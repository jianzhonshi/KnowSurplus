import { FixedExpenseItem, MonthlyForecast } from '../domain/ForecastModels';
import { Money } from '../../recurring/domain/Money';

@Component
export struct ForecastMonthCard {
  @Prop month: MonthlyForecast;
  @Prop hasHistory: boolean = false;
  @Prop dailyAverageMinor: number = 0;

  build() {
    Column({ space: 10 }) {
      Row() {
        Text(`${this.month.period} · ${this.month.days} 天`).fontSize(18).fontWeight(FontWeight.Medium)
        Blank()
        Text(this.hasHistory ? '预计总支出' : '仅已知固定支出').fontSize(12).fontColor('#667085')
      }.width('100%')
      Text(`¥${Money.format(this.month.totalMinor)}`).fontSize(26).fontWeight(FontWeight.Bold).width('100%')
      Row() {
        Text('周期支出').fontSize(14).fontColor('#475467')
        Blank()
        Text(`¥${Money.format(this.month.fixedMinor)}`).fontSize(14)
      }.width('100%')
      if (this.hasHistory) {
        Text(`日均约 ¥${(this.dailyAverageMinor / 100).toFixed(4)} × ${this.month.days} 天 + 周期 ¥${Money.format(this.month.fixedMinor)}`)
          .fontSize(12).fontColor('#667085').width('100%')
      }
      Row() {
        Text('非固定支出估算').fontSize(14).fontColor('#475467')
        Blank()
        Text(this.hasHistory ? `¥${Money.format(this.month.variableMinor)}` : '历史不足，暂不估算').fontSize(13)
      }.width('100%')
      if (this.month.fixedItems.length === 0) {
        Text('本月没有有效周期支出').fontSize(12).fontColor('#667085').width('100%')
      }
      ForEach(this.month.fixedItems, (item: FixedExpenseItem) => {
        Row() {
          Column({ space: 3 }) {
            Text(item.name).fontSize(13).maxLines(2)
            Text(`${item.date} · ${item.source}`).fontSize(11).fontColor('#667085')
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          Text(`¥${Money.format(item.amountMinor)}`).fontSize(13).margin({ left: 8 })
        }.width('100%').padding({ top: 6 })
      })
    }.width('100%').padding(16).backgroundColor(Color.White).borderRadius(16)
  }
}
