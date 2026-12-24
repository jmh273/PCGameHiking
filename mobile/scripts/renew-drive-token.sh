#!/usr/bin/env bash
# 重新取得 Drive refresh token 並更新 GitHub secrets(token 失效、CI 報 invalid_grant 時用)。
#
# 用法(在 repo 根目錄,Git Bash 或一般終端機):
#   bash mobile/scripts/renew-drive-token.sh [client id]
#   bash mobile/scripts/renew-drive-token.sh --self-test      # 自測:替身 gh / uv,不連外、不開瀏覽器
#
# 和 setup-drive.sh 的差別:不建 Cloud 專案、不改資料夾 variable,只沿用現有設定重新授權。
# 實際的授權、寫 secret、唯讀前置檢查都交給 setup_drive_secrets.py(已自測):
#   client secret 以不回顯的方式輸入,三個值經標準輸入交給 gh secret set,不出現在畫面、引數或檔案。
# 本腳本自己不呼叫 gh variable set、gh secret set。
#
# 由使用者親手執行。MUST NOT 加 set -x。
# 退出碼:0 完成(自測:每列相符);1 失敗(自測:有列不符;或 setup_drive_secrets.py 失敗);
#        2 跑不起來(缺工具、不在 repo 根目錄、缺 variable、沒有 client id)。
set -euo pipefail

# 替身斷言(自測用):在 PATH 前面加上 $1 之後,每個被替換的命令都 MUST 解析到 $2/<命令>;不成立回非 0。
# 自測啟動任何子行程之前都先過這一關:替身沒蓋住真的 gh,測試就會動到真實 repo。
assert_resolves_to_stub() {
  local path_dir=$1 expect_dir=$2 c got
  shift 2
  for c in "$@"; do
    got=$(PATH="$path_dir:$PATH" command -v "$c" 2>/dev/null || true)
    [ "$got" = "$expect_dir/$c" ] || { echo "替身斷言失敗:$c 解析到「${got:-(找不到)}」,預期「$expect_dir/$c」" >&2; return 1; }
  done
}

self_test() {
  set +e
  local c
  for c in git grep; do
    command -v "$c" >/dev/null 2>&1 || { echo "錯誤:自測需要 $c,找不到。" >&2; exit 2; }
  done
  local SELF ST BIN REPO STUBS="gh uv"
  SELF=$(cd "$(dirname "$0")" && pwd)/$(basename "$0")
  ST=$(mktemp -d) || { echo "錯誤:建不了暫存區。" >&2; exit 2; }
  # 暫存區 MUST 是 POSIX 路徑:磁碟機代號加冒號的形狀會把 PATH 切斷,結果叫到真的 gh。
  case "$ST" in
    [A-Za-z]:*) rm -rf "$ST"; echo "錯誤:暫存區是 Windows 形狀的路徑,PATH 會被冒號切斷,自測中止。" >&2; exit 2 ;;
  esac
  trap 'rm -rf "$ST"' EXIT
  : > "$ST/.pdk-selftest"
  BIN=$ST/bin; REPO=$ST/repo
  mkdir -p "$BIN" "$ST/store" "$ST/empty" "$REPO/mobile/scripts"
  git -C "$REPO" init -q || { echo "錯誤:git init 失敗。" >&2; exit 2; }
  : > "$REPO/mobile/scripts/setup_drive_secrets.py"   # 空檔:替身 uv 不會真的執行它

  # 兩個替身共用同一份內容,依自己的檔名分工;存放區不符一律回 97,不假裝成功。
  # argv 每個引數用方括號包起來記錄,含空白的值有沒有被正確引號包住才看得出來。
  cat > "$BIN/gh" <<'STUB'
#!/usr/bin/env bash
root=${PDK_FAKE_ROOT:-}
if [ -z "$root" ] || [ ! -f "$root/.pdk-selftest" ] || [ ! -d "$root/store" ]; then
  echo "替身:不在自測暫存區內,拒絕動作" >&2; exit 97
fi
here=$(cd "$(dirname "$0")" && pwd)
rootn=$(cd "$root" && pwd)
if [ "$here" != "$rootn/bin" ]; then
  echo "替身:位置與存放區不符,拒絕動作" >&2; exit 97
