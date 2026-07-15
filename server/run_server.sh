#!/usr/bin/env bash
# 전사 서버 기동 (이미 떠 있으면 재기동 안 함). 로그=server.log, PID=server.pid
set -e
cd "$(dirname "$0")"
if [ -f server.pid ] && kill -0 "$(cat server.pid)" 2>/dev/null; then
  echo "already running, pid=$(cat server.pid)"
  exit 0
fi
PY="python3"
[ -x ../.venv/bin/python ] && PY="../.venv/bin/python"
nohup "$PY" transcribe_server.py "$@" >> server.log 2>&1 &
echo $! > server.pid
echo "started, pid=$(cat server.pid), log=$(pwd)/server.log"
