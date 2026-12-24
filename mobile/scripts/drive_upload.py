# /// script
# requires-python = ">=3.10"
# dependencies = []
# ///
"""把已驗證的 APK 上傳到 Google Drive(只新增、不刪除),只依賴 Python 標準函式庫。

用法(由 uv 提供直譯器;CI 與本機是同一條指令):

    uv run --no-project --python 3.12 mobile/scripts/drive_upload.py check            # 唯讀前置檢查
    uv run --no-project --python 3.12 mobile/scripts/drive_upload.py upload <apk>     # 上傳並以 id 驗證
    uv run --no-project --python 3.12 mobile/scripts/drive_upload.py --self-test      # 自測(行程內假 Drive,不碰網路)

(3.12 是撰寫當時的觀察值;使用前自己查現況。)

輸入:四個環境變數(這是本腳本讀取的唯一環境變數;token 與 Drive 的端點是常數,不可由命令列或環境變數覆寫,
否則 refresh token 可以被送到任意主機):

    MOBILE_DRIVE_CLIENT_ID  MOBILE_DRIVE_CLIENT_SECRET  MOBILE_DRIVE_REFRESH_TOKEN  MOBILE_DRIVE_FOLDER_NAME

退出碼:0 成功(含 check 找不到資料夾而只報告);1 Drive 端失敗(同名資料夾不只一個、API 4xx/5xx、上傳或驗證不符);
2 設定或用法錯(缺環境變數、資料夾名稱空白或含換行、APK 不存在);3 授權失敗(token 端點拒絕、scope 不符)。
不重試:任何失敗直接結束,要重來就重跑 job(每次重試都可能多一份檔案)。

只送出五種請求:token 端點 POST、以名稱列出資料夾 GET(只在資料夾解析一處)、以 id 取回 metadata GET、
建立資料夾 / 啟動上傳工作階段 POST、上傳內容 PUT。沒有 DELETE、沒有 PATCH、沒有任何移入垃圾桶的呼叫。
輸出前一律先遮蔽 client id、client secret、refresh token 與 access token 的值。
"""

from __future__ import annotations

import argparse
import ast
import hashlib
import json
import os
import re
import sys
import tempfile
import threading
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import NamedTuple

for _stream in (sys.stdout, sys.stderr):
    try:
        _stream.reconfigure(encoding="utf-8", errors="replace")
    except Exception:  # pragma: no cover
        pass

SCOPE_FILE = "https://www.googleapis.com/auth/drive.file"
FOLDER_MIME = "application/vnd.google-apps.folder"
APK_MIME = "application/vnd.android.package-archive"
ENV_CLIENT_ID = "MOBILE_DRIVE_CLIENT_ID"
ENV_CLIENT_SECRET = "MOBILE_DRIVE_CLIENT_SECRET"
ENV_REFRESH_TOKEN = "MOBILE_DRIVE_REFRESH_TOKEN"
ENV_FOLDER_NAME = "MOBILE_DRIVE_FOLDER_NAME"
ENV_NAMES = (ENV_CLIENT_ID, ENV_CLIENT_SECRET, ENV_REFRESH_TOKEN, ENV_FOLDER_NAME)
EXIT_OK, EXIT_DRIVE, EXIT_CONFIG, EXIT_AUTH = 0, 1, 2, 3


class Endpoints(NamedTuple):
    token: str
    api: str
    upload: str


DEFAULT_ENDPOINTS = Endpoints("https://oauth2.googleapis.com/token", "https://www.googleapis.com/drive/v3", "https://www.googleapis.com/upload/drive/v3")


API_TIMEOUT = 60
UPLOAD_TIMEOUT = 900
MASK = "***"
NOT_VISIBLE_NOTE = (
    "你若曾在 Drive 網頁上手建過同名資料夾,app 看不見它(drive.file 只看得見這個 Cloud 專案的 app 建立或被開啟的內容),"
    "屆時會出現兩個同名資料夾;請把手建的那一個改名或刪掉。"
)


class Fail(Exception):
    def __init__(self, code: int, lines: list[str]):
        super().__init__("; ".join(lines))
        self.code = code
        self.lines = lines


class _Out:
    """所有輸出的唯一出口:先遮蔽憑證的值(長度至少 8 才替換,避免誤傷短字串)。"""

    def __init__(self, emit):
        self._emit = emit
        self._secrets: list[str] = []

    def add_secret(self, value: str) -> None:
        if value and len(value) >= 8:
            for v in (value, urllib.parse.quote(value, safe="")):
                if v not in self._secrets:
                    self._secrets.append(v)

    def mask(self, text: str) -> str:
        for v in sorted(self._secrets, key=len, reverse=True):
            text = text.replace(v, MASK)
        return text

    def __call__(self, text: str) -> None:
        self._emit(self.mask(text))


def _gh_escape(text: str) -> str:
    return text.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")


def _warn(out: _Out, title: str, message: str) -> None:
    out(f"::warning title={title}::{_gh_escape(message)}")


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    """不跟隨轉址:轉址可能把 Authorization 帶去別的主機。"""

    def redirect_request(self, *args, **kwargs):
        return None


class _Web:
    def __init__(self, opener=None):
        self.opener = opener or urllib.request.build_opener(_NoRedirect)

    def request(self, method: str, url: str, headers: dict | None = None, data: bytes | None = None, timeout: int = API_TIMEOUT):
        req = urllib.request.Request(url, data=data, headers=headers or {}, method=method)
        try:
            with self.opener.open(req, timeout=timeout) as resp:
                return resp.status, resp.headers, resp.read()
        except urllib.error.HTTPError as exc:
            return exc.code, exc.headers, exc.read()
        except (urllib.error.URLError, OSError) as exc:
            raise Fail(EXIT_DRIVE, [f"網路錯誤({method} {urllib.parse.urlsplit(url).netloc}):{type(exc).__name__}: {exc}"])


def _json(raw: bytes) -> dict:
    try:
        data = json.loads(raw.decode("utf-8")) if raw else {}
    except (UnicodeDecodeError, json.JSONDecodeError):
        return {}
    return data if isinstance(data, dict) else {}


def _excerpt(raw: bytes) -> str:
    return raw.decode("utf-8", "replace").strip().replace("\n", " ")[:300]


