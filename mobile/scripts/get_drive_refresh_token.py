# /// script
# requires-python = ">=3.10"
# dependencies = []
# ///
"""在本機以瀏覽器授權,取得 Google Drive 上傳用的 refresh token(使用者親手執行一次)。

用法:

    uv run --no-project --python 3.12 mobile/scripts/get_drive_refresh_token.py [--client-id <桌面應用程式型用戶端的 id>] [--no-browser]
    uv run --no-project --python 3.12 mobile/scripts/get_drive_refresh_token.py --self-test

(3.12 是撰寫當時的觀察值;使用前自己查現況。)

行為與限制(刻意的):
- 流程:在 127.0.0.1 的隨機埠起回呼服務 → 印出(並嘗試開啟)授權網址,參數含 scope=drive.file、access_type=offline、
  prompt=consent、state 與 PKCE → 收到回呼後比對 state → 以授權碼到 token 端點換 token → 只把三件套印到終端機。
- 不寫任何檔案:落地的 token 是多一個會被誤提交的機密檔。
- 不呼叫任何 Drive API,只碰 OAuth 的授權與 token 兩個端點:在 drive.file 之下任何「順手驗一下」的 Drive 呼叫只會拿到空清單、證明不了任何事。
- client secret 不接受命令列引數(會留在 shell 歷史與行程清單):以環境變數 MOBILE_DRIVE_CLIENT_SECRET 或不回顯的互動輸入給。
- client id 以 --client-id 或互動輸入給(id 不是秘密,但也不要貼進對話)。

退出碼:0 成功;1 授權或換 token 失敗(state 不符、沒有 refresh token、scope 不是恰為 drive.file、逾時);2 用法錯。
"""

from __future__ import annotations

import argparse
import ast
import base64
import getpass
import hashlib
import json
import os
import secrets
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
import webbrowser
from http.server import BaseHTTPRequestHandler, HTTPServer, ThreadingHTTPServer
from pathlib import Path
from typing import NamedTuple

for _stream in (sys.stdout, sys.stderr):
    try:
        _stream.reconfigure(encoding="utf-8", errors="replace")
    except Exception:  # pragma: no cover
        pass

SCOPE_FILE = "https://www.googleapis.com/auth/drive.file"
AUTH_URL = "https://accounts.google.com/o/oauth2/v2/auth"
TOKEN_URL = "https://oauth2.googleapis.com/token"
ENV_CLIENT_SECRET = "MOBILE_DRIVE_CLIENT_SECRET"


class Endpoints(NamedTuple):
    auth: str
    token: str


DEFAULT_ENDPOINTS = Endpoints(AUTH_URL, TOKEN_URL)


ENV_CLIENT_ID = "MOBILE_DRIVE_CLIENT_ID"
ENV_REFRESH_TOKEN = "MOBILE_DRIVE_REFRESH_TOKEN"
MASK = "***"


class _Result:
    def __init__(self):
        self.params: dict[str, str] | None = None


def _mask_for(emit, secrets_list: list[str]):
    def out(text: str) -> None:
        for v in sorted((s for s in secrets_list if s and len(s) >= 8), key=len, reverse=True):
            text = text.replace(v, MASK)
        emit(text)

    return out


def _wait_for_callback(result: _Result, port_holder: list) -> HTTPServer:
    class H(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_GET(self):
            q = urllib.parse.parse_qs(urllib.parse.urlsplit(self.path).query)
            if "code" not in q and "error" not in q:
                self.send_response(404)
                self.end_headers()
                return
            result.params = {k: v[0] for k, v in q.items()}
            raw = "已收到授權結果,可以關閉這個視窗,回到終端機。".encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "text/plain; charset=utf-8")
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)

    server = HTTPServer(("127.0.0.1", 0), H)
    server.timeout = 0.5
    port_holder.append(server.server_address[1])
    return server


