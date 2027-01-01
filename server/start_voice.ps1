param([string]$HdcPath = '')
$ErrorActionPreference = 'Stop'
$voicePython = Join-Path $PSScriptRoot '.venv/Scripts/python.exe'
if (!(Test-Path -LiteralPath $voicePython)) {
  throw 'Initialize server/.venv and requirements-voice.txt first. See server/README.md.'
}
Push-Location (Split-Path $PSScriptRoot -Parent)
try {
  if ($HdcPath -eq '' -and $env:DEVECO_SDK_HOME) {
    $candidate = Join-Path $env:DEVECO_SDK_HOME 'default/openharmony/toolchains/hdc.exe'
    if (Test-Path -LiteralPath $candidate) { $HdcPath = $candidate }
  }
  if ($HdcPath -eq '') {
    $hdcCommand = Get-Command hdc -ErrorAction SilentlyContinue
    if ($hdcCommand) { $HdcPath = $hdcCommand.Source }
  }
  if ($HdcPath -ne '' -and (Test-Path -LiteralPath $HdcPath)) {
    & $voicePython -m server.app --host 127.0.0.1 --port 8765 --hdc-path $HdcPath
  } else {
    Write-Warning 'HDC not found. Pass -HdcPath or configure DEVECO_SDK_HOME for automatic port forwarding.'
    & $voicePython -m server.app --host 127.0.0.1 --port 8765
  }
} finally {
  Pop-Location
}
