import { createExpenseForecastService } from '../ForecastModule';
import { MonthlyForecast } from '../domain/ForecastModels';
import { ForecastViewModel } from './ForecastViewModel';
import { ForecastComparisonChart } from './ForecastComparisonChart';
import { ForecastMonthCard } from './ForecastMonthCard';

@Component
export struct ForecastPanel {
  @State private model: ForecastViewModel = new ForecastViewModel(createExpenseForecastService());

  aboutToAppear(): void { this.model.refresh(); }

  build() {
    Column({ space: 12 }) {
      Row() {
        Text('支出预测').fontSize(24).fontWeight(FontWeight.Bold).layoutWeight(1)
        Button(this.model.busy ? '计算中…' : '重新计算').fontSize(13).backgroundColor('#245BDB')
          .enabled(!this.model.busy).onClick(() => this.model.refresh())
      }.width('100%')
      Text('采样范围：上一个自然月').fontSize(13).fontColor('#667085').width('100%')
      if (this.model.errorMessage !== '') {
        Text(this.model.errorMessage).fontSize(13).fontColor('#B42318').width('100%')
      }
      if (this.model.stale && this.model.loaded) {
        Text('以下为上次计算结果，数据可能已变化，请重新计算后使用。').fontSize(12).fontColor('#B54708')
      }
      Scroll() {
        Column({ space: 12 }) {
          if (this.model.loaded) {
            Text(`计算日期 ${this.model.report.asOf} · 从下个月起预测 3 个月`).fontSize(12).fontColor('#667085').width('100%')
            if (!this.model.report.hasHistory) {
              Text('上个月暂无支出记录，以下只展示已知周期支出，不能视为完整月支出预测。')
                .fontSize(14).fontColor('#B54708').padding(14).backgroundColor('#FFFAEB').borderRadius(12).width('100%')
            }
            ForecastComparisonChart({ months: this.model.report.months, hasHistory: this.model.report.hasHistory })
            ForEach(this.model.report.months, (month: MonthlyForecast) => {
              ForecastMonthCard({ month: month, hasHistory: this.model.report.hasHistory,
                dailyAverageMinor: this.model.report.dailyAverageMinor })
            }, (month: MonthlyForecast) => month.period)
          } else {
            Text(this.model.busy ? '正在读取流水并计算…' : '点击重新计算生成预测').fontColor('#667085').padding(24)
          }
        }.width('100%').padding({ bottom: 12 })
      }.width('100%').layoutWeight(1).scrollBar(BarState.Off)
    }.width('100%').height('100%').padding({ left: 16, right: 16, top: 16, bottom: 12 }).backgroundColor('#F1F3F5')
  }
}