fi
name=${0##*/}
{ printf '[%s]' "$@"; echo; } >> "$rootn/argv.$name.log"
case "$name" in
  gh)
    case "$1 ${2:-}" in
      "auth status") [ "${PDK_FAKE_MODE:-}" = noauth ] && exit 1; exit 0 ;;
      "repo view") echo "example-owner/pdk-selftest"; exit 0 ;;
      "variable get")
        [ "${PDK_FAKE_MODE:-}" = novar ] && exit 1
        echo "Example App APK"; exit 0 ;;
      "secret list")
        printf 'MOBILE_DRIVE_CLIENT_ID\t2026-01-01T00:00:00Z\nOTHER_SECRET\t2026-01-01T00:00:00Z\n'; exit 0 ;;
    esac ;;
  uv)
    [ "${PDK_FAKE_MODE:-}" = uvfail ] && exit 3
    exit 0 ;;
esac
echo "替身 $name:未支援 $*" >&2; exit 98
STUB
  chmod +x "$BIN/gh"
  cp "$BIN/gh" "$BIN/uv"; chmod +x "$BIN/uv"

  local LAUNCHES=0 RC=0 FAKE_MODE=ok EXPECT_DIR=""
  # 在假 repo 內以子行程跑主流程;標準輸入從檔案餵入。啟動前先過替身斷言(gh 與 uv 都要)。
  launch() {
    local ans=$1
    shift
    # shellcheck disable=SC2086
    assert_resolves_to_stub "$BIN" "${EXPECT_DIR:-$BIN}" $STUBS || { RC=97; return 0; }
    LAUNCHES=$((LAUNCHES + 1))
    RC=0
    ( cd "$REPO" && PATH="$BIN:$PATH" PDK_FAKE_ROOT="$ST" PDK_FAKE_MODE="$FAKE_MODE" bash "$SELF" "$@" ) < "$ans" > "$ST/out" 2> "$ST/err"
    RC=$?
    return 0
  }
  reset_store() {
    rm -f "$ST"/argv.*.log
    for c in $STUBS; do : > "$ST/argv.$c.log"; done
  }
  uv_calls() { grep -c . "$ST/argv.uv.log"; }

  local ROWS="" BAD=0 TOTAL=0
  row() {  # 編號 情境 預期 實際
    local v=符合
    TOTAL=$((TOTAL + 1))
    [ "$3" = "$4" ] || { v=不符; BAD=$((BAD + 1)); }
    ROWS="$ROWS| $1 | $2 | $3 | $4 | $v |"$'\n'
  }

  local CID=fake-client-id-selftest.apps.example.invalid
  local EXPECT_ARGV="[run][--no-project][--python][3.12][mobile/scripts/setup_drive_secrets.py][--repo][example-owner/pdk-selftest][--folder][Example App APK][--client-id][$CID]"
  printf '' > "$ST/ans_none"
  printf '%s\n' "$CID" > "$ST/ans_cid"
  printf '\n' > "$ST/ans_blank"
  local ok notes want got

  # ---- R1 正向:client id 由引數給
  reset_store
  launch "$ST/ans_none" "$CID"
  ok=1; notes=""
  [ "$RC" = 0 ] || { ok=0; notes="$notes 退出碼$RC"; }
  grep -qxF -- "$EXPECT_ARGV" "$ST/argv.uv.log" || { ok=0; notes="$notes uv的argv不對"; }
  grep -qE 'MOBILE_DRIVE_(CLIENT_SECRET|REFRESH_TOKEN)' "$ST/argv.uv.log" && { ok=0; notes="$notes uv的argv含secret名稱"; }
  grep -qE '^\[(variable|secret)\]\[set\]' "$ST/argv.gh.log" && { ok=0; notes="$notes 出現寫入型gh呼叫"; }
  grep -q 'dry_run=true' "$ST/out" || { ok=0; notes="$notes 標準輸出沒有dry_run=true"; }
  want="0;uv 的 argv 逐字正確(--folder 的值含空白仍是單一引數)且無 secret 名稱;gh 沒有 variable set / secret set;標準輸出含 dry_run=true"
  if [ "$ok" = 1 ]; then got="$want"; else got="不符:$notes"; fi
  row R1 "正向:client id 由引數給" "$want" "$got"

  # ---- R2 正向:client id 由標準輸入給
  reset_store
  launch "$ST/ans_cid"
  ok=1; notes=""
  [ "$RC" = 0 ] || { ok=0; notes="$notes 退出碼$RC"; }
  grep -qxF -- "$EXPECT_ARGV" "$ST/argv.uv.log" || { ok=0; notes="$notes uv的argv不對"; }
  want="0;uv 的 argv 與 R1 相同"
  if [ "$ok" = 1 ]; then got="$want"; else got="不符:$notes"; fi
  row R2 "正向:client id 由標準輸入給" "$want" "$got"

  # ---- R3 沒有 variable
  reset_store
  FAKE_MODE=novar
  launch "$ST/ans_none" "$CID"
  FAKE_MODE=ok
  got="$RC;$(grep -q 'MOBILE_DRIVE_FOLDER_NAME' "$ST/err" && echo 標準錯誤指名variable || echo 未指名variable);$([ "$(uv_calls)" = 0 ] && echo uv未被呼叫 || echo uv被呼叫了)"
  row R3 "沒有 variable MOBILE_DRIVE_FOLDER_NAME(對照)" "2;標準錯誤指名variable;uv未被呼叫" "$got"

  # ---- R4 gh 未登入
  reset_store
  FAKE_MODE=noauth
  launch "$ST/ans_none" "$CID"
  FAKE_MODE=ok
  got="$RC;$(grep -q 'gh auth login' "$ST/err" && echo 訊息指示gh_auth_login || echo 訊息沒有指示);$([ "$(uv_calls)" = 0 ] && echo uv未被呼叫 || echo uv被呼叫了);$(grep -qF '[repo][view]' "$ST/argv.gh.log" && echo 出現repo_view || echo 沒有repo_view)"
  row R4 "gh 未登入(對照)" "2;訊息指示gh_auth_login;uv未被呼叫;沒有repo_view" "$got"

  # ---- R5 client id 空白
  reset_store
  launch "$ST/ans_blank"
  got="$RC;$(grep -q '沒有 client id' "$ST/err" && echo 因沒有clientid而停 || echo 停的原因不對);$([ "$(uv_calls)" = 0 ] && echo uv未被呼叫 || echo uv被呼叫了)"
  row R5 "client id 空白(對照)" "2;因沒有clientid而停;uv未被呼叫" "$got"

  # ---- R6 setup_drive_secrets.py 失敗
  reset_store
  FAKE_MODE=uvfail
  launch "$ST/ans_none" "$CID"
  FAKE_MODE=ok
  got="$RC;$(grep -q '退出碼 3' "$ST/err" && echo 標準錯誤含退出碼3 || echo 標準錯誤沒有退出碼3);$(grep -q 'dry_run=true' "$ST/out" && echo 輸出含dry_run || echo 輸出不含dry_run)"
  row R6 "setup_drive_secrets.py 失敗(替身 uv 回 3,對照)" "1;標準錯誤含退出碼3;輸出不含dry_run" "$got"

  # ---- R7 假 repo 內沒有 setup_drive_secrets.py
  reset_store
  mv "$REPO/mobile/scripts/setup_drive_secrets.py" "$ST/setup_drive_secrets.py.bak"
  launch "$ST/ans_none" "$CID"
  mv "$ST/setup_drive_secrets.py.bak" "$REPO/mobile/scripts/setup_drive_secrets.py"
  got="$RC;$([ ! -s "$ST/argv.gh.log" ] && [ ! -s "$ST/argv.uv.log" ] && echo gh與uv都沒有紀錄 || echo gh或uv有紀錄)"
  row R7 "假 repo 內沒有 setup_drive_secrets.py(對照)" "2;gh與uv都沒有紀錄" "$got"

  # ---- R8 替身守門自身:gh、uv 各一次(PATH 沒蓋住替身目錄 ⇒ 解析到別處)+ 預期目錄不符時不啟動子行程
  local l0=$LAUNCHES bad_cmd=""
  for c in $STUBS; do
    assert_resolves_to_stub "$ST/empty" "$BIN" "$c" 2>/dev/null && bad_cmd="$bad_cmd $c"
  done
  reset_store
  EXPECT_DIR="$ST/not-the-stub-dir"
  launch "$ST/ans_none" "$CID"
  EXPECT_DIR=""
  got="$([ -z "$bad_cmd" ] && echo gh與uv的斷言都回非0 || echo 有斷言放行了);$([ "$RC" != 0 ] && [ "$LAUNCHES" = "$l0" ] && ! [ -s "$ST/argv.gh.log" ] && ! [ -s "$ST/argv.uv.log" ] && echo 預期目錄不符時沒有啟動子行程 || echo 啟動了子行程)"
  row R8 "替身守門自身:gh、uv 各一次,且預期目錄不符時不啟動子行程(對照)" "gh與uv的斷言都回非0;預期目錄不符時沒有啟動子行程" "$got"

  # ---- R9 沒給引數、標準輸入 EOF(空檔,連換行都沒有;R5 餵的是換行,read 回 0,這裡 read 回 1)
  reset_store
  launch "$ST/ans_none"
  got="$RC;$(grep -q '沒有 client id' "$ST/err" && echo 因沒有clientid而停 || echo 停的原因不對);$([ "$(uv_calls)" = 0 ] && echo uv未被呼叫 || echo uv被呼叫了)"
  row R9 "沒給引數、標準輸入 EOF(對照;標準輸入是空檔)" "2;因沒有clientid而停;uv未被呼叫" "$got"

  echo "renew-drive-token 自測:情境 × 預期 × 實際"
  echo "| # | 情境 | 預期 | 實際 | 判定 |"
  echo "| --- | --- | --- | --- | --- |"
  printf '%s' "$ROWS"
  if [ "$BAD" != 0 ]; then
    echo "自測失敗:$BAD/$TOTAL 列不符"
    exit 1
  fi
  echo "自測完成:$TOTAL/$TOTAL 列符合"
  exit 0
}

