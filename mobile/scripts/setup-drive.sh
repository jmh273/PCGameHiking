#!/usr/bin/env bash
# 一次性:建立 Google Cloud 專案與 Drive API,引導主控台上無法自動化的兩步,
# 再取得 refresh token 並把 4 個 Drive 的值直接設進 GitHub。
#
# 用法(在 repo 根目錄,Git Bash 或一般終端機):
#   bash mobile/scripts/setup-drive.sh [Cloud 專案 id]
#   bash mobile/scripts/setup-drive.sh --self-test      # 自測:替身 gh / gcloud / uv / cmd.exe,不連外、不開瀏覽器
# 不給專案 id 時列出現有專案讓你選;多個 app 可共用同一個專案。
#
# 由使用者親手執行;client secret 與 refresh token 不出現在畫面、命令列引數或任何檔案。
# MUST NOT 加 set -x。
# 退出碼:0 完成(自測:每列相符);1 失敗(自測:有列不符);2 跑不起來(缺工具、值未渲染)。
set -euo pipefail

# 佔位符只出現在這一段(單引號賦值);渲染前執行會在下面被擋下。
APP_NAME='行山計步'

die() { echo "錯誤:$*" >&2; exit 1; }

# 未渲染就執行:退出碼 2,不是 0。比對只用 '{{' 兩個字元,不寫出完整的佔位符形狀。
case "$APP_NAME" in
  *'{{'*) echo "錯誤:APP_NAME 尚未渲染(還是範本裡的佔位符)。請先以渲染器生成專案,再執行本腳本。" >&2; exit 2 ;;
esac

# Cloud 專案 id 的格式(外部規則,2026-10 規劃時的官方說明;使用前自己再查一次):
# 小寫字母開頭、只含小寫英數與連字號、不以連字號結尾、長度 6 到 30。
valid_project_id() { printf '%s' "$1" | grep -Eq '^[a-z][a-z0-9-]{4,28}[a-z0-9]$'; }

# 替身斷言(自測用):在 PATH 前面加上 $1 之後,每個被替換的命令都 MUST 解析到 $2/<命令>;不成立回非 0。
# 自測啟動任何子行程之前都先過這一關:替身沒蓋住真的 gh,測試值就會寫進真實 repo。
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
  for c in git grep sed tr; do
    command -v "$c" >/dev/null 2>&1 || { echo "錯誤:自測需要 $c,找不到。" >&2; exit 2; }
  done
  local SELF ST BIN REPO STUBS="gh gcloud uv cmd.exe"
  SELF=$(cd "$(dirname "$0")" && pwd)/$(basename "$0")
  ST=$(mktemp -d) || { echo "錯誤:建不了暫存區。" >&2; exit 2; }
  # 暫存區 MUST 是 POSIX 路徑:磁碟機代號加冒號的形狀會把 PATH 切斷,結果叫到真的 gh。
  case "$ST" in
    [A-Za-z]:*) rm -rf "$ST"; echo "錯誤:暫存區是 Windows 形狀的路徑,PATH 會被冒號切斷,自測中止。" >&2; exit 2 ;;
  esac
  trap 'rm -rf "$ST"' EXIT
  : > "$ST/.pdk-selftest"
  BIN=$ST/bin; REPO=$ST/repo
  mkdir -p "$BIN" "$ST/store" "$ST/empty" "$REPO"
  git -C "$REPO" init -q || { echo "錯誤:git init 失敗。" >&2; exit 2; }

  # 四個替身共用同一份內容,依自己的檔名分工;存放區不符一律回 97,不假裝成功。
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
store=$rootn/store
name=${0##*/}
echo "$*" >> "$rootn/argv.$name.log"
case "$name" in
  gh)
    case "$1 ${2:-}" in
      "auth status") exit 0 ;;
      "repo view")
        if [ "${PDK_FAKE_MODE:-}" = long-owner ]; then echo "example-owner-with-a-very-long-name-over-the-limit/pdk-selftest"; else echo "example-owner/pdk-selftest"; fi
        exit 0 ;;
      "variable set")
        v=$7
        [ "${PDK_FAKE_MODE:-}" = bad-variable ] && v=wrong-value
        printf '%s' "$v" > "$store/var.$3"; exit 0 ;;
      "variable get") cat "$store/var.$3" 2>/dev/null || exit 1; exit 0 ;;
    esac ;;
  gcloud)
    case "$1 ${2:-}" in
      "auth list") echo "selftest-account"; exit 0 ;;
      "projects list") echo "existing-proj-1"; exit 0 ;;
      "projects describe") [ -e "$store/proj.$3" ]; exit $? ;;
      "projects create") : > "$store/proj.$3"; exit 0 ;;
      "services enable") exit 0 ;;
    esac ;;
  uv) exit 0 ;;
  cmd.exe) exit 0 ;;
