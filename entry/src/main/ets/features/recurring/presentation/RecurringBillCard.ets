import { Categories } from '../../../common/categories/Categories';
import { RecurringBill, BillStatus } from '../domain/RecurringModels';
import { Money } from '../domain/Money';
import { TextList } from '../../../viewmodel/AccountList';

@Component
export struct RecurringBillCard {
  @Prop bill: RecurringBill;
  @Prop busy: boolean = false;
  onConfirm: () => void = () => {};
  onSkip: () => void = () => {};

  build() {
    Column({ space: 10 }) {
      Row() {
        Text(this.bill.name).fontSize(17).fontWeight(FontWeight.Medium).layoutWeight(1).maxLines(2)
        Text(`¥${Money.format(this.bill.amountMinor)}`).fontSize(20).fontColor('#D92D20').margin({ left: 12 })
      }.width('100%')
      Row() {
        Text(Categories.label(this.bill.category)).fontSize(13).fontColor('#667085')
        Blank()
        Text(`${this.bill.dueDate} 到期`).fontSize(13).fontColor('#667085')
      }.width('100%')
      if (this.bill.status === BillStatus.Pending) {
        Row({ space: 10 }) {
          Button('本期跳过').fontSize(14).backgroundColor('#F2F4F7').fontColor('#475467')
            .enabled(!this.busy).onClick(() => this.onSkip())
          Button('确认入账').fontSize(14).layoutWeight(1).backgroundColor('#245BDB')
            .enabled(!this.busy).onClick(() => this.onConfirm())
        }.width('100%')
      } else {
        Text(this.bill.status === BillStatus.Confirmed ? '已入账' : '已跳过')
          .fontSize(13).fontColor('#667085').width('100%')
      }
    }.width('100%').padding(16).backgroundColor(Color.White).borderRadius(16)
  }
}
