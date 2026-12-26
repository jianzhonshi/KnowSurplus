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

  // 构建方法，用于创建和配置用户界面组件
  build() {
    // 定义一个列组件，包含一个图像，并且点击该图像可以关闭当前控制器
    Column() {
      // 加载并显示一个名为'half.png'的图像
      Image($rawfile('half.png'))// 设置图像的宽度
        .width($r('app.float.component_size_L'))// 设置图像的高度
        .height($r('app.float.component_size_S'))// 当图像被点击时，关闭当前控制器（如果存在）
        .onClick(() => {
          if (!this.saving) this.controller?.close();
        })


      /**
       * 创建一个标签页组件，用于展示不同类型的账户信息
       * @param {Object} props - 组件属性对象
       * @param {number} props.index - 当前激活的标签页索引
       * @param {string[]} props.payList - 支付账户列表
       * @param {string[]} props.earnList - 收入账户列表
       * @param {function} props.selectAccount - 选择账户时的回调函数
       * @param {function} props.TabBuilder - 用于构建标签栏的函数
       */
      Tabs({ barPosition: BarPosition.Start, index: this.curIndex }) {
        // 构建第一个标签页的内容，展示支付账户信息
        TabContent() {
          Scroll(this.scroller) {
            Row() {
              ForEach(this.payList, (item: AccountItem) => {
                Column() {
                  // 根据当前选中的类型决定显示哪个图标
                  Image(this.curType === item.typeText ? item.iconSelected : item.icon)
                    .width($r('app.float.image_size'))
                    .aspectRatio(CommonConstants.FULL_SIZE)

                  // 显示账户类型的文本，高亮当前选中的类型
                  Text(TextList[item.typeText])
                    .fontSize($r('app.float.font_size_S'))
                    .fontColor(this.curType === item.typeText ? Color.White : $r('app.color.main_color'))
                    .margin({ top: $r('app.float.edge_size_S') })
                }
                .width($r('app.float.component_size_LP'))
                .aspectRatio(CommonConstants.FULL_SIZE)
                .padding({ top: $r('app.float.edge_size_M') })
                .margin({ top: $r('app.float.edge_size_MP'), left: $r('app.float.edge_size_M') })
                .align(Alignment.TopStart)
                .backgroundColor(this.curType === item.typeText ? $r('app.color.main_color') :
                $r('app.color.background_color'))
                .borderRadius($r('app.float.radius_size_S'))
                .onClick(() => {
                  this.selectAccount(item);
                })
              })
            }
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
        }
        .tabBar(this.TabBuilder(0))
        .margin({ bottom: $r('app.float.edge_size_LP') })

        // 构建第二个标签页的内容，展示收入账户信息
        TabContent() {
          Scroll(this.scroller) {
            Row() {
              ForEach(this.earnList, (item: AccountItem) => {
                Column() {
                  // 根据当前选中的类型决定显示哪个图标
                  Image(this.curType === item.typeText ? item.iconSelected : item.icon)
                    .width($r('app.float.image_size'))
                    .aspectRatio(CommonConstants.FULL_SIZE)

                  // 显示账户类型的文本，高亮当前选中的类型
                  Text(TextList[item.typeText])
                    .fontSize($r('app.float.font_size_S'))
                    .fontColor(this.curType === item.typeText ? Color.White : $r('app.color.main_color'))
                    .margin({ top: $r('app.float.edge_size_S') })
                }
                .width($r('app.float.component_size_LP'))
                .aspectRatio(CommonConstants.FULL_SIZE)
                .padding({ top: $r('app.float.edge_size_M') })
                .margin({ top: $r('app.float.edge_size_MP'), left: $r('app.float.edge_size_M') })
                .align(Alignment.TopStart)
                .backgroundColor(this.curType === item.typeText ? $r('app.color.main_color') :
                $r('app.color.background_color'))
                .borderRadius($r('app.float.radius_size_S'))
                .onClick(() => {
                  this.selectAccount(item);
                })
              })
            }
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
        }
        // 设置底部标签栏，参数为1表示这是标签栏的第1个子项
        .tabBar(this.TabBuilder(1))
        // 设置底部边距为全局浮动物体边缘大小的LP值，以确保不会与底部其他元素重叠
        .margin({ bottom: $r('app.float.edge_size_LP') })
      }
      // 设置宽度为全屏宽度
      .width(CommonConstants.FULL_WIDTH)
      // 设置高度为标签栏的标准高度
      .height(CommonConstants.TABS_HEIGHT)
      // 设置为水平方向，因为默认就是水平方向，所以这里主要是为了强调或未来可能的改变预留
      .vertical(false)
      // 设置标签栏模式为固定模式，以确保在滚动时标签栏保持不动
      .barMode(BarMode.Fixed).enabled(!this.saving)
      // 当标签切换时触发onChange回调，更新当前标签索引
      .onChange((index) => {
        // 将当前索引设置为切换到的标签索引
        this.curIndex = index;
      })

      // 标签在左，金额和日期在右，保持每行垂直居中。
      Column() {
        Row() {
          Text($r('app.string.count_text'))
            .width(64)
            .fontSize($r('app.float.font_size_M'))
            .fontColor(Color.Black)

          TextInput({
            placeholder: $r('app.string.input_text'),
            text: this.inputAmount
          })
            .layoutWeight(1)
            .height(48)
            .fontSize($r('app.float.font_size_M'))
            .textAlign(TextAlign.End)
            .padding({ left: 12, right: 0 })
            .backgroundColor(Color.Transparent)
            .type(InputType.NUMBER_DECIMAL).enabled(!this.saving)
            .onChange((value: string) => {
              this.inputAmount = value;
            })
        }
        .width(CommonConstants.FULL_WIDTH)
        .height(52)
        .alignItems(VerticalAlign.Center)
        .border({ width: { bottom: 0.5 }, color: '#F1F3F5' })

        Row() {
          Text($r('app.string.Time'))
            .width(64)
            .fontSize($r('app.float.font_size_M'))
            .fontColor(Color.Black)

          Text(LedgerDate.caption(this.entryDate))
            .layoutWeight(1)
            .fontSize($r('app.float.font_size_M'))
            .textAlign(TextAlign.End)
            .maxLines(1)
        }
        .width(CommonConstants.FULL_WIDTH)
        .height(52)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.showDatePickerDialog();
        })
      }
      .width(CommonConstants.FULL_WIDTH)
      .padding({
        left: $r('app.float.font_size_L'),
        right: $r('app.float.font_size_L'),
        top: $r('app.float.edge_size_S')
      })

      /**
       * 创建一个确认按钮，用于在界面中确认操作
       * 该按钮根据当前的语言资源文件设置确认文本，并在点击时执行确认逻辑
       * 如果账户类型文本为空或当前索引与新账户的账户类型不匹配，则显示提示信息
       * 金额校验后等待数据库保存结果；成功关闭，失败保留草稿并展示提示。
       */
      Column() {
        if (this.errorMessage !== '') {
          Text(this.errorMessage).fontSize(12).fontColor('#B42318').padding({ left: 12, right: 12, bottom: 8 })
        }
        Button() {
          Text(this.saving ? '保存中…' : $r('app.string.confirm_text'))
            .fontSize($r('app.float.font_size_M'))
            .fontColor(Color.White)
        }
        .width(CommonConstants.FULL_WIDTH)
        .height($r('app.float.component_size_M'))
        .enabled(!this.saving)
        .onClick(() => this.submit())
      }
      
      // 设置布局权重为充满整个屏幕
      .layoutWeight(CommonConstants.FULL_SIZE)
      // 设置底部、左边和右边的内边距为字体大小L
      .padding({
        bottom: $r('app.float.font_size_L'),
        left: $r('app.float.font_size_L'),
        right: $r('app.float.font_size_L')
      })
      // 设置内容对齐方式为末尾对齐
      .justifyContent(FlexAlign.End)
    }
    // 设置宽度为充满整个屏幕
    .width(CommonConstants.FULL_WIDTH)
    // 设置高度为对话框标准高度
    .height(CommonConstants.DIALOG_HEIGHT)
    // 设置圆角边框，只在顶部的左右两个角有圆角
    .borderRadius({ topLeft: $r('app.float.font_size_L'), topRight: $r('app.float.font_size_L') })
    // 设置背景颜色为白色
    .backgroundColor(Color.White)
    // 设置对齐方式为屏幕的右下角
    .align(Alignment.BottomEnd)
  }
}
