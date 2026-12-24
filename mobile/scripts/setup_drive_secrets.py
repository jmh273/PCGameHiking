# /// script
# requires-python = ">=3.10"
# dependencies = []
# ///
"""取得 Drive 的 refresh token,並把三件套直接設進 GitHub secrets,再以真實 Drive 跑一次唯讀前置檢查。

由 setup-drive.sh 呼叫(使用者親手執行):

    uv run --no-project --python 3.12 mobile/scripts/setup_drive_secrets.py --repo <owner>/<repo> --folder <資料夾名稱> [--client-id <id>]
    uv run --no-project --python 3.12 mobile/scripts/setup_drive_secrets.py --self-test

授權流程沿用 get_drive_refresh_token.py(已自測);這裡只把它原本印到終端機的三個值攔下來,
經由標準輸入交給 `gh secret set`,值不出現在畫面、剪貼簿、命令列引數或任何檔案。

主流程拆成可注入的函式(授權端點、開網址、gh 執行器、前置檢查、輸出),main() 只負責接上真的那一套;
自測(--self-test)用假 token 端點與假執行器,只連 127.0.0.1,不碰真實的 gh 與 Google。
產品路徑不讀任何測試旗標或測試用環境變數。

退出碼:0 成功;1 授權、設定 secret 或前置檢查失敗(自測:有列不符);2 用法錯。
"""

from __future__ import annotations

import argparse
import os
import subprocess
import sys
import webbrowser

import drive_upload
import get_drive_refresh_token as token_helper

NAMES = (token_helper.ENV_CLIENT_ID, token_helper.ENV_CLIENT_SECRET, token_helper.ENV_REFRESH_TOKEN)
# 原腳本「請把值貼進 GitHub」「貼完關掉視窗」的指示在這裡不適用,略過不印。
SKIP_PREFIXES = ("授權完成。", "貼完就關掉")


def collect(argv: list[str], env: dict, ep, open_url, emit) -> tuple[int, dict[str, str]]:
    """跑授權流程;三個值攔下來回傳,其餘訊息照常輸出。"""
    values: dict[str, str] = {}

    def capture(line: str) -> None:
        s = line.strip()
        for name in NAMES:
            if s.startswith(name + "="):
                values[name] = s[len(name) + 1:]
                return
        if s.startswith(SKIP_PREFIXES):
            return
        emit(line)

    code = token_helper.run(argv, env, ep, capture, open_url)
    return code, values


def push(values: dict[str, str], repo: str, runner=subprocess.run) -> None:
    for name in NAMES:
        runner(["gh", "secret", "set", name, "-R", repo], input=values[name], text=True, check=True, capture_output=True)


def run_flow(repo: str, folder: str, client_id: str | None, env: dict, ep, open_url, runner, check, emit, collector=collect) -> int:
    """主流程。check(env, emit) 是前置檢查,回退出碼;全部依賴由呼叫端注入(collector 預設就是上面的 collect)。"""
    code, values = collector(["--client-id", client_id] if client_id else [], env, ep, open_url, emit)
    if code != 0:
        return 1
    if set(values) != set(NAMES):
        emit("授權流程回報成功,但沒有攔到全部三個值;沒有設定任何 secret。")
        return 1

    emit(f"把 3 個 Drive secrets 設進 {repo} ...")
    try:
        push(values, repo, runner)
    except subprocess.CalledProcessError as exc:
        emit(f"gh secret set 失敗:{(exc.stderr or '').strip()[:300]}")
        return 1

    # 用剛取得的值,以 CI 的同一支腳本對真實 Drive 跑唯讀前置檢查:token、scope、資料夾解析一次驗完。
    emit("以真實 Drive 跑一次唯讀前置檢查(與 CI 同一支腳本)...")
    check_code = check({**values, "MOBILE_DRIVE_FOLDER_NAME": folder}, emit)
    if check_code != 0:
        emit(f"前置檢查失敗(退出碼 {check_code});secrets 已設定,修正後可重跑本腳本覆蓋。")
        return 1
    emit("完成:3 個 secrets 已設定,前置檢查通過。")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="setup_drive_secrets.py")
    parser.add_argument("--repo", required=True)
    parser.add_argument("--folder", required=True)
    parser.add_argument("--client-id")
    args = parser.parse_args(sys.argv[1:] if argv is None else argv)

    emit = lambda s: print(s, flush=True)
    check = lambda env, out: drive_upload.run_cli(["check"], env, drive_upload.DEFAULT_ENDPOINTS, out)
    return run_flow(args.repo, args.folder, args.client_id, dict(os.environ), token_helper.DEFAULT_ENDPOINTS, webbrowser.open, subprocess.run, check, emit)


# ==== SELFTEST-BOUNDARY 以下不屬於設定 secret 的路徑 ====

FAKE_REPO = "example-owner/pdk-selftest"
FAKE_FOLDER = "Pdk Selftest APK"


class _Runner:
    """假的 gh 執行器:記錄每次呼叫的 argv 與標準輸入;fail_at 指定第幾次呼叫丟 CalledProcessError。"""

    def __init__(self, fail_at: int | None = None):
        self.calls: list[tuple[list[str], str]] = []
        self.fail_at = fail_at

    def __call__(self, cmd, input=None, text=None, check=None, capture_output=None):
        self.calls.append((list(cmd), input))
        if self.fail_at is not None and len(self.calls) == self.fail_at:
            raise subprocess.CalledProcessError(1, cmd, output="", stderr="gh: 假的失敗(自測)")
        return subprocess.CompletedProcess(cmd, 0, "", "")


