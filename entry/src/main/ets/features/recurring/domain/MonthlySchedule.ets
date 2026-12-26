import { BillStatus, GenerationBatch, RecurringBill, RecurringPlan } from './RecurringModels';

// Local calendar arithmetic only: no UTC conversion and no fixed 30-day intervals.
export class MonthlySchedule {
  static pad(value: number): string {
    return value < 10 ? `0${value}` : value.toString();
  }

  static dateKey(date: Date): string {
    return `${date.getFullYear()}-${MonthlySchedule.pad(date.getMonth() + 1)}-${MonthlySchedule.pad(date.getDate())}`;
  }

  static parseDate(value: string): Date {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) {
      throw new Error('日期格式应为 YYYY-MM-DD');
    }
    const parts = value.split('-').map((part: string) => Number(part));
    const result = new Date(parts[0], parts[1] - 1, parts[2]);
    if (parts[0] < 2000 || parts[0] > 2100 || MonthlySchedule.dateKey(result) !== value) {
      throw new Error('请选择 2000 至 2100 年内的有效日期');
    }
    return result;
  }

  static nextPeriod(period: string): string {
    const parts = period.split('-');
    const next = new Date(Number(parts[0]), Number(parts[1]), 1);
    return MonthlySchedule.dateKey(next).slice(0, 7);
  }

  static dueDate(period: string, day: number): string {
    const parts = period.split('-');
    const year = Number(parts[0]);
    const month = Number(parts[1]);
    const lastDay = new Date(year, month, 0).getDate();
    return `${period}-${MonthlySchedule.pad(Math.min(day, lastDay))}`;
  }

  static firstPeriod(startsOn: string, day: number): string {
    const period = startsOn.slice(0, 7);
    return MonthlySchedule.dueDate(period, day) < startsOn ? MonthlySchedule.nextPeriod(period) : period;
  }

  static collectDue(plan: RecurringPlan, today: string): GenerationBatch {
    const bills: RecurringBill[] = [];
    let period = plan.nextPeriod;
    const cutoff = plan.endsOn !== '' && plan.endsOn < today ? plan.endsOn : today;
    while (period <= cutoff.slice(0, 7)) {
      const due = MonthlySchedule.dueDate(period, plan.dayOfMonth);
      if (due > cutoff) {
        break;
      }
      if (due >= plan.startsOn) {
        bills.push({
          id: 0, planId: plan.id, period: period, dueDate: due,
          name: plan.name, amountMinor: plan.amountMinor, category: plan.category,
          status: BillStatus.Pending, accountId: 0
        });
      }
      period = MonthlySchedule.nextPeriod(period);
    }
    return { bills: bills, nextPeriod: period };
  }

  static ledgerDate(dueDate: string): string {
    const date = MonthlySchedule.parseDate(dueDate);
    const weekdays = ['星期日', '星期一', '星期二', '星期三', '星期四', '星期五', '星期六'];
    // Keep the existing ledger's unpadded month format for its chart filters.
    return `${date.getFullYear()}-${date.getMonth() + 1}-${date.getDate()} ${weekdays[date.getDay()]}`;
  }
}
