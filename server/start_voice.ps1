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
    $devices = @(& $HdcPath list targets) | Where-Object { $_ -and $_ -notmatch '^\[' }
    foreach ($device in $devices) { & $HdcPath -t $device.Trim() rport tcp:8765 tcp:8765 }
    if ($devices.Count -eq 0) { Write-Warning 'No emulator connected. Start it and run hdc rport tcp:8765 tcp:8765.' }
  } else { Write-Warning 'HDC not found. Pass -HdcPath or configure DEVECO_SDK_HOME for automatic port forwarding.' }
  & $voicePython -m server.app --host 127.0.0.1 --port 8765
} finally {
  Pop-Location
}
