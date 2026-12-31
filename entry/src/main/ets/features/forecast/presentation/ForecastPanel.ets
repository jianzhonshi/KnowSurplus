import { createExpenseForecastService } from '../ForecastModule';
import { ForecastExpense, HistoricalSample, MonthlyForecast } from '../domain/ForecastModels';
import { ForecastViewModel } from './ForecastViewModel';
import { ForecastComparisonChart } from './ForecastComparisonChart';
import { ForecastMonthCard } from './ForecastMonthCard';
import { ForecastExpenseCard } from './ForecastExpenseCard';
import { Money } from '../../recurring/domain/Money';

@Component
export struct ForecastPanel {
  @State private model: ForecastViewModel = new ForecastViewModel(createExpenseForecastService());
  @State private expensesVisible: boolean = false;

  aboutToAppear(): void { this.model.refresh(); }

  @Builder
  private expenseSheet() {
    Column({ space: 12 }) {
      Row() {
        Text('历史样本明细').fontSize(20).fontWeight(FontWeight.Bold).layoutWeight(1)
        Button('返回').fontSize(14).enabled(!this.model.busy).onClick(() => this.expensesVisible = false)
      }.width('100%')
      Text('排除只影响预测，不修改原账目。周期入账已自动剔除；这里列出本次采样日期内的支出，包含本月至今。')
        .fontSize(13).fontColor('#667085').width('100%')
      if (this.model.errorMessage !== '') {
        Text(this.model.errorMessage).fontSize(13).fontColor('#B42318')
      }
      List({ space: 10 }) {
        if (this.model.report.expenses.length === 0) {
          ListItem() { Text('当前窗口没有可展示的历史支出').fontColor('#667085').padding(20) }
        }
        ForEach(this.model.report.expenses, (expense: ForecastExpense) => {
          ListItem() {
            ForecastExpenseCard({ expense: expense, busy: this.model.busy || this.model.stale,
              onToggle: () => this.model.exclude(expense.id, !expense.excluded) })
          }
        }, (expense: ForecastExpense) => expense.id.toString())
      }.width('100%').layoutWeight(1)
    }.width('100%').height('100%').padding(20).backgroundColor(Color.White)
  }

  @Builder
  private calculationBasis() {
    Column({ space: 10 }) {
      Row() {
        Text('计算依据').fontSize(17).fontWeight(FontWeight.Medium).layoutWeight(1)
        Button('管理样本').fontSize(12).backgroundColor('#EDF2FF').fontColor('#245BDB')
          .enabled(!this.model.busy && !this.model.stale).onClick(() => this.expensesVisible = true)
      }.width('100%')
      Text('预计月支出 = 历史日均非固定支出 × 目标月天数 + 目标月周期支出').fontSize(13).fontColor('#475467').width('100%')
      Text(`历史日均：${this.model.report.hasHistory ? '约 ¥' + (this.model.report.dailyAverageMinor / 100).toFixed(4) + '/天' : '暂无支出样本'}`)
        .fontSize(14).width('100%')
      if (this.model.report.hasHistory) {
        Text(`采样 ${this.model.report.historyStartsOn} 至 ${this.model.report.historyEndsOn}，共 ${this.model.report.historyDays} 天`)
          .fontSize(12).fontColor('#475467').width('100%')
        Text(`日均 = 非固定支出 ¥${Money.format(this.model.report.historyVariableMinor)} ÷ ${this.model.report.historyDays} 天；按未舍入的日均计算，每月结果四舍五入到分。`)
          .fontSize(12).fontColor('#667085').width('100%')
      }
      ForEach(this.model.report.samples, (sample: HistoricalSample) => {
        Column({ space: 4 }) {
          Row() {
            Text(`${sample.period} · ${sample.days} 天`).fontSize(13).layoutWeight(1)
            Text(`非固定 ¥${Money.format(sample.variableMinor)}`).fontSize(13)
          }.width('100%')
          Text(`${sample.startsOn} 至 ${sample.endsOn}`).fontSize(11).fontColor('#667085').width('100%')
          Text(`总支出 ${Money.format(sample.totalMinor)} − 周期入账 ${Money.format(sample.recurringMinor)} − 手动排除 ${Money.format(sample.excludedMinor)}`)
            .fontSize(11).fontColor('#667085').width('100%')
        }.width('100%')
      }, (sample: HistoricalSample) => sample.period)
      Text('窗口包含本月至今，最早从历史首笔支出当天开始。没有消费的日期也计入天数，未来日期不参与。手动记录但未关联周期账单的固定费用，需要在样本中自行排除。')
        .fontSize(12).fontColor('#667085').lineHeight(18).width('100%')
      Text('固定支出按当前有效计划推算，考虑起止日期和短月月末；已有账单优先使用快照，已跳过的账单不再计入。')
        .fontSize(12).fontColor('#667085').lineHeight(18).width('100%')
      if (this.model.report.invalidRecords > 0) {
        Text(`有 ${this.model.report.invalidRecords} 条日期或金额无效的支出未纳入计算。`).fontSize(12).fontColor('#B54708')
      }
    }.width('100%').padding(16).backgroundColor(Color.White).borderRadius(16)
  }

