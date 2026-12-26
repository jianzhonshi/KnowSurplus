import { BillRepository, PlanRepository } from '../domain/RecurringRepositories';
import { BillStatus, PlanDraft, PlanStatus, RecurringPlan, RecurringSnapshot } from '../domain/RecurringModels';
import { Money } from '../domain/Money';
import { MonthlySchedule } from '../domain/MonthlySchedule';

export class RecurringBillingService {
  private plans: PlanRepository;
  private bills: BillRepository;

  constructor(plans: PlanRepository, bills: BillRepository) {
    this.plans = plans;
    this.bills = bills;
  }

  async synchronize(today: string = MonthlySchedule.dateKey(new Date())): Promise<void> {
    MonthlySchedule.parseDate(today);
    const plans = await this.plans.list();
    for (const plan of plans) {
      if (plan.status === PlanStatus.Active) {
        await this.bills.generate(plan.id, today);
      }
    }
  }

  async load(): Promise<RecurringSnapshot> {
    await this.synchronize();
    return {
      plans: await this.plans.list(),
      pending: await this.bills.list(BillStatus.Pending, false),
      history: await this.bills.list(BillStatus.Confirmed, true)
    };
  }

  async save(draft: PlanDraft, id: number): Promise<void> {
    const name = draft.name.trim();
    if (name.length === 0 || name.length > 40) {
      throw new Error('计划名称应为 1 至 40 个字符');
    }
    const allowed = ['foods', 'snacks', 'fuel', 'travel', 'games', 'pets'];
    if (allowed.indexOf(draft.category) < 0) {
      throw new Error('请选择有效的支出分类');
    }
    if (!Number.isInteger(draft.dayOfMonth) || draft.dayOfMonth < 1 || draft.dayOfMonth > 31) {
      throw new Error('每月日期应为 1 至 31 日');
    }
    const minor = Money.parse(draft.amountText);
    MonthlySchedule.parseDate(draft.startsOn);
    if (draft.endsOn !== '') {
      MonthlySchedule.parseDate(draft.endsOn);
      if (draft.endsOn < draft.startsOn) {
        throw new Error('结束日期不能早于起始日期');
      }
    }
    // Capture already-due bills under the old rule before editing a plan.
    await this.synchronize();
    const plan: RecurringPlan = {
      id: id, name: name, amountMinor: minor, category: draft.category,
      dayOfMonth: draft.dayOfMonth, startsOn: draft.startsOn, endsOn: draft.endsOn,
      status: PlanStatus.Active,
      nextPeriod: MonthlySchedule.firstPeriod(draft.startsOn, draft.dayOfMonth)
    };
    await this.plans.save(plan);
  }

  async changeStatus(id: number, status: PlanStatus): Promise<void> {
    await this.synchronize();
    await this.plans.changeStatus(id, status, MonthlySchedule.dateKey(new Date()));
  }

  confirm(id: number): Promise<void> {
    return this.bills.confirm(id);
  }

  skip(id: number): Promise<void> {
    return this.bills.skip(id);
  }
}
