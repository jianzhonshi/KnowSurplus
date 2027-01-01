import { http } from '@kit.NetworkKit';
import { AssistantConnection } from '../../assistant/domain/AssistantModels';
import { AssistantValidation } from '../../assistant/domain/AssistantValidation';
import { VoiceTranscriber } from '../domain/VoicePorts';

interface VoiceResponse { schemaVersion: number; mode: string; text: string; }
interface VoiceError { error?: VoiceErrorMessage; }
interface VoiceErrorMessage { message: string; }

export class LocalVoiceGateway implements VoiceTranscriber {
  private connection: AssistantConnection;
  private request?: http.HttpRequest;
  private cancelled: boolean = false;
  constructor(connection: AssistantConnection) { this.connection = AssistantValidation.connection(connection); }
  async transcribe(pcm: ArrayBuffer): Promise<string> {
    if (this.cancelled) throw new Error('本次转写已取消');
    const request = http.createHttp();
    this.request = request;
    try {
      const headers: Record<string, string> = { 'Content-Type': 'audio/pcm' };
      if (this.connection.accessToken !== '') headers.Authorization = `Bearer ${this.connection.accessToken}`;
      let response: http.HttpResponse;
      try {
        response = await request.request(this.connection.serverUrl + '/v1/voice/transcribe', {
          method: http.RequestMethod.POST, header: headers, extraData: pcm, usingCache: false,
          connectTimeout: 10000, readTimeout: 120000, expectDataType: http.HttpDataType.STRING });
      } catch (error) {
        if (this.cancelled) throw new Error('本次转写已取消');
        throw new Error('无法连接电脑语音服务或等待超时。请启动 server/start_voice.ps1，检查服务地址及 HDC 8765 反向端口后重新录音。');
      }
      if (this.cancelled) throw new Error('本次转写已取消');
      const body = response.result as string;
      if (typeof body !== 'string' || body.length > 16384) throw new Error('语音服务响应格式无效');
      if (response.responseCode !== 200) {
        let message = `本地语音转写失败（${response.responseCode}）`;
        try { const value = JSON.parse(body) as VoiceError; if (typeof value.error?.message === 'string') message = value.error.message.slice(0, 300); } catch (error) {}
        throw new Error(message);
      }
      const value = JSON.parse(body) as VoiceResponse;
      if (value.schemaVersion !== 1 || value.mode !== 'local' || typeof value.text !== 'string' || value.text.length > 2000) {
        throw new Error('语音服务返回的识别文字无效');
      }
      return value.text;
    } finally {
      if (this.request === request) { this.request = undefined; request.destroy(); }
    }
  }
  cancel(): void {
    this.cancelled = true;
    const request = this.request;
    this.request = undefined;
    if (request) request.destroy();
  }
}
