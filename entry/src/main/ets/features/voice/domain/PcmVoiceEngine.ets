import { PcmRecorder, VoiceEngine, VoiceListener, VoiceTranscriber } from './VoicePorts';

// Audio remains in memory. Cancellation never sends the recorded content.
export class PcmVoiceEngine implements VoiceEngine {
  private recorder: PcmRecorder;
  private transcriber: VoiceTranscriber;
  private listener: VoiceListener;
  private chunks: Uint8Array[] = [];
  private bytes: number = 0;
  private id: string = '';
  private closed: boolean = false;
  private finishing: boolean = false;
  private starting?: Promise<void>;
  private releasing?: Promise<void>;

  constructor(recorder: PcmRecorder, transcriber: VoiceTranscriber, listener: VoiceListener) {
    this.recorder = recorder;
    this.transcriber = transcriber;
    this.listener = listener;
  }

  start(id: string): void {
    if (this.closed || this.starting) return;
    this.id = id;
    this.starting = this.recorder.start((data: ArrayBuffer) => this.receive(data));
    this.starting.then(() => {
      if (!this.closed) this.listener.onStart(id);
    }).catch(() => this.fail('录音启动失败，请检查麦克风权限及模拟器音频输入。'));
  }

  finish(id: string): void {
    if (id !== this.id || this.closed || this.finishing) return;
    this.finishing = true;
    this.send().catch((error: Error) => this.fail(error.message || '本地转写失败，请检查电脑服务。'));
  }

  cancel(id: string): void {
    if (this.closed) return;
    this.closed = true;
    this.transcriber.cancel();
    this.dispose();
  }

  shutdown(): void { this.cancel(this.id); }

  private receive(data: ArrayBuffer): void {
    if (this.closed || this.finishing || data.byteLength % 2 !== 0) return;
    const available = Math.min(data.byteLength, 1760000 - this.bytes);
    if (available <= 0) return;
    const chunk = new Uint8Array(available);
    chunk.set(new Uint8Array(data, 0, available));
    this.chunks.push(chunk);
    this.bytes += available;
    const samples = new DataView(data);
    let peak = 0;
    for (let offset = 0; offset < available; offset += 2) peak = Math.max(peak, Math.abs(samples.getInt16(offset, true)));
    this.listener.onProgress?.(this.id, this.bytes / 32000, Math.round(peak * 100 / 32768));
  }

  private async send(): Promise<void> {
    if (this.starting) await this.starting;
    if (this.closed) return;
    await this.recorder.stop();
    if (this.closed) return;
    if (this.bytes < 16000) throw new Error('录音不足半秒或未收到音频，请检查电脑麦克风后重试。');
    const pcm = new Uint8Array(this.bytes);
    let offset = 0;
    this.chunks.forEach((chunk: Uint8Array) => { pcm.set(chunk, offset); offset += chunk.length; });
    await this.dispose(); // Release microphone before any network or CPU work.
    if (this.closed) return;
    const text = await this.transcriber.transcribe(pcm.buffer as ArrayBuffer);
    if (this.closed) return;
    if (text.trim() !== '') this.listener.onResult(this.id, text, true);
    if (!this.closed) this.listener.onComplete(this.id);
  }

  private fail(message: string): void {
    if (this.closed) return;
    this.listener.onError(this.id, -1, message);
    this.cancel(this.id);
  }

  private dispose(): Promise<void> {
    if (!this.releasing) this.releasing = this.release();
    return this.releasing;
  }

  private async release(): Promise<void> {
    try { if (this.starting) await this.starting; } catch (error) {}
    try { await this.recorder.stop(); } catch (error) {}
    try { await this.recorder.release(); } catch (error) {}
    this.chunks = [];
    this.bytes = 0;
  }
}
