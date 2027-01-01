import { http } from '@kit.NetworkKit';
import { AssistantConnection } from '../../assistant/domain/AssistantModels';
import { AssistantValidation } from '../../assistant/domain/AssistantValidation';

interface ServiceHealth {
  status: string;
  configured: boolean;
  speech?: SpeechHealth;
}
interface SpeechHealth { configured: boolean; warming?: boolean; }

@Observed
export class VoiceServiceCheck {
  busy: boolean = false;
  message: string = '';
  async check(connection: AssistantConnection): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    this.message = '正在检测设备到服务的连接…';
    const request = http.createHttp();
    try {
      const address = AssistantValidation.connection(connection).serverUrl;
      let response: http.HttpResponse;
      try {
        response = await request.request(address + '/health', {
          method: http.RequestMethod.GET, usingCache: false, connectTimeout: 4000, readTimeout: 4000,
          expectDataType: http.HttpDataType.STRING });
      } catch (error) {
        throw new Error(address.startsWith('http:') ?
          '设备连不到电脑服务。请连接 USB 调试或模拟器，运行带 HDC 路径的 start_voice.ps1；127.0.0.1 需要 8765 反向转发。' :
          '无法访问已配置的 HTTPS 服务，请检查服务地址及设备网络。');
      }
      if (response.responseCode !== 200 || typeof response.result !== 'string' || response.result.length > 16384) {
        throw new Error('健康检查失败，请核对服务地址是否为本项目服务');
      }
      const health = JSON.parse(response.result as string) as ServiceHealth;
      if (health.status !== 'ok') throw new Error('服务尚未就绪');
      if (!health.speech?.configured) throw new Error('服务已连接，但本地语音模型未配置，请运行 server 的语音初始化脚本');
      if (health.speech.warming) { this.message = '连接正常，语音模型正在预热，稍后即可录音。'; return; }
      this.message = health.configured ? '连接正常，语音模型已就绪。可长按录音；访问令牌将在实际请求时验证。' :
        '语音服务可用，但 DeepSeek 密钥未配置，暂时不能提取账目。';
    } catch (error) { this.message = (error as Error).message || '连接检测失败'; }
    finally { request.destroy(); this.busy = false; }
  }
}
