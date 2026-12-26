import { relationalStore } from '@kit.ArkData';
import CommonConstants from '../constants/CommonConstants';

export class DatabaseSchema {
  static async ensure(store: relationalStore.RdbStore): Promise<void> {
    store.beginTransaction();
    try {
      await store.executeSql(CommonConstants.ACCOUNT_TABLE.sqlCreate);
      await store.executeSql(`CREATE TABLE IF NOT EXISTS recurring_plans (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL, amount_minor INTEGER NOT NULL CHECK(amount_minor > 0),
        category TEXT NOT NULL, day_of_month INTEGER NOT NULL CHECK(day_of_month BETWEEN 1 AND 31),
        starts_on TEXT NOT NULL, ends_on TEXT NOT NULL DEFAULT '',
        status TEXT NOT NULL CHECK(status IN ('active','paused','cancelled')),
        next_period TEXT NOT NULL)`);
      await store.executeSql(`CREATE TABLE IF NOT EXISTS recurring_bills (
        id INTEGER PRIMARY KEY AUTOINCREMENT, plan_id INTEGER NOT NULL,
        period TEXT NOT NULL, due_date TEXT NOT NULL, name TEXT NOT NULL,
        amount_minor INTEGER NOT NULL CHECK(amount_minor > 0), category TEXT NOT NULL,
        status TEXT NOT NULL CHECK(status IN ('pending','confirmed','skipped')),
        account_id INTEGER NOT NULL DEFAULT 0,
        UNIQUE(plan_id, period))`);
      await store.executeSql('CREATE INDEX IF NOT EXISTS idx_recurring_bills_status_due ON recurring_bills(status, due_date)');
      await store.executeSql('CREATE INDEX IF NOT EXISTS idx_recurring_bills_account ON recurring_bills(account_id, status)');
      await store.executeSql('CREATE TABLE IF NOT EXISTS forecast_exclusions (account_id INTEGER PRIMARY KEY)');
      store.commit();
    } catch (error) {
      store.rollBack();
      throw new Error((error as Error).message);
    }
  }
}
