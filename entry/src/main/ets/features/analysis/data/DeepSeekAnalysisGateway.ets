import { http } from '@kit.NetworkKit';
import { AssistantConnection } from '../../assistant/domain/AssistantModels';
import { AssistantValidation } from '../../assistant/domain/AssistantValidation';
import { AnalysisExplanation, AnalysisFacts, AnalysisGateway, AnalysisItem, AnalysisPlan } from '../domain/AnalysisModels';
import { AnalysisValidation } from '../domain/AnalysisValidation';

interface PlanResponse { schemaVersion: number; requestId: string; mode: string; plan: AnalysisPlan; }
interface ExplanationResponse extends AnalysisExplanation { schemaVersion: number; requestId: string; }
interface ServiceError { error?: ErrorMessage; }
interface ErrorMessage { message: string; }

export class DeepSeekAnalysisGateway implements AnalysisGateway {
  private async post(route: string, payload: string, connection: AssistantConnection): Promise<string> {
    const settings = AssistantValidation.connection(connection);
    const request = http.createHttp();
    try {
      const headers: Record<string, string> = { 'Content-Type': 'application/json' };
      if (settings.accessToken) headers.Authorization = `Bearer ${settings.accessToken}`;
      const response = await request.request(settings.serverUrl + route, { method: http.RequestMethod.POST,
        header: headers, extraData: payload, usingCache: false, connectTimeout: 10000, readTimeout: 60000, expectDataType: http.HttpDataType.STRING });
      const body = response.result as string;
      if (typeof body !== 'string' || body.length > 131072) throw new Error('服务响应格式无效');
      if (response.responseCode !== 200) {
        let message = `分析请求失败（${response.responseCode}）`;
        try { const error = JSON.parse(body) as ServiceError; if (typeof error.error?.message === 'string') message = error.error.message.slice(0, 300); } catch (_) {}
        throw new Error(message);
      }
      return body;
    } finally { request.destroy(); }
  }

  async plan(question: string, reference: string, id: string, connection: AssistantConnection): Promise<AnalysisPlan> {
    const response = JSON.parse(await this.post('/v1/analysis/plan', JSON.stringify({ text: question, referenceDate: reference, requestId: id }), connection)) as PlanResponse;
    if (!response || response.schemaVersion !== 1 || response.requestId !== id) throw new Error('查询规划响应无效');
    AnalysisValidation.plan(response.plan);
    return response.plan;
  }

  async explain(question: string, reference: string, id: string, facts: AnalysisFacts, connection: AssistantConnection): Promise<AnalysisExplanation> {
    const response = JSON.parse(await this.post('/v1/analysis/explain', JSON.stringify({ text: question, referenceDate: reference, requestId: id, facts: facts }), connection)) as ExplanationResponse;
    if (!response || response.schemaVersion !== 1 || response.requestId !== id || ['deepseek', 'test'].indexOf(response.mode) < 0 ||
      !Array.isArray(response.observations) || response.observations.length === 0 || response.observations.length > 4 ||
      !Array.isArray(response.suggestions) || response.suggestions.length > 3) throw new Error('AI 解读响应无效');
    response.observations.concat(response.suggestions).forEach((item: AnalysisItem) => {
      if (!item || typeof item.code !== 'string' || !/^[a-z_]{1,40}$/.test(item.code) || typeof item.text !== 'string' || item.text.length > 600) throw new Error('AI 解读字段无效');
    });
    return response;
  }
}
