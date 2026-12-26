import { McBarChart, McPieChart } from '@mcui/mccharts';
import { LedgerStatisticsViewModel } from './LedgerStatisticsViewModel';
import { LedgerMonthSummary } from './LedgerMonthSummary';
import { LedgerChartOptions } from './LedgerChartOptions';

@Component
export struct LedgerStatisticsPanel {
  @ObjectLink model: LedgerStatisticsViewModel;
  onPickMonth: () => void = () => {};

  private categoryLabel(key: string): string {
    try { return this.getUIContext().getHostContext()?.resourceManager.getStringByNameSync(key) ?? key; }
    catch (_) { return key; }
  }

  build() {
    Column({ space: 8 }) {
      Row() {
        Button('上个月').fontSize(13).backgroundColor(Color.Transparent).fontColor('#245BDB').onClick(() => this.model.shiftMonth(-1))
        Blank()
        Text('收支统计').fontSize(20).fontWeight(FontWeight.Medium)
        Blank()
        Button('下个月').fontSize(13).backgroundColor(Color.Transparent).fontColor('#245BDB').onClick(() => this.model.shiftMonth(1))
      }.width('100%')
      LedgerMonthSummary({ summary: this.model.statistics.summary, busy: this.model.busy, onPickMonth: this.onPickMonth })
      if (this.model.errorMessage !== '') {
        Text(this.model.errorMessage).fontColor('#B42318').fontSize(12)
      }
      Column() {
        Text('当月支出分类').fontSize(14).fontColor('#667085').width('100%')
        if (this.model.statistics.categories.length === 0) {
          Text(this.model.busy ? '加载中…' : '当月暂无支出').fontColor('#98A2B3').fontSize(14).layoutWeight(1)
        } else {
          McPieChart({ options: LedgerChartOptions.categories(this.model.statistics.categories, (key: string) => this.categoryLabel(key)) })
            .layoutWeight(1)
        }
      }.width('100%').layoutWeight(1)
      Column() {
        Text(`${this.model.year} 年各月收支`).fontSize(14).fontColor('#667085').width('100%')
        McBarChart({ options: LedgerChartOptions.annual(this.model.statistics.annual) }).layoutWeight(1)
      }.width('100%').layoutWeight(1)
    }.width('100%').height('100%').padding({ left: 12, right: 12, top: 12, bottom: 12 })
  }
}