def _scenario(mode: str = "ok", fail_at: int | None = None, check_code: int = 0, collector=collect):
    fake = token_helper._FakeToken(mode)
    fake.start()
    out: list[str] = []
    runner = _Runner(fail_at)
    checks: list[dict] = []

    def check(env, emit):
        checks.append(dict(env))
        return check_code

    try:
        open_url, _seen = token_helper._browser(fake)
        try:
            code = run_flow(FAKE_REPO, FAKE_FOLDER, token_helper.FAKE_CLIENT_ID, {token_helper.ENV_CLIENT_SECRET: token_helper.FAKE_SECRET}, fake.endpoints(), open_url, runner, check, out.append, collector)
        except Exception as exc:  # 判定被拿掉時可能在別處炸開:記成「例外」,讓該列轉紅
            code = f"例外 {type(exc).__name__}"
    finally:
        fake.stop()
    return code, "\n".join(out), runner, checks


def run_self_test() -> int:
    rows: list[tuple[str, str, str, str]] = []

    def add(rid, label, want, got):
        rows.append((rid, label, want, got))

    secrets_shown = lambda out: token_helper.FAKE_SECRET in out or token_helper.FAKE_REFRESH in out

    # P1 正向
    code, out, runner, checks = _scenario()
    want_calls = [(["gh", "secret", "set", n, "-R", FAKE_REPO], v) for n, v in zip(NAMES, (token_helper.FAKE_CLIENT_ID, token_helper.FAKE_SECRET, token_helper.FAKE_REFRESH))]
    calls_ok = runner.calls == want_calls
    check_ok = len(checks) == 1 and checks[0].get("MOBILE_DRIVE_FOLDER_NAME") == FAKE_FOLDER and all(n in checks[0] for n in NAMES)
    add("P1", "正向(假 token 端點、假執行器)", "0;3 次 gh secret set 且標準輸入依序是三個值;輸出不含 secret;前置檢查一次且環境含資料夾名稱",
        f"{code};{'3 次 gh secret set 且標準輸入依序是三個值' if calls_ok else 'gh 呼叫不符'};{'輸出不含 secret' if not secrets_shown(out) else '輸出含 secret'};{'前置檢查一次且環境含資料夾名稱' if check_ok else '前置檢查不符'}")

    # P2 token 回應沒有 refresh token
    code, out, runner, checks = _scenario("no_refresh")
    add("P2", "token 回應沒有 refresh token(對照)", "1;執行器未被呼叫;前置檢查未被呼叫;訊息指名沒有 refresh token",
        f"{code};{'執行器未被呼叫' if not runner.calls else '執行器被呼叫了'};{'前置檢查未被呼叫' if not checks else '前置檢查被呼叫了'};{'訊息指名沒有 refresh token' if '沒有 refresh token' in out else '停的原因不對'}")

    # P3 scope 過寬
    code, out, runner, checks = _scenario("wide")
    add("P3", "scope 過寬(對照)", "1;執行器未被呼叫;前置檢查未被呼叫;輸出不含 refresh token;訊息指名權限範圍不符",
        f"{code};{'執行器未被呼叫' if not runner.calls else '執行器被呼叫了'};{'前置檢查未被呼叫' if not checks else '前置檢查被呼叫了'};{'輸出不含 refresh token' if token_helper.FAKE_REFRESH not in out else '輸出含 refresh token'};{'訊息指名權限範圍不符' if '權限範圍' in out else '停的原因不對'}")

    # P4 gh 失敗
    code, out, runner, checks = _scenario(fail_at=1)
    add("P4", "gh 執行器丟出 CalledProcessError(對照)", "1;前置檢查未被呼叫;輸出不含 secret;訊息指名 gh secret set 失敗",
        f"{code};{'前置檢查未被呼叫' if not checks else '前置檢查被呼叫了'};{'輸出不含 secret' if not secrets_shown(out) else '輸出含 secret'};{'訊息指名 gh secret set 失敗' if 'gh secret set 失敗' in out else '停的原因不對'}")

    # P5 前置檢查失敗
    code, out, runner, checks = _scenario(check_code=3)
    msg_ok = "secrets 已設定" in out and "重跑" in out
    add("P5", "前置檢查回非 0(對照)", "1;訊息說明 secrets 已設定、修正後重跑可覆蓋",
        f"{code};{'訊息說明 secrets 已設定、修正後重跑可覆蓋' if msg_ok else '訊息缺漏'}")

    # P6 授權流程回 0,但只攔到兩個值(守門:攔不全就不設定任何 secret)
    def partial_collector(argv, env, ep, open_url, emit):
        code, values = collect(argv, env, ep, open_url, emit)
        return code, {k: v for k, v in values.items() if k != token_helper.ENV_REFRESH_TOKEN}

    code, out, runner, checks = _scenario(collector=partial_collector)
    add("P6", "授權流程回 0 但只攔到兩個值(對照)", "1;執行器未被呼叫;前置檢查未被呼叫;訊息指名沒有攔到全部三個值",
        f"{code};{'執行器未被呼叫' if not runner.calls else '執行器被呼叫了'};{'前置檢查未被呼叫' if not checks else '前置檢查被呼叫了'};{'訊息指名沒有攔到全部三個值' if '沒有攔到全部三個值' in out else '停的原因不對'}")

    print("setup_drive_secrets 自測:情境 × 預期 × 實際")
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
