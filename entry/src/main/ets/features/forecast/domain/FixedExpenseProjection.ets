import { FixedExpenseItem, ForecastBill, ForecastPlan } from './ForecastModels';
import { MonthlySchedule } from '../../recurring/domain/MonthlySchedule';

export class FixedExpenseProjection {
  static forPeriod(period: string, plans: ForecastPlan[], bills: ForecastBill[]): FixedExpenseItem[] {
    const items: FixedExpenseItem[] = [];
    // Snapshots take precedence over a later-edited/paused/cancelled plan.
    for (const bill of bills) {
      if (bill.period === period && bill.status !== 'skipped') {
        items.push({ name: bill.name, date: bill.dueDate, amountMinor: bill.amountMinor,
          source: bill.status === 'confirmed' ? '已入账账单' : '待确认账单' });
      }
    }
    for (const plan of plans) {
      if (plan.status !== 'active' || period < plan.nextPeriod) continue;
      const existing = bills.find((bill: ForecastBill) => bill.planId === plan.id && bill.period === period);
      if (existing) continue; // Includes skipped snapshots: never project them again.
      const due = MonthlySchedule.dueDate(period, plan.dayOfMonth);
      if (due < plan.startsOn || (plan.endsOn !== '' && due > plan.endsOn)) continue;
      items.push({ name: plan.name, date: due, amountMinor: plan.amountMinor, source: '有效周期计划' });
    }
    return items.sort((left: FixedExpenseItem, right: FixedExpenseItem) => left.date.localeCompare(right.date));
  }
}
