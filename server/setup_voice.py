"""Run with server/.venv Python once, before an offline classroom demonstration."""
from pathlib import Path
from faster_whisper.utils import download_model

if __name__ == '__main__':
    target = Path(__file__).with_name('models') / 'faster-whisper-small'
    download_model('small', output_dir=str(target))
    print('Local Mandarin model ready. Start the server with server/.venv Python.')
