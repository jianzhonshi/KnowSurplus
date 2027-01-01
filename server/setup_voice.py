"""Run with server/.venv Python once, before an offline classroom demonstration."""
from pathlib import Path
import argparse
from faster_whisper.utils import download_model

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--model', choices=['base', 'small'], default='base')
    args = parser.parse_args()
    target = Path(__file__).with_name('models') / ('faster-whisper-' + args.model)
    download_model(args.model, output_dir=str(target))
    print('Local Mandarin model ready. Start the server with server/.venv Python.')