if [ "${1:-}" = "--self-test" ]; then
  self_test
fi

cd "$(git rev-parse --show-toplevel 2>/dev/null || echo .)"
[ -f mobile/scripts/setup_drive_secrets.py ] || { echo "錯誤:找不到 mobile/scripts/setup_drive_secrets.py,請在專案 repo 內執行。" >&2; exit 2; }
for c in gh uv; do
  command -v "$c" >/dev/null 2>&1 || { echo "錯誤:找不到 $c。" >&2; exit 2; }
done
gh auth status >/dev/null 2>&1 || { echo "錯誤:gh 尚未登入,先執行 gh auth login。" >&2; exit 2; }

REPO=$(gh repo view --json nameWithOwner --jq .nameWithOwner)
FOLDER=$(gh variable get MOBILE_DRIVE_FOLDER_NAME -R "$REPO" 2>/dev/null || true)
[ -n "$FOLDER" ] || { echo "錯誤:$REPO 沒有 variable MOBILE_DRIVE_FOLDER_NAME;第一次設定請改用 setup-drive.sh。" >&2; exit 2; }

cat <<MSG
repo:            $REPO
Drive 資料夾:    $FOLDER
會更新的 secret: MOBILE_DRIVE_CLIENT_ID、MOBILE_DRIVE_CLIENT_SECRET、MOBILE_DRIVE_REFRESH_TOKEN

