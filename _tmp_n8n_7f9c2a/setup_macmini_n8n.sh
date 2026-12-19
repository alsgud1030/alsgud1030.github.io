#!/usr/bin/env bash
# =============================================================================
#  🎬 Mac mini(Apple Silicon) 유튜브 쇼츠 자동화 원클릭 설치 스크립트
#
#  설치 내용
#    · Homebrew (없으면 자동 설치) + ~/.zshrc PATH 등록
#    · node / ffmpeg / python@3.11 / yt-dlp / cloudflared
#    · n8n (npm 전역 설치)
#    · 로컬 Whisper (python 3.11 가상환경 ~/n8n-shorts/.venv, PEP 668 오류 회피)
#    · ~/n8n-shorts/{clips,audio,subtitles,output,bgm} 작업 폴더
#    · ~/n8n-shorts/start_n8n.sh            (Execute Command 허용해서 n8n 시작)
#    · ~/n8n-shorts/start_n8n_with_tunnel.sh (n8n 백그라운드 + cloudflared 임시 HTTPS 터널)
#    · ~/n8n-shorts/stop_n8n.sh              (백그라운드 n8n 종료)
#    · ~/n8n-shorts/사용법.txt
#
#  사용법 (맥미니 터미널에서)
#    bash setup_macmini_n8n.sh
# =============================================================================
set -e

# ---------- 보기 좋은 로그 ----------
if [ -t 1 ]; then
  C_RESET="$(printf '\033[0m')"
  C_CYAN="$(printf '\033[1;36m')"
  C_GREEN="$(printf '\033[1;32m')"
  C_YELLOW="$(printf '\033[1;33m')"
  C_RED="$(printf '\033[1;31m')"
  C_BOLD="$(printf '\033[1m')"
else
  C_RESET=""; C_CYAN=""; C_GREEN=""; C_YELLOW=""; C_RED=""; C_BOLD=""
fi

step() { printf "\n%s━━ [%s] %s ━━%s\n" "$C_CYAN" "$1" "$2" "$C_RESET"; }
ok()   { printf "   %s✔%s %s\n" "$C_GREEN" "$C_RESET" "$1"; }
info() { printf "   • %s\n" "$1"; }
warn() { printf "   %s⚠ %s%s\n" "$C_YELLOW" "$1" "$C_RESET"; }
fail() { printf "   %s✘ %s%s\n" "$C_RED" "$1" "$C_RESET" >&2; exit 1; }

WORK="$HOME/n8n-shorts"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

cat <<'BANNER'

══════════════════════════════════════════════════════════════════════
  🎬 유튜브 쇼츠 자동화 (n8n + FFmpeg + Whisper) Mac mini 설치 도우미
  · Apple Silicon(M1~M5) Mac 전용, 10~20분 정도 걸릴 수 있습니다
  · 중간에 macOS 관리자 비밀번호를 물을 수 있습니다
══════════════════════════════════════════════════════════════════════

BANNER

# -----------------------------------------------------------------------------
step "1/8" "Mac / Apple Silicon 확인"
OS_NAME="$(uname -s)"
ARCH="$(uname -m)"
info "OS: $OS_NAME · 아키텍처: $ARCH"

if [ "$OS_NAME" != "Darwin" ]; then
  warn "이 스크립트는 macOS용입니다. 그래도 계속 진행합니다."
fi
if [ "$ARCH" != "arm64" ]; then
  warn "Apple Silicon(arm64)이 아닙니다. Homebrew 경로(/opt/homebrew)가 다를 수 있습니다."
fi

if ! xcode-select -p >/dev/null 2>&1; then
  warn "Xcode Command Line Tools가 없어 보입니다. 설치 안내 창이 뜨면 '설치'를 눌러주세요."
  xcode-select --install || true
fi

mkdir -p "$WORK/clips" "$WORK/audio" "$WORK/subtitles" "$WORK/output" "$WORK/bgm"
ok "작업 폴더 준비 완료: $WORK (clips / audio / subtitles / output / bgm)"

# -----------------------------------------------------------------------------
step "2/8" "Homebrew 확인 및 설치"
if [ -x /opt/homebrew/bin/brew ]; then
  ok "Homebrew가 이미 설치되어 있습니다."
else
  info "Homebrew가 없어서 지금 설치합니다. (몇 분 걸릴 수 있습니다)"
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
fi
if [ -x /opt/homebrew/bin/brew ]; then
  eval "$(/opt/homebrew/bin/brew shellenv)"