  build() {
    Column({ space: 12 }) {
      Row() {
        Text('支出预测').fontSize(24).fontWeight(FontWeight.Bold).layoutWeight(1)
        Button(this.model.busy ? '计算中…' : '重新计算').fontSize(13).backgroundColor('#245BDB')
          .enabled(!this.model.busy).onClick(() => this.model.refresh())
      }.width('100%')
      Row({ space: 8 }) {
        Text('历史窗口（含本月）').fontSize(13).fontColor('#667085')
        ForEach([3, 6], (window: number) => {
          Button(`${window} 个月`).fontSize(13)
            .backgroundColor(this.model.lookback === window ? '#245BDB' : Color.White)
            .fontColor(this.model.lookback === window ? Color.White : '#475467')
            .enabled(!this.model.busy).onClick(() => this.model.refresh(window))
        }, (window: number) => window.toString())
      }.width('100%')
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
              Text('历史不足：暂无截至今天的支出样本，以下只展示已知周期支出，不能视为完整月支出预测。')
                .fontSize(14).fontColor('#B54708').padding(14).backgroundColor('#FFFAEB').borderRadius(12).width('100%')
            } else if (this.model.report.historyDays < 30) {
              Text(`目前仅有 ${this.model.report.historyDays} 天采样记录，日均估算可能波动较大。`)
                .fontSize(13).fontColor('#B54708').width('100%')
            }
            ForecastComparisonChart({ months: this.model.report.months, hasHistory: this.model.report.hasHistory })
            ForEach(this.model.report.months, (month: MonthlyForecast) => {
              ForecastMonthCard({ month: month, hasHistory: this.model.report.hasHistory,
                dailyAverageMinor: this.model.report.dailyAverageMinor })
            }, (month: MonthlyForecast) => month.period)
            this.calculationBasis()
            Text('结果随历史流水与周期计划变化，是当前条件下的估算。').fontSize(12).fontColor('#667085').width('100%')
          } else {
            Text(this.model.busy ? '正在读取流水并计算…' : '点击重新计算生成预测').fontColor('#667085').padding(24)
          }
        }.width('100%').padding({ bottom: 12 })
      }.width('100%').layoutWeight(1).scrollBar(BarState.Off)
    }.width('100%').height('100%').padding({ left: 16, right: 16, top: 16, bottom: 12 }).backgroundColor('#F1F3F5')
    .bindSheet($$this.expensesVisible, this.expenseSheet, {
      height: SheetSize.LARGE, showClose: false, dragBar: false,
      shouldDismiss: (action: SheetDismiss) => { if (!this.model.busy) action.dismiss(); }
    })
  }
}