def run(argv: list[str], env: dict, ep: "Endpoints", emit, open_url, wait_seconds: float = 300) -> int:
    parser = argparse.ArgumentParser(prog="get_drive_refresh_token.py", description="取得 Drive 上傳用的 refresh token(只印到終端機,不寫檔)")
    parser.add_argument("--client-id", help="桌面應用程式型用戶端的 id;省略時互動輸入")
    parser.add_argument("--no-browser", action="store_true", help="只印出授權網址,不嘗試開啟瀏覽器")
    parser.add_argument("--self-test", action="store_true", help="自測(假 token 端點)")
    args = parser.parse_args(argv)
    client_id = args.client_id or input("client id: ").strip()
    secret = env.get(ENV_CLIENT_SECRET) or getpass.getpass("client secret(不會顯示): ").strip()
    if not client_id or not secret:
        emit("需要 client id 與 client secret。")
        return 2
    verifier = secrets.token_urlsafe(64)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode("ascii")).digest()).decode("ascii").rstrip("=")
    state = secrets.token_urlsafe(24)
    result = _Result()
    port_holder: list[int] = []
    server = _wait_for_callback(result, port_holder)
    redirect = f"http://127.0.0.1:{port_holder[0]}"
    out = _mask_for(emit, [secret, verifier])
    url = ep.auth + "?" + urllib.parse.urlencode({
        "client_id": client_id,
        "redirect_uri": redirect,
        "response_type": "code",
        "scope": SCOPE_FILE,
        "access_type": "offline",
        "prompt": "consent",
        "state": state,
        "code_challenge": challenge,
        "code_challenge_method": "S256",
    })
    try:
        out("請在瀏覽器完成授權(用你要放 APK 的那個 Google 帳號)。授權網址:")
        out(url)
        if not args.no_browser:
            try:
                open_url(url)
            except Exception:
                out("(無法自動開啟瀏覽器,請手動貼上上面的網址。)")
        deadline = time.monotonic() + wait_seconds
        while result.params is None and time.monotonic() < deadline:
            server.handle_request()
    finally:
        server.server_close()
    if result.params is None:
        out("等不到授權回呼(逾時)。請重跑並在瀏覽器完成授權。")
        return 1
    params = result.params
    if params.get("state") != state:
        out("回呼的 state 與送出的不符,已中止(可能不是你自己發起的授權)。")
        return 1
    if "error" in params:
        out(f"授權被拒或失敗:{params.get('error')}")
        return 1
    form = urllib.parse.urlencode({
        "code": params["code"],
        "client_id": client_id,
        "client_secret": secret,
        "redirect_uri": redirect,
        "grant_type": "authorization_code",
        "code_verifier": verifier,
    }).encode("ascii")
    out = _mask_for(emit, [secret, verifier, params["code"]])
    req = urllib.request.Request(ep.token, data=form, headers={"Content-Type": "application/x-www-form-urlencoded"}, method="POST")
    try:
        with urllib.request.build_opener().open(req, timeout=60) as resp:
            status, raw = resp.status, resp.read()
    except urllib.error.HTTPError as exc:
        status, raw = exc.code, exc.read()
    except (urllib.error.URLError, OSError) as exc:
        out(f"連不上 token 端點:{type(exc).__name__}: {exc}")
        return 1
    try:
        body = json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError):
        body = {}
    if status != 200 or not isinstance(body, dict):
        out(f"token 端點拒絕:HTTP {status} {raw.decode('utf-8', 'replace')[:300]}")
        if isinstance(body, dict) and body.get("error") == "invalid_client":
            out("可能的根因(未逐一證實):client id 與 client secret 不是同一個用戶端,或貼上的 client secret 有誤(不回顯的輸入提示下,貼上可能沒貼進去)。")
            out("下一步:在視窗內按滑鼠右鍵貼上(不要用 Ctrl+V),或預先設環境變數 " + ENV_CLIENT_SECRET + " 再重跑;仍失敗就到 Cloud 主控台的用戶端頁新增密鑰。")
        return 1
    refresh = body.get("refresh_token")
    out = _mask_for(emit, [secret, verifier, params["code"], str(body.get("access_token") or "")])
    if not refresh:
        out("回應沒有 refresh token:這個用戶端先前已被授權過。")
        out("下一步:到 Google 帳號的「第三方存取權」頁移除這個 app 的存取權,再重跑本腳本。")
        return 1
    scope_raw = body.get("scope")
    if not isinstance(scope_raw, str) or set(scope_raw.split()) != set([SCOPE_FILE]):
        out(f"回應的權限範圍不是恰為 drive.file(實際:{scope_raw!r}),不輸出 refresh token。")
        return 1
    out("")
    out("授權完成。請把下面三個值只貼進 GitHub 的 secrets(MOBILE_DRIVE_FOLDER_NAME 另以 variable 設定):")
    emit("  " + ENV_CLIENT_ID + "=" + client_id)
    emit("  " + ENV_CLIENT_SECRET + "=" + secret)
    emit("  " + ENV_REFRESH_TOKEN + "=" + refresh)
    out("")
    out("貼完就關掉這個終端機視窗(這三個值只存在於畫面上,本腳本沒有寫任何檔案)。")
    out("提醒:OAuth 同意畫面要改為「正式發布」(In production);停在測試狀態時 refresh token 約 7 天後失效〔觀察:Google 文件,2026-08;你要自己查證現況〕。")
    return 0


