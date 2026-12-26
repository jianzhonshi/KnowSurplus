import { createRecurringBillingService } from '../RecurringModule';
import { PlanDraft, PlanStatus, RecurringBill, RecurringPlan } from '../domain/RecurringModels';
import { MonthlySchedule } from '../domain/MonthlySchedule';
import { Money } from '../domain/Money';
import { RecurringBillsViewModel } from './RecurringBillsViewModel';
import { RecurringPlanEditor } from './RecurringPlanEditor';
import { RecurringPlanCard } from './RecurringPlanCard';
import { RecurringBillCard } from './RecurringBillCard';

@Component
export struct RecurringBillsPanel {
  @State private model: RecurringBillsViewModel = new RecurringBillsViewModel(createRecurringBillingService());
  @State private section: number = 0;
  @State private editorVisible: boolean = false;
  @State private editingId: number = 0;
  @State private draft: PlanDraft = {
    name: '', amountText: '', category: 'games', dayOfMonth: 1,
    startsOn: MonthlySchedule.dateKey(new Date()), endsOn: ''
  };

  aboutToAppear(): void {
    this.model.refresh();
  }

  private createPlan(): void {
    this.editingId = 0;
    this.model.errorMessage = '';
    this.draft = {
      name: '', amountText: '', category: 'games', dayOfMonth: new Date().getDate(),
      startsOn: MonthlySchedule.dateKey(new Date()), endsOn: ''
    };
    this.editorVisible = true;
  }

  private edit(plan: RecurringPlan): void {
    this.editingId = plan.id;
    this.model.errorMessage = '';
    this.draft = {
      name: plan.name, amountText: Money.format(plan.amountMinor), category: plan.category,
      dayOfMonth: plan.dayOfMonth, startsOn: plan.startsOn, endsOn: plan.endsOn
    };
    this.editorVisible = true;
  }

  private async save(draft: PlanDraft): Promise<void> {
    if (await this.model.save(draft, this.editingId)) {
      this.editorVisible = false;
      this.section = 1;
    }
  }

  private cancelPlan(plan: RecurringPlan): void {
    AlertDialog.show({
      title: '取消周期计划',
      message: `取消“${plan.name}”后不再生成新账单。已有待确认账单仍可处理，历史流水保留。此计划不能恢复。`,
      primaryButton: { value: '返回', action: () => {} },
      secondaryButton: { value: '取消计划', action: () => this.model.changeStatus(plan.id, PlanStatus.Cancelled) }
    });
  }

  private skipBill(bill: RecurringBill): void {
    AlertDialog.show({
      title: '跳过本期账单', message: `跳过 ${bill.period} 的“${bill.name}”？本期不会再次生成，也不会计入支出。`,
      primaryButton: { value: '返回', action: () => {} },
      secondaryButton: { value: '本期跳过', action: () => this.model.skip(bill.id) }
    });
  }

  @Builder
  private editorSheet() {
    RecurringPlanEditor({
      draft: this.draft, editing: this.editingId !== 0, busy: this.model.busy,
      errorMessage: this.model.errorMessage,
      onSave: (draft: PlanDraft) => this.save(draft),
      onCancel: () => this.editorVisible = false
    })
  }

  @Builder
  private emptyState(message: string) {
    Column({ space: 12 }) {
      Text(message).fontSize(16).fontColor('#475467')
      Text('新建一个每月重复的支出计划，到期后在这里确认入账。').fontSize(13).fontColor('#667085')
    }.width('100%').padding(24).backgroundColor(Color.White).borderRadius(16)
  }

