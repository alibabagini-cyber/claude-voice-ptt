# claude-voice-ptt Windows 설치 (관리자 불필요, winget 사용)
# 사용: PowerShell에서  .\install.ps1
$ErrorActionPreference = "Stop"

Write-Host "== claude-voice-ptt Windows 설치 =="

# 1) AutoHotkey v2
if (-not (Get-Command autohotkey -ErrorAction SilentlyContinue) -and
    -not (Test-Path "$env:ProgramFiles\AutoHotkey\v2\AutoHotkey64.exe")) {
    Write-Host "[1/3] AutoHotkey v2 설치..."
    winget install -e --id AutoHotkey.AutoHotkey --accept-source-agreements --accept-package-agreements
} else { Write-Host "[1/3] AutoHotkey OK" }

# 2) ffmpeg (마이크 녹음용)
if (-not (Get-Command ffmpeg -ErrorAction SilentlyContinue)) {
    Write-Host "[2/3] ffmpeg 설치..."
    winget install -e --id Gyan.FFmpeg --accept-source-agreements --accept-package-agreements
    Write-Host "  ※ 새 터미널부터 PATH 반영됩니다."
} else { Write-Host "[2/3] ffmpeg OK" }

# 3) 시작 프로그램 등록 (로그인 시 자동 실행)
$startup = [Environment]::GetFolderPath("Startup")
$ahk = Join-Path $PSScriptRoot "ptt.ahk"
$lnk = Join-Path $startup "claude-voice-ptt.lnk"
$ws = New-Object -ComObject WScript.Shell
$sc = $ws.CreateShortcut($lnk)
$sc.TargetPath = $ahk
$sc.Save()
Write-Host "[3/3] 시작 프로그램 등록: $lnk"

# 4) 전사 서버 연결 확인
try {
    $h = Invoke-RestMethod "http://127.0.0.1:18765/health" -TimeoutSec 3
    Write-Host "서버 연결 OK (model=$($h.model))"
} catch {
    Write-Host "⚠ 전사 서버(127.0.0.1:18765)에 연결 안 됨 — 서버 쪽 install.sh / run_server.sh 먼저 실행하세요."
}

Write-Host ""
Write-Host "완료. ptt.ahk를 더블클릭(또는 재로그인)하면 트레이에 뜹니다. F9 꾹 누르고 말하세요."