def _reason(raw: bytes) -> str:
    err = _json(raw).get("error")
    if isinstance(err, dict):
        errors = err.get("errors")
        if isinstance(errors, list) and errors and isinstance(errors[0], dict) and errors[0].get("reason"):
            return str(errors[0]["reason"])
        return str(err.get("status") or err.get("message") or "")
    return str(err or "")


def _esc(value: str) -> str:
    return value.replace("\\", "\\\\").replace("'", "\\'")


def _origin(url: str) -> tuple[str, str]:
    p = urllib.parse.urlsplit(url)
    return p.scheme, p.netloc


# ---------------------------------------------------------------- 診斷(哪一項 → 最常見根因 → 下一步)


def _token_failure(status: int, raw: bytes) -> Fail:
    parsed = _json(raw)
    err = str(parsed.get("error") or "")
    body = f"伺服器回應:HTTP {status} {_excerpt(raw)}"
    if err == "invalid_grant":
        return Fail(EXIT_AUTH, [
            "授權失敗:token 端點回 invalid_grant,refresh token 已失效。",
            "最常見根因:OAuth 同意畫面停在「測試」狀態(測試狀態的 refresh token 約 7 天後撤銷〔觀察:Google 文件,2026-08;你要自己查證現況〕)、"
            "你在 Google 帳號的第三方存取權頁移除了這個 app、或 token 長期未使用。",
            "下一步:確認同意畫面已正式發布(In production),再在 repo 根目錄、你自己的終端機執行 bash mobile/scripts/renew-drive-token.sh,重新取得 refresh token 並更新三個 secret。",
            body,
        ])
    if err in ("invalid_client", "deleted_client") or "deleted_client" in body:
        return Fail(EXIT_AUTH, [
            f"授權失敗:token 端點回 {err or 'invalid_client'},用戶端不被接受。",
            "最常見根因:client id / secret 不符、用戶端已被刪除、或 secret 被重設。",
            "下一步:確認 MOBILE_DRIVE_CLIENT_ID 與 MOBILE_DRIVE_CLIENT_SECRET 來自同一個用戶端,且類型是「桌面應用程式」。",
            body,
        ])
    if err == "unauthorized_client":
        return Fail(EXIT_AUTH, [
            "授權失敗:token 端點回 unauthorized_client,這個用戶端不能用 refresh token 換 token。",
            "最常見根因:用戶端類型選錯(不是桌面應用程式)。",
            "下一步:重建「桌面應用程式」型用戶端,並重新取得 refresh token。",
            body,
        ])
    code = EXIT_AUTH if status < 500 else EXIT_DRIVE
    return Fail(code, [f"token 端點失敗:HTTP {status} {err or '(無錯誤代碼)'}。", "下一步:5xx 為 Google 端錯誤,重跑 job;4xx 請核對三件套。", body])


def _api_failure(step: str, status: int, raw: bytes) -> Fail:
    reason = _reason(raw)
    head = f"Drive API 失敗({step}):HTTP {status},原因代碼 {reason or '(無)'}。"
    tail = f"伺服器回應:{_excerpt(raw)}"
    if status == 401:
        return Fail(EXIT_DRIVE, [head, "最常見根因:access token 被拒。", "下一步:重跑一次;仍失敗就視同 invalid_grant 處理(重新取得 refresh token)。", tail])
    if status == 403 and reason in ("insufficientPermissions", "insufficientFilePermissions"):
        return Fail(EXIT_DRIVE, [head, "最常見根因:這個身分對資料夾沒有寫入權,多半是權限被改,或 refresh token 的範圍不是預期的那個。", "下一步:確認資料夾仍由這個 app 建立且未被改權限,必要時重新取得 refresh token。", tail])
    if status == 403 and reason == "storageQuotaExceeded":
        return Fail(EXIT_DRIVE, [head, "最常見根因:帳號的雲端空間已滿。", "下一步:CI 不能替你清空間;手動清出空間後重跑 job。", tail])
    if status == 404:
        return Fail(EXIT_DRIVE, [head, "最常見根因:目標在兩次請求之間被刪除或移入垃圾桶。", "下一步:重跑 job。", tail])
    if status >= 500:
        return Fail(EXIT_DRIVE, [head, "最常見根因:Google 端錯誤。", "下一步:重跑 job(若 Drive 已有同名檔,重跑會多一份,見 drive-upload.md)。", tail])
    return Fail(EXIT_DRIVE, [head, "下一步:依原因代碼查 Drive API 文件;本腳本不重試。", tail])


# ---------------------------------------------------------------- 流程


def _get_access_token(web: _Web, ep: "Endpoints", env: dict, out: _Out) -> str:
    form = urllib.parse.urlencode({
        "client_id": env[ENV_CLIENT_ID],
        "client_secret": env[ENV_CLIENT_SECRET],
        "refresh_token": env[ENV_REFRESH_TOKEN],
        "grant_type": "refresh_token",
    }).encode("ascii")
    status, _h, raw = web.request("POST", ep.token, {"Content-Type": "application/x-www-form-urlencoded"}, form)
    if status != 200:
        raise _token_failure(status, raw)
    parsed = _json(raw)
    access = parsed.get("access_token")
    if not isinstance(access, str) or not access:
        raise Fail(EXIT_AUTH, ["授權失敗:token 回應沒有 access_token。", f"伺服器回應:{_excerpt(raw)}"])
    out.add_secret(access)
    scope_raw = parsed.get("scope")
    if not isinstance(scope_raw, str) or not scope_raw.strip():
        raise Fail(EXIT_AUTH, [
            "授權失敗:token 回應沒有 scope 欄位,無法確認權限範圍恰為 drive.file。",
            "下一步:這道檢查不放行缺 scope 的回應;請確認用的是專屬用戶端重新取得的 refresh token。",
        ])
    scopes = set(scope_raw.split())
    if scopes != set([SCOPE_FILE]):
        raise Fail(EXIT_AUTH, [
            f"授權失敗:token 的權限範圍不是恰為 drive.file(實際:{' '.join(sorted(scopes))})。",
            "這個 refresh token 的權限範圍比 drive.file 寬,多半是重用了其他用途的用戶端或 token。",
            "下一步:CI 要用專屬用戶端重新取得 refresh token。",
        ])
    return access


def _auth(tok: str, **extra: str) -> dict:
    return {"Authorization": f"Bearer {tok}", **extra}


