import { VoiceCancellation } from './domain/VoicePorts';

// A single microphone owner. Backgrounding never resumes capture automatically.
export class VoiceLifecycle {
  private static owner?: VoiceCancellation;

  static activate(owner: VoiceCancellation): void {
    if (VoiceLifecycle.owner && VoiceLifecycle.owner !== owner) VoiceLifecycle.stop();
    VoiceLifecycle.owner = owner;
  }

  static release(owner: VoiceCancellation): void {
    if (VoiceLifecycle.owner === owner) VoiceLifecycle.owner = undefined;
  }

  static stop(): void {
    const owner = VoiceLifecycle.owner;
    VoiceLifecycle.owner = undefined;
    if (owner) owner.cancel('已停止语音录入，请重新点击开始。');
  }
}
