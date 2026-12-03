#!/bin/bash
# 사운드 키트 설치: earshot(효과음 생성) + Openverse(무료 이미지·오디오 검색)
# macOS 기본 bash 3.2 호환. 사용: curl -fsSL <이 파일 주소> | bash
# 이 파일은 tools/sound-kit/build.py 가 만든다. 직접 고치지 말고 템플릿을 고친다.
set -u

EARSHOT_REF="7a7f7c5c70d4a763a1eca4b3666af7c77e313f97"   # 시험한 earshot 1.0.0 커밋
PY_VER="${SOUNDKIT_PYTHON:-3.11}"   # 이 버전 조합으로 시험함
SKILLS="$HOME/.claude/skills"
BIN="$HOME/.local/bin"
LOG="$HOME/sound-kit-log.txt"
TESTDIR="$HOME/sound-kit-test"
: > "$LOG"

step() { printf '\n[%s] %s\n' "$1" "$2" | tee -a "$LOG"; }
ok()   { printf '  -> %s\n' "$1" | tee -a "$LOG"; }
warn() { printf '  !! %s\n' "$1" | tee -a "$LOG"; WARNED=1; }
fail() {
  printf '\n[실패] %s\n' "$1" | tee -a "$LOG"
  printf '자세한 기록: %s  (이 파일 내용을 Claude에게 붙여넣어 주세요)\n' "$LOG"
  exit 1
}
WARNED=0
mkdir -p "$BIN" "$SKILLS" "$TESTDIR"
export PATH="$BIN:$PATH"

# ---------------------------------------------------------------- 1. uv
step "1/5" "설치 도구(uv) 준비"
command -v curl >/dev/null 2>&1 || fail "curl 이 없습니다."
command -v git >/dev/null 2>&1 || fail "git 이 없습니다. 터미널에 xcode-select --install 을 입력해 설치한 뒤 다시 실행하세요."
if command -v uv >/dev/null 2>&1; then
  ok "이미 있음: $(uv --version 2>/dev/null)"
else
  curl -LsSf https://astral.sh/uv/install.sh 2>>"$LOG" | env UV_NO_MODIFY_PATH=1 sh >>"$LOG" 2>&1
  if ! command -v uv >/dev/null 2>&1 && command -v python3 >/dev/null 2>&1; then
    ok "기본 설치가 안 되어 다른 방법으로 시도"
    python3 -m pip install --user -q uv >>"$LOG" 2>&1 </dev/null
    UB=$(python3 -c 'import site,os; print(os.path.join(site.getuserbase(),"bin"))' 2>/dev/null)
    [ -n "${UB:-}" ] && [ -x "$UB/uv" ] && ln -sf "$UB/uv" "$BIN/uv"
  fi
  command -v uv >/dev/null 2>&1 || fail "uv 를 설치하지 못했습니다 (인터넷 연결 확인)"
  ok "설치 완료: $(uv --version 2>/dev/null)"
fi

# ---------------------------------------------------------------- 2. earshot
step "2/5" "earshot 설치 (효과음 생성, 1~3분)"
UV_TOOL_BIN_DIR="$BIN" uv tool install --force --python "$PY_VER" \
  "earshot @ git+https://github.com/Leonxlnx/earshot@${EARSHOT_REF}" >>"$LOG" 2>&1 </dev/null \
  || fail "earshot 설치 실패"
[ -x "$BIN/earshot" ] || fail "earshot 명령이 만들어지지 않았습니다"
ok "설치 완료: $BIN/earshot"

# ---------------------------------------------------------------- 3. 스킬
step "3/5" "Claude Code 스킬 설치"
mkdir -p "$SKILLS/earshot" "$SKILLS/openverse/scripts"
curl -fsSL "https://raw.githubusercontent.com/Leonxlnx/earshot/${EARSHOT_REF}/skills/earshot/SKILL.md" \
  -o "$SKILLS/earshot/SKILL.md.new" 2>>"$LOG" && [ -s "$SKILLS/earshot/SKILL.md.new" ] \
  && mv "$SKILLS/earshot/SKILL.md.new" "$SKILLS/earshot/SKILL.md" \
  || fail "earshot 스킬 파일을 받지 못했습니다"
