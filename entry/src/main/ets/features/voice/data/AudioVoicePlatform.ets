import { audio } from '@kit.AudioKit';
import { PcmRecorder, VoiceEngine, VoiceListener, VoicePlatform } from '../domain/VoicePorts';
import { PcmVoiceEngine } from '../domain/PcmVoiceEngine';
import { MicrophoneAccess } from './MicrophoneAccess';
import { LocalVoiceGateway } from './LocalVoiceGateway';
import { AnalysisSettings } from '../../analysis/domain/AnalysisModels';

class AudioKitRecorder implements PcmRecorder {
  private capturer: audio.AudioCapturer;
  private stopped: boolean = false;
  private released: boolean = false;
  constructor(capturer: audio.AudioCapturer) { this.capturer = capturer; }
  async start(onData: (buffer: ArrayBuffer) => void): Promise<void> {
    this.capturer.on('readData', onData);
    await this.capturer.start();
  }
  async stop(): Promise<void> {
    if (this.stopped || this.released) return;
    this.stopped = true;
    this.capturer.off('readData');
    if (this.capturer.state === audio.AudioState.STATE_RUNNING) await this.capturer.stop();
  }
  async release(): Promise<void> {
    if (this.released) return;
    this.released = true;
    await this.capturer.release();
  }
}

export class AudioVoicePlatform implements VoicePlatform {
  private settings: AnalysisSettings;
  constructor(settings: AnalysisSettings) { this.settings = settings; }
  supported(): boolean { return this.unavailableReason() === ''; }
  unavailableReason(): string {
    return canIUse('SystemCapability.Multimedia.Audio.Capturer') ? '' : '此设备不支持麦克风录音，请继续文字输入。';
  }
  resultTimeout(): number { return 125000; }
  authorize(): Promise<boolean> { return MicrophoneAccess.authorize(); }
  async create(listener: VoiceListener): Promise<VoiceEngine> {
    const connection = await this.settings.loadConnection();
    const gateway = new LocalVoiceGateway(connection);
    const capturer = await audio.createAudioCapturer({
      streamInfo: { samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_16000, channels: audio.AudioChannel.CHANNEL_1,
        sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE, encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW },
      capturerInfo: { source: audio.SourceType.SOURCE_TYPE_MIC, capturerFlags: 0 }
    });
    return new PcmVoiceEngine(new AudioKitRecorder(capturer), gateway, listener);
  }
}
