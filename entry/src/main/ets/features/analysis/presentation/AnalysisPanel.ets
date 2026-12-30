import { Categories } from '../../../common/categories/Categories';
import { AnalysisCategory, AnalysisItem, AnalysisMonth } from '../domain/AnalysisModels';
import { AnalysisViewModel } from './AnalysisViewModel';
import { ASSISTANT_CATEGORIES } from '../../assistant/domain/AssistantModels';
import AccountData from '../../../viewmodel/AccountData';
import { Money } from '../../../common/utils/Money';

@Component
export struct AnalysisPanel {
  @ObjectLink model: AnalysisViewModel;
  @State private recordsVisible: boolean = false;
  private label(key: string): string { return Categories.label(key); }

  @Builder
  private records() {
    Column({ space: 12 }) {
      Row() {
        Text('相关账目（只读）').fontSize(20).layoutWeight(1)
        Button('返回').onClick(() => this.recordsVisible = false)
      }.width('100%')
      if (this.model.report) {
        Text(`共 ${this.model.report.count} 笔，按日期与入库顺序升序展示前 50 笔。汇总使用全部匹配记录。`).fontSize(12).fontColor('#667085')
        List({ space: 8 }) {
          ForEach(this.model.report.records, (entry: AccountData) => {
            ListItem() {
              Column({ space: 6 }) {
                Text(`${entry.time} · ${this.label(entry.typeText)}`).fontSize(13).width('100%')
                Text(`${entry.accountType === 0 ? '支出' : '收入'} ¥${Money.format(entry.amountMinor)}`).fontSize(16).width('100%')
                if (entry.note) { Text(entry.note).fontSize(12).fontColor('#667085').width('100%') }
              }.width('100%').padding(14).backgroundColor('#F1F3F5').borderRadius(12)
            }
          }, (entry: AccountData) => entry.id.toString())
        }.width('100%').layoutWeight(1)
      }
    }.width('100%').height('100%').padding(18)
  }

  build() {
    Column({ space: 10 }) {
      Text('AI 消费分析').fontSize(23).fontWeight(FontWeight.Bold).width('100%')
      Scroll() {
        Column({ space: 12 }) {
          Text('输入问题后仅发送问题和参考日期来确定查询范围，金额由本地账目计算。服务连接沿用“文字记账”的连接设置。')
            .fontSize(12).fontColor('#667085').width('100%')
          TextArea({ text: this.model.question, placeholder: '例如：这个月哪类支出最多？最近三个月餐饮支出如何变化？' })
            .height(100).maxLength(1000).enabled(!this.model.busy).onChange((text: string) => this.model.question = text)
          Button(this.model.busy ? '处理中…' : '查询本地账目').width('100%').enabled(!this.model.busy).onClick(() => this.model.query())
          if (this.model.errorMessage !== '') { Text(this.model.errorMessage).fontColor('#B42318').fontSize(13).width('100%') }
          if (this.model.report) {
            Column({ space: 8 }) {
              Text(this.model.answeredQuestion).fontSize(16).width('100%')
              Text(`${this.model.report.plan.startDate} 至 ${this.model.report.plan.endDate}`).fontSize(14).width('100%')
              Text(`范围：${this.model.report.plan.accountType === -1 ? '收支' : this.model.report.plan.accountType === 0 ? '支出' : '收入'} · ${this.model.report.plan.category === '' ? '全部分类' : this.label(this.model.report.plan.category)}`)
                .fontSize(12).width('100%')
              if (this.model.report.plan.minMinor > 0) {
                Text(`${this.model.report.plan.minOperator === 'gt' ? '超过' : '至少'} ¥${Money.format(this.model.report.plan.minMinor)}`).fontSize(12).width('100%')
              }
              if (this.model.report.plan.maxMinor > 0) {
                Text(`${this.model.report.plan.maxOperator === 'lt' ? '低于' : '至多'} ¥${Money.format(this.model.report.plan.maxMinor)}`).fontSize(12).width('100%')
              }
              Text(`匹配 ${this.model.report.count} 笔 · 收入 ¥${Money.format(this.model.report.incomeMinor)} · 支出 ¥${Money.format(this.model.report.expenseMinor)}`)
                .fontSize(15).width('100%')
              Text(`净收支 ¥${Money.format(this.model.report.incomeMinor - this.model.report.expenseMinor)}（筛选后收入－支出，不代表账户余额）`).fontSize(12).width('100%')
              if (this.model.report.count === 0) { Text('没有符合条件的账目，请调整日期或筛选条件。').fontColor('#667085').fontSize(13) }
              ForEach(this.model.report.categories, (category: AnalysisCategory) => {
                Text(`${category.accountType === 0 ? '支出' : '收入'} · ${this.label(category.category)}：¥${Money.format(category.amountMinor)}（${category.count} 笔）`).fontSize(13).width('100%')
              }, (category: AnalysisCategory) => `${category.accountType}:${category.category}`)
              if (this.model.report.plan.kind === 'trend') {
                ForEach(this.model.report.months, (month: AnalysisMonth) => {
                  Text(`${month.period}：收入 ¥${Money.format(month.incomeMinor)}，支出 ¥${Money.format(month.expenseMinor)}`).fontSize(13).width('100%')
                }, (month: AnalysisMonth) => month.period)
              }
              Button('查看相关账目').width('100%').enabled(this.model.report.count > 0).onClick(() => this.recordsVisible = true)
              Text('结果保留自上次查询，账目变更后请重新查询。').fontSize(12).fontColor('#667085').width('100%')
              if (this.model.report.invalidCount > 0) { Text(`全库有 ${this.model.report.invalidCount} 条日期或金额无效的流水未参与查询。`).fontSize(12).fontColor('#B54708') }
            }.width('100%').padding(14).backgroundColor(Color.White).borderRadius(16)
            Text('生成 AI 解读会发送当前查询条件、分类与逐月汇总，不发送单笔流水、ID 或备注。AI 仅选择程序核验过的结论和建议。').fontSize(12).fontColor('#667085').width('100%')
            Button('生成 AI 解读（发送汇总）').width('100%').enabled(!this.model.busy && this.model.report.count > 0).onClick(() => this.model.explain())
          }
          if (this.model.explanation) {
            Text(this.model.explanation.mode === 'test' ? '联调桩解读（非真实模型）' : 'DeepSeek 解读').fontSize(16).width('100%')
            ForEach(this.model.explanation.observations.concat(this.model.explanation.suggestions), (item: AnalysisItem) => {
              Text(item.text).fontSize(14).width('100%').padding(12).backgroundColor(Color.White).borderRadius(12)
            }, (item: AnalysisItem) => item.code)
          }
        }.width('100%').padding({ bottom: 16 })
      }.width('100%').layoutWeight(1).align(Alignment.TopStart)
    }.width('100%').height('100%').padding(14).backgroundColor('#F1F3F5')
    .bindSheet($$this.recordsVisible, this.records, { height: SheetSize.LARGE, showClose: false, dragBar: false })
  }
}