fi
command -v brew >/dev/null 2>&1 || fail "Homebrew를 찾지 못했습니다. 터미널을 새로 열고 다시 실행해 보세요."
export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"

# ~/.zshrc 에 Homebrew PATH 등록 (이미 있으면 건너뜀)
touch "$HOME/.zshrc"
if ! grep -q 'brew shellenv' "$HOME/.zshrc" 2>/dev/null; then
  {
    printf '\n# >>> Homebrew (n8n-shorts setup) >>>\n'
    printf 'eval "$(/opt/homebrew/bin/brew shellenv)"\n'
    printf '# <<< Homebrew (n8n-shorts setup) <<<\n'
  } >> "$HOME/.zshrc"
  ok "~/.zshrc 에 Homebrew PATH를 추가했습니다."
else
  ok "~/.zshrc 에 Homebrew PATH 설정이 이미 있습니다."
fi

# -----------------------------------------------------------------------------
step "3/8" "기본 프로그램 설치 (node · ffmpeg · python@3.11 · yt-dlp · cloudflared)"
info "이미 설치된 것은 건너뛰고, 없는 것만 설치합니다."
brew install node ffmpeg python@3.11 yt-dlp cloudflared
ok "brew install 완료"

# n8n 2.x는 Node 24 이상이 필요
NODE_VER="$(node -v 2>/dev/null || echo none)"
NODE_MAJOR="$(printf '%s' "$NODE_VER" | sed 's/^v//' | cut -d. -f1)"
if [ "$NODE_VER" = "none" ] || [ "${NODE_MAJOR:-0}" -lt 24 ]; then
  info "Node가 24 미만($NODE_VER)입니다. 업그레이드합니다..."
  brew upgrade node || true
  NODE_VER="$(node -v 2>/dev/null || echo none)"
  NODE_MAJOR="$(printf '%s' "$NODE_VER" | sed 's/^v//' | cut -d. -f1)"
fi
if [ "$NODE_VER" = "none" ] || [ "${NODE_MAJOR:-0}" -lt 24 ]; then
  fail "n8n 2.x는 Node 24 이상이 필요합니다. 현재: $NODE_VER — 'brew upgrade node' 후 다시 실행하세요."
fi
ok "Node $NODE_VER"

ffmpeg -version >/dev/null 2>&1 && ok "FFmpeg $(ffmpeg -version 2>/dev/null | head -1 | cut -d' ' -f3)" || fail "ffmpeg 설치를 확인하지 못했습니다."
command -v cloudflared >/dev/null 2>&1 && ok "cloudflared $(cloudflared --version 2>/dev/null | head -1 | cut -d' ' -f3)" || fail "cloudflared 설치를 확인하지 못했습니다."
command -v yt-dlp >/dev/null 2>&1 && ok "yt-dlp $(yt-dlp --version 2>/dev/null | head -1)" || warn "yt-dlp를 찾지 못했습니다. (이 파이프라인에서는 선택 사항)"

# -----------------------------------------------------------------------------
step "4/8" "n8n 설치 (npm 전역 설치)"
NPM_PREFIX="$(npm prefix -g 2>/dev/null || echo /opt/homebrew)"
if [ -w "$NPM_PREFIX/lib" ] || [ -w "$NPM_PREFIX/lib/node_modules" ] || [ "$NPM_PREFIX" = "/opt/homebrew" ]; then
  npm install -g n8n
else
  warn "npm 전역 폴더($NPM_PREFIX)에 쓰기 권한이 없어 sudo로 설치합니다."
  sudo npm install -g n8n
fi
export PATH="$NPM_PREFIX/bin:$PATH"
N8N_BIN="$(command -v n8n || true)"
[ -n "$N8N_BIN" ] || fail "n8n 설치 후 실행 파일을 찾지 못했습니다. (npm prefix: $NPM_PREFIX)"
ok "n8n 설치 완료: $N8N_BIN (버전 $(n8n --version 2>/dev/null | head -1))"

# -----------------------------------------------------------------------------
step "5/8" "로컬 Whisper 설치 (python 3.11 가상환경 → macOS PEP 668 오류 회피)"
PY311="/opt/homebrew/opt/python@3.11/bin/python3.11"
if [ ! -x "$PY311" ]; then
  PY311="$(command -v python3.11 || true)"
