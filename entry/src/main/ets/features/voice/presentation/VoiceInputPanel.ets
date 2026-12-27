import { VoiceViewModel } from './VoiceViewModel';
import { AssistantViewModel } from '../../assistant/presentation/AssistantViewModel';

@Component
export struct VoiceInputPanel {
  @ObjectLink voice: VoiceViewModel;
  @ObjectLink ledger: AssistantViewModel;

  aboutToDisappear(): void { this.voice.cancel('离开页面，已取消本次语音录入。'); }

  build() {
    Column({ space: 8 }) {
      Text('语音录入 · 普通话').fontSize(16).fontWeight(FontWeight.Medium).width('100%')
      Text('使用系统离线识别。首次开始时申请麦克风权限；仅在点击解析后发送文字，不保存或上传录音。')
        .fontSize(12).fontColor('#667085').width('100%')
      if (this.voice.unavailableReason !== '') {
        Text(this.voice.unavailableReason).fontSize(13).fontColor('#B54708').width('100%')
      }
      if (!this.voice.active) {
        Button(this.voice.unavailableReason === '' ? '开始语音录入' : '当前设备不支持语音识别').width('100%')
          .enabled(!this.ledger.busy && this.voice.transcript.trim() === '' && this.voice.unavailableReason === '')
          .onClick(() => this.voice.start())
      } else {
        Row({ space: 8 }) {
          Button(this.voice.phase === 'listening' ? '结束并识别' : this.voice.phase === 'finishing' ? '整理结果…' : '正在准备…')
            .layoutWeight(1).enabled(this.voice.phase === 'listening').onClick(() => this.voice.finish())
          Button('取消').backgroundColor('#98A2B3').onClick(() => this.voice.cancel())
        }.width('100%')
      }
      if (this.voice.transcript !== '') {
        TextArea({ text: this.voice.transcript, placeholder: '识别文字' }).height(88).maxLength(2000)
          .enabled(!this.voice.active && !this.ledger.busy).onChange((value: string) => this.voice.edit(value))
        Row({ space: 8 }) {
          Button('加入下方输入框').layoutWeight(1).enabled(!this.voice.active && !this.ledger.busy)
            .onClick(() => this.ledger.text = this.voice.appendTo(this.ledger.text))
          Button('清除').backgroundColor('#98A2B3').enabled(!this.voice.active && !this.ledger.busy)
            .onClick(() => this.voice.discard())
        }.width('100%')
      }
      if (this.voice.message !== '') {
        Text(this.voice.message).fontSize(12).fontColor('#245BDB').width('100%')
      }
    }.width('100%').padding(12).backgroundColor(Color.White).borderRadius(12)
  }
}