def _resolve_folder(web: _Web, ep: "Endpoints", tok: str, name: str, create: bool, out: _Out) -> str | None:
    query = urllib.parse.urlencode({
        "q": "mimeType = '%s' and name = '%s' and trashed = false" % (FOLDER_MIME, _esc(name)),
        "fields": "nextPageToken,files(id,name,mimeType,trashed)",
        "pageSize": "10",
        "spaces": "drive",
    })
    status, _h, raw = web.request("GET", f"{ep.api}/files?{query}", _auth(tok))
    if not 200 <= status < 300:
        raise _api_failure("以名稱列出資料夾", status, raw)
    parsed = _json(raw)
    files = parsed.get("files") if isinstance(parsed.get("files"), list) else []
    ids = [str(f.get("id")) for f in files if isinstance(f, dict)]
    if len(ids) >= 2 or parsed.get("nextPageToken"):
        more = "(回應還有下一頁)" if parsed.get("nextPageToken") else ""
        raise Fail(EXIT_DRIVE, [
            f"資料夾「{name}」有多個同名的結果{more},不任選其一,也不建立或上傳:",
            *[f"  - {i}" for i in ids],
            "最常見根因:資料夾曾被重建(例如從垃圾桶還原)。請在 Drive 介面合併成一個,保留由 app 建立的那個。",
        ])
    if len(ids) == 1:
        fid = ids[0]
        status, _h, raw = web.request("GET", f"{ep.api}/files/{urllib.parse.quote(fid, safe='')}?fields=id,name,mimeType,trashed", _auth(tok))
        if not 200 <= status < 300:
            raise _api_failure("以 id 取回資料夾", status, raw)
        meta = _json(raw)
        if meta.get("mimeType") != FOLDER_MIME:
            raise Fail(EXIT_DRIVE, [f"id {fid} 不是資料夾(mimeType {meta.get('mimeType')})。"])
        if meta.get("trashed"):
            raise Fail(EXIT_DRIVE, [f"資料夾 {fid} 在垃圾桶裡;請還原或重建後重跑 job。"])
        return fid
    if not create:
        _warn(out, "Drive 資料夾", f"找不到這個 app 看得見的資料夾「{name}」;第一次 tag 發版時會建立。" + NOT_VISIBLE_NOTE)
        return None
    body = json.dumps({"name": name, "mimeType": FOLDER_MIME}).encode("utf-8")
    status, _h, raw = web.request("POST", f"{ep.api}/files?fields=id,name,mimeType", _auth(tok, **{"Content-Type": "application/json; charset=UTF-8"}), body)
    if not 200 <= status < 300:
        raise _api_failure("建立資料夾", status, raw)
    fid = _json(raw).get("id")
    if not isinstance(fid, str) or not fid:
        raise Fail(EXIT_DRIVE, ["建立資料夾的回應沒有 id。", f"伺服器回應:{_excerpt(raw)}"])
    _warn(out, "Drive 資料夾", f"已在「我的雲端硬碟」根目錄建立資料夾「{name}」(id {fid})。" + NOT_VISIBLE_NOTE)
    return fid


def _create_file(web: _Web, ep: "Endpoints", tok: str, apk: Path, data: bytes, folder_id: str) -> str:
    meta = json.dumps({"name": apk.name, "parents": [folder_id]}).encode("utf-8")
    headers = _auth(tok, **{
        "Content-Type": "application/json; charset=UTF-8",
        "X-Upload-Content-Type": APK_MIME,
        "X-Upload-Content-Length": str(len(data)),
    })
    status, resp_headers, raw = web.request("POST", f"{ep.upload}/files?uploadType=resumable&fields=id,name", headers, meta)
    if not 200 <= status < 300:
        raise _api_failure("啟動上傳工作階段", status, raw)
    location = resp_headers.get("Location")
    if not location:
        raise Fail(EXIT_DRIVE, ["啟動上傳工作階段的回應沒有 Location。"])
    if _origin(location) != _origin(ep.upload):
        raise Fail(EXIT_DRIVE, [f"上傳工作階段的 Location 不在預期的主機({urllib.parse.urlsplit(location).netloc}),拒絕上傳。"])
    status, _h, raw = web.request("PUT", location, {"Content-Type": APK_MIME, "Content-Length": str(len(data))}, data, timeout=UPLOAD_TIMEOUT)
    if not 200 <= status < 300:
        raise _api_failure("上傳內容", status, raw)
    fid = _json(raw).get("id")
    if not isinstance(fid, str) or not fid:
        raise Fail(EXIT_DRIVE, ["上傳完成的回應沒有 id,無法驗證結果。", f"伺服器回應:{_excerpt(raw)}"])
    return fid


def _verify_upload(web: _Web, ep: "Endpoints", tok: str, fid: str, apk: Path, size: int, md5: str, folder_id: str) -> dict:
    url = f"{ep.api}/files/{urllib.parse.quote(fid, safe='')}?fields=id,name,size,md5Checksum,mimeType,parents,trashed"
    status, _h, raw = web.request("GET", url, _auth(tok))
    if not 200 <= status < 300:
        raise _api_failure("以 id 取回新檔 metadata", status, raw)
    meta = _json(raw)
    problems: list[str] = []
    if meta.get("name") != apk.name:
        problems.append(f"名稱不符:期望 {apk.name},實際 {meta.get('name')}")
    if str(meta.get("size")) != str(size):
        problems.append(f"大小不符:期望 {size} 位元組,實際 {meta.get('size')}")
    if str(meta.get("md5Checksum") or "").lower() != md5:
        problems.append(f"MD5 不符:期望 {md5},實際 {meta.get('md5Checksum')}")
    if folder_id not in (meta.get("parents") or []):
        problems.append(f"所在資料夾不符:期望 {folder_id},實際 {meta.get('parents')}")
    if meta.get("trashed"):
        problems.append("新檔在垃圾桶裡")
    if problems:
        raise Fail(EXIT_DRIVE, ["上傳後的驗證失敗(以新檔 id 取回 metadata 比對):", *[f"  - {p}" for p in problems]])
    return meta


def _config_errors(argv_cmd: str, apk_arg: str | None, env: dict) -> list[str]:
    missing = [n for n in ENV_NAMES if not (env.get(n) or "").strip()]
    if missing:
        return [f"缺少設定:{', '.join(missing)}。請以 GitHub 的 secrets / variables 提供這四個值(見 references/drive-upload.md)。"]
    folder = env[ENV_FOLDER_NAME]
    if "\n" in folder or "\r" in folder:
        return [ENV_FOLDER_NAME + " 含換行字元(複製貼上時常見);請重設成單行。"]
    if argv_cmd == "upload" and not Path(apk_arg or "").is_file():
        return [f"找不到要上傳的 APK:{apk_arg}"]
    return []


