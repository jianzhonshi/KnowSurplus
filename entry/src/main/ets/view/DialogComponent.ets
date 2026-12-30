import { CategoryPicker } from '../common/categories/CategoryPicker';
import { Money } from '../common/utils/Money';


import AccountData from '../viewmodel/AccountData';
import AccountItem from '../viewmodel/AccountItem';
import CommonConstants from '../common/constants/CommonConstants';
import { PayList, EarnList, TextList } from '../viewmodel/AccountList';
import { LedgerDate } from '../features/ledger/domain/LedgerDate';


@CustomDialog
export struct DialogComponent {
  controller?: CustomDialogController;
  @Link isInsert: boolean;
  @Link newAccount: AccountData;
  confirm?: (isInsert: boolean, newAccount: AccountData) => Promise<boolean>;
  private scroller: Scroller = new Scroller();
  @State inputAmount: string = '';
  @State payList: Array<AccountItem> = PayList;
  @State earnList: Array<AccountItem> = EarnList;
  @State bgColor: string = '';
  @State curIndex: number = 0;
  @State curType: string = '';
  @State entryDate: string = '';
  @State saving: boolean = false;
  @State errorMessage: string = '';

  private async submit(): Promise<void> {
    if (this.saving) return;
    this.errorMessage = '';
    if (this.newAccount.typeText === '' || this.curIndex !== this.newAccount.accountType) {
      this.errorMessage = '请选择收入或支出分类';
      return;
    }
    this.saving = true;
    try {
      const account: AccountData = {
        id: this.newAccount.id, accountType: this.newAccount.accountType,
        typeText: this.newAccount.typeText, amountMinor: Money.parse(this.inputAmount), time: this.entryDate
      };
      if (this.confirm && await this.confirm(this.isInsert, account)) this.controller?.close();
      else this.errorMessage = '保存失败，填写内容已保留，请重试；原记录被删除时请返回后重新新增';
    } catch (error) {
      this.errorMessage = (error as Error).message || '保存失败，填写内容已保留，请重试';
    } finally { this.saving = false; }
  }

  @Builder
  /**
   * 构建选项卡界面的函数
   *
   * 该函数用于根据传入的索引值构建一个选项卡界面，索引值决定了当前显示的内容
   *
   * @param index 选项卡的索引值，用于决定显示的内容
   * @returns 返回构建的选项卡界面元素
   */
  TabBuilder(index: number) {
    // 定义一个列布局，用于容纳选项卡的文本内容
    Column() {
      // 根据索引值显示不同的文本内容，索引为0时显示支付文本，否则显示收入文本
      Text(index === 0 ? $r('app.string.pay_text') : $r('app.string.income_text'))
        // 设置文本字体大小
        .fontSize($r('app.float.font_size_M'))
        // 根据当前选项卡是否为选中状态，设置文本颜色，选中时显示主色调，否则显示灰色
        .fontColor(this.curIndex === index ? $r('app.color.main_color') : Color.Gray)
    }
    // 设置列布局的宽度
    .width($r('app.float.component_size_LM'))
    // 设置列布局的内边距，顶部和底部分别设置不同的边距值
    .padding({ top: $r('app.float.edge_size_LM'), bottom: $r('app.float.edge_size_S') })
    // 设置列布局的外边距，底部设置边距值
    .margin({ bottom: $r('app.float.edge_size_S') })
    // 设置列布局的边框，只有在当前选项卡为选中状态时，底部边框才显示，否则不显示
    .border({
      width: { bottom: this.curIndex === index ? $r('app.float.border_size_M') : '' },
      color: this.curIndex === index ? $r('app.color.main_color') : Color.White
    })
  }
  showDatePickerDialog(): void {
    if (this.saving) return;
    const selected = LedgerDate.parse(this.entryDate) ?? new Date();
    this.getUIContext().showDatePickerDialog({
      start: new Date(2000, 0, 1), end: new Date(2100, 11, 31),
      selected: selected, lunar: false,
      onDateAccept: (value: Date) => {
        this.entryDate = LedgerDate.storage(value);
        // Retain the selection even if the outer dialog re-enters its lifecycle.
        this.newAccount.time = this.entryDate;
      }
    });
  }

  aboutToAppear(): void {
    this.inputAmount = this.newAccount.amountMinor > 0 ? Money.format(this.newAccount.amountMinor) : '';
    this.curIndex = this.newAccount.accountType;
    this.curType = this.newAccount.typeText;
    this.entryDate = LedgerDate.storage(LedgerDate.parse(this.newAccount.time) ?? new Date());
    this.newAccount.time = this.entryDate;
  }


  /**
   * 选择账户类型
   *
   * 该方法用于在给定的账户项中选择一个账户类型，并将该类型的相关信息赋值给新账户对象
   * 主要用于在用户选择了一个特定的账户类型后，更新新账户对象的类型信息
   *
   * @param item 被选中的账户项，包含账户类型和类型文本
   */
  selectAccount(item: AccountItem) {
    if (this.saving) return;
    // 将选中项的账户类型赋值给新账户的账户类型
    this.newAccount.accountType = item.accountType;
    // 将选中项的类型文本赋值给新账户的类型文本
    this.newAccount.typeText = item.typeText;
    // 更新当前选择的类型文本
    this.curType = item.typeText;
  }

  build() {
    Column({ space: 12 }) {
      Row({ space: 12 }) {
        Button('支出').backgroundColor(this.curIndex === 0 ? '#245BDB' : '#98A2B3').enabled(!this.saving).onClick(() => this.curIndex = 0)
        Button('收入').backgroundColor(this.curIndex === 1 ? '#245BDB' : '#98A2B3').enabled(!this.saving).onClick(() => this.curIndex = 1)
        Blank()
        Button('取消').enabled(!this.saving).onClick(() => this.controller?.close())
      }.width('100%')
      Scroll() {
        CategoryPicker({ accountType: this.curIndex, selected: this.curType, locked: this.saving,
          onSelect: (key: string) => { this.curType = key; this.newAccount.typeText = key; this.newAccount.accountType = this.curIndex; } })
      }.width('100%').layoutWeight(1).align(Alignment.TopStart)
      Row() {
        Text('金额（元）').width(80)
        TextInput({ text: this.inputAmount, placeholder: '请输入金额' }).type(InputType.NUMBER_DECIMAL).layoutWeight(1)
          .enabled(!this.saving).onChange((value: string) => this.inputAmount = value)
      }.width('100%')
      Button(LedgerDate.caption(this.entryDate)).width('100%').enabled(!this.saving).onClick(() => this.showDatePickerDialog())
      if (this.errorMessage !== '') { Text(this.errorMessage).fontSize(12).fontColor('#B42318').width('100%') }
      Button(this.saving ? '保存中…' : '确定').width('100%').enabled(!this.saving).onClick(() => this.submit())
    }.width('100%').height('78%').padding(16).backgroundColor(Color.White).borderRadius({ topLeft: 20, topRight: 20 })
  }
}
