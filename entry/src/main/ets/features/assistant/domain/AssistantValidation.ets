import { Categories } from '../../../common/categories/Categories';
import AccountData from '../../../viewmodel/AccountData';
import { Money } from '../../../common/utils/Money';
import { LedgerDate } from '../../ledger/domain/LedgerDate';
import { ASSISTANT_CATEGORIES, AssistantConnection, AssistantDraft, AssistantResponse, AssistantSession } from './AssistantModels';

export class AssistantValidation {
  static connection(connection: AssistantConnection): AssistantConnection {
    const address = connection.serverUrl.trim().replace(/\/+$/, '');
    if (!/^https:\/\/[A-Za-z0-9.-]+(?::\d{1,5})?$/.test(address) &&
      !/^http:\/\/(127\.0\.0\.1|localhost)(?::\d{1,5})?$/.test(address)) {
      throw new Error('服务地址请填写 HTTPS 域名；本机联调可用 http://127.0.0.1:8765');
    }
    if (connection.accessToken.length > 512 || /[\r\n]/.test(connection.accessToken)) throw new Error('服务访问令牌格式无效');
    return { serverUrl: address, accessToken: connection.accessToken.trim() };
  }

  static isDate(text: string): boolean {
    const date = LedgerDate.parse(text);
    return date !== undefined && date.getFullYear() >= 2000 && date.getFullYear() <= 2100 && LedgerDate.storage(date) === text;
  }

  static checkSession(session: AssistantSession): void {
    if (!session || typeof session.batchId !== 'string' || !/^[A-Za-z0-9_-]{8,100}$/.test(session.batchId) ||
      typeof session.text !== 'string' || session.text.length > 2000 || typeof session.referenceDate !== 'string' ||
      !AssistantValidation.isDate(session.referenceDate) || (session.mode !== 'deepseek' && session.mode !== 'test') ||
      !Array.isArray(session.entries) || session.entries.length > 20 || !Array.isArray(session.warnings) || session.warnings.length > 10) {
      throw new Error('待确认账目格式无效，请重新解析');
    }
    const ids: string[] = [];
    session.entries.forEach((entry: AssistantDraft) => {
      if (!entry || typeof entry.id !== 'string' || !/^\d{1,2}$/.test(entry.id) || ids.indexOf(entry.id) >= 0 ||
        !Number.isInteger(entry.accountType) || [-1, 0, 1].indexOf(entry.accountType) < 0 ||
        typeof entry.category !== 'string' || entry.category.length > 30 || typeof entry.amountText !== 'string' || entry.amountText.length > 20 ||
        typeof entry.date !== 'string' || entry.date.length > 20 || typeof entry.note !== 'string' || entry.note.length > 200 ||
        typeof entry.selected !== 'boolean' || !Array.isArray(entry.issues) || entry.issues.length > 10) {
        throw new Error('待确认账目字段无效，请重新解析');
      }
      ids.push(entry.id);
      entry.issues.forEach((issue: string) => { if (typeof issue !== 'string' || issue.length > 200) throw new Error('账目提示无效'); });
    });
    session.warnings.forEach((warning: string) => { if (typeof warning !== 'string' || warning.length > 200) throw new Error('解析提示无效'); });
  }

  static response(text: string, expectedId: string, original: string, reference: string): AssistantSession {
    if (text.length > 131072) throw new Error('解析结果过大，请缩短输入');
    const response = JSON.parse(text) as AssistantResponse;
    if (!response || response.schemaVersion !== 1 || response.requestId !== expectedId) throw new Error('服务返回格式或请求编号不正确');
    const session: AssistantSession = { batchId: expectedId, text: original, referenceDate: reference,
      mode: response.mode, entries: response.entries, warnings: response.warnings };
    AssistantValidation.checkSession(session);
    return session;
  }

  static entries(session: AssistantSession): AccountData[] {
    AssistantValidation.checkSession(session);
    const selected = session.entries.filter((entry: AssistantDraft) => entry.selected);
    if (selected.length === 0) throw new Error('请至少勾选一笔要入账的记录');
    return selected.map((entry: AssistantDraft, index: number): AccountData => {
      if (!Categories.valid(entry.category, entry.accountType)) {
        throw new Error(`第 ${index + 1} 笔：请选择收入／支出和对应分类`);
      }
      if (!AssistantValidation.isDate(entry.date)) throw new Error(`第 ${index + 1} 笔：请选择有效日期`);
      return { id: 0, accountType: entry.accountType, typeText: entry.category,
        amountMinor: Money.parse(entry.amountText), time: entry.date, note: entry.note.trim(), source: 'assistant' };
    });
  }
}
