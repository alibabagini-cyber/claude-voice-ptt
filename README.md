# claude-voice-ptt

Windows에서 **키 하나 꾹 누르고 말하면**, 로컬 Whisper가 한국어로 전사해서 **지금 포커스된 창에 타이핑**해 주는 푸시투톡 음성 입력기. 타이핑이 느린 사용자가 Claude Code / Claude 앱 / 터미널을 말로 조작하는 용도로 만들었다.

- 전사는 **100% 로컬**(faster-whisper) — 음성이 외부로 나가지 않는다.
- 대상 앱 제한 없음: 포커스된 창이 타깃 (기본은 터미널/에디터/브라우저 허용 목록제).
- 용어집으로 고유명사 오인 교정 ("하린 → 할인" 같은 문제).

## 구조

```
[Windows]  ptt.ahk (F9 꾹=녹음) ──raw PCM──▶ [로컬/WSL] transcribe_server.py (faster-whisper 상주)
                 ◀──전사 텍스트(plain)──
           포커스된 창에 SendText (+옵션 Enter)
```

> **쓰는 사람용 안내는 [사용설명서.md](사용설명서.md)** (설치 없이 사용법만, 한 장). 이 README는 설치·운영자용.

## 설치

**서버 쪽 (WSL 또는 같은 PC의 Python):**
```bash
./install.sh          # venv + faster-whisper + 서버 기동 (포트 18765)
curl -s http://127.0.0.1:18765/health
```

**Windows 쪽 (PowerShell):**
```powershell
cd windows
.\install.ps1         # AutoHotkey v2 + ffmpeg (winget) + 시작 프로그램 등록
```

첫 실행 시 마이크 장치를 자동 감지해 캐시한다(`%APPDATA%\claude-voice-ptt-device.txt` — 마이크 바꾸면 이 파일 삭제).

## 사용

1. **F9를 꾹 누른 채** 말한다 (트레이 툴팁 "🎙 녹음 중").
2. 떼면 전사 → **포커스된 창에 타이핑**. 항상 클립보드에도 복사됨.
3. `ptt.ahk` 상단 설정: `AUTO_ENTER`(전송까지), `HOTKEY_NAME`, `ALLOW_APPS`.

## 멀티세션 동작 원칙 (Claude Code 세션 여러 개일 때)

| 시나리오 | 동작 |
|---|---|
| 세션(창) 여러 개 | **지금 포커스된 창**에 들어간다 — 키보드와 동일. Alt+Tab으로 고르고 말하면 됨 |
| A세션 작업 중 B세션에 말하기 | 서버는 동시 요청을 큐로 직렬 처리 — 죽지 않고 순서대로 나옴 |
| **녹음 중에 창을 바꾸면** | 타이핑하지 않고 클립보드에만 넣고 알림 (오발사 방지 가드) |
| 허용 목록 밖 앱(카톡 등)에 대고 말함 | 타이핑하지 않고 클립보드에만 (STRICT_APPS) |

## 용어집 (고유명사 교정)

`server/glossary.local.txt`에 자주 쓰는 이름·용어를 쉼표로 나열. 서버 재시작 없이 즉시 반영된다.

## 트러블슈팅

- **전사 실패**: `curl -s http://127.0.0.1:18765/health` — 서버 살아있는지. `server/server.log` 확인.
- **녹음 안 됨**: `ffmpeg -list_devices true -f dshow -i dummy`로 마이크 잡히는지. 장치 캐시 파일 삭제 후 재시도.
- **한글이 이상하게 들어감**: 대상 앱이 SendText 유니코드를 못 받는 경우 — 클립보드에 있으니 Ctrl+V.
- **느림**: 기본 모델 small/CPU. GPU 있으면 `run_server.sh --model medium --device cuda --compute float16`.

## 라이선스

MIT
