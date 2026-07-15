#Requires AutoHotkey v2.0
; =====================================================================
; claude-voice-ptt — 푸시투톡 한국어 음성 입력 (Windows)
;
; F9를 꾹 누르고 말하고, 떼면: 녹음 → 로컬 전사 서버 → 포커스된 창에 타이핑.
; 세션(창)이 여러 개면 "지금 포커스된 창"이 타깃 — 키보드와 동일한 원칙.
;
; 안전 가드:
;  - 녹음 시작 시의 창과 주입 시점의 창이 다르면 타이핑하지 않고
;    클립보드에 넣고 알림 (녹음 중 Alt+Tab 오발사 방지)
;  - STRICT_APPS=true면 허용 앱 목록 밖의 창에는 타이핑하지 않음
;  - 전사 결과는 항상 클립보드에도 복사됨 (Ctrl+V로 언제든 재사용)
; =====================================================================

; ---------- 설정 ----------
HOTKEY_NAME := "F9"                       ; 푸시투톡 키
SERVER := "http://127.0.0.1:18765"        ; 전사 서버 (WSL/로컬)
AUTO_ENTER := false                       ; true면 타이핑 후 Enter까지
STRICT_APPS := true                       ; 허용 앱에만 타이핑 (그 외 클립보드)
ALLOW_APPS := "WindowsTerminal.exe,wt.exe,cmd.exe,powershell.exe,pwsh.exe,conhost.exe,Code.exe,Claude.exe,chrome.exe,msedge.exe,firefox.exe"
MAX_RECORD_SEC := 120                     ; 녹음 최대 길이 (자동 종료)
FFMPEG := "ffmpeg.exe"                    ; PATH에 있으면 그대로, 아니면 절대경로

; ---------- 내부 상태 ----------
RecPid := 0
RecFile := A_Temp "\ptt_rec.pcm"
TargetWin := 0
DevCache := A_AppData "\claude-voice-ptt-device.txt"

Hotkey HOTKEY_NAME, StartRec
Hotkey HOTKEY_NAME " Up", StopRec
TrayTip "claude-voice-ptt", "준비됨 — " HOTKEY_NAME " 꾹 누르고 말하세요", 1

; ---------- 마이크 장치 감지 (첫 실행 시 1회, 캐시) ----------
GetAudioDevice() {
    global DevCache, FFMPEG
    if FileExist(DevCache)
        return Trim(FileRead(DevCache, "UTF-8"), " `t`r`n")
    tmp := A_Temp "\ptt_devices.txt"
    RunWait A_ComSpec ' /c "' FFMPEG ' -hide_banner -list_devices true -f dshow -i dummy 2> "' tmp '""', , "Hide"
    dev := ""
    for line in StrSplit(FileRead(tmp, "UTF-8"), "`n") {
        if InStr(line, "(audio)") {
            if RegExMatch(line, '"([^"]+)"', &m) {
                dev := m[1]
                break
            }
        }
    }
    if (dev = "") {
        MsgBox "마이크 장치를 못 찾았습니다. ffmpeg 설치와 마이크 연결을 확인하세요.", "claude-voice-ptt", 48
        Exit
    }
    FileAppend dev, DevCache, "UTF-8"
    return dev
}

; ---------- 녹음 시작 ----------
StartRec(*) {
    global RecPid, RecFile, TargetWin
    if RecPid
        return  ; 키 리핏 무시
    TargetWin := WinExist("A")  ; 녹음 시작 시점의 창 기억
    try FileDelete RecFile
    dev := GetAudioDevice()
    ; raw PCM s16le 16k mono — 강제 종료해도 파일이 깨지지 않는 포맷
    cmd := FFMPEG ' -hide_banner -loglevel error -f dshow -i audio="' dev '"'
        . ' -ac 1 -ar 16000 -f s16le -y "' RecFile '"'
    Run A_ComSpec ' /c "' cmd '"', , "Hide", &RecPid
    ToolTip "🎙 녹음 중… (" HOTKEY_NAME " 떼면 전송)"
    SetTimer AutoStop, -MAX_RECORD_SEC * 1000
}

AutoStop() {
    global RecPid
    if RecPid
        StopRec()
}

; ---------- 녹음 종료 → 전사 → 주입 ----------
StopRec(*) {
    global RecPid, RecFile, TargetWin
    if !RecPid
        return
    SetTimer AutoStop, 0
    pid := RecPid
    RecPid := 0
    ; ffmpeg 트리(cmd 자식 포함) 종료 — raw PCM이라 하드킬 안전
    RunWait A_ComSpec ' /c taskkill /pid ' pid ' /t /f >nul 2>&1', , "Hide"
    Sleep 150
    if !FileExist(RecFile) || FileGetSize(RecFile) < 8000 {  ; ~0.25초 미만
        ToolTip "🎙 너무 짧음 — 다시"
        SetTimer () => ToolTip(), -1200
        return
    }
    ToolTip "⏳ 전사 중…"
    resp := A_Temp "\ptt_resp.txt"
    try FileDelete resp
    ; Windows 내장 curl 사용
    RunWait A_ComSpec ' /c curl -s --max-time 90 --data-binary "@' RecFile '"'
        . ' -H "Content-Type: application/octet-stream"'
        . ' -o "' resp '" ' SERVER '/transcribe', , "Hide"
    text := FileExist(resp) ? Trim(FileRead(resp, "UTF-8"), " `t`r`n") : ""
    if (text = "" || InStr(text, "transcribe error")) {
        ToolTip "❌ 전사 실패 — 서버 확인 (" SERVER "/health)"
        SetTimer () => ToolTip(), -2500
        return
    }
    A_Clipboard := text  ; 항상 클립보드에도 (재사용/폴백)
    Inject(text)
}

; ---------- 주입 (멀티세션 가드 포함) ----------
Inject(text) {
    global TargetWin, AUTO_ENTER, STRICT_APPS, ALLOW_APPS
    cur := WinExist("A")
    ; 가드 1: 녹음 중 창이 바뀌었으면 타이핑하지 않음 (오발사 방지)
    if (cur != TargetWin) {
        ToolTip "📋 창이 바뀌어서 클립보드에만 복사됨 — 원하는 세션에서 Ctrl+V"
        SetTimer () => ToolTip(), -3000
        return
    }
    ; 가드 2: 허용 앱 검사
    if STRICT_APPS {
        proc := WinGetProcessName("A")
        if !InStr("," ALLOW_APPS ",", "," proc ",") {
            ToolTip "📋 [" proc "]에는 타이핑 안 함 — 클립보드에 복사됨"
            SetTimer () => ToolTip(), -3000
            return
        }
    }
    ToolTip "⌨ 입력 중…"
    SendText text
    if AUTO_ENTER
        Send "{Enter}"
    ToolTip "✅ " SubStr(text, 1, 40)
    SetTimer () => ToolTip(), -1500
}
