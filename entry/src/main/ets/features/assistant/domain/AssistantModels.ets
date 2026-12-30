import { BUILTIN_CATEGORIES, Category } from '../../../common/categories/Categories';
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
export const ASSISTANT_CATEGORIES: AssistantCategory[] = BUILTIN_CATEGORIES.map((item: Category): AssistantCategory => ({ key: item.key, label: item.label, accountType: item.accountType }));

export interface AssistantEntryRepository { insert(entries: AccountData[]): Promise<number[]>; }
