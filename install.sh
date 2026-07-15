#!/usr/bin/env bash
# claude-voice-ptt 서버 설치 (WSL/Linux). 사용: ./install.sh
set -e
cd "$(dirname "$0")"
echo "== claude-voice-ptt 서버 설치 =="
if ! python3 -c "import faster_whisper" 2>/dev/null; then
  echo "[1/2] venv + faster-whisper 설치…"
  python3 -m venv .venv
  ./.venv/bin/pip install -q --upgrade pip faster-whisper
else
  echo "[1/2] faster-whisper OK (시스템 파이썬)"
fi
[ -f server/glossary.local.txt ] || cp server/glossary.example.txt server/glossary.local.txt
echo "[2/2] 서버 기동…"
bash server/run_server.sh
echo ""
echo "확인: curl -s http://127.0.0.1:18765/health"
echo "매 부팅 자동 기동은 crontab 또는 자체 스케줄러에 server/run_server.sh를 5분 주기로 등록하세요(이미 떠 있으면 no-op)."
