$ErrorActionPreference = 'Stop'
$voicePython = Join-Path $PSScriptRoot '.venv/Scripts/python.exe'
if (!(Test-Path -LiteralPath $voicePython)) {
  throw 'Initialize server/.venv and requirements-voice.txt first. See server/README.md.'
}
Push-Location (Split-Path $PSScriptRoot -Parent)
try {
  & $voicePython -m server.app --host 127.0.0.1 --port 8765
} finally {
  Pop-Location
}