fi
if [ -z "$PY311" ] || [ ! -x "$PY311" ]; then
  fail "python3.11을 찾지 못했습니다. 'brew install python@3.11' 후 다시 실행하세요."
fi
info "Python: $PY311"

if [ ! -x "$WORK/.venv/bin/python" ]; then
  "$PY311" -m venv "$WORK/.venv"
  ok "가상환경 생성: $WORK/.venv"
else
  ok "가상환경이 이미 있습니다: $WORK/.venv"
fi

info "openai-whisper 설치 중... (PyTorch 등이 함께 받아져 5~10분 걸릴 수 있습니다)"
"$WORK/.venv/bin/python" -m pip install --upgrade pip >/dev/null
"$WORK/.venv/bin/pip" install --upgrade openai-whisper

if [ -x "$WORK/.venv/bin/whisper" ]; then
  ok "Whisper 설치 완료: $WORK/.venv/bin/whisper"
else
  fail "Whisper 실행 파일이 없습니다. '$WORK/.venv/bin/pip install -U openai-whisper' 를 직접 실행해 보세요."
fi

# -----------------------------------------------------------------------------
step "6/8" "BGM 기본 파일 준비"
if [ ! -f "$WORK/bgm/bgm.mp3" ]; then
  ffmpeg -y -hide_banner -loglevel error -f lavfi -i "anullsrc=r=44100:cl=stereo" -t 60 -c:a libmp3lame -q:a 9 "$WORK/bgm/bgm.mp3"
  ok "무음 BGM 플레이스홀더 생성: $WORK/bgm/bgm.mp3 (원하는 음악 파일로 바꿔도 됩니다)"
else
  ok "BGM 파일이 이미 있습니다: $WORK/bgm/bgm.mp3"
fi

# -----------------------------------------------------------------------------
step "7/8" "실행 스크립트 생성 (n8n 시작 · Cloudflare 터널 · 종료)"

# ---------- ~/n8n-shorts/start_n8n.sh ----------
cat > "$WORK/start_n8n.sh" <<'N8N_START_EOF'
#!/bin/zsh
# ────────────────────────────────────────────────────────────────
#  n8n 로컬 시작 스크립트 (http://localhost:5678)
#  · NODES_EXCLUDE="[]"  → n8n 2.x에서 기본 차단된 Execute Command 노드 허용
#  · N8N_RESTRICT_FILE_ACCESS_TO → 파일 노드가 ~/n8n-shorts 안만 읽고 쓰게 제한
#  · N8N_BLOCK_ENV_ACCESS_IN_NODE=false → 파일 경로에 $env.HOME 표현식 사용 허용
# ────────────────────────────────────────────────────────────────
export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:$PATH"
if command -v npm >/dev/null 2>&1; then
  export PATH="$(npm prefix -g 2>/dev/null)/bin:$PATH"
fi

export NODES_EXCLUDE="[]"
export N8N_RESTRICT_FILE_ACCESS_TO="$HOME/n8n-shorts"
export N8N_BLOCK_ENV_ACCESS_IN_NODE=false
export N8N_SECURE_COOKIE=false
export N8N_PORT=5678
export N8N_HOST=localhost
export GENERIC_TIMEZONE="Asia/Seoul"
export TZ="Asia/Seoul"
export N8N_DIAGNOSTICS_ENABLED=false

cd "$HOME/n8n-shorts"
echo "🚀 n8n 시작 (http://localhost:5678) — 종료하려면 Ctrl+C"
exec n8n start
N8N_START_EOF

# ---------- ~/n8n-shorts/start_n8n_with_tunnel.sh ----------
cat > "$WORK/start_n8n_with_tunnel.sh" <<'N8N_TUNNEL_EOF'
#!/bin/zsh
# ────────────────────────────────────────────────────────────────
#  n8n 백그라운드 실행 + Cloudflare 임시 HTTPS 터널
#  · n8n을 백그라운드로 띄우고, 포그라운드에서 cloudflared 터널을 연다.
#  · 화면에 표시되는  https://xxxxx.trycloudflare.com  주소를 복사해서 전달하면
#    외부(브라우저)에서 n8n에 접속할 수 있다.
#  · Ctrl+C 를 누르면 터널(공개 주소)만 닫히고,
#    n8n은 localhost:5678 에서 계속 실행된다. (끄려면 ~/n8n-shorts/stop_n8n.sh)
# ────────────────────────────────────────────────────────────────
set -u

