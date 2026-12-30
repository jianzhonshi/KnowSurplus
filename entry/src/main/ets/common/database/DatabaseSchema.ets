import { relationalStore } from '@kit.ArkData';
import CommonConstants from '../constants/CommonConstants';
import { LedgerMigrationV1 } from './LedgerMigrationV1';
import { AssistantSchemaV2 } from './AssistantSchemaV2';

export class DatabaseSchema {
  static async ensure(store: relationalStore.RdbStore): Promise<void> {
    let stage = '创建账目表';
    // Native RDB metadata queries can use a separate read connection. Commit
    // idempotent base DDL before inspecting it; each version remains atomic.
    try {
      await store.executeSql(CommonConstants.ACCOUNT_TABLE.sqlCreate);
      stage = '创建周期计划表';
      await store.executeSql(`CREATE TABLE IF NOT EXISTS recurring_plans (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL, amount_minor INTEGER NOT NULL CHECK(amount_minor > 0),
        category TEXT NOT NULL, day_of_month INTEGER NOT NULL CHECK(day_of_month BETWEEN 1 AND 31),
        starts_on TEXT NOT NULL, ends_on TEXT NOT NULL DEFAULT '',
        status TEXT NOT NULL CHECK(status IN ('active','paused','cancelled')),
        next_period TEXT NOT NULL)`);
      stage = '创建周期账单表';
      await store.executeSql(`CREATE TABLE IF NOT EXISTS recurring_bills (
        id INTEGER PRIMARY KEY AUTOINCREMENT, plan_id INTEGER NOT NULL,
        period TEXT NOT NULL, due_date TEXT NOT NULL, name TEXT NOT NULL,
        amount_minor INTEGER NOT NULL CHECK(amount_minor > 0), category TEXT NOT NULL,
        status TEXT NOT NULL CHECK(status IN ('pending','confirmed','skipped')),
        account_id INTEGER NOT NULL DEFAULT 0,
        UNIQUE(plan_id, period))`);
      stage = '创建索引与版本表';
      await store.executeSql('CREATE INDEX IF NOT EXISTS idx_recurring_bills_status_due ON recurring_bills(status, due_date)');
      await store.executeSql('CREATE INDEX IF NOT EXISTS idx_recurring_bills_account ON recurring_bills(account_id, status)');
      await store.executeSql('CREATE TABLE IF NOT EXISTS forecast_exclusions (account_id INTEGER PRIMARY KEY)');
      await store.executeSql('CREATE TABLE IF NOT EXISTS schema_migrations (version INTEGER PRIMARY KEY)');
      stage = '读取数据库版本';
      const versions = await store.querySql('SELECT COALESCE(MAX(version), 0) AS version FROM schema_migrations');
      let version = 0;
      try { if (versions.goToFirstRow()) version = versions.getLong(0); }
      finally { versions.close(); }
      if (version > 2) throw new Error('数据库版本高于当前应用，请使用更新版本');
      if (version < 1) {
        stage = '迁移金额与日期';
        store.beginTransaction();
        try {
          await LedgerMigrationV1.apply(store);
          await store.insert('schema_migrations', { version: 1 });
          store.commit();
        } catch (error) { store.rollBack(); throw error as Error; }
      }
      if (version < 2) {
        stage = '迁移助手字段';
        store.beginTransaction();
        try {
          await AssistantSchemaV2.apply(store);
          await store.insert('schema_migrations', { version: 2 });
          store.commit();
        } catch (error) { store.rollBack(); throw error as Error; }
      }
    } catch (error) {
      throw new Error(`数据库初始化失败（${stage}）：${(error as Error).message}`);
    }
  }
}
