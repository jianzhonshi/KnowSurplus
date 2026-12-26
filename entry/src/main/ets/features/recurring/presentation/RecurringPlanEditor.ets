import { PlanDraft } from '../domain/RecurringModels';
import { MonthlySchedule } from '../domain/MonthlySchedule';
import { PayList, TextList } from '../../../viewmodel/AccountList';
import AccountItem from '../../../viewmodel/AccountItem';

@Component
export struct RecurringPlanEditor {
  @Prop draft: PlanDraft;
  @Prop editing: boolean = false;
  @Prop busy: boolean = false;
  @Prop errorMessage: string = '';
  onSave: (draft: PlanDraft) => void = () => {};
  onCancel: () => void = () => {};
  @State name: string = '';
  @State amount: string = '';
  @State category: string = 'games';
  @State day: string = '1';
  @State startsOn: string = '';
  @State endsOn: string = '';

  aboutToAppear(): void {
    this.name = this.draft.name;
    this.amount = this.draft.amountText;
    this.category = this.draft.category;
    this.day = this.draft.dayOfMonth.toString();
    this.startsOn = this.draft.startsOn;
    this.endsOn = this.draft.endsOn;
  }

  private chooseDate(end: boolean): void {
    const value = end ? this.endsOn : this.startsOn;
    DatePickerDialog.show({
      start: new Date(2000, 0, 1), end: new Date(2100, 11, 31),
      selected: value === '' ? new Date() : MonthlySchedule.parseDate(value),
      onDateAccept: (date: Date) => {
        if (end) this.endsOn = MonthlySchedule.dateKey(date);
        else this.startsOn = MonthlySchedule.dateKey(date);
      }
    });
  }

  build() {
    Column({ space: 12 }) {
      Text(this.editing ? '修改周期计划' : '新建周期计划').fontSize(22).fontWeight(FontWeight.Bold).width('100%')
      Scroll() {
        Column({ space: 16 }) {
          TextInput({ placeholder: '计划名称，如视频会员', text: this.name }).maxLength(40)
            .onChange((value: string) => this.name = value).enabled(!this.busy)
          Row() {
            Text('金额（元）').width(92).fontSize(15)
            TextInput({ placeholder: '如 25.00', text: this.amount }).layoutWeight(1)
              .type(InputType.NUMBER_DECIMAL).textAlign(TextAlign.End).enabled(!this.busy)
              .onChange((value: string) => this.amount = value)
          }.width('100%')
          Row() {
            Text('每月日期').width(92).fontSize(15)
            TextInput({ placeholder: '1 至 31', text: this.day }).layoutWeight(1)
              .type(InputType.Number).maxLength(2).textAlign(TextAlign.End).enabled(!this.busy)
              .onChange((value: string) => this.day = value)
          }.width('100%')
          Text('支出分类').fontSize(15).width('100%')
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(PayList, (item: AccountItem) => {
              Button(TextList[item.typeText]).fontSize(13).margin({ right: 8, bottom: 8 })
                .backgroundColor(this.category === item.typeText ? '#245BDB' : '#F2F4F7')
                .fontColor(this.category === item.typeText ? Color.White : '#475467')
                .enabled(!this.busy).onClick(() => this.category = item.typeText)
            }, (item: AccountItem) => item.typeText)
          }.width('100%')
          Row() {
            Text('起始日期').fontSize(15)
            Blank()
            Button(this.startsOn).fontSize(14).backgroundColor('#F2F4F7').fontColor('#344054')
              .enabled(!this.editing && !this.busy).onClick(() => this.chooseDate(false))
          }.width('100%')
          Row() {
            Text('结束日期').fontSize(15)
            Blank()
            Button(this.endsOn === '' ? '长期有效' : this.endsOn).fontSize(14)
              .backgroundColor('#F2F4F7').fontColor('#344054').enabled(!this.busy)
              .onClick(() => this.chooseDate(true))
            if (this.endsOn !== '') {
              Button('清除').fontSize(12).margin({ left: 6 }).backgroundColor('#F2F4F7')
                .fontColor('#475467').enabled(!this.busy).onClick(() => this.endsOn = '')
            }
          }.width('100%')
          Text('29、30、31 日在短月份按月末处理。起始日期之前的费用不会生成；选择过去日期会补生成已到期账单。')
            .fontSize(13).fontColor('#667085').lineHeight(20)
          if (this.editing) {
            Text('起始日期创建后不可修改。修改仅影响后续生成的账单，已有待确认账单保留原金额和日期。')
              .fontSize(13).fontColor('#667085').lineHeight(20)
          }
          if (this.errorMessage !== '') {
            Text(this.errorMessage).fontSize(14).fontColor('#B42318').width('100%')
          }
        }.width('100%').padding({ bottom: 16 })
      }.layoutWeight(1).width('100%').scrollBar(BarState.Off)
      Row({ space: 12 }) {
        Button('返回').layoutWeight(1).backgroundColor('#F2F4F7').fontColor('#344054')
          .enabled(!this.busy).onClick(() => this.onCancel())
        Button(this.busy ? '保存中…' : '保存计划').layoutWeight(2).backgroundColor('#245BDB')
          .enabled(!this.busy).onClick(() => this.onSave({
            name: this.name, amountText: this.amount, category: this.category,
            dayOfMonth: Number(this.day), startsOn: this.startsOn, endsOn: this.endsOn
          }))
      }.width('100%')
    }.width('100%').height('100%').padding(24).backgroundColor(Color.White)
  }
}