開始之前先確認(否則新 token 過幾天又會失效):
  Google Cloud 主控台 → API 和服務 → OAuth 同意畫面 → 發布狀態要是「正式版(In production)」,
  不是「測試」。「測試」狀態下 refresh token 約 7 天〔觀察:Google 文件,2026-08;你要自己查證現況〕就失效。
需要準備:「桌面應用程式」型 OAuth 用戶端的 client id 與 client secret
  (主控台 → API 和服務 → 憑證;client secret 在用戶端詳細資料頁)。
MSG

CLIENT_ID=${1:-}
if [ -z "$CLIENT_ID" ]; then
  printf 'client id: '
  read -r CLIENT_ID || true
fi
[ -n "$CLIENT_ID" ] || { echo "錯誤:沒有 client id。" >&2; exit 2; }

echo "接下來會開瀏覽器授權;client secret 會以不顯示的方式詢問。"
UV_RC=0
uv run --no-project --python 3.12 mobile/scripts/setup_drive_secrets.py \
  --repo "$REPO" --folder "$FOLDER" --client-id "$CLIENT_ID" || UV_RC=$?
# 子行程失敗一律以 1 結束(不原樣帶出它的退出碼,否則會超出 0/1/2 的約定),也不印「完成」。
if [ "$UV_RC" -ne 0 ]; then
  echo "錯誤:setup_drive_secrets.py 以退出碼 $UV_RC 結束,secret 可能沒有更新;看上方訊息。" >&2
  exit 1
fi

echo
echo "secret 更新時間(應該是剛剛):"
gh secret list -R "$REPO" | grep MOBILE_DRIVE_ || true
echo
echo "完成。要在 CI 上確認,執行:gh workflow run mobile-release.yml -R $REPO -f dry_run=true"
