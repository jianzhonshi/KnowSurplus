import { relationalStore } from '@kit.ArkData';
import { DatabaseConnection } from '../../../common/database/DatabaseConnection';
import { ForecastBill, ForecastExpense, ForecastPlan, ForecastRepository, ForecastSource } from '../domain/ForecastModels';
import { ForecastCalendar } from '../domain/ForecastCalendar';

// A read-only snapshot of ledger/plans/bills. Only exclusion preferences are written.
export class RdbForecastRepository implements ForecastRepository {
  private database: DatabaseConnection;

  constructor(database: DatabaseConnection) { this.database = database; }

  read(): Promise<ForecastSource> {
    return this.database.run(async (store: relationalStore.RdbStore): Promise<ForecastSource> => {
      const source: ForecastSource = { expenses: [], plans: [], bills: [], invalidRecords: 0 };
      await this.readExpenses(store, source);
      source.plans = await this.readPlans(store);
      source.bills = await this.readBills(store);
      return source;
    });
  }

  private async readExpenses(store: relationalStore.RdbStore, source: ForecastSource): Promise<void> {
    const rows = await store.querySql(`SELECT a.id, a.amount, a.time, a.typeText,
      EXISTS(SELECT 1 FROM recurring_bills b WHERE b.account_id = a.id AND b.status = 'confirmed') AS is_recurring,
      EXISTS(SELECT 1 FROM forecast_exclusions e WHERE e.account_id = a.id) AS is_excluded
      FROM accountTable a WHERE a.accountType = 0`);
    try {
      while (rows.goToNextRow()) {
        const date = ForecastCalendar.normalizeLedgerDate(rows.getString(rows.getColumnIndex('time')));
        const amount = rows.getDouble(rows.getColumnIndex('amount'));
        const minor = Math.round(amount * 100);
        if (date === '' || !Number.isFinite(minor) || !Number.isSafeInteger(minor) || minor <= 0) {
          source.invalidRecords++;
          continue;
        }
        source.expenses.push({ id: rows.getLong(rows.getColumnIndex('id')), date: date,
          category: rows.getString(rows.getColumnIndex('typeText')), amountMinor: minor,
          recurring: rows.getLong(rows.getColumnIndex('is_recurring')) === 1,
          excluded: rows.getLong(rows.getColumnIndex('is_excluded')) === 1 });
      }
    } finally { rows.close(); }
  }

  private async readPlans(store: relationalStore.RdbStore): Promise<ForecastPlan[]> {
    const rows = await store.query(new relationalStore.RdbPredicates('recurring_plans'));
    const plans: ForecastPlan[] = [];
    try {
      while (rows.goToNextRow()) {
        plans.push({ id: rows.getLong(rows.getColumnIndex('id')), name: rows.getString(rows.getColumnIndex('name')),
          amountMinor: rows.getLong(rows.getColumnIndex('amount_minor')),
          dayOfMonth: rows.getLong(rows.getColumnIndex('day_of_month')),
          startsOn: rows.getString(rows.getColumnIndex('starts_on')), endsOn: rows.getString(rows.getColumnIndex('ends_on')),
          status: rows.getString(rows.getColumnIndex('status')), nextPeriod: rows.getString(rows.getColumnIndex('next_period')) });
      }
    } finally { rows.close(); }
    return plans;
  }

  private async readBills(store: relationalStore.RdbStore): Promise<ForecastBill[]> {
    const rows = await store.query(new relationalStore.RdbPredicates('recurring_bills'));
    const bills: ForecastBill[] = [];
    try {
      while (rows.goToNextRow()) {
        bills.push({ planId: rows.getLong(rows.getColumnIndex('plan_id')), period: rows.getString(rows.getColumnIndex('period')),
          dueDate: rows.getString(rows.getColumnIndex('due_date')), name: rows.getString(rows.getColumnIndex('name')),
          amountMinor: rows.getLong(rows.getColumnIndex('amount_minor')), status: rows.getString(rows.getColumnIndex('status')) });
      }
    } finally { rows.close(); }
    return bills;
  }

  setExcluded(accountId: number, excluded: boolean): Promise<void> {
    return this.database.transaction(async (store: relationalStore.RdbStore): Promise<void> => {
      const rows = await store.querySql(`SELECT a.id,
        EXISTS(SELECT 1 FROM recurring_bills b WHERE b.account_id = a.id AND b.status = 'confirmed') AS is_recurring
        FROM accountTable a WHERE a.id = ? AND a.accountType = 0`, [accountId]);
      try {
        if (!rows.goToFirstRow()) throw new Error('该支出已不存在，请刷新后重试');
        if (rows.getLong(rows.getColumnIndex('is_recurring')) === 1) throw new Error('周期入账已自动剔除，无需手动排除');
      } finally { rows.close(); }
      if (excluded) {
        await store.insert('forecast_exclusions', { account_id: accountId }, relationalStore.ConflictResolution.ON_CONFLICT_IGNORE);
      } else {
        await store.delete(new relationalStore.RdbPredicates('forecast_exclusions').equalTo('account_id', accountId));
      }
    });
  }
}
