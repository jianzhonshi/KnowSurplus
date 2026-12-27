import AccountData from '../../../viewmodel/AccountData';

export interface AssistantConnection { serverUrl: string; accessToken: string; }
export interface AssistantDraft {
  id: string;
  accountType: number;
  category: string;
  amountText: string;
  date: string;
  note: string;
  selected: boolean;
  issues: string[];
}
export interface AssistantSession {
  batchId: string;
  text: string;
  referenceDate: string;
  mode: string;
  entries: AssistantDraft[];
  warnings: string[];
}
export interface AssistantResponse {
  schemaVersion: number;
  requestId: string;
  mode: string;
  entries: AssistantDraft[];
  warnings: string[];
}
export interface AssistantParser {
  parse(text: string, referenceDate: string, batchId: string, connection: AssistantConnection): Promise<AssistantSession>;
}
export interface AssistantRepository {
  loadConnection(): Promise<AssistantConnection>;
  saveConnection(connection: AssistantConnection): Promise<void>;
  loadDraft(): Promise<AssistantSession | undefined>;
  saveDraft(session: AssistantSession): Promise<void>;
  discardDraft(): Promise<void>;
  savedIds(batchId: string): Promise<number[]>;
  importEntries(session: AssistantSession): Promise<number[]>;
}
export interface AssistantCategory { key: string; label: string; accountType: number; }
export const ASSISTANT_CATEGORIES: AssistantCategory[] = [
  { key: 'foods', label: '餐饮', accountType: 0 }, { key: 'snacks', label: '零食', accountType: 0 },
  { key: 'fuel', label: '加油', accountType: 0 }, { key: 'travel', label: '交通旅行', accountType: 0 },
  { key: 'games', label: '娱乐', accountType: 0 }, { key: 'pets', label: '宠物', accountType: 0 },
  { key: 'income', label: '一般收入', accountType: 1 }, { key: 'invest', label: '投资收益', accountType: 1 }
];

export interface AssistantEntryRepository { insert(entries: AccountData[]): Promise<number[]>; }
