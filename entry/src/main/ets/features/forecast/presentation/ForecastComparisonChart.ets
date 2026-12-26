import { MonthlyForecast } from '../domain/ForecastModels';
import { Money } from '../../recurring/domain/Money';

// Native layout bars avoid coupling prediction to a third-party chart option format.
@Component
export struct ForecastComparisonChart {
  @Prop months: MonthlyForecast[] = [];
  @Prop hasHistory: boolean = false;

  private widthFor(amount: number): string {
    const maximum = this.months.reduce((max: number, month: MonthlyForecast) => Math.max(max, month.totalMinor), 1);
    return `${(amount * 100 / maximum).toFixed(2)}%`;
  }

  build() {
    Column({ space: 16 }) {
      Text('未来三个月支出组成').fontSize(17).fontWeight(FontWeight.Medium).width('100%')
      Row({ space: 6 }) {
        Row() {}.width(10).height(10).backgroundColor('#245BDB').borderRadius(3)
        Text('固定支出').fontSize(12).fontColor('#667085')
        Row() {}.width(10).height(10).backgroundColor('#12B7A6').borderRadius(3).margin({ left: 12 })
        Text(this.hasHistory ? '非固定支出估算' : '非固定支出待估算').fontSize(12).fontColor('#667085')
      }.width('100%')
      ForEach(this.months, (month: MonthlyForecast) => {
        Column({ space: 6 }) {
          Row() {
            Text(month.period).fontSize(14)
            Blank()
            Text(`¥${Money.format(month.totalMinor)}`).fontSize(14).fontWeight(FontWeight.Medium)
          }.width('100%')
          Row() {
            Row() {}.width(this.widthFor(month.fixedMinor)).height(12).backgroundColor('#245BDB')
            Row() {}.width(this.widthFor(month.variableMinor)).height(12).backgroundColor('#12B7A6')
          }.width('100%').height(12).backgroundColor('#F2F4F7').borderRadius(6).clip(true)
        }.width('100%')
      }, (month: MonthlyForecast) => month.period)
    }.width('100%').padding(16).backgroundColor(Color.White).borderRadius(16)
  }
}
