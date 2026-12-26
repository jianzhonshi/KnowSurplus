import { RecurringBillingService } from '../application/RecurringBillingService';
import { PlanDraft, PlanStatus, RecurringBill, RecurringPlan } from '../domain/RecurringModels';
import { Money } from '../domain/Money';

@Observed
export class RecurringBillsViewModel {
  plans: RecurringPlan[] = [];
  pending: RecurringBill[] = [];
  history: RecurringBill[] = [];
  busy: boolean = false;
  loaded: boolean = false;
  stale: boolean = true;
  errorMessage: string = '';
  notice: string = '';

  private service: RecurringBillingService;

  constructor(service: RecurringBillingService) {
    this.service = service;
  }

  pendingTotal(): string {
    return Money.format(this.pending.reduce((sum: number, bill: RecurringBill) => sum + bill.amountMinor, 0));
  }

  private async perform(action: () => Promise<void>, notice: string): Promise<boolean> {
    if (this.busy) {
      return false;
    }
    this.busy = true;
    this.errorMessage = '';
    this.notice = '';
    let committed = false;
    try {
      await action();
      committed = true;
      this.notice = notice;
      const snapshot = await this.service.load();
      this.plans = snapshot.plans;
      this.pending = snapshot.pending;
      this.history = snapshot.history;
      this.loaded = true;
      this.stale = false;
      return true;
    } catch (error) {
      const reason = error as Error;
      this.stale = true;
      this.errorMessage = committed && notice !== '' ?
        `操作已完成，但列表刷新失败，请点击“检查到期”刷新，勿重复提交。${reason.message}` :
        reason.message || '操作失败，请重试';
      return committed && notice !== '';
    } finally {
      this.busy = false;
    }
  }

  async refresh(): Promise<void> {
    await this.perform(async (): Promise<void> => {}, '');
  }

  save(draft: PlanDraft, id: number): Promise<boolean> {
    return this.perform(() => this.service.save(draft, id), id === 0 ? '周期计划已创建' : '计划已更新，已有账单保持不变');
  }

  async changeStatus(id: number, status: PlanStatus): Promise<void> {
    await this.perform(() => this.service.changeStatus(id, status), '计划状态已更新');
  }

  async confirm(id: number): Promise<void> {
    await this.perform(() => this.service.confirm(id), '已按到期日记入支出，可在记账和统计页查看');
  }

  async skip(id: number): Promise<void> {
    await this.perform(() => this.service.skip(id), '本期账单已跳过，不会重复生成');
  }
}