def main(argv: list[str] | None = None) -> int:
    try:
        return run(sys.argv[1:] if argv is None else argv, dict(os.environ), DEFAULT_ENDPOINTS, lambda s: print(s, flush=True), webbrowser.open)
    except SystemExit as exc:
        return exc.code if isinstance(exc.code, int) else 2


# ==== SELFTEST-BOUNDARY 以下不屬於取得 token 的路徑(結構掃描 H6 只看這一行之前的程式碼) ====

FAKE_CLIENT_ID = "fake-client-id-helper"
FAKE_SECRET = "fake-client-secret-helper"
FAKE_CODE = "fake-auth-code-helper"
FAKE_REFRESH = "fake-refresh-token-helper"


class _FakeToken:
    """假 token 端點:驗證授權碼、用戶端與 PKCE(code_verifier 的 S256 要等於授權網址的 code_challenge)。"""

    def __init__(self, mode="ok"):
        self.mode = mode
        self.calls = 0
        self.challenge = ""
        self.server = None

    def start(self):
        fake = self

        class H(BaseHTTPRequestHandler):
            def log_message(self, *a):
                pass

            def do_POST(self):
                fake.calls += 1
                n = int(self.headers.get("Content-Length") or 0)
                form = urllib.parse.parse_qs(self.rfile.read(n).decode("utf-8"))
                status, body = fake.answer(form)
                raw = json.dumps(body).encode("utf-8")
                self.send_response(status)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(raw)))
                self.end_headers()
                self.wfile.write(raw)

        self.server = ThreadingHTTPServer(("127.0.0.1", 0), H)
        self.port = self.server.server_address[1]
        threading.Thread(target=self.server.serve_forever, daemon=True).start()

    def stop(self):
        self.server.shutdown()
        self.server.server_close()

    def endpoints(self) -> Endpoints:
        return Endpoints("http://127.0.0.1:1/auth", f"http://127.0.0.1:{self.port}/token")

    def answer(self, form):
        if self.mode == "bad_client":
            return 401, {"error": "invalid_client", "error_description": "The provided client secret is invalid: " + form.get("client_secret", [""])[0]}
        verifier = form.get("code_verifier", [""])[0]
        digest = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode("ascii")).digest()).decode("ascii").rstrip("=")
        if form.get("grant_type") != ["authorization_code"] or form.get("code") != [FAKE_CODE] or form.get("client_id") != [FAKE_CLIENT_ID] or form.get("client_secret") != [FAKE_SECRET]:
            return 400, {"error": "invalid_grant", "error_description": "Bad Request"}
        if digest != self.challenge:
            return 400, {"error": "invalid_grant", "error_description": "Invalid code verifier."}
        resp = {"access_token": "fake-access-helper", "expires_in": 3599, "token_type": "Bearer", "scope": SCOPE_FILE, "refresh_token": FAKE_REFRESH}
        if self.mode == "no_refresh":
            del resp["refresh_token"]
        if self.mode == "wide":
            resp["scope"] = SCOPE_FILE + " https://www.googleapis.com/auth/drive"
        return 200, resp