def run_cli(argv: list[str], env: dict, ep: "Endpoints", emit, opener=None) -> int:
    parser = argparse.ArgumentParser(prog="drive_upload.py", description="把已驗證的 APK 上傳到 Google Drive(只新增)")
    parser.add_argument("--self-test", action="store_true", help="自測(行程內假 Drive)")
    sub = parser.add_subparsers(dest="cmd", required=True)
    sub.add_parser("check", help="唯讀前置檢查:換 token、驗 scope、以名稱解析資料夾(找不到只警告,不建立)")
    up = sub.add_parser("upload", help="上傳 APK(只新增)")
    up.add_argument("apk", help="已驗證的 APK 路徑")
    args = parser.parse_args(argv)
    out = _Out(emit)
    for n in (ENV_CLIENT_ID, ENV_CLIENT_SECRET, ENV_REFRESH_TOKEN):
        out.add_secret(env.get(n) or "")
    problems = _config_errors(args.cmd, getattr(args, "apk", None), env)
    if problems:
        for p in problems:
            out(p)
        out(f"::error::{_gh_escape(problems[0])}")
        return EXIT_CONFIG
    web = _Web(opener)
    name = env[ENV_FOLDER_NAME]
    try:
        tok = _get_access_token(web, ep, env, out)
        folder_id = _resolve_folder(web, ep, tok, name, args.cmd == "upload", out)
        if args.cmd == "check":
            out(f"前置檢查通過:資料夾「{name}」" + (f"id {folder_id}" if folder_id else "尚未建立(第一次 tag 發版時建立)"))
            return EXIT_OK
        apk = Path(args.apk)
        data = apk.read_bytes()
        md5 = hashlib.md5(data, usedforsecurity=False).hexdigest()
        fid = _create_file(web, ep, tok, apk, data, folder_id)
        meta = _verify_upload(web, ep, tok, fid, apk, len(data), md5, folder_id)
    except Fail as exc:
        for line in exc.lines:
            out(line)
        out(f"::error::{_gh_escape(exc.lines[0])}")
        return exc.code
    out("上傳完成並已驗證:")
    out(f"  file id: {fid}")
    out(f"  名稱: {meta.get('name')}")
    out(f"  位元組數: {len(data)}")
    out(f"  MD5: {md5}")
    out(f"  資料夾 id: {folder_id}")
    return EXIT_OK


def main(argv: list[str] | None = None) -> int:
    try:
        return run_cli(sys.argv[1:] if argv is None else argv, dict(os.environ), DEFAULT_ENDPOINTS, lambda s: print(s, flush=True))
    except SystemExit as exc:
        return exc.code if isinstance(exc.code, int) else EXIT_CONFIG


# ==== SELFTEST-BOUNDARY 以下不屬於上傳路徑(結構掃描 U17 只看這一行之前的程式碼) ====

FAKE_ENV = {
    ENV_CLIENT_ID: "fake-client-id-selftest",
    ENV_CLIENT_SECRET: "fake-client-secret-selftest",
    ENV_REFRESH_TOKEN: "fake-refresh-token-selftest",
    ENV_FOLDER_NAME: "Selftest Folder",
}
FAKE_ACCESS = "fake-access-token-selftest"
APK_NAME = "app-release-selftest.apk"
APK_BYTES = bytes((i * 7 + 3) % 256 for i in range(5000))
APK_MD5 = hashlib.md5(APK_BYTES, usedforsecurity=False).hexdigest()
ALL_METHODS: set[str] = set()


def _err_body(status: int, reason: str, message: str = "x") -> dict:
    return {"error": {"code": status, "message": message, "errors": [{"domain": "global", "reason": reason, "message": message}]}}


