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
        models = Path(__file__).with_name('models')
        default = models / 'faster-whisper-base'
        if not (default / 'model.bin').is_file(): default = models / 'faster-whisper-small'
        self.path = Path(model_path or os.getenv('KNOWSURPLUS_ASR_MODEL') or default)
        self.model = None
        self.converter = None
        self.np = None
        self.warming = False
        self.lock = threading.Lock()

    def status(self):
        return dict(provider='faster-whisper-local', configured=(self.path / 'model.bin').is_file(),
                    loaded=self.model is not None, warming=self.warming,
                    profile=self.path.name.removeprefix('faster-whisper-') if self.path.name in
                    ('faster-whisper-base', 'faster-whisper-small') else 'custom')

    def _prepare(self):
        if self.model is not None and self.converter is not None:
            return
        if not self.status()['configured']:
            raise ServiceError(503, 'VOICE_NOT_CONFIGURED', '本地语音模型尚未下载，请运行 server 的语音初始化脚本')
        try:
            import numpy as np
            from faster_whisper import WhisperModel
            from opencc import OpenCC
        except ImportError:
            raise ServiceError(503, 'VOICE_DEPENDENCY_MISSING', '请使用 server/.venv 启动服务，并安装 requirements-voice.txt（含简繁转换）') from None
        self.np = np
        self.converter = OpenCC('t2s')
        self.model = WhisperModel(str(self.path), device='cpu', compute_type='int8',
                                  cpu_threads=min(4, os.cpu_count() or 1), local_files_only=True)

    def warmup(self):
        with self.lock:
            self.warming = True
            try:
                self._prepare()
                # Synthetic silence initializes inference kernels; no text is exposed.
                segments, _ = self.model.transcribe(self.np.zeros(16000, dtype=self.np.float32),
                    language='zh', beam_size=1, best_of=1, temperature=0,
                    vad_filter=False, max_new_tokens=1, condition_on_previous_text=False)
                list(segments)
            finally:
                self.warming = False

    def start_warmup(self):
        def prepare():
            try:
                self.warmup()
            except Exception:
                pass  # Request-time validation provides actionable errors without leaking internals.
        threading.Thread(target=prepare, name='speech-warmup', daemon=True).start()

    def transcribe(self, data):
        audible = validate_pcm(data)
        if not self.lock.acquire(blocking=False):
            if self.warming:
                raise ServiceError(503, 'VOICE_WARMING', '语音模型正在启动预热，请稍后重试')
            raise ServiceError(429, 'VOICE_BUSY', '电脑正在识别上一段语音，请稍后重试')
        try:
            self._prepare()
            if not audible: return ''
            waveform = self.np.frombuffer(data, dtype='<i2').astype(self.np.float32) / 32768.0
            segments, _ = self.model.transcribe(waveform, language='zh', beam_size=1, best_of=1,
                temperature=0, vad_filter=True, without_timestamps=True, condition_on_previous_text=False,
                initial_prompt='以下是普通话记账语音的简体中文转写。')
            text = ''.join(segment.text for segment in segments
                           if segment.no_speech_prob < 0.6 and segment.avg_logprob > -1.0).strip()
            text = self.converter.convert(text)
            if len(text) > 2000:
                raise ServiceError(422, 'VOICE_TEXT_TOO_LONG', '识别文字超过 2000 字，请分段录入')
            return text
        except ServiceError:
            raise
        except Exception:
            raise ServiceError(503, 'VOICE_FAILED', '本地语音识别失败，请检查模型文件和本地识别依赖') from None
        finally:
            self.lock.release()