def _browser(fake: _FakeToken, state_override: str | None = None):
    """假瀏覽器:不開視窗,解析授權網址後對回呼網址送出授權碼。同時把授權網址的參數留給自測檢查。"""
    seen: dict = {}

    def open_url(url: str) -> None:
        q = urllib.parse.parse_qs(urllib.parse.urlsplit(url).query)
        seen["query"] = {k: v[0] for k, v in q.items()}
        fake.challenge = seen["query"].get("code_challenge", "")
        redirect = seen["query"]["redirect_uri"]
        state = state_override if state_override is not None else seen["query"].get("state", "")

        def go():
            target = f"{redirect}?{urllib.parse.urlencode({'code': FAKE_CODE, 'state': state})}"
            try:
                urllib.request.build_opener(urllib.request.ProxyHandler({})).open(target, timeout=10).read()
            except Exception:
                pass

        threading.Thread(target=go, daemon=True).start()

    return open_url, seen


def _listing() -> set[str]:
    import tempfile

    names = {f"cwd:{p}" for p in os.listdir(os.getcwd())}
    names |= {f"tmp:{p}" for p in os.listdir(tempfile.gettempdir())}
    return names


def _run_helper(mode="ok", argv=None, state_override=None, env=None):
    fake = _FakeToken(mode)
    fake.start()
    out: list[str] = []
    try:
        open_url, seen = _browser(fake, state_override)
        try:
            code = run(argv if argv is not None else ["--client-id", FAKE_CLIENT_ID], {ENV_CLIENT_SECRET: FAKE_SECRET} if env is None else env, fake.endpoints(), out.append, open_url, 20)
        except SystemExit as exc:
            code = exc.code if isinstance(exc.code, int) else 2
        except Exception as exc:  # 判定被拿掉時可能在別處炸開:記成「例外」,讓該列轉紅
            code = f"例外 {type(exc).__name__}"
    finally:
        fake.stop()
    return code, "\n".join(out), fake, seen


