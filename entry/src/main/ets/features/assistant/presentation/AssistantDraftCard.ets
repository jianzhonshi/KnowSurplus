import { CategoryPicker } from '../../../common/categories/CategoryPicker';
import { ASSISTANT_CATEGORIES, AssistantCategory, AssistantDraft } from '../domain/AssistantModels';
import { LedgerDate } from '../../ledger/domain/LedgerDate';

@Component
export struct AssistantDraftCard {
  @Prop draft: AssistantDraft;
  @Prop locked: boolean = false;
  onChange: (field: string, value: string) => void = () => {};

  private pickDate(): void {
    this.getUIContext().showDatePickerDialog({
      start: new Date(2000, 0, 1), end: new Date(2100, 11, 31),
      selected: LedgerDate.parse(this.draft.date) ?? new Date(),
      onDateAccept: (date: Date) => this.onChange('date', LedgerDate.storage(date))
    });
  }

  build() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Checkbox({ name: this.draft.id }).select(this.draft.selected).enabled(!this.locked)
          .onChange((value: boolean) => this.onChange('selected', value.toString()))
        Text(`第 ${this.draft.id} 笔`).fontSize(16).layoutWeight(1)
        Button('支出').fontSize(12).backgroundColor(this.draft.accountType === 0 ? '#245BDB' : '#98A2B3')
          .enabled(!this.locked).onClick(() => this.onChange('accountType', '0'))
        Button('收入').fontSize(12).backgroundColor(this.draft.accountType === 1 ? '#245BDB' : '#98A2B3')
          .enabled(!this.locked).onClick(() => this.onChange('accountType', '1'))
      }.width('100%')
      TextInput({ text: this.draft.amountText, placeholder: '金额（元），最多两位小数' })
        .type(InputType.NUMBER_DECIMAL).enabled(!this.locked)
        .onChange((value: string) => this.onChange('amountText', value))
      CategoryPicker({ accountType: this.draft.accountType, selected: this.draft.category, locked: this.locked, onSelect: (key: string) => this.onChange('category', key) })
      Button(this.draft.date === '' ? '请选择记账日期' : LedgerDate.caption(this.draft.date)).fontSize(13)
        .enabled(!this.locked).onClick(() => this.pickDate())
      TextInput({ text: this.draft.note, placeholder: '备注（可选）' }).maxLength(200).enabled(!this.locked)
        .onChange((value: string) => this.onChange('note', value))
      ForEach(this.draft.issues, (issue: string) => {
        Text(issue).fontSize(12).fontColor('#B54708').width('100%')
      }, (issue: string) => issue)
    }.width('100%').padding(14).backgroundColor(Color.White).borderRadius(16)
  }
}