class _Fake:
    """行程內的假 Drive:記錄每個請求,並實作真實 API 會拒絕的情形。"""

    def __init__(self, **cfg):
        self.cfg = {
            "token": "ok", "visible": [("fld-1", FAKE_ENV[ENV_FOLDER_NAME])], "hidden": False, "next_page": False,
            "list_status": None, "folder_get": "ok", "folder_create": "ok", "session": "ok", "put": "ok", "meta": "ok",
        }
        self.cfg.update(cfg)
        self.log: list[tuple[str, str, str, dict]] = []  # (標籤, 方法, 路徑, 查詢)
        self.visible = [{"id": i, "name": n, "mimeType": FOLDER_MIME, "trashed": False} for i, n in self.cfg["visible"]]
        self.hidden = [{"id": "fld-web", "name": FAKE_ENV[ENV_FOLDER_NAME], "mimeType": FOLDER_MIME, "trashed": False}] if self.cfg["hidden"] else []
        self.created: dict[str, dict] = {}
        self.sessions: dict[str, dict] = {}
        self.files: dict[str, dict] = {}
        self.server = None

    # ---- 生命週期
    def start(self):
        fake = self

        class H(BaseHTTPRequestHandler):
            def log_message(self, *a):
                pass

            def _go(self):
                fake._handle(self)

            do_GET = do_POST = do_PUT = do_DELETE = do_PATCH = _go

        self.server = ThreadingHTTPServer(("127.0.0.1", 0), H)
        self.port = self.server.server_address[1]
        threading.Thread(target=self.server.serve_forever, daemon=True).start()

    def stop(self):
        self.server.shutdown()
        self.server.server_close()

    def endpoints(self) -> Endpoints:
        base = f"http://127.0.0.1:{self.port}"
        return Endpoints(f"{base}/token", f"{base}/drive/v3", f"{base}/upload/drive/v3")

    def labels(self) -> list[str]:
        return [x[0] for x in self.log]

    # ---- 路由
    def _send(self, h, status, body=None, headers=None):
        raw = json.dumps(body).encode("utf-8") if body is not None else b""
        h.send_response(status)
        h.send_header("Content-Type", "application/json")
        h.send_header("Content-Length", str(len(raw)))
        for k, v in (headers or {}).items():
            h.send_header(k, v)
        h.end_headers()
        h.wfile.write(raw)

    def _fields(self, q, obj):
        want = q.get("fields", [""])[0]
        if not want:
            return obj
        keep = {f.strip() for f in want.split(",")}
        return {k: v for k, v in obj.items() if k in keep}

    def _api_error(self, h, spec):
        status, reason = spec
        self._send(h, status, _err_body(status, reason))

    def _handle(self, h):
        url = urllib.parse.urlsplit(h.path)
        q = urllib.parse.parse_qs(url.query, keep_blank_values=True)
        n = int(h.headers.get("Content-Length") or 0)
        body = h.rfile.read(n) if n else b""
        path, method = url.path, h.command
        ALL_METHODS.add(method)

        def rec(label):
            self.log.append((label, method, path, {k: v[0] for k, v in q.items()}))

        if path == "/token" and method == "POST":
            rec("token")
            return self._token(h, body)
        auth_ok = h.headers.get("Authorization") == "Bearer " + FAKE_ACCESS
        if path == "/drive/v3/files" and method == "GET":
            rec("list")
            if not auth_ok:
                return self._api_error(h, (401, "authError"))
            if self.cfg.get("echo_api"):
                everything = " ".join([h.headers.get("Authorization", ""), *FAKE_ENV.values()])
                return self._send(h, 403, _err_body(403, "rateLimitExceeded", "denied " + everything))
            if self.cfg["list_status"]:
                return self._api_error(h, self.cfg["list_status"])
            return self._list(h, q)
        if path == "/drive/v3/files" and method == "POST":
            rec("create-folder")
            meta = json.loads(body or b"{}")
            if meta.get("mimeType") != FOLDER_MIME or not meta.get("name"):
                return self._api_error(h, (400, "invalid"))
            if self.cfg["folder_create"] == "noid":
                return self._send(h, 200, {"name": meta["name"], "mimeType": FOLDER_MIME})
            rec_f = {"id": "fld-new-1", "name": meta["name"], "mimeType": FOLDER_MIME, "trashed": False, "parents": ["root-id"]}
            self.created[rec_f["id"]] = rec_f
            return self._send(h, 200, self._fields(q, rec_f))
        m = re.fullmatch(r"/drive/v3/files/([^/]+)", path)
        if m and method == "GET":
            fid = m.group(1)
            if fid in self.files:
                rec("file-get")
                return self._file_get(h, q, fid)
            rec("folder-get")
            return self._folder_get(h, q, fid)
        if path == "/upload/drive/v3/files" and method == "POST":
            rec("session")
            return self._session(h, body)
        m = re.fullmatch(r"/upload/session/(\d+)", path)
        if m and method == "PUT":
            rec("put")
            return self._put(h, m.group(1), body)
        rec("other")
        self._api_error(h, (405, "methodNotAllowed"))

    def _token(self, h, body):
        form = urllib.parse.parse_qs(body.decode("utf-8"))
        mode = self.cfg["token"]
        sent = form.get("refresh_token", [""])[0]
        if mode == "invalid_grant":
            return self._send(h, 400, {"error": "invalid_grant", "error_description": "Token has been expired or revoked."})
        if mode == "echo":
            echoed = " ".join(f"{k}={v[0]}" for k, v in form.items() if k in ("client_id", "client_secret", "refresh_token"))
            return self._send(h, 400, {"error": "invalid_grant", "error_description": "Bad Request " + echoed})
        if mode == "invalid_client":
            return self._send(h, 401, {"error": "invalid_client", "error_description": "Unauthorized"})
        if mode == "deleted_client":
            return self._send(h, 401, {"error": "deleted_client", "error_description": "The OAuth client was deleted."})
        if mode == "unauthorized_client":
            return self._send(h, 400, {"error": "unauthorized_client", "error_description": "Unauthorized"})
        if form.get("grant_type") != ["refresh_token"] or form.get("client_id") != [FAKE_ENV[ENV_CLIENT_ID]] or form.get("client_secret") != [FAKE_ENV[ENV_CLIENT_SECRET]]:
            return self._send(h, 401, {"error": "invalid_client", "error_description": "Unauthorized"})
        if sent != FAKE_ENV[ENV_REFRESH_TOKEN]:
            return self._send(h, 400, {"error": "invalid_grant", "error_description": "Bad Request"})
        resp = {"access_token": FAKE_ACCESS, "expires_in": 3599, "token_type": "Bearer", "scope": SCOPE_FILE}
        if mode == "wide":
            resp["scope"] = SCOPE_FILE + " https://www.googleapis.com/auth/drive"
        if mode == "no_scope":
            del resp["scope"]
        self._send(h, 200, resp)

    def _list(self, h, q):
        text = q.get("q", [""])[0]
        m = re.search(r"name = '((?:[^'\\]|\\.)*)'", text)
        name = re.sub(r"\\(.)", r"\1", m.group(1)) if m else None
        pool = list(self.visible)
        found = [f for f in pool if FOLDER_MIME in text and "trashed = false" in text and f["name"] == name and not f["trashed"]]
        resp = {"files": [self._fields({"fields": ["id,name,mimeType,trashed"]}, f) for f in found]}
        if self.cfg["next_page"]:
            resp["nextPageToken"] = "next-token"
        self._send(h, 200, resp)

    def _folder_get(self, h, q, fid):
        if self.cfg["folder_get"] == "404":
            return self._api_error(h, (404, "notFound"))
        known = {f["id"]: f for f in self.visible}
        known.update(self.created)
        if fid not in known:
            return self._api_error(h, (404, "notFound"))
        f = dict(known[fid])
        if self.cfg["folder_get"] == "notfolder":
            f["mimeType"] = "text/plain"
        if self.cfg["folder_get"] == "trashed":
            f["trashed"] = True
        self._send(h, 200, self._fields(q, f))

    def _session(self, h, body):
        spec = self.cfg["session"]
        if isinstance(spec, tuple):
            return self._api_error(h, spec)
        meta = json.loads(body or b"{}")
        parent = (meta.get("parents") or [None])[0]
        known = {f["id"] for f in self.visible} | set(self.created)
        if parent not in known:
            return self._api_error(h, (404, "notFound"))
        if spec == "noloc":
            return self._send(h, 200, {})
        sid = str(len(self.sessions) + 1)
        self.sessions[sid] = {"name": meta.get("name"), "parents": meta.get("parents")}
        loc = "http://127.0.0.2:1/elsewhere" if spec == "offsite" else f"http://127.0.0.1:{self.port}/upload/session/{sid}"
        self._send(h, 200, {}, {"Location": loc})

    def _put(self, h, sid, body):
        spec = self.cfg["put"]
        if isinstance(spec, tuple):
            return self._api_error(h, spec)
        sess = self.sessions.get(sid)
        if sess is None:
            return self._api_error(h, (404, "notFound"))
        if self.cfg["put"] == "noid":
            return self._send(h, 200, {"name": sess["name"]})
        fid = "file-0001"
        self.files[fid] = {
            "id": fid, "name": sess["name"], "size": str(len(body)), "md5Checksum": hashlib.md5(body, usedforsecurity=False).hexdigest(),
            "mimeType": APK_MIME, "parents": sess["parents"], "trashed": False,
        }
        self._send(h, 200, {"id": fid, "name": sess["name"]})

    def _file_get(self, h, q, fid):
        mode = self.cfg["meta"]
        if mode == "404":
            return self._api_error(h, (404, "notFound"))
        f = dict(self.files[fid])
        if mode == "size":
            f["size"] = str(int(f["size"]) + 1)
        if mode == "md5":
            f["md5Checksum"] = "0" * 32
        if mode == "parents":
            f["parents"] = ["fld-other"]
        if mode == "trashed":
            f["trashed"] = True
        self._send(h, 200, self._fields(q, f))