export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:$PATH"
WORK="$HOME/n8n-shorts"
LOG="$WORK/n8n.log"
PIDFILE="$WORK/.n8n.pid"

mkdir -p "$WORK"

# 1) 이미 n8n이 떠 있는지 확인
if curl -fsS -m 2 http://localhost:5678/healthz >/dev/null 2>&1; then
  echo "ℹ️  n8n이 이미 http://localhost:5678 에서 실행 중입니다. (새로 띄우지 않고 터널만 엽니다)"
else
  echo "🚀 n8n을 백그라운드로 시작합니다... (로그: $LOG)"
  nohup "$WORK/start_n8n.sh" >> "$LOG" 2>&1 &
  echo $! > "$PIDFILE"

  # n8n이 응답할 때까지 최대 90초 대기 (/healthz/readiness = DB 준비까지 끝났는지)
  READY=0
  for i in $(seq 1 90); do
    if curl -fsS -m 2 http://localhost:5678/healthz/readiness >/dev/null 2>&1; then
      READY=1
      break
    fi
    sleep 1
  done

  if [ "$READY" = "1" ]; then
    echo "✅ n8n 준비 완료: http://localhost:5678"
  else
    echo "⚠️  n8n이 90초 안에 응답하지 않았습니다. 로그 마지막 20줄:"
    tail -n 20 "$LOG" 2>/dev/null || true
    echo "   첫 실행은 DB 초기화 때문에 조금 더 걸릴 수 있습니다. 터널은 그대로 엽니다."
  fi
fi

if ! command -v cloudflared >/dev/null 2>&1; then
  echo "❌ cloudflared가 없습니다. 'brew install cloudflared' 후 다시 실행하세요."
  exit 1
fi

echo ""
echo "☁️  Cloudflare 임시 HTTPS 터널을 엽니다."
echo "    잠시 후 아래에 표시되는  https://xxxxx.trycloudflare.com  주소를 복사해 랩틸에게 보내주세요."
echo "    ⚠️ 이 주소를 아는 사람은 누구나 n8n 로그인 화면에 접근할 수 있습니다."
echo "    ⚠️ 세팅이 끝나면 Ctrl+C 로 터널을 닫으세요. (n8n은 localhost:5678에서 계속 실행)"
echo ""

exec cloudflared tunnel --no-autoupdate --url http://localhost:5678
N8N_TUNNEL_EOF

# ---------- ~/n8n-shorts/stop_n8n.sh ----------
cat > "$WORK/stop_n8n.sh" <<'N8N_STOP_EOF'
#!/bin/zsh
# 백그라운드 n8n 종료 스크립트
WORK="$HOME/n8n-shorts"
PIDFILE="$WORK/.n8n.pid"

if [ -f "$PIDFILE" ]; then
  PID="$(cat "$PIDFILE")"
  if kill -0 "$PID" 2>/dev/null; then
    kill "$PID" 2>/dev/null || true
    sleep 1
    kill -9 "$PID" 2>/dev/null || true
    echo "🛑 n8n을 종료했습니다. (PID $PID)"
  else
    echo "n8n 프로세스(PID $PID)가 이미 종료되어 있습니다."
  fi
  rm -f "$PIDFILE"
else
  echo "PID 파일이 없습니다. 'pkill -f \"n8n start\"' 로 직접 종료할 수 있습니다."
fi
N8N_STOP_EOF

# ---------- ~/n8n-shorts/사용법.txt ----------
cat > "$WORK/사용법.txt" <<'N8N_GUIDE_EOF'
🎬 유튜브 쇼츠 자동화 (n8n) — Mac mini 사용법
================================================================

1) n8n 켜기 (밖에서 접속할 HTTPS 주소도 함께 열기)
   터미널에 입력:
     ~/n8n-shorts/start_n8n_with_tunnel.sh
   → 화면에 뜨는  https://xxxxx.trycloudflare.com  주소를 복사해서 랩틸에게 보내기
   → 로컬에서만 쓰려면: ~/n8n-shorts/start_n8n.sh  (http://localhost:5678)
   ※ Ctrl+C = 터널 닫기 (n8n은 계속 실행됨) / n8n까지 끄기: ~/n8n-shorts/stop_n8n.sh

2) n8n 워크플로우 불러오기
   n8n 화면 오른쪽 위 ⋯ → Import from File →  n8n-shorts/shorts_automation_n8n.json

