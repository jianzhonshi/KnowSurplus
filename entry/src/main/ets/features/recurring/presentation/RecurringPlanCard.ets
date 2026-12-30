import { Categories } from '../../../common/categories/Categories';
import { RecurringPlan, PlanStatus } from '../domain/RecurringModels';
import { MonthlySchedule } from '../domain/MonthlySchedule';
import { Money } from '../domain/Money';
import { TextList } from '../../../viewmodel/AccountList';

@Component
export struct RecurringPlanCard {
  @Prop plan: RecurringPlan;
  @Prop busy: boolean = false;
  onEdit: () => void = () => {};
  onToggle: () => void = () => {};
  onCancel: () => void = () => {};

  private statusText(): string {
    if (this.plan.status === PlanStatus.Cancelled) return '已取消';
    if (this.plan.status === PlanStatus.Paused) return '已暂停';
    if (this.plan.endsOn !== '' && this.plan.endsOn < MonthlySchedule.dateKey(new Date())) return '已到期';
    return '进行中';
  }

  build() {
    Column({ space: 12 }) {
      Row() {
        Text(this.plan.name).fontSize(18).fontWeight(FontWeight.Medium).layoutWeight(1).maxLines(2)
        Text(this.statusText()).fontSize(12).fontColor('#667085').margin({ left: 12 })
      }.width('100%')
      Row() {
        Text(`¥${Money.format(this.plan.amountMinor)}`).fontSize(22).fontWeight(FontWeight.Bold)
        Blank()
        Text(`每月 ${this.plan.dayOfMonth} 日`).fontSize(14).fontColor('#475467')
      }.width('100%')
      Text(Categories.label(this.plan.category)).fontSize(13).fontColor('#667085').width('100%')
      Text(`${this.plan.startsOn} 起${this.plan.endsOn === '' ? ' · 长期有效' : '，至 ' + this.plan.endsOn}`)
        .fontSize(12).fontColor('#667085').width('100%')
      if (this.plan.status !== PlanStatus.Cancelled) {
        Row({ space: 8 }) {
          Button('修改').fontSize(13).backgroundColor('#EDF2FF').fontColor('#245BDB')
            .enabled(!this.busy).onClick(() => this.onEdit())
          Button(this.plan.status === PlanStatus.Paused ? '恢复' : '暂停').fontSize(13)
            .backgroundColor('#F2F4F7').fontColor('#344054').enabled(!this.busy).onClick(() => this.onToggle())
          Blank()
          Button('取消计划').fontSize(13).backgroundColor('#FFF1F0').fontColor('#C4320A')
            .enabled(!this.busy).onClick(() => this.onCancel())
        }.width('100%')
      }
    }.width('100%').padding(16).backgroundColor(Color.White).borderRadius(16)
  }
}
