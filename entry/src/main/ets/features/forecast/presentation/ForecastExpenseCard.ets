import { Categories } from '../../../common/categories/Categories';
import { ForecastExpense } from '../domain/ForecastModels';
import { Money } from '../../recurring/domain/Money';
import { TextList } from '../../../viewmodel/AccountList';

@Component
export struct ForecastExpenseCard {
  @Prop expense: ForecastExpense;
  @Prop busy: boolean = false;
  onToggle: () => void = () => {};

  build() {
    Column({ space: 8 }) {
      Row() {
        if (TextList[this.expense.category]) {
          Text(Categories.label(this.expense.category)).fontSize(15).layoutWeight(1)
        } else {
          Text(Categories.label(this.expense.category)).fontSize(15).layoutWeight(1)
        }
        Text(`¥${Money.format(this.expense.amountMinor)}`).fontSize(16)
      }.width('100%')
      Row() {
        Text(this.expense.date).fontSize(12).fontColor('#667085')
        Blank()
        if (this.expense.recurring) {
          Text('周期入账，已自动剔除').fontSize(12).fontColor('#667085')
        } else {
          Button(this.expense.excluded ? '恢复计入' : '排除一次性支出').fontSize(12)
            .backgroundColor(this.expense.excluded ? '#FFF1F0' : '#EDF2FF')
            .fontColor(this.expense.excluded ? '#B42318' : '#245BDB')
            .enabled(!this.busy).onClick(() => this.onToggle())
        }
      }.width('100%')
    }.width('100%').padding(14).backgroundColor('#F9FAFB').borderRadius(12)
  }
}
