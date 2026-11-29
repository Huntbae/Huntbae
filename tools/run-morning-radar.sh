#!/bin/bash
# 모닝 레이더 쇼츠 원클릭 실행 (macOS 기본 bash 3.2 호환)
# 사용: curl -fsSL <이 파일 주소> | bash            (원고 기본값: 가장 최근 briefs/*.md)
#       curl -fsSL <이 파일 주소> | bash -s -- briefs/2026-11-29.md
set -u

PROJ="$HOME/huntbae-remotion-shorts"
LOG="$HOME/morning-radar-log.txt"
: > "$LOG"

step() { printf '\n[%s] %s\n' "$1" "$2" | tee -a "$LOG"; }
ok()   { printf '  -> %s\n' "$1" | tee -a "$LOG"; }
fail() {
  printf '\n[실패] %s\n' "$1" | tee -a "$LOG"
  printf '자세한 기록: %s  (이 파일 내용을 Claude에게 붙여넣어 주세요)\n' "$LOG"
  exit 1
}

REPO_URL="https://github.com/Huntbae/huntbae-remotion-shorts"
REPO_BRANCH="claude/github-repo-analysis-hv7y94"
GH_VER="2.106.0"
TTY_IN=/dev/null
( exec </dev/tty ) 2>/dev/null && TTY_IN=/dev/tty

find_gh() {
  if command -v gh >/dev/null 2>&1; then GH=$(command -v gh); return 0; fi
  if [ -x "$HOME/.local/bin/gh" ]; then GH="$HOME/.local/bin/gh"; return 0; fi
  return 1
}

install_gh() {
  case "$(uname -m)" in
    arm64|aarch64) ARCH=arm64 ;;
    x86_64) ARCH=amd64 ;;
    *) fail "지원하지 않는 맥 종류입니다: $(uname -m)" ;;
  esac
  ok "GitHub 프로그램(gh $GH_VER) 설치 중"
  TMPG=$(mktemp -d)
  curl -fsSL -o "$TMPG/gh.zip" "https://github.com/cli/cli/releases/download/v${GH_VER}/gh_${GH_VER}_macOS_${ARCH}.zip" >>"$LOG" 2>&1 \
    || fail "GitHub 프로그램을 내려받지 못했습니다 (인터넷 연결 확인)"
  unzip -oq "$TMPG/gh.zip" -d "$TMPG" >>"$LOG" 2>&1 || fail "GitHub 프로그램 압축을 풀지 못했습니다"
  BIN=$(find "$TMPG" -type f -path '*/bin/gh' | head -1)
  [ -n "$BIN" ] || fail "GitHub 프로그램 파일을 찾지 못했습니다"
  mkdir -p "$HOME/.local/bin" && cp "$BIN" "$HOME/.local/bin/gh" && chmod +x "$HOME/.local/bin/gh"
  rm -rf "$TMPG"
  GH="$HOME/.local/bin/gh"
}

get_from_github() {
  find_gh || install_gh
  if ! "$GH" auth status --hostname github.com >>"$LOG" 2>&1; then
    printf '\n  GitHub 로그인이 필요합니다 (처음 한 번만).\n'
    printf '  1) 아래에 8자리 코드가 나오면 복사하세요\n'
    printf '  2) Enter를 누르면 브라우저가 열립니다 -> 코드를 붙여넣고 Authorize(승인)\n'
    printf '  3) 중간에 영어로 Y/n 질문이 나오면 그냥 Enter\n\n'
    "$GH" auth login --hostname github.com --git-protocol https --web <"$TTY_IN" \
      || fail "GitHub 로그인이 끝나지 않았습니다. 명령을 다시 실행해 주세요."
  fi
  "$GH" auth setup-git --hostname github.com >>"$LOG" 2>&1 || fail "git에 GitHub 로그인을 연결하지 못했습니다"
  if [ -e "$PROJ" ]; then
    if [ -z "$(ls -A "$PROJ" 2>/dev/null)" ]; then rmdir "$PROJ"; else
      fail "$PROJ 폴더가 이미 있는데 프로젝트가 아닙니다. 그 폴더 이름을 바꾸고 다시 실행하세요."
    fi
  fi
  ok "GitHub에서 프로젝트 받는 중"
  git clone -q -b "$REPO_BRANCH" "$REPO_URL" "$PROJ" >>"$LOG" 2>&1 || fail "GitHub에서 프로젝트를 받지 못했습니다"
}

# ---------------------------------------------------------------- 1. 프로젝트 찾기
step "1/4" "프로젝트 찾는 중"
if [ -f "$PROJ/scripts/make-episode.ts" ]; then
  ok "이미 있음: $PROJ"
  if [ -d "$PROJ/.git" ]; then
    git -C "$PROJ" pull -q --ff-only >>"$LOG" 2>&1 && ok "최신 원고로 업데이트함" || ok "업데이트 건너뜀(로컬 그대로 사용)"
  fi
