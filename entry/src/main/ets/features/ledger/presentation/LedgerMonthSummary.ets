import { MonthlySummary } from '../domain/LedgerStatistics';
import { Money } from '../../recurring/domain/Money';

@Component
export struct LedgerMonthSummary {
  @Prop summary: MonthlySummary;
  @Prop busy: boolean = false;
  onPickMonth: () => void = () => {};

  build() {
    Row({ space: 12 }) {
      Column({ space: 4 }) {
        Text(`${this.summary.year}年`).fontSize(12).fontColor('#667085')
        Text(`${this.summary.month}月 ⌄`).fontSize(23).fontWeight(FontWeight.Medium).fontColor('#1D2939')
      }.alignItems(HorizontalAlign.Start).width(72).onClick(() => this.onPickMonth())
      Column({ space: 7 }) {
        Text('收入').fontSize(12).fontColor('#667085')
        Text(this.busy ? '—' : Money.format(this.summary.incomeMinor)).fontSize(21).fontWeight(FontWeight.Medium)
          .fontColor('#067647').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      Column({ space: 7 }) {
        Text('支出').fontSize(12).fontColor('#667085')
        Text(this.busy ? '—' : Money.format(this.summary.expenseMinor)).fontSize(21).fontWeight(FontWeight.Medium)
          .fontColor('#D04A35').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
    }.width('100%').padding({ top: 16, bottom: 16, left: 18, right: 18 })
    .backgroundColor('#EAF0FF').borderRadius(18)
  }
}
