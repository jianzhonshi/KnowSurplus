import { abilityAccessCtrl, common } from '@kit.AbilityKit';
import { speechRecognizer } from '@kit.CoreSpeechKit';
import { VoiceClock, VoiceEngine, VoiceListener, VoicePlatform } from '../domain/VoicePorts';

class HarmonyVoiceEngine implements VoiceEngine {
  private engine: speechRecognizer.SpeechRecognitionEngine;
  constructor(engine: speechRecognizer.SpeechRecognitionEngine) { this.engine = engine; }
  start(sessionId: string): void {
    this.engine.startListening({ sessionId: sessionId,
      audioInfo: { audioType: 'pcm', sampleRate: 16000, soundChannel: 1, sampleBit: 16 },
      extraParams: { recognitionMode: 0, vadBegin: 10000, vadEnd: 1500, maxAudioDuration: 55000 } });
  }
  finish(sessionId: string): void { this.engine.finish(sessionId); }
  cancel(sessionId: string): void { this.engine.cancel(sessionId); }
  shutdown(): void { this.engine.shutdown(); }
}

export class HarmonyVoicePlatform implements VoicePlatform {
  private static context?: common.UIAbilityContext;

  static configure(context: common.UIAbilityContext): void { HarmonyVoicePlatform.context = context; }
  supported(): boolean { return canIUse('SystemCapability.AI.SpeechRecognizer'); }

  async authorize(): Promise<boolean> {
    if (!HarmonyVoicePlatform.context) throw new Error('No active ability context');
    const result = await abilityAccessCtrl.createAtManager().requestPermissionsFromUser(
      HarmonyVoicePlatform.context, ['ohos.permission.MICROPHONE']);
    return result.authResults.length === 1 && result.authResults[0] === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
  }

  async create(listener: VoiceListener): Promise<VoiceEngine> {
    const engine = await speechRecognizer.createEngine({ language: 'zh-CN', online: 1,
      extraParams: { locate: 'CN', recognizerMode: 'short' } });
    try {
      engine.setListener({
        onStart: (id: string, message: string) => listener.onStart(id),
        onEvent: (id: string, code: number, message: string) => {},
        onResult: (id: string, result: speechRecognizer.SpeechRecognitionResult) => listener.onResult(id, result.result, result.isFinal),
        onComplete: (id: string, message: string) => listener.onComplete(id),
        onError: (id: string, code: number, message: string) => listener.onError(id, code)
      });
    } catch (error) { engine.shutdown(); throw error as Error; }
    return new HarmonyVoiceEngine(engine);
  }
}

export class SystemVoiceClock implements VoiceClock {
  after(milliseconds: number, callback: () => void): number { return setTimeout(callback, milliseconds); }
  clear(id: number): void { clearTimeout(id); }
}