else
  ZIP=$(find "$HOME/Downloads" "$HOME/Desktop" -maxdepth 2 -type f -name 'huntbae-remotion-shorts*.zip' 2>/dev/null | head -1)
  SRC=$(find "$HOME/Downloads" "$HOME/Desktop" -maxdepth 4 -type f -path '*huntbae-remotion-shorts*/scripts/make-episode.ts' 2>/dev/null | head -1)
  if [ -n "$ZIP" ]; then
    ok "압축 파일 발견: $ZIP"
    TMPX=$(mktemp -d)
    unzip -oq "$ZIP" -d "$TMPX" >>"$LOG" 2>&1 || fail "압축을 풀지 못했습니다: $ZIP"
    INNER=$(find "$TMPX" -maxdepth 3 -type f -path '*/scripts/make-episode.ts' | head -1)
    [ -n "$INNER" ] || fail "압축 파일 안에 프로젝트가 없습니다: $ZIP"
    cp -R "$(dirname "$(dirname "$INNER")")" "$PROJ" || fail "프로젝트를 $PROJ 로 옮기지 못했습니다"
    rm -rf "$TMPX"
  elif [ -n "$SRC" ]; then
    ok "자동으로 풀린 폴더 발견: $(dirname "$(dirname "$SRC")")"
    cp -R "$(dirname "$(dirname "$SRC")")" "$PROJ" || fail "프로젝트를 $PROJ 로 옮기지 못했습니다"
  else
    ok "내려받은 파일이 없어 GitHub에서 직접 받습니다"
    get_from_github
  fi
  [ -f "$PROJ/scripts/make-episode.ts" ] || fail "프로젝트 준비에 실패했습니다"
  ok "준비됨: $PROJ"
fi
cd "$PROJ" || fail "$PROJ 로 이동하지 못했습니다"

BRIEF="${1:-}"
if [ -z "$BRIEF" ]; then
  BRIEF=$(ls -1 briefs/*.md 2>/dev/null | grep -v sample | sort | tail -1)
fi
[ -n "$BRIEF" ] && [ -f "$BRIEF" ] || fail "원고 파일이 없습니다 (briefs 폴더 확인)"
ok "원고: $BRIEF"

# ---------------------------------------------------------------- 2. Node 패키지
step "2/4" "프로그램 설치 중 (처음 한 번 1~3분)"
command -v npm >/dev/null 2>&1 || fail "Node.js가 없습니다. https://nodejs.org 에서 LTS를 설치한 뒤 다시 실행하세요."
if [ -d node_modules/@remotion/cli ]; then
  ok "이미 설치됨"
else
  npm install --no-audit --no-fund >>"$LOG" 2>&1 || fail "npm install 실패"
  ok "설치 완료"
fi

# ---------------------------------------------------------------- 3. 음성 엔진
step "3/4" "음성 엔진 준비 중"
ENGINES=""
if [ -n "${RADAR_TTS:-}" ]; then
  ENGINES="$RADAR_TTS"
else
  if [ -x .venv-tts/bin/edge-tts ] || {
       python3 -c 'import venv' >>"$LOG" 2>&1 &&
       python3 -m venv .venv-tts >>"$LOG" 2>&1 &&
       .venv-tts/bin/pip install -q edge-tts >>"$LOG" 2>&1; }; then
    ENGINES="edge"
    ok "edge-tts 준비됨 (자연스러운 음성)"
  else
    ok "edge-tts 준비 실패 -> 맥 내장 음성으로 대체 시도"
  fi
  if command -v say >/dev/null 2>&1 && say -v '?' 2>/dev/null | grep -q '^Yuna'; then
    ENGINES="$ENGINES say"
    ok "맥 내장 음성(Yuna) 사용 가능"
  fi
  [ -n "$ENGINES" ] || fail "쓸 수 있는 음성 엔진이 없습니다 (edge-tts 설치 실패, 맥 Yuna 음성 없음)"
fi
export PATH="$PROJ/.venv-tts/bin:$PATH"

# ---------------------------------------------------------------- 4. 영상 만들기
step "4/4" "영상 만드는 중 (3~10분, 첫 실행은 렌더용 크롬을 받느라 더 걸림)"
DONE=""
for E in $ENGINES; do
  ok "음성 엔진: $E"
  if npx tsx scripts/make-episode.ts "$BRIEF" --tts "$E" >>"$LOG" 2>&1; then
    DONE="$E"
    break
  fi
  ok "$E 로 실패 -> 다음 방법 시도"
done
[ -n "$DONE" ] || fail "영상 만들기에 실패했습니다"

OUT=$(ls -td out/*/ 2>/dev/null | head -1)
OUT="${OUT%/}"
MP4=$(ls "$OUT"/*.mp4 2>/dev/null | head -1)
[ -n "$MP4" ] || fail "영상 파일이 만들어지지 않았습니다"
printf '\n[완료] 음성: %s\n  영상: %s\n  폴더: %s\n' "$DONE" "$PROJ/$MP4" "$PROJ/$OUT" | tee -a "$LOG"
command -v open >/dev/null 2>&1 && open "$OUT"
exit 0