  build() {
    Column({ space: 12 }) {
      Row() {
        Text('周期账单').fontSize(24).fontWeight(FontWeight.Bold).layoutWeight(1)
        Button('新建').fontSize(14).backgroundColor('#245BDB').enabled(!this.model.busy && !this.model.stale)
          .onClick(() => this.createPlan())
      }.width('100%')
      Row() {
        Column({ space: 4 }) {
          Text('待确认支出').fontSize(13).fontColor('#667085')
          Text(this.model.loaded ? `¥${this.model.pendingTotal()}` : '—').fontSize(26).fontWeight(FontWeight.Bold)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        Button(this.model.busy ? '处理中…' : '检查到期').fontSize(13)
          .backgroundColor('#EDF2FF').fontColor('#245BDB').enabled(!this.model.busy)
          .onClick(() => this.model.refresh())
      }.width('100%').padding(16).backgroundColor(Color.White).borderRadius(16)
      Text('到期只生成待确认账单，确认后按到期日计入支出，不会实际扣款。')
        .fontSize(12).fontColor('#667085').width('100%')
      Row({ space: 6 }) {
        ForEach(['待确认', '周期计划', '处理记录'], (title: string, index: number) => {
          Button(title).layoutWeight(1).fontSize(13)
            .backgroundColor(this.section === index ? '#245BDB' : Color.White)
            .fontColor(this.section === index ? Color.White : '#475467')
            .onClick(() => this.section = index)
        }, (title: string) => title)
      }.width('100%')
      if (this.model.errorMessage !== '') {
        Text(this.model.errorMessage).fontSize(13).fontColor('#B42318').width('100%')
      }
      if (this.model.notice !== '') {
        Text(this.model.notice).fontSize(13).fontColor('#067647').width('100%')
      }
      if (this.model.busy && !this.model.loaded) {
        Text('正在检查到期账单…').fontSize(13).fontColor('#667085')
      }
      if (this.model.stale && this.model.loaded) {
        Text('以下为上次读取的记录，请点击“检查到期”刷新后再操作。').fontSize(12).fontColor('#B54708')
      }
      List({ space: 12 }) {
        if (this.section === 0) {
          if (this.model.loaded && !this.model.busy && this.model.errorMessage === '' && this.model.pending.length === 0) {
            ListItem() { this.emptyState('暂无待确认账单') }
          }
          ForEach(this.model.pending, (bill: RecurringBill) => {
            ListItem() {
              RecurringBillCard({ bill: bill, busy: this.model.busy || this.model.stale,
                onConfirm: () => this.model.confirm(bill.id), onSkip: () => this.skipBill(bill) })
            }
          }, (bill: RecurringBill) => bill.id.toString())
        } else if (this.section === 1) {
          ListItem() {
            Text('暂停期间不补生成往月账单；恢复时从当月继续。已生成的账单保持不变。')
              .fontSize(12).fontColor('#667085').width('100%')
          }
          if (this.model.loaded && !this.model.busy && this.model.errorMessage === '' && this.model.plans.length === 0) {
            ListItem() { this.emptyState('还没有周期计划') }
          }
          ForEach(this.model.plans, (plan: RecurringPlan) => {
            ListItem() {
              RecurringPlanCard({ plan: plan, busy: this.model.busy || this.model.stale,
                onEdit: () => this.edit(plan),
                onToggle: () => this.model.changeStatus(plan.id,
                  plan.status === PlanStatus.Paused ? PlanStatus.Active : PlanStatus.Paused),
                onCancel: () => this.cancelPlan(plan) })
            }
          }, (plan: RecurringPlan) => plan.id.toString())
        } else {
          ListItem() { Text('最近 50 条处理记录').fontSize(12).fontColor('#667085') }
          if (this.model.loaded && !this.model.busy && this.model.errorMessage === '' && this.model.history.length === 0) {
            ListItem() { this.emptyState('暂无处理记录') }
          }
          ForEach(this.model.history, (bill: RecurringBill) => {
            ListItem() { RecurringBillCard({ bill: bill }) }
          }, (bill: RecurringBill) => bill.id.toString())
        }
      }.layoutWeight(1).width('100%').scrollBar(BarState.Off)
    }.width('100%').height('100%').padding({ top: 16, left: 16, right: 16, bottom: 12 })
    .backgroundColor('#F1F3F5')
    .bindSheet($$this.editorVisible, this.editorSheet, {
      height: SheetSize.LARGE, showClose: false, dragBar: false,
      shouldDismiss: (action: SheetDismiss) => { if (!this.model.busy) action.dismiss(); }
    })
  }
}
