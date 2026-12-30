import { relationalStore } from '@kit.ArkData';

export class AssistantSchemaV2 {
  static async apply(store: relationalStore.RdbStore): Promise<void> {
    let stage = '读取助手字段';
    try {
      // Inspect committed metadata through an ordinary SELECT result set.
      const columns = await store.querySql("SELECT name FROM pragma_table_info('accountTable')");
      let hasNote = false;
      let hasSource = false;
      try {
        if (columns.goToFirstRow()) do {
          const name = columns.getString(columns.getColumnIndex('name'));
          if (name === 'note') hasNote = true;
          if (name === 'source') hasSource = true;
        } while (columns.goToNextRow());
      } finally { columns.close(); }
      if (!hasNote) { stage = '添加备注字段'; await store.executeSql("ALTER TABLE accountTable ADD COLUMN note TEXT NOT NULL DEFAULT ''"); }
      if (!hasSource) { stage = '添加来源字段'; await store.executeSql("ALTER TABLE accountTable ADD COLUMN source TEXT NOT NULL DEFAULT 'manual'"); }
      stage = '更新周期来源';
      await store.executeSql("UPDATE accountTable SET source = 'recurring' WHERE source = 'manual' AND id IN " +
        "(SELECT account_id FROM recurring_bills WHERE status = 'confirmed')");
      stage = '创建助手批次表';
      await store.executeSql('CREATE TABLE IF NOT EXISTS assistant_batches (id TEXT PRIMARY KEY, payload TEXT NOT NULL, account_ids TEXT NOT NULL)');
      stage = '创建助手状态表';
      await store.executeSql('CREATE TABLE IF NOT EXISTS assistant_state (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
    } catch (error) { throw new Error(`${stage}：${(error as Error).message}`); }
  }
}
