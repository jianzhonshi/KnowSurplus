import { relationalStore } from '@kit.ArkData';
import { BillStatus, PlanStatus, RecurringBill, RecurringPlan } from '../domain/RecurringModels';

export function readPlan(row: relationalStore.ResultSet): RecurringPlan {
  return {
    id: row.getLong(row.getColumnIndex('id')),
    name: row.getString(row.getColumnIndex('name')),
    amountMinor: row.getLong(row.getColumnIndex('amount_minor')),
    category: row.getString(row.getColumnIndex('category')),
    dayOfMonth: row.getLong(row.getColumnIndex('day_of_month')),
    startsOn: row.getString(row.getColumnIndex('starts_on')),
    endsOn: row.getString(row.getColumnIndex('ends_on')),
    status: row.getString(row.getColumnIndex('status')) as PlanStatus,
    nextPeriod: row.getString(row.getColumnIndex('next_period'))
  };
}

export function readBill(row: relationalStore.ResultSet): RecurringBill {
  return {
    id: row.getLong(row.getColumnIndex('id')),
    planId: row.getLong(row.getColumnIndex('plan_id')),
    period: row.getString(row.getColumnIndex('period')),
    dueDate: row.getString(row.getColumnIndex('due_date')),
    name: row.getString(row.getColumnIndex('name')),
    amountMinor: row.getLong(row.getColumnIndex('amount_minor')),
    category: row.getString(row.getColumnIndex('category')),
    status: row.getString(row.getColumnIndex('status')) as BillStatus,
    accountId: row.getLong(row.getColumnIndex('account_id'))
  };
}

export async function findPlan(store: relationalStore.RdbStore, id: number): Promise<RecurringPlan> {
  const rows = await store.query(new relationalStore.RdbPredicates('recurring_plans').equalTo('id', id));
  try {
    if (!rows.goToFirstRow()) {
      throw new Error('该周期计划不存在，请刷新');
    }
    return readPlan(rows);
  } finally {
    rows.close();
  }
}

export async function findBill(store: relationalStore.RdbStore, id: number): Promise<RecurringBill> {
  const rows = await store.query(new relationalStore.RdbPredicates('recurring_bills').equalTo('id', id));
  try {
    if (!rows.goToFirstRow()) {
      throw new Error('该账单不存在，请刷新');
    }
    return readBill(rows);
  } finally {
    rows.close();
  }
}