def _run(cfg: dict, cmd: str, env: dict | None = None, apk: bool = True, apk_path: str | None = None):
    fake = _Fake(**cfg)
    fake.start()
    out: list[str] = []
    try:
        with tempfile.TemporaryDirectory(prefix="drive_upload_selftest_") as tmp:
            p = Path(tmp) / APK_NAME
            if apk:
                p.write_bytes(APK_BYTES)
            argv = [cmd] if cmd == "check" else [cmd, apk_path or str(p)]
            opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
            try:
                code = run_cli(argv, dict(FAKE_ENV if env is None else env), fake.endpoints(), out.append, opener)
            except SystemExit as exc:
                code = exc.code if isinstance(exc.code, int) else 2
            except Exception as exc:  # 判定被拿掉時可能在別處炸開:記成「例外」,讓該列轉紅,不讓自測整個中斷
                code = f"例外 {type(exc).__name__}"
    finally:
        fake.stop()
    return code, "\n".join(out), fake


def _env_without(*names):
    return {k: v for k, v in FAKE_ENV.items() if k not in names}


def _product_ast():
    src = Path(__file__).read_text(encoding="utf-8")
    lines = src.splitlines()
    boundary = next(i for i, l in enumerate(lines, 1) if l.startswith("# ==== SELFTEST-BOUNDARY"))
    tree = ast.parse(src)
    nodes = [n for n in tree.body if (n.end_lineno or 0) < boundary]
    doc_ids = set()
    for n in nodes:
        for x in ast.walk(n):
            if isinstance(x, (ast.FunctionDef, ast.ClassDef)) and x.body and isinstance(x.body[0], ast.Expr) and isinstance(x.body[0].value, ast.Constant) and isinstance(x.body[0].value.value, str):
                doc_ids.add(id(x.body[0].value))
    strings = [c.value for n in nodes for c in ast.walk(n) if isinstance(c, ast.Constant) and isinstance(c.value, str) and id(c) not in doc_ids]
    return nodes, strings


