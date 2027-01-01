import { VoiceClock, VoiceEngine, VoiceListener, VoicePlatform, VoiceCancellation } from '../domain/VoicePorts';
import { VoiceLifecycle } from '../VoiceLifecycle';

@Observed
export class VoiceViewModel implements VoiceCancellation {
  phase: string = 'idle';
  transcript: string = '';
  message: string = '';
  recordedSeconds: number = 0;
  inputLevel: number = 0;
  private platform: VoicePlatform;
  private clock: VoiceClock;
  private engine?: VoiceEngine;
  private revision: number = 0;
  private sessionId: string = '';
  private timer: number = -1;
  private committed: string = '';
  private lastFinal: string = '';
  private interimSinceFinal: boolean = false;
  private held: boolean = false;
  private successful: boolean = false;
  private settled: Array<(text: string) => void> = [];

  waitForResult(): Promise<string> {
    if (!this.active) return Promise.resolve(this.successful ? this.transcript.trim() : '');
    return new Promise<string>((resolve) => this.settled.push(resolve));
  }

  constructor(platform: VoicePlatform, clock: VoiceClock) {
    this.platform = platform;
    this.clock = clock;
  }

  get active(): boolean { return this.phase !== 'idle'; }
  get unavailableReason(): string { return this.platform.unavailableReason(); }

  async beginHold(): Promise<void> {
    if (this.active || this.held || this.transcript.trim() !== '') return;
    this.held = true;
    await this.start();
  }

  releaseHold(): boolean {
    if (!this.held) return false;
    this.held = false;
    if (this.phase === 'listening') this.finish();
    else if (this.phase === 'permission' || this.phase === 'preparing') {
      this.cancel('录音尚未就绪。首次授权后，请重新长按麦克风再说话。');
    }
    return true;
  }

  cancelHold(): void {
    if (!this.held) return;
    this.held = false;
    this.cancel(this.phase === 'permission' ? '首次授权后，请重新长按麦克风再说话。' : '已取消本次录音。');
  }

  async start(): Promise<void> {
    if (this.active || this.transcript.trim() !== '') return;
    this.message = '';
    this.successful = false;
    this.recordedSeconds = 0;
    this.inputLevel = 0;
    if (!this.platform.supported()) {
      this.message = this.unavailableReason;
      return;
    }
    const revision = ++this.revision;
    const id = `voice_${Date.now()}_${revision}`;
    this.sessionId = id;
    this.committed = '';
    this.lastFinal = '';
    this.interimSinceFinal = false;
    this.phase = 'permission';
    VoiceLifecycle.activate(this);
    try {
      const granted = await this.platform.authorize();
      if (!this.current(revision, id)) return;
      if (!granted) {
        this.fail('未获得麦克风权限。可在系统设置中授权后重试，也可继续文字输入。');
        return;
      }
      this.phase = 'preparing';
      this.deadline(15000, () => this.fail('语音服务启动超时，请重试或使用文字输入。'));
      const listener: VoiceListener = {
        onStart: (sessionId: string) => {
          if (!this.current(revision, sessionId) || this.phase !== 'preparing') return;
          this.phase = 'listening';
          this.message = '正在录音，松手后识别，最多 55 秒。';
          this.deadline(55000, () => this.finish());
        },
        onResult: (sessionId: string, text: string, isFinal: boolean) => {
          if (!this.current(revision, sessionId)) return;
          const value = text.trim();
          if (value === '') return;
          if (isFinal) {
            if (value !== this.lastFinal || this.interimSinceFinal) this.committed += value;
            this.lastFinal = value;
            this.interimSinceFinal = false;
            this.transcript = this.committed;
          } else {
            this.interimSinceFinal = true;
            this.transcript = this.committed + value;
          }
          if (this.transcript.length > 2000) {
            this.transcript = this.transcript.substring(0, 2000);
            this.fail('识别文字超过 2000 字，已停止并仅保留前 2000 字，请核对。');
          }
        },
        onComplete: (sessionId: string) => {
          if (!this.current(revision, sessionId)) return;
          this.successful = true;
          this.message = this.transcript.trim() === '' ? '没有识别到文字，请重新按住麦克风说话。' : '语音识别完成。';
          this.close();
        },
        onError: (sessionId: string, code: number, message?: string) => {
          if (this.current(revision, sessionId)) this.fail(message ?? `语音识别失败（${code}）。请核对已有文字，或清除后重试。`);
        },
        onProgress: (sessionId: string, seconds: number, level: number) => {
          if (!this.current(revision, sessionId)) return;
          this.recordedSeconds = Math.round(seconds * 10) / 10;
          this.inputLevel = level;
        }
      };
      const engine = await this.platform.create(listener);
      if (!this.current(revision, id)) { this.shutdown(engine); return; }
      this.engine = engine;
      engine.start(id);
    } catch (error) {
      if (this.current(revision, id)) this.fail('无法启动系统语音识别，请检查权限、系统语音服务后重试，或使用文字输入。');
    }
  }

  finish(): void {
    if (this.phase !== 'listening' || !this.engine) return;
    this.phase = 'finishing';
    this.message = '录音结束，正在转写。电脑首次加载模型可能需要一些时间…';
    this.deadline(this.platform.resultTimeout(), () => this.fail('等待识别结果超时，已停止录音。请核对已有文字。'));
    try { this.engine.finish(this.sessionId); }
    catch (error) { this.fail('结束识别失败，已停止录音。请核对已有文字。'); }
  }

  cancel(message: string = '已取消本次语音录入。'): void {
    this.held = false;
    if (!this.active) return;
    this.transcript = '';
    this.close();
    this.message = message;
  }

  discard(): void {
    if (this.active) return;
    this.transcript = '';
    this.message = '';
  }

  edit(value: string): void { if (!this.active) this.transcript = value.substring(0, 2000); }

  appendTo(existing: string): string {
    if (this.active || this.transcript.trim() === '') return existing;
    const result = existing.trim() === '' ? this.transcript.trim() : `${existing}\n${this.transcript.trim()}`;
    if (result.length > 2000) {
      this.message = '合并后超过 2000 字，请先缩短输入；识别文字已保留。';
      return existing;
    }
    this.discard();
    this.message = '已加入输入框，核对后点击解析；确认卡片后才入账。';
    return result;
  }

  private current(revision: number, id: string): boolean {
    return this.active && this.revision === revision && this.sessionId === id;
  }

  private deadline(milliseconds: number, callback: () => void): void {
    if (this.timer !== -1) this.clock.clear(this.timer);
    const revision = this.revision;
    this.timer = this.clock.after(milliseconds, () => { if (revision === this.revision && this.active) callback(); });
  }

  private fail(message: string): void { this.message = message; this.close(); }

  private close(): void {
    const engine = this.engine;
    const id = this.sessionId;
    ++this.revision; // Invalidate callbacks before releasing native resources.
    this.phase = 'idle';
    this.engine = undefined;
    if (this.timer !== -1) this.clock.clear(this.timer);
    this.timer = -1;
    VoiceLifecycle.release(this);
    if (engine) {
      try { engine.cancel(id); } catch (error) { /* May already be complete. */ }
      this.shutdown(engine);
    }
    const waiting = this.settled;
    this.settled = [];
    waiting.forEach((resolve: (text: string) => void) => resolve(this.successful ? this.transcript.trim() : ''));
  }

  private shutdown(engine: VoiceEngine): void {
    try { engine.shutdown(); } catch (error) { /* Already released by the system. */ }
  }
}
