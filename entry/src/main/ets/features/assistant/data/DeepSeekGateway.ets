import { http } from '@kit.NetworkKit';
import { AssistantConnection, AssistantParser, AssistantSession } from '../domain/AssistantModels';
import { AssistantValidation } from '../domain/AssistantValidation';

interface ErrorResponse { error?: ServiceError; }
interface ServiceError { message: string; }

export class DeepSeekGateway implements AssistantParser {
  async parse(text: string, referenceDate: string, batchId: string, connection: AssistantConnection): Promise<AssistantSession> {
    const settings = AssistantValidation.connection(connection);
    const request = http.createHttp();
    try {
      const headers: Record<string, string> = { 'Content-Type': 'application/json' };
      if (settings.accessToken !== '') headers.Authorization = `Bearer ${settings.accessToken}`;
      const response = await request.request(settings.serverUrl + '/v1/ledger/parse', {
        method: http.RequestMethod.POST, header: headers, usingCache: false,
        connectTimeout: 10000, readTimeout: 60000, expectDataType: http.HttpDataType.STRING,
        extraData: JSON.stringify({ text: text, referenceDate: referenceDate, requestId: batchId })
      });
      const body = response.result as string;
      if (typeof body !== 'string' || body.length > 131072) throw new Error('服务响应无效或过大');
      if (response.responseCode !== 200) {
        let message = `服务请求失败（${response.responseCode}）`;
        try {
          const error = JSON.parse(body) as ErrorResponse;
          if (typeof error.error?.message === 'string') message = error.error.message.slice(0, 300);
        } catch (_) {}
        throw new Error(message);
      }
      return AssistantValidation.response(body, batchId, text, referenceDate);
    } catch (error) {
      throw new Error((error as Error).message || '无法连接解析服务，请检查服务地址和网络');
    } finally { request.destroy(); }
  }
}
