"""Local-only Mandarin transcription. Raw audio is never persisted or sent to DeepSeek."""
import array
import os
from pathlib import Path
import sys
import threading
from server.errors import ServiceError

MAX_AUDIO_BYTES = 16000 * 2 * 55


def validate_pcm(data):
    if not 16000 <= len(data) <= MAX_AUDIO_BYTES or len(data) % 2:
        raise ServiceError(400, 'INVALID_AUDIO', '请录制 0.5 至 55 秒语音（16kHz、单声道、16bit PCM）')
    samples = array.array('h', data)
    if sys.byteorder != 'little': samples.byteswap()
    return max(abs(value) for value in samples) >= 50


class LocalTranscriber:
    def __init__(self, model_path=None):
        self.path = Path(model_path or os.getenv('KNOWSURPLUS_ASR_MODEL') or Path(__file__).with_name('models') / 'faster-whisper-small')
        self.model = None
        self.lock = threading.Lock()

    def status(self):
        return dict(provider='faster-whisper-local', configured=(self.path / 'model.bin').is_file(), loaded=self.model is not None)

    def transcribe(self, data):
        audible = validate_pcm(data)
        if not self.lock.acquire(blocking=False):
            raise ServiceError(429, 'VOICE_BUSY', '电脑正在识别上一段语音，请稍后重试')
        try:
            if not self.status()['configured']:
                raise ServiceError(503, 'VOICE_NOT_CONFIGURED', '本地语音模型尚未下载，请运行 server 的语音初始化脚本')
            try:
                import numpy as np
                from faster_whisper import WhisperModel
            except ImportError:
                raise ServiceError(503, 'VOICE_DEPENDENCY_MISSING', '请使用 server/.venv 启动服务，并安装 requirements-voice.txt') from None
            if not audible: return ''
            if self.model is None:
                self.model = WhisperModel(str(self.path), device='cpu', compute_type='int8',
                                          cpu_threads=min(4, os.cpu_count() or 1), local_files_only=True)
            waveform = np.frombuffer(data, dtype='<i2').astype(np.float32) / 32768.0
            segments, _ = self.model.transcribe(waveform, language='zh', beam_size=3, vad_filter=True,
                                                condition_on_previous_text=False)
            text = ''.join(segment.text for segment in segments
                           if segment.no_speech_prob < 0.6 and segment.avg_logprob > -1.0).strip()
            if len(text) > 2000:
                raise ServiceError(422, 'VOICE_TEXT_TOO_LONG', '识别文字超过 2000 字，请分段录入')
            return text
        except ServiceError:
            raise
        except Exception:
            raise ServiceError(503, 'VOICE_FAILED', '本地语音识别失败，请检查模型文件和本地识别依赖') from None
        finally:
            self.lock.release()