esac
echo "替身 $name:未支援 $*" >&2; exit 98
STUB
  chmod +x "$BIN/gh"
  for c in gcloud uv cmd.exe; do cp "$BIN/gh" "$BIN/$c"; chmod +x "$BIN/$c"; done

  local LAUNCHES=0 RC=0 FAKE_MODE=ok EXPECT_DIR=""
  # 在假 repo 內以子行程跑主流程;答案從檔案餵入。啟動前先過替身斷言(四個命令都要)。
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
    rm -f "$ST/store"/* "$ST"/argv.*.log
    : > "$ST/store/proj.existing-proj-1"
    for c in $STUBS; do : > "$ST/argv.$c.log"; done
  }
  creates() { grep -c '^projects create' "$ST/argv.gcloud.log"; }
  uv_calls() { grep -c . "$ST/argv.uv.log"; }

  local ROWS="" BAD=0 TOTAL=0
  row() {  # 編號 情境 預期 實際
    local v=符合
    TOTAL=$((TOTAL + 1))
    [ "$3" = "$4" ] || { v=不符; BAD=$((BAD + 1)); }
    ROWS="$ROWS| $1 | $2 | $3 | $4 | $v |"$'\n'
  }

  local CID=fake-client-id-selftest.apps.example.invalid
  printf 'new\n\n\n\n%s\n' "$CID" > "$ST/ans_new"
  printf '\nexisting-proj-1\n\n\n\n%s\n' "$CID" > "$ST/ans_blank_then_existing"
  printf 'new\n\n\n\n\n' > "$ST/ans_blank_client"
  printf 'new\n' > "$ST/ans_new_only"
  local got ok notes want

  # ---- D1 正向
  reset_store
  launch "$ST/ans_new"
  ok=1; notes=""
  [ "$RC" = 0 ] || { ok=0; notes="$notes 退出碼$RC"; }
  [ "$(creates)" = 1 ] && grep -qx 'projects create app-release-example-owner --name=App Release' "$ST/argv.gcloud.log" || { ok=0; notes="$notes projects_create不是恰一次或id不對"; }
  [ "$(cat "$ST/store/var.MOBILE_DRIVE_FOLDER_NAME" 2>/dev/null)" = "$APP_NAME APK" ] || { ok=0; notes="$notes 資料夾名稱不是APP_NAME加APK"; }
  grep -qxF -- "run --no-project --python 3.12 mobile/scripts/setup_drive_secrets.py --repo example-owner/pdk-selftest --folder $APP_NAME APK --client-id $CID" "$ST/argv.uv.log" || { ok=0; notes="$notes uv的argv不對"; }
  grep -qE 'MOBILE_DRIVE_(CLIENT_SECRET|REFRESH_TOKEN)' "$ST/argv.uv.log" && { ok=0; notes="$notes uv的argv含secret名稱"; }
  [ "$(awk 'NR==1{print $1}' "$ST/argv.cmd.exe.log")" = "//c" ] || { ok=0; notes="$notes cmd.exe第一個參數不是//c"; }
  want="0;projects create 恰一次且 id 正確;資料夾 variable = APP_NAME + APK;uv 的 argv 有 --repo --folder --client-id 且無 secret 名稱;cmd.exe 第一個參數是 //c"
  if [ "$ok" = 1 ]; then got="$want"; else got="不符:$notes"; fi
  row D1 "正向:輸入 new、兩次 Enter、資料夾名稱空白、貼用戶端 ID" "$want" "$got"

  # ---- D2 空輸入不建專案
  reset_store
  launch "$ST/ans_blank_then_existing"
  got="$RC;$([ "$(creates)" = 0 ] && echo 沒有projects_create || echo 出現了projects_create);$(grep -q '專案已存在' "$ST/out" && echo 沿用既有專案 || echo 沒有沿用既有專案)"
  row D2 "先空白 Enter 再輸入既有 id(對照:空輸入不建專案)" "0;沒有projects_create;沿用既有專案" "$got"

  # ---- D3 用戶端 ID 空白
  reset_store
  launch "$ST/ans_blank_client"
  got="$RC;$([ "$(uv_calls)" = 0 ] && echo uv未被呼叫 || echo uv被呼叫了);$(grep -q '用戶端 ID 不可空白' "$ST/err" && echo 因用戶端ID空白而停 || echo 停的原因不對)"
  row D3 "用戶端 ID 空白(對照)" "1;uv未被呼叫;因用戶端ID空白而停" "$got"

  # ---- D4 owner 導出的預設 id 不合格式
  reset_store
  FAKE_MODE=long-owner
  launch "$ST/ans_new_only"
  FAKE_MODE=ok
  got="$RC;$([ "$(creates)" = 0 ] && echo 沒有projects_create || echo 出現了projects_create);$(grep -q '以引數' "$ST/err" && echo 訊息要求以引數給id || echo 訊息沒有要求以引數給id)"
  row D4 "owner 導出的預設 id 不合 Cloud 專案 id 格式 + 輸入 new(對照)" "1;沒有projects_create;訊息要求以引數給id" "$got"

  # ---- D5 資料夾 variable 讀回不符
  reset_store
  FAKE_MODE=bad-variable
  launch "$ST/ans_new"
  FAKE_MODE=ok
  got="$RC;$(grep -q 'MOBILE_DRIVE_FOLDER_NAME' "$ST/err" && echo 標準錯誤指名variable || echo 未指名);$([ "$(uv_calls)" = 0 ] && echo uv未被呼叫 || echo uv被呼叫了)"
  row D5 "資料夾 variable 讀回不符(對照)" "1;標準錯誤指名variable;uv未被呼叫" "$got"

  # ---- D6 替身守門自身:四個命令各一次(PATH 沒蓋住替身目錄 ⇒ 解析到別處)+ 預期目錄不符時不啟動子行程
  local l0=$LAUNCHES bad_cmd=""
  for c in $STUBS; do
    assert_resolves_to_stub "$ST/empty" "$BIN" "$c" 2>/dev/null && bad_cmd="$bad_cmd $c"
  done
  reset_store
  EXPECT_DIR="$ST/not-the-stub-dir"
  launch "$ST/ans_new"
  EXPECT_DIR=""
  got="$([ -z "$bad_cmd" ] && echo 四個命令的斷言都回非0 || echo 有斷言放行了);$([ "$RC" != 0 ] && [ "$LAUNCHES" = "$l0" ] && ! [ -s "$ST/argv.gh.log" ] && echo 預期目錄不符時沒有啟動子行程 || echo 啟動了子行程)"
  row D6 "替身守門自身:四個命令各一次,且預期目錄不符時不啟動子行程(對照)" "四個命令的斷言都回非0;預期目錄不符時沒有啟動子行程" "$got"

  echo "setup-drive 自測:情境 × 預期 × 實際"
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

pause() { printf '%s(完成後按 Enter)' "$1"; read -r _; }
# MUST 用 //c:Git Bash 會把 /c 改寫成磁碟機路徑,cmd 就變成互動式殼層卡住等輸入。
open_url() { echo "  $1"; cmd.exe //c start "" "$1" </dev/null >/dev/null 2>&1 || true; }

for c in gcloud gh uv; do command -v "$c" >/dev/null || die "找不到 $c。"; done
gh auth status >/dev/null 2>&1 || die "gh 尚未登入,先執行 gh auth login。"
cd "$(git rev-parse --show-toplevel)"
REPO=$(gh repo view --json nameWithOwner --jq .nameWithOwner)
OWNER=${REPO%%/*}
# --- 1. gcloud 登入 --------------------------------------------------------
if [ -z "$(gcloud auth list --filter=status:ACTIVE --format='value(account)' 2>/dev/null)" ]; then
  echo "gcloud 尚未登入,開啟瀏覽器登入(用要放 APK 的那個 Google 帳號)..."
  gcloud auth login
fi
ACCOUNT=$(gcloud auth list --filter=status:ACTIVE --format='value(account)')

# 多個 app 可以共用同一個 Cloud 專案:品牌、發布狀態與桌面用戶端只需設定一次。
# 代價:drive.file 以 Cloud 專案為界,同專案的 app 看得到彼此上傳的檔案。
PROJECT=${1:-}
if [ -z "$PROJECT" ]; then
  echo "現有的 Cloud 專案:"
  gcloud projects list --format="value(projectId)" | sed 's/^/  /'
  DEFAULT=app-release-$(printf '%s' "$OWNER" | tr '[:upper:]_' '[:lower:]-')
  # 空輸入不建立新專案:誤按 Enter 的代價是多一個專案,所以新建要明說。
  while [ -z "$PROJECT" ]; do
    printf '輸入要沿用的專案 id(輸入 new 則建立 %s):' "$DEFAULT"
    read -r PROJECT
  done
  if [ "$PROJECT" = new ]; then
    # 由 owner 導出的預設 id 可能不合 Cloud 專案 id 的格式(太長、結尾是連字號等):不建立,請使用者自己給。
    valid_project_id "$DEFAULT" || die "預設的專案 id「$DEFAULT」不合 Cloud 專案 id 的格式,請以引數指定:bash mobile/scripts/setup-drive.sh <專案 id>"
    PROJECT=$DEFAULT
  fi
fi
echo "Google 帳號:$ACCOUNT"
echo "GitHub repo:$REPO"
echo "Cloud 專案:$PROJECT"
echo

# --- 2. Cloud 專案與 Drive API(可自動化的部分)------------------------------
if gcloud projects describe "$PROJECT" >/dev/null 2>&1; then
  echo "專案已存在,沿用。"
else
  echo "建立 Cloud 專案..."
  gcloud projects create "$PROJECT" --name="App Release" \
    || die "建立專案失敗(id 被別人用了就換一個:bash mobile/scripts/setup-drive.sh <其他 id>;公司帳號也可能被組織政策禁止)。"
fi
echo "啟用 Google Drive API..."
gcloud services enable drive.googleapis.com --project "$PROJECT"
echo

# --- 3. 主控台上 Google 沒有開放 API 的兩步 -----------------------------------
C="https://console.cloud.google.com/auth"
echo "== 步驟 A:品牌與發布狀態(這個專案已經做過就直接按 Enter)=="
echo "  1. 「品牌」頁:填應用程式名稱(App Release)、使用者支援電子郵件、開發人員聯絡信箱;"
echo "     首頁與隱私權政策網址可填 https://github.com/$OWNER。"
echo "  2. 「目標對象」頁:"
echo "     - 有「內部」選項(公司 Workspace 帳號)→ 選內部即可,不需要發布。"
echo "     - 只能選「外部」→ 按「發布應用程式」改為正式發布。🔴 停在「測試」,token 約 7 天後失效。"
open_url "$C/branding?project=$PROJECT"
open_url "$C/audience?project=$PROJECT"
pause "做完品牌與目標對象"
echo
echo "== 步驟 B:建立 OAuth 用戶端(這個專案已有桌面用戶端就直接按 Enter,下一步貼它的 ID)=="
echo "  應用程式類型選「電腦版應用程式 / Desktop app」,名稱自訂(例如 app-release-ci)。"
echo "  若表單要你填套件名稱與 SHA-1,就是選成 Android 了,返回改選。"
echo "  建好後先別關掉對話框,下一步要用它的用戶端 ID 與密鑰。"
open_url "$C/clients/create?project=$PROJECT"
pause "建好用戶端"
echo

# --- 4. 上傳資料夾名稱 ------------------------------------------------------
# APP_NAME 可能含 %:一律經 %s 輸出,不放進 printf 的格式字串。
printf '上傳資料夾名稱 [%s APK]:' "$APP_NAME"
read -r FOLDER
FOLDER=${FOLDER:-$APP_NAME APK}
echo "🔴 不要在 Drive 網頁先建這個資料夾:app 看不見手建的資料夾,第一次發版時會自動建立。"
gh variable set MOBILE_DRIVE_FOLDER_NAME -R "$REPO" --body "$FOLDER"
# 回讀確認:逐字比對,不符就停在這裡,不進入授權步驟。
[ "$(gh variable get MOBILE_DRIVE_FOLDER_NAME -R "$REPO")" = "$FOLDER" ] || die "variable MOBILE_DRIVE_FOLDER_NAME 回讀不符。"
echo

# --- 5. 授權、設 secrets、真實 Drive 前置檢查 ---------------------------------
printf '貼上用戶端 ID:'
read -r CLIENT_ID
[ -n "$CLIENT_ID" ] || die "用戶端 ID 不可空白。"
echo "接著會詢問用戶端密鑰(不會顯示;在視窗內按右鍵貼上),然後開瀏覽器請你授權。"
uv run --no-project --python 3.12 mobile/scripts/setup_drive_secrets.py \
  --repo "$REPO" --folder "$FOLDER" --client-id "$CLIENT_ID"

echo
echo "全部完成。"
echo "提醒:約一週後回頭確認 CI 仍能上傳;出現 invalid_grant 多半是步驟 A 的發布狀態被改回測試;改回正式發布後執行 bash mobile/scripts/renew-drive-token.sh 重新授權。"
