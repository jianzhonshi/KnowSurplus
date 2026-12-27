import { relationalStore } from '@kit.ArkData';

export class AssistantSchemaV2 {
  static async apply(store: relationalStore.RdbStore): Promise<void> {
    const columns = await store.querySql('PRAGMA table_info(accountTable)');
    let hasNote = false;
    let hasSource = false;
    try {
      while (columns.goToNextRow()) {
        const name = columns.getString(columns.getColumnIndex('name'));
        if (name === 'note') hasNote = true;
        if (name === 'source') hasSource = true;
      }
    } finally { columns.close(); }
    if (!hasNote) await store.executeSql("ALTER TABLE accountTable ADD COLUMN note TEXT NOT NULL DEFAULT ''");
    if (!hasSource) await store.executeSql("ALTER TABLE accountTable ADD COLUMN source TEXT NOT NULL DEFAULT 'manual'");
    await store.executeSql("UPDATE accountTable SET source = 'recurring' WHERE source = 'manual' AND id IN " +
      "(SELECT account_id FROM recurring_bills WHERE status = 'confirmed')");
    await store.executeSql('CREATE TABLE IF NOT EXISTS assistant_batches (id TEXT PRIMARY KEY, payload TEXT NOT NULL, account_ids TEXT NOT NULL)');
    await store.executeSql('CREATE TABLE IF NOT EXISTS assistant_state (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
  }
}
