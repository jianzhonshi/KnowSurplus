export interface VoiceListener {
  onStart: (sessionId: string) => void;
  onResult: (sessionId: string, text: string, isFinal: boolean) => void;
  onComplete: (sessionId: string) => void;
  onError: (sessionId: string, code: number, message?: string) => void;
  onProgress?: (sessionId: string, seconds: number, level: number) => void;
}

export interface VoiceEngine {
  start(sessionId: string): void;
  finish(sessionId: string): void;
  cancel(sessionId: string): void;
  shutdown(): void;
}

export interface VoicePlatform {
  supported(): boolean;
  unavailableReason(): string;
  resultTimeout(): number;
  authorize(): Promise<boolean>;
  create(listener: VoiceListener): Promise<VoiceEngine>;
}

export interface VoiceClock {
  after(milliseconds: number, callback: () => void): number;
  clear(id: number): void;
}

export interface VoiceCancellation {
  cancel(message?: string): void;
}

export interface PcmRecorder {
  start(onData: (buffer: ArrayBuffer) => void): Promise<void>;
  stop(): Promise<void>;
  release(): Promise<void>;
}

export interface VoiceTranscriber {
  transcribe(pcm: ArrayBuffer): Promise<string>;
  cancel(): void;
}