ok "earshot 스킬: $SKILLS/earshot"

cat > "$SKILLS/openverse/SKILL.md" <<'SOUNDKIT_EOF_OPENVERSE_SKILL'
@@OPENVERSE_SKILL@@
SOUNDKIT_EOF_OPENVERSE_SKILL

cat > "$SKILLS/openverse/scripts/openverse.py" <<'SOUNDKIT_EOF_OPENVERSE_PY'
@@OPENVERSE_PY@@
SOUNDKIT_EOF_OPENVERSE_PY

cat > "$BIN/openverse" <<'SOUNDKIT_EOF_WRAPPER'
#!/bin/bash
# Openverse 검색 도구 실행기 (sound-kit 설치 스크립트가 만듦)
S="$HOME/.claude/skills/openverse/scripts/openverse.py"
export PATH="$HOME/.local/bin:$PATH"
if command -v uv >/dev/null 2>&1; then
  exec uv run --no-project -q --python "@@PY_VER@@" "$S" "$@"
fi
exec python3 "$S" "$@"
SOUNDKIT_EOF_WRAPPER
# 위 실행기 안의 파이썬 버전을 이번 설치에 쓴 버전으로 맞춘다
sed -i.bak "s/@@PY_VER@@/${PY_VER}/" "$BIN/openverse" && rm -f "$BIN/openverse.bak"
chmod +x "$BIN/openverse" "$SKILLS/openverse/scripts/openverse.py"
"$BIN/openverse" --help >>"$LOG" 2>&1 </dev/null || fail "openverse 명령이 실행되지 않습니다"
ok "openverse 스킬: $SKILLS/openverse"

# ---------------------------------------------------------------- 4. PATH
step "4/5" "명령어 경로 등록"
LINE='export PATH="$HOME/.local/bin:$PATH"'
touch "$HOME/.zshrc"
if grep -qxF "$LINE" "$HOME/.zshrc"; then ok "이미 등록됨"; else echo "$LINE" >> "$HOME/.zshrc"; ok "~/.zshrc 에 등록 (새 터미널부터 적용)"; fi

# ---------------------------------------------------------------- 5. 시험
step "5/5" "동작 시험"
if "$BIN/earshot" make "a soft success sound" -o "$TESTDIR/earshot-test.wav" >>"$LOG" 2>&1 </dev/null \
   && [ -s "$TESTDIR/earshot-test.wav" ]; then
  ok "earshot: 소리 생성 성공 ($TESTDIR/earshot-test.wav)"
  if command -v afplay >/dev/null 2>&1; then
    afplay "$TESTDIR/earshot-test.wav" >>"$LOG" 2>&1 </dev/null && ok "방금 '딸깍' 하는 짧은 소리가 들렸다면 정상입니다"
  fi
else
  fail "earshot 이 소리를 만들지 못했습니다"
fi

if OUT=$("$BIN/openverse" audio "rain" --category sound_effect -n 3 2>&1 </dev/null); then
  printf '%s\n' "$OUT" >>"$LOG"
  ok "Openverse: 검색 성공 ($(printf '%s\n' "$OUT" | head -1))"
else
  printf '%s\n' "$OUT" >>"$LOG"
  warn "Openverse 검색 시험 실패: $(printf '%s\n' "$OUT" | tail -1)"
fi

if [ "$WARNED" = 1 ]; then
  printf '\n[부분 완료] earshot 은 준비됐고, 위 !! 표시 항목은 확인이 필요합니다. 기록: %s\n' "$LOG" | tee -a "$LOG"
else
  printf '\n[완료] earshot 과 Openverse 를 쓸 수 있습니다.\n' | tee -a "$LOG"
fi
printf '  Claude Code 를 새로 켠 뒤 이렇게 말해 보세요:\n'
printf '    "모닥불 소리 20초짜리 만들어줘"\n'
printf '    "한옥 밤 풍경 무료 이미지 찾아줘"\n'
exit 0
