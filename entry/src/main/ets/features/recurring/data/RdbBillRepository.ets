import { relationalStore } from '@kit.ArkData';
import { DatabaseConnection } from '../../../common/database/DatabaseConnection';
import { BillRepository } from '../domain/RecurringRepositories';
import { BillStatus, PlanStatus, RecurringBill } from '../domain/RecurringModels';
import { MonthlySchedule } from '../domain/MonthlySchedule';
import { findBill, findPlan, readBill } from './RecurringRows';

export class RdbBillRepository implements BillRepository {
  private database: DatabaseConnection;

  constructor(database: DatabaseConnection) {
    this.database = database;
  }

  generate(planId: number, today: string): Promise<void> {
    return this.database.transaction(async (store: relationalStore.RdbStore): Promise<void> => {
      const plan = await findPlan(store, planId);
      if (plan.status !== PlanStatus.Active) {
        return;
      }
      const batch = MonthlySchedule.collectDue(plan, today);
      for (const bill of batch.bills) {
        const values: relationalStore.ValuesBucket = {
          plan_id: bill.planId, period: bill.period, due_date: bill.dueDate,
          name: bill.name, amount_minor: bill.amountMinor, category: bill.category,
          status: BillStatus.Pending, account_id: 0
        };
        // UNIQUE(plan_id, period) is the durable deduplication boundary.
        await store.insert('recurring_bills', values, relationalStore.ConflictResolution.ON_CONFLICT_IGNORE);
      }
      if (batch.nextPeriod !== plan.nextPeriod) {
        await store.update({ next_period: batch.nextPeriod },
          new relationalStore.RdbPredicates('recurring_plans').equalTo('id', planId));
      }
    });
  }

  list(status: BillStatus, history: boolean): Promise<RecurringBill[]> {
    return this.database.run(async (store: relationalStore.RdbStore): Promise<RecurringBill[]> => {
      const predicates = new relationalStore.RdbPredicates('recurring_bills');
      if (history) {
        predicates.notEqualTo('status', BillStatus.Pending).orderByDesc('due_date').orderByDesc('id').limitAs(50);
      } else {
        predicates.equalTo('status', status).orderByAsc('due_date').orderByAsc('id');
      }
      const rows = await store.query(predicates);
      const bills: RecurringBill[] = [];
      try {
        while (rows.goToNextRow()) {
          bills.push(readBill(rows));
        }
      } finally {
        rows.close();
      }
      return bills;
    });
  }

  confirm(id: number): Promise<void> {
    return this.database.transaction(async (store: relationalStore.RdbStore): Promise<void> => {
      const bill = await findBill(store, id);
      if (bill.status === BillStatus.Confirmed) {
        return; // Retrying after a successful commit never creates a second ledger entry.
      }
      if (bill.status !== BillStatus.Pending) {
        throw new Error('该账单已跳过，不能再次入账');
      }
      const accountId = await store.insert('accountTable', {
        accountType: 0, typeText: bill.category,
        amount_minor: bill.amountMinor, time: MonthlySchedule.ledgerDate(bill.dueDate), source: 'recurring'
      });
      if (accountId <= 0) {
        throw new Error('入账失败，账单仍保持待确认状态');
      }
      await store.update({ status: BillStatus.Confirmed, account_id: accountId },
        new relationalStore.RdbPredicates('recurring_bills').equalTo('id', id));
    });
  }

  skip(id: number): Promise<void> {
    return this.database.transaction(async (store: relationalStore.RdbStore): Promise<void> => {
      const bill = await findBill(store, id);
      if (bill.status === BillStatus.Skipped) {
        return;
      }
      if (bill.status !== BillStatus.Pending) {
        throw new Error('已入账的账单不能跳过，可在记账页管理流水');
      }
      await store.update({ status: BillStatus.Skipped },
        new relationalStore.RdbPredicates('recurring_bills').equalTo('id', id));
    });
  }
}
