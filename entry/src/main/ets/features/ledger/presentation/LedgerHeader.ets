@Component
export struct LedgerHeader {
  onEdit: () => void = () => {};

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Text('知余').fontSize(30).fontWeight(FontWeight.Medium).fontFamily('HarmonyOS Sans SC')
        .letterSpacing(6).fontColor('#1D2939')
      Row() {
        Blank()
        Button({ type: ButtonType.Normal }) {
          Image($rawfile('ic_public_edit.svg')).width(24).height(24)
        }.width(44).height(44).backgroundColor(Color.Transparent).borderRadius(12).onClick(() => this.onEdit())
      }.width('100%')
    }.width('100%').height(60).padding({ left: 12, right: 12 })
  }
}