3) 구글 시트 준비 (1행은 헤더)
   A열: topic      B열: status
   2행부터:  A열에 영상 주제를 적고, B열(status)은 비워 두거나 TODO
   → 처리가 끝난 행은 자동으로 DONE 이 됩니다. (DONE 행은 건너뜀)

4) 워크플로우에서 바꿀 것 (자리 표시자)
   · AI 대본·장면 프롬프트 생성 (OpenAI)  →  YOUR_OPENAI_API_KEY
   · ElevenLabs 음성 생성 (TTS)          →  YOUR_ELEVENLABS_API_KEY, YOUR_ELEVENLABS_VOICE_ID
   · 영상 AI에 장면 요청 (Kling/Runway)    →  실제 영상 AI API 주소·키 (자리 표시자!)
   · 구글 시트 노드 2개  →  구글 계정 연결 후 시트 선택
   · 유튜브에 비공개 업로드  →  채널 구글 계정 연결 (처음엔 private 비공개 업로드)

5) 테스트
   '시작: 수동 테스트' → Execute workflow  (주제 1개만 넣고 테스트)
   성공하면 오른쪽 위 Active(활성)를 켜서 매일 09:00 자동 실행

폴더 구조
   ~/n8n-shorts/audio/voice.mp3          ← ElevenLabs 내레이션
   ~/n8n-shorts/subtitles/voice.srt     ← Whisper 자막
   ~/n8n-shorts/clips/scene_1~5.mp4     ← 영상 AI 클립 5개
   ~/n8n-shorts/bgm/bgm.mp3             ← 배경음악 (기본: 무음, 원하는 곡으로 교체)
   ~/n8n-shorts/output/final_shorts.mp4 ← 최종 완성 영상
   ~/n8n-shorts/n8n.log                 ← n8n 실행 로그
N8N_GUIDE_EOF

chmod +x "$WORK/start_n8n.sh" "$WORK/start_n8n_with_tunnel.sh" "$WORK/stop_n8n.sh"
ok "생성 완료:"
info "$WORK/start_n8n.sh"
info "$WORK/start_n8n_with_tunnel.sh"
info "$WORK/stop_n8n.sh"
info "$WORK/사용법.txt"

# -----------------------------------------------------------------------------
step "8/8" "워크플로우 JSON 복사 (같은 폴더에 있으면)"
if [ -f "$SCRIPT_DIR/shorts_automation_n8n.json" ]; then
  cp "$SCRIPT_DIR/shorts_automation_n8n.json" "$WORK/shorts_automation_n8n.json"
  ok "복사됨: $WORK/shorts_automation_n8n.json (n8n에서 Import from File)"
else
  warn "'$SCRIPT_DIR/shorts_automation_n8n.json' 이 없어 복사를 건너뛰었습니다. n8n에서 Import 할 때 원본 파일을 골라 주세요."
fi

# -----------------------------------------------------------------------------
printf "\n%s══════════════════════════════════════════════════════════════════════%s\n" "$C_BOLD" "$C_RESET"
printf "%s🎉 설치 완료! 이제 맥미니에서 아래 4단계 순서로 진행하세요.%s\n" "$C_BOLD" "$C_RESET"
printf "%s══════════════════════════════════════════════════════════════════════%s\n" "$C_BOLD" "$C_RESET"
cat <<SUMMARY
  [1단계] n8n + Cloudflare 터널 켜기
          ~/n8n-shorts/start_n8n_with_tunnel.sh
          → 화면에 뜨는 https://xxxxx.trycloudflare.com 주소를 복사해서 랩틸에게 보내기

  [2단계] n8n에서 워크플로우 불러오기
          n8n 화면 오른쪽 위 ⋯ → Import from File
          → $WORK/shorts_automation_n8n.json 선택

  [3단계] 구글 시트 만들기 + API 키·계정 연결
          · 구글 시트 1행 헤더:  topic | status   (2행부터 주제 입력, status는 비우기)
          · OpenAI / ElevenLabs / 영상 AI 자리 표시자(키·주소) 바꾸기
          · Google Sheets 노드 2개 + YouTube 노드에 구글 계정 연결

  [4단계] 1편 테스트 → 검수 → 자동화 ON
          · '시작: 수동 테스트' → Execute workflow 로 1편만 테스트
          · 유튜브에 '비공개'로 올라온 영상 확인 후 직접 공개 전환
          · 문제없으면 오른쪽 위 Active(활성)를 켜서 매일 09:00 자동 실행

  자세한 내용: $WORK/사용법.txt
SUMMARY
