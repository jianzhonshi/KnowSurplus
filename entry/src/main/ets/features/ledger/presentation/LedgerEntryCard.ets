import { Categories } from '../../../common/categories/Categories';
import AccountData from '../../../viewmodel/AccountData';
import { ImageList, TextList } from '../../../viewmodel/AccountList';
import { LedgerDate } from '../domain/LedgerDate';
import { Money } from '../../recurring/domain/Money';

@Component
export struct LedgerEntryCard {
  @Prop account: AccountData;
  @Prop editing: boolean = false;
  onEdit: () => void = () => {};
  onSelect: (selected: boolean) => void = () => {};

  build() {
    Column({ space: 8 }) {
      Text(LedgerDate.caption(this.account.time)).fontSize(11).fontColor('#98A2B3').width('100%')
      Row({ space: 12 }) {
        Image(ImageList[this.account.typeText] ?? $rawfile('games.png')).width(36).height(36)
        Text(Categories.label(this.account.typeText)).fontSize(15).layoutWeight(1)
        if (this.editing) {
          Toggle({ type: ToggleType.Checkbox }).onChange((value: boolean) => this.onSelect(value))
        } else {
          Text(`${this.account.accountType === 0 ? '−' : '+'}${Money.format(this.account.amountMinor)}`)
            .fontSize(16).fontWeight(FontWeight.Medium)
            .fontColor(this.account.accountType === 0 ? '#D04A35' : '#067647')
        }
      }.width('100%')
      if (this.account.note) {
        Text(this.account.note).fontSize(12).fontColor('#667085').width('100%').maxLines(2)
      }
    }.width('100%').padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .border({ width: { bottom: 0.5 }, color: '#F2F4F7' })
    .onClick(() => { if (!this.editing) this.onEdit(); })
  }
}