def run_self_test() -> int:
    rows: list[tuple[str, str, str, str]] = []  # (id, 情境, 預期, 實際)
    names_of = lambda out: all(n in out for n in ENV_NAMES)

    def add(rid, label, want, got):
        rows.append((rid, label, want, got))

    def seq(fake):
        return ",".join(fake.labels()) or "(無請求)"

    # U1 正向
    code, out, fk = _run({}, "check")
    add("U1-check", "正向 check(恰 1 個同名資料夾)", "0;token,list,folder-get;印出資料夾 id", f"{code};{seq(fk)};{'印出資料夾 id' if 'fld-1' in out else '未印'}")
    code, out, fk = _run({}, "upload")
    shown = all(x in out for x in ("file-0001", str(len(APK_BYTES)), APK_MD5, "fld-1"))
    add("U1", "正向 upload(恰 1 個同名資料夾)", "0;token,list,folder-get,session,put,file-get;印出 id、大小、MD5、資料夾", f"{code};{seq(fk)};{'印出 id、大小、MD5、資料夾' if shown else '輸出缺項'}")

    # U2 三件套缺項
    for rid, name in (("U2-id", ENV_CLIENT_ID), ("U2-secret", ENV_CLIENT_SECRET), ("U2-token", ENV_REFRESH_TOKEN)):
        code, out, fk = _run({}, "upload", _env_without(name))
        add(rid, f"缺 {name}", f"2;指名 {name};0 次請求", f"{code};{'指名 ' + name if name in out else '未指名'};{len(fk.log)} 次請求")
    code, out, fk = _run({}, "check", {})
    add("U2-all", "四項全缺(check)", "2;四個名稱全列;0 次請求", f"{code};{'四個名稱全列' if names_of(out) else '名稱不全'};{len(fk.log)} 次請求")

    # U3 資料夾名稱
    code, out, fk = _run({}, "upload", _env_without(ENV_FOLDER_NAME))
    add("U3-missing", "缺 MOBILE_DRIVE_FOLDER_NAME", "2;0 次請求", f"{code};{len(fk.log)} 次請求")
    code, out, fk = _run({}, "upload", {**FAKE_ENV, ENV_FOLDER_NAME: "   "})
    add("U3-blank", "資料夾名稱只有空白", "2;0 次請求", f"{code};{len(fk.log)} 次請求")
    code, out, fk = _run({}, "upload", {**FAKE_ENV, ENV_FOLDER_NAME: "Selftest\nFolder"})
    add("U3-newline", "資料夾名稱含換行", "2;0 次請求", f"{code};{len(fk.log)} 次請求")

    # U4 APK 不存在
    code, out, fk = _run({}, "upload", apk=False)
    add("U4", "APK 不存在", "2;0 次請求", f"{code};{len(fk.log)} 次請求")

    # U5 / U6 授權失敗
    code, out, fk = _run({"token": "invalid_grant"}, "upload")
    ok = "正式發布" in out and "重新取得" in out and "renew-drive-token.sh" in out
    add("U5", "token 端點 invalid_grant", "3;訊息含正式發布、重新取得與 renew-drive-token.sh 的指引", f"{code};{'訊息含正式發布、重新取得與 renew-drive-token.sh 的指引' if ok else '訊息缺指引'}")
    for rid, mode, key in (("U6-invalid_client", "invalid_client", "來自同一個用戶端"), ("U6-deleted_client", "deleted_client", "來自同一個用戶端"), ("U6-unauthorized_client", "unauthorized_client", "重建「桌面應用程式」型用戶端")):
        code, out, fk = _run({"token": mode}, "upload")
        add(rid, f"token 端點 {mode}", f"3;訊息含專屬診斷({key})", f"{code};{'訊息含專屬診斷(' + key + ')' if key in out else '訊息缺專屬診斷(' + key + ')'}")

    # U7 scope
    code, out, fk = _run({"token": "wide"}, "upload")
    add("U7-wide", "scope 較寬(多了完整 drive)", "3;未進入資料夾解析", f"{code};{'未進入資料夾解析' if 'list' not in fk.labels() else '已進入資料夾解析'}")
    code, out, fk = _run({"token": "no_scope"}, "upload")
    add("U7-noscope", "token 回應缺 scope", "3;未進入資料夾解析", f"{code};{'未進入資料夾解析' if 'list' not in fk.labels() else '已進入資料夾解析'}")

    # U8 網頁手建的同名資料夾(假服務持有、列出時不回傳)
    code, out, fk = _run({"hidden": True, "visible": []}, "check")
    add("U8-check", "0 個看得見的同名資料夾(check)", "0;token,list;::warning 與看不見手建同名資料夾說明;無建立請求", f"{code};{seq(fk)};{'::warning 與看不見手建同名資料夾說明' if '::warning' in out and '看不見' in out and '手建' in out else '缺警告或說明'};{'無建立請求' if 'create-folder' not in fk.labels() else '有建立請求'}")
    code, out, fk = _run({"hidden": True, "visible": []}, "upload")
    parents = fk.sessions.get("1", {}).get("parents")
    add("U8-upload", "0 個看得見的同名資料夾(upload)", "0;1 次建立資料夾;::warning 含新資料夾 id;parents=['fld-new-1']",
        f"{code};{fk.labels().count('create-folder')} 次建立資料夾;{'::warning 含新資料夾 id' if '::warning' in out and 'fld-new-1' in out else '警告缺漏'};parents={parents}")

    # U9 同名不只一個
    code, out, fk = _run({"visible": [("fld-a", FAKE_ENV[ENV_FOLDER_NAME]), ("fld-b", FAKE_ENV[ENV_FOLDER_NAME])]}, "upload")
    add("U9-two", "2 個同名資料夾", "1;列出 fld-a 與 fld-b;token,list", f"{code};{'列出 fld-a 與 fld-b' if 'fld-a' in out and 'fld-b' in out else '未列出兩個 id'};{seq(fk)}")
    code, out, fk = _run({"next_page": True}, "upload")
    add("U9-nextpage", "回應帶下一頁標記", "1;token,list", f"{code};{seq(fk)}")

    # U10 API 失敗
    for rid, cfg, key in (
        ("U10-401", {"list_status": (401, "authError")}, "access token 被拒"),
        ("U10-403perm", {"list_status": (403, "insufficientFilePermissions")}, "沒有寫入權"),
        ("U10-403other", {"list_status": (403, "rateLimitExceeded")}, "依原因代碼查"),
        ("U10-429", {"list_status": (429, "tooManyRequests")}, "依原因代碼查"),
        ("U10-5xx", {"list_status": (500, "backendError")}, "Google 端錯誤"),
        ("U10-folder404", {"folder_get": "404"}, "兩次請求之間被刪除"),
        ("U10-notfolder", {"folder_get": "notfolder"}, "不是資料夾"),
        ("U10-trashed", {"folder_get": "trashed"}, "在垃圾桶裡"),
        ("U10-403quota", {"session": (403, "storageQuotaExceeded")}, "雲端空間已滿"),
    ):
        code, out, fk = _run(cfg, "upload")
        add(rid, f"API 失敗:{rid[4:]}", f"1;訊息含專屬內容({key})", f"{code};{'訊息含專屬內容(' + key + ')' if key in out else '訊息缺專屬內容(' + key + ')'}")

    # U11 上傳工作階段
    code, out, fk = _run({"session": "noloc"}, "upload")
    add("U11", "上傳工作階段缺 Location", "1;沒有 PUT", f"{code};{'沒有 PUT' if 'put' not in fk.labels() else '有 PUT'}")
    code, out, fk = _run({"session": "offsite"}, "upload")
    add("U11-offsite", "Location 指向別的主機", "1;沒有 PUT", f"{code};{'沒有 PUT' if 'put' not in fk.labels() else '有 PUT'}")

    # U12 建立回應缺 id
    code, out, fk = _run({"put": "noid"}, "upload")
    add("U12-file", "建立檔案的回應缺 id", "1;沒有 file-get", f"{code};{'沒有 file-get' if 'file-get' not in fk.labels() else '有 file-get'}")
    code, out, fk = _run({"visible": [], "folder_create": "noid"}, "upload")
    add("U12-folder", "建立資料夾的回應缺 id", "1;沒有 session", f"{code};{'沒有 session' if 'session' not in fk.labels() else '有 session'}")

    # U13 上傳後取回的 metadata 不符
    n = len(APK_BYTES)
    for rid, mode, want_txt in (("U13-size", "size", (str(n), str(n + 1))), ("U13-md5", "md5", (APK_MD5, "0" * 32)), ("U13-parents", "parents", ("fld-1", "fld-other")), ("U13-404", "404", ("兩次請求之間被刪除",)), ("U13-trashed", "trashed", ("新檔在垃圾桶裡",))):
        code, out, fk = _run({"meta": mode}, "upload")
        shown = all(t in out for t in want_txt)
        add(rid, f"取回的 metadata 不符:{mode}", "1;印出期望值與實際值", f"{code};{'印出期望值與實際值' if shown else '輸出缺期望或實際值'}")

    # U14 名稱跳脫
    tricky = "O'Brien\\Co"
    code, out, fk = _run({"visible": [("fld-q", tricky)]}, "check", {**FAKE_ENV, ENV_FOLDER_NAME: tricky})
    raw_q = next((x[3].get("q", "") for x in fk.log if x[0] == "list"), "")
    ok = "name = 'O\\'Brien\\\\Co'" in raw_q
    add("U14", "名稱含單引號與反斜線", "0;查詢條件為跳脫後的形狀;解析到 fld-q", f"{code};{'查詢條件為跳脫後的形狀' if ok else '查詢條件 ' + raw_q};{'解析到 fld-q' if 'fld-q' in out else '未解析到'}")

    # U15 錯誤本文回顯憑證
    secrets3 = (FAKE_ENV[ENV_CLIENT_ID], FAKE_ENV[ENV_CLIENT_SECRET], FAKE_ENV[ENV_REFRESH_TOKEN])
    code, out, fk = _run({"token": "echo"}, "upload")
    leaked = [n for n, v in zip(("client id", "client secret", "refresh token"), secrets3) if v in out]
    add("U15", "token 端點錯誤本文回顯 client id、client secret、refresh token", "3;輸出不含三項、含遮蔽記號", f"{code};{'輸出不含三項' if not leaked else '輸出含 ' + '、'.join(leaked)}、{'含遮蔽記號' if '***' in out else '無遮蔽記號'}")
    code, out, fk = _run({"echo_api": True}, "upload")
    leaked = [n for n, v in zip(("access token", "client id", "client secret", "refresh token"), (FAKE_ACCESS, *secrets3)) if v in out]
    add("U15-access", "API 錯誤本文回顯 access token、client id、client secret、refresh token", "1;輸出不含四項、含遮蔽記號", f"{code};{'輸出不含四項' if not leaked else '輸出含 ' + '、'.join(leaked)}、{'含遮蔽記號' if '***' in out else '無遮蔽記號'}")

    # U16 check 不寫入
    for rid, vis, want_code in (("U16-0", [], 0), ("U16-1", [("fld-1", FAKE_ENV[ENV_FOLDER_NAME])], 0), ("U16-2", [("fld-a", FAKE_ENV[ENV_FOLDER_NAME]), ("fld-b", FAKE_ENV[ENV_FOLDER_NAME])], 1)):
        code, out, fk = _run({"visible": vis}, "check")
        writes = [l for l in fk.labels() if l not in ("token", "list", "folder-get")]
        add(rid, f"check:{len(vis)} 個看得見的資料夾", f"{want_code};除 token 外沒有寫入類請求", f"{code};{'除 token 外沒有寫入類請求' if not writes else '有 ' + ','.join(writes)}")

    # U16-methods:整個自測期間假服務收到的方法集合
    add("U16-methods", "全部情境中假服務收到的 HTTP 方法", "GET,POST,PUT", ",".join(sorted(ALL_METHODS)) or "(無)")

    # U17 結構掃描
    nodes, strings = _product_ast()
    verbs = {s for s in strings if s in ("GET", "POST", "PUT", "DELETE", "PATCH", "HEAD", "OPTIONS")}
    add("U17-methods", "腳本自身:HTTP 方法常數", "GET,POST,PUT", ",".join(sorted(verbs)) or "(無)")
    q_keys = [c for n in nodes for c in ast.walk(n) if isinstance(c, ast.Dict) for k in c.keys if isinstance(k, ast.Constant) and k.value == "q"]
    q_in_url = [s for s in strings if "q=" in s]
    list_nodes = [b for n in nodes for b in ast.walk(n) if isinstance(b, ast.BinOp) and isinstance(b.op, ast.Mod) and isinstance(b.left, ast.Constant) and isinstance(b.left.value, str) and "trashed = false" in b.left.value]
    list_ok = len(q_keys) == 1 and not q_in_url and len(list_nodes) == 1 and "FOLDER_MIME" in ast.unparse(list_nodes[0].right) and "mimeType" in list_nodes[0].left.value
    add("U17-list", "腳本自身:列出端點", "只在資料夾解析一處且查詢含資料夾類型", "只在資料夾解析一處且查詢含資料夾類型" if list_ok else f"q 鍵 {len(q_keys)} 處、網址內 q= {len(q_in_url)} 處、查詢式 {len(list_nodes)} 處")
    trash_dicts = [c for n in nodes for c in ast.walk(n) if isinstance(c, ast.Dict) for k in c.keys if isinstance(k, ast.Constant) and k.value == "trashed"]
    trash_str = [s for s in strings if "trashed=true" in s.replace(" ", "").lower()]
    add("U17-trashed", "腳本自身:垃圾桶寫入", "沒有", "沒有" if not trash_dicts and not trash_str else "有")
    env_consts = {s for s in strings if s.startswith("MOBILE_")}
    environ_refs = [c for n in nodes for c in ast.walk(n) if isinstance(c, ast.Attribute) and c.attr in ("environ", "getenv")]
    env_ok = env_consts <= set(ENV_NAMES) and len(environ_refs) <= 1
    add("U17-env", "腳本自身:讀取的環境變數", "只有四個名稱、且 os.environ 只在入口出現一次", "只有四個名稱、且 os.environ 只在入口出現一次" if env_ok else f"名稱 {sorted(env_consts - set(ENV_NAMES))}、environ 參照 {len(environ_refs)} 處")
    flags = sorted({a.value for n in nodes for c in ast.walk(n) if isinstance(c, ast.Call) and isinstance(c.func, ast.Attribute) and c.func.attr == "add_argument" for a in c.args[:1] if isinstance(a, ast.Constant) and isinstance(a.value, str) and a.value.startswith("-")})
    add("U17-argv", "腳本自身:命令列旗標", "只有 --self-test", ",".join(flags) if flags != ["--self-test"] else "只有 --self-test")

    print("drive_upload 自測:情境 × 預期 × 實際")
    print("| # | 情境 | 預期 | 實際 | 判定 |")
    print("| --- | --- | --- | --- | --- |")
    bad = 0
    for rid, label, want, got in rows:
        ok = want == got
        bad += 0 if ok else 1
        print(f"| {rid} | {label} | {want} | {got} | {'符合' if ok else '不符'} |")
    if bad:
        print(f"自測失敗:{bad}/{len(rows)} 列不符")
        return 1
    print(f"自測完成:{len(rows)}/{len(rows)} 列符合")
    return 0


if __name__ == "__main__":
    if "--self-test" in sys.argv[1:]:
        sys.exit(run_self_test())
    sys.exit(main())
