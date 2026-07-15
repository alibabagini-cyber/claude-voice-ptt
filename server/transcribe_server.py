#!/usr/bin/env python3
"""claude-voice-ptt 전사 서버 — faster-whisper 상주, localhost 전용.

- POST /transcribe : 오디오 바이트 → 전사 텍스트 (text/plain, UTF-8)
  * wav/mp3/ogg/m4a (매직바이트로 감지) 또는 raw PCM s16le 16kHz mono
    (raw PCM은 녹음 프로세스를 강제 종료해도 헤더 깨질 일이 없어 PTT에 안전)
- GET  /health     : {"ok": true, "model": "...", "busy": false}

모델은 시작 시 1회 로드 후 상주. 동시 요청은 lock으로 직렬 처리(모델 1개) —
여러 세션/병렬 발화에도 죽지 않고 순서대로 처리된다.
용어집(--glossary)은 요청마다 다시 읽으므로 서버 재시작 없이 수정 가능.
"""
import argparse
import json
import os
import tempfile
import threading
import time
import wave
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

MODEL = None
LOCK = threading.Lock()
ARGS = None

MAGIC = [
    (b"RIFF", ".wav"), (b"OggS", ".ogg"), (b"ID3", ".mp3"),
    (b"\xff\xfb", ".mp3"), (b"\xff\xf3", ".mp3"), (b"fLaC", ".flac"),
]


def sniff_suffix(data):
    for magic, suf in MAGIC:
        if data[: len(magic)] == magic:
            return suf
    if len(data) >= 12 and data[4:8] == b"ftyp":  # m4a/mp4
        return ".m4a"
    return None  # raw PCM 취급


def save_audio(data):
    """바이트 → 디코드 가능한 임시 파일 경로. raw PCM은 wav로 감싼다."""
    suf = sniff_suffix(data)
    if suf:
        f = tempfile.NamedTemporaryFile(suffix=suf, delete=False)
        f.write(data)
        f.close()
        return f.name
    if len(data) % 2:  # s16le 정렬 (녹음 강제종료로 홀수 바이트일 수 있음)
        data = data[:-1]
    f = tempfile.NamedTemporaryFile(suffix=".wav", delete=False)
    with wave.open(f, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(16000)
        w.writeframes(data)
    f.close()
    return f.name


def load_glossary():
    p = Path(ARGS.glossary)
    if p.exists():
        return " ".join(p.read_text(encoding="utf-8").split())[:300] or None
    return None


class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *a):
        pass  # 요청 로그는 아래에서 직접

    def _send(self, code, body, ctype="text/plain; charset=utf-8"):
        raw = body.encode("utf-8") if isinstance(body, str) else body
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_GET(self):
        if self.path == "/health":
            self._send(200, json.dumps(
                {"ok": True, "model": ARGS.model, "busy": LOCK.locked()}
            ), "application/json")
        else:
            self._send(404, "not found")

    def do_POST(self):
        if self.path != "/transcribe":
            return self._send(404, "not found")
        n = int(self.headers.get("Content-Length", 0))
        if n <= 0:
            return self._send(400, "empty body")
        if n > 50 * 1024 * 1024:
            return self._send(400, "too large (>50MB)")
        data = self.rfile.read(n)
        tmp = save_audio(data)
        try:
            t0 = time.time()
            with LOCK:  # 동시 요청 직렬화 — 병렬 발화 시 큐잉
                queued = time.time() - t0
                segs, _ = MODEL.transcribe(
                    tmp, language=ARGS.lang, vad_filter=True,
                    initial_prompt=load_glossary(),
                )
                text = " ".join(s.text.strip() for s in segs).strip()
            print(f"[{time.strftime('%H:%M:%S')}] {n}B → {len(text)}자 "
                  f"(대기 {queued:.1f}s, 총 {time.time() - t0:.1f}s): {text[:60]}",
                  flush=True)
            self._send(200, text)
        except Exception as e:
            print(f"[{time.strftime('%H:%M:%S')}] ERROR: {e}", flush=True)
            self._send(500, f"transcribe error: {e}")
        finally:
            os.unlink(tmp)


def main():
    global MODEL, ARGS
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=18765)
    ap.add_argument("--model", default="small")
    ap.add_argument("--lang", default="ko")
    ap.add_argument("--device", default="cpu")
    ap.add_argument("--compute", default="int8")
    ap.add_argument("--glossary", default=str(Path(__file__).parent / "glossary.local.txt"))
    ARGS = ap.parse_args()

    print(f"loading model {ARGS.model} ({ARGS.device}/{ARGS.compute})…", flush=True)
    t0 = time.time()
    from faster_whisper import WhisperModel
    MODEL = WhisperModel(ARGS.model, device=ARGS.device, compute_type=ARGS.compute)
    print(f"model ready in {time.time() - t0:.1f}s — http://127.0.0.1:{ARGS.port}", flush=True)

    srv = ThreadingHTTPServer(("127.0.0.1", ARGS.port), Handler)
    srv.serve_forever()


if __name__ == "__main__":
    main()