def run_self_test() -> int:
    rows: list[tuple[str, str, str, str]] = []

    def add(rid, label, want, got):
        rows.append((rid, label, want, got))

    # 目錄列表比對只看「私有的空目錄」:工作目錄與暫存目錄都換成自測專用的,避免別的行程同時動到共用暫存目錄而誤判
    import shutil
    import tempfile

    base = tempfile.mkdtemp(prefix="get_drive_refresh_token_selftest_")
    old_cwd, old_tmp = os.getcwd(), tempfile.tempdir
    try:
        work, tmp = os.path.join(base, "work"), os.path.join(base, "tmp")
        os.makedirs(work)
        os.makedirs(tmp)
        os.chdir(work)
        tempfile.tempdir = tmp
        before = _listing()
        code, out, fake, seen = _run_helper()
        after = _listing()
    finally:
        os.chdir(old_cwd)
        tempfile.tempdir = old_tmp
        shutil.rmtree(base, ignore_errors=True)
    names_shown = all(n in out for n in ("MOBILE_DRIVE_CLIENT_ID", "MOBILE_DRIVE_CLIENT_SECRET", "MOBILE_DRIVE_REFRESH_TOKEN"))
    q = seen.get("query", {})
    url_ok = q.get("scope") == SCOPE_FILE and q.get("access_type") == "offline" and q.get("prompt") == "consent" and q.get("code_challenge_method") == "S256" and bool(q.get("state"))
    add("H1", "正向(假 token 端點、行程內送出授權碼)", "0;印出三個名稱;授權網址參數齊全;目錄列表前後相同",
        f"{code};{'印出三個名稱' if names_shown else '名稱不全'};{'授權網址參數齊全' if url_ok else '授權網址參數缺漏'};{'目錄列表前後相同' if before == after else '多了 ' + ','.join(sorted(after - before))}")

    code, out, fake, seen = _run_helper(state_override="wrong-state")
    add("H2", "回呼的 state 不符", "1;沒有呼叫 token 端點", f"{code};{'沒有呼叫 token 端點' if fake.calls == 0 else '呼叫了 token 端點'}")

    code, out, fake, seen = _run_helper("no_refresh")
    add("H3", "回應沒有 refresh_token", "1;指名第三方存取權頁", f"{code};{'指名第三方存取權頁' if '第三方存取權' in out else '未指名'}")

    code, out, fake, seen = _run_helper("wide")
    add("H4", "scope 不是恰為 drive.file", "1;不印出 refresh token", f"{code};{'不印出 refresh token' if FAKE_REFRESH not in out else '印出了 refresh token'}")

    code, out, fake, seen = _run_helper("bad_client")
    ok = "下一步" in out and "右鍵" in out and FAKE_SECRET not in out and "invalid_client" in out
    add("H7", "token 端點回 invalid_client(client secret 不符)", "1;給出下一步與貼上方式的提示;不印出 client secret", f"{code};{'給出下一步與貼上方式的提示;不印出 client secret' if ok else '缺提示或洩漏 client secret'}")

    code, out, fake, seen = _run_helper(argv=["--client-id", FAKE_CLIENT_ID, "--client-secret", "x"])
    add("H5", "以 --client-secret 傳入", "2;沒有任何請求", f"{code};{'沒有任何請求' if fake.calls == 0 and not seen else '有請求'}")

    src = Path(__file__).read_text(encoding="utf-8")
    boundary = next(i for i, l in enumerate(src.splitlines(), 1) if l.startswith("# ==== SELFTEST-BOUNDARY"))
    nodes = [n for n in ast.parse(src).body if (n.end_lineno or 0) < boundary]
    write_attrs = {"write_text", "write_bytes", "mkdir", "makedirs", "touch", "mkstemp", "NamedTemporaryFile", "TemporaryDirectory", "rename", "unlink", "copyfile", "dump"}
    writes = []
    for n in nodes:
        for c in ast.walk(n):
            if isinstance(c, ast.Call):
                f = c.func
                if isinstance(f, ast.Name) and f.id == "open":
                    mode = c.args[1].value if len(c.args) > 1 and isinstance(c.args[1], ast.Constant) else next((k.value.value for k in c.keywords if k.arg == "mode" and isinstance(k.value, ast.Constant)), "r")
                    if any(ch in str(mode) for ch in "wax+"):
                        writes.append("open(寫入)")
                if isinstance(f, ast.Attribute) and f.attr in write_attrs:
                    writes.append(f.attr)
                if isinstance(f, ast.Attribute) and f.attr == "open":
                    # Path(...).open(mode):mode 是第一個引數且只由模式字元組成;opener.open(req, ...) 與 os.open(路徑, 旗標) 的第一個引數不是模式字串,不誤傷
                    pmode = c.args[0].value if c.args and isinstance(c.args[0], ast.Constant) else next((k.value.value for k in c.keywords if k.arg == "mode" and isinstance(k.value, ast.Constant)), "r")
                    if isinstance(pmode, str) and pmode and all(ch in "rwxabt+U" for ch in pmode) and any(ch in pmode for ch in "wax+"):
                        writes.append("Path.open(寫入)")
                if isinstance(f, ast.Attribute) and f.attr == "replace":
                    # Path(...).replace(...) 與 os.replace 是檔案操作;str.replace 的接收者不是這兩種,不誤傷
                    recv = f.value
                    if (isinstance(recv, ast.Call) and isinstance(recv.func, ast.Name) and recv.func.id == "Path") or (isinstance(recv, ast.Name) and recv.id in ("os", "shutil")):
                        writes.append("replace(檔案)")
    doc_ids = {id(x.body[0].value) for n in nodes for x in ast.walk(n) if isinstance(x, (ast.FunctionDef, ast.ClassDef)) and x.body and isinstance(x.body[0], ast.Expr) and isinstance(x.body[0].value, ast.Constant)}
    urls = {c.value for n in nodes for c in ast.walk(n) if isinstance(c, ast.Constant) and isinstance(c.value, str) and c.value.startswith("http") and not c.value.startswith("http://127.0.0.1") and id(c) not in doc_ids}
    urls.discard(SCOPE_FILE)  # 權限範圍是識別字串,不是要連線的端點
    drive_hosts = sorted(u for u in urls if "drive" in u.lower() or u.startswith("https://www.googleapis.com"))
    ok = not writes and not drive_hosts and urls <= {AUTH_URL, TOKEN_URL}
    add("H6", "結構掃描:寫檔呼叫與端點", "沒有寫檔呼叫、沒有 Drive API 主機、端點只有授權與 token 兩個", "沒有寫檔呼叫、沒有 Drive API 主機、端點只有授權與 token 兩個" if ok else f"寫檔 {writes}、Drive 主機 {drive_hosts}、端點 {sorted(urls)}")

    print("get_drive_refresh_token 自測:情境 × 預期 × 實際")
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
