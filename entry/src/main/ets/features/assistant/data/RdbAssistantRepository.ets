import { relationalStore } from '@kit.ArkData';
import { DatabaseConnection } from '../../../common/database/DatabaseConnection';
import { AssistantConnection, AssistantRepository, AssistantSession } from '../domain/AssistantModels';
import { AssistantValidation } from '../domain/AssistantValidation';
import { AnalysisSettings } from '../../analysis/domain/AnalysisModels';

export class RdbAssistantRepository implements AssistantRepository, AnalysisSettings {
  private database: DatabaseConnection;
  constructor(database: DatabaseConnection) { this.database = database; }

  private readState(key: string): Promise<string> {
    return this.database.run(async (store: relationalStore.RdbStore): Promise<string> => {
      const rows = await store.querySql('SELECT value FROM assistant_state WHERE key = ?', [key]);
      try { return rows.goToFirstRow() ? rows.getString(0) : ''; }
      finally { rows.close(); }
    });
  }

  private writeState(key: string, value: string): Promise<void> {
    return this.database.run(async (store: relationalStore.RdbStore): Promise<void> => {
      await store.executeSql('INSERT OR REPLACE INTO assistant_state(key, value) VALUES (?, ?)', [key, value]);
    });
  }

  async loadConnection(): Promise<AssistantConnection> {
    const text = await this.readState('connection');
    if (text === '') return { serverUrl: 'http://127.0.0.1:8765', accessToken: '' };
    return AssistantValidation.connection(JSON.parse(text) as AssistantConnection);
  }
  saveConnection(connection: AssistantConnection): Promise<void> {
    return this.writeState('connection', JSON.stringify(AssistantValidation.connection(connection)));
  }
  async loadDraft(): Promise<AssistantSession | undefined> {
    const text = await this.readState('draft');
    if (text === '') return undefined;
    const session = JSON.parse(text) as AssistantSession;
    AssistantValidation.checkSession(session);
    return session;
  }
  saveDraft(session: AssistantSession): Promise<void> {
    AssistantValidation.checkSession(session);
    return this.writeState('draft', JSON.stringify(session));
  }
  discardDraft(): Promise<void> { return this.writeState('draft', ''); }

  savedIds(batchId: string): Promise<number[]> {
    return this.database.run(async (store: relationalStore.RdbStore): Promise<number[]> => {
      const rows = await store.querySql('SELECT account_ids FROM assistant_batches WHERE id = ?', [batchId]);
      try { return rows.goToFirstRow() ? JSON.parse(rows.getString(0)) as number[] : []; }
      finally { rows.close(); }
    });
  }

  importEntries(session: AssistantSession): Promise<number[]> {
    const entries = AssistantValidation.entries(session);
    const payload = JSON.stringify(entries);
    return this.database.transaction(async (store: relationalStore.RdbStore): Promise<number[]> => {
      const previous = await store.querySql('SELECT payload, account_ids FROM assistant_batches WHERE id = ?', [session.batchId]);
      try {
        if (previous.goToFirstRow()) {
          if (previous.getString(0) !== payload) throw new Error('该批次已入账，请重新解析后再新增');
          return JSON.parse(previous.getString(1)) as number[];
        }
      } finally { previous.close(); }
      const ids: number[] = [];
      for (const entry of entries) {
        const id = await store.insert('accountTable', { accountType: entry.accountType, typeText: entry.typeText,
          amount_minor: entry.amountMinor, time: entry.time, note: entry.note ?? '', source: 'assistant' });
        if (id <= 0) throw new Error('入账失败，未保存本批次，请重试');
        ids.push(id);
      }
      await store.insert('assistant_batches', { id: session.batchId, payload: payload, account_ids: JSON.stringify(ids) });
      return ids;
    });
  }
}
