import { VoiceViewModel } from './VoiceViewModel';
import { AssistantViewModel } from '../../assistant/presentation/AssistantViewModel';

@Component
export struct VoiceInputPanel {
  @ObjectLink voice: VoiceViewModel;
  @ObjectLink ledger: AssistantViewModel;

  aboutToDisappear(): void { this.voice.cancel('离开页面，已取消本次语音录入。'); }

  build() {
    Column({ space: 8 }) {
      Text('识别文字').fontSize(16).fontWeight(FontWeight.Medium).width('100%')
      Text('首页长按麦克风录音，松手转写。音频只发送至配置的本地服务，不保存；核对文字后加入输入框，点击解析才交给 DeepSeek。')
        .fontSize(12).fontColor('#667085').width('100%')
      if (this.voice.unavailableReason !== '') {
        Text(this.voice.unavailableReason).fontSize(13).fontColor('#B54708').width('100%')
      }
      if (this.voice.active) {
        Row({ space: 8 }) {
          Text('正在识别，请稍候…').fontSize(13).layoutWeight(1)
          Button('取消').backgroundColor('#98A2B3').onClick(() => this.voice.cancel())
        }.width('100%')
        Text(`已采集 ${this.voice.recordedSeconds.toFixed(1)} 秒 · 输入音量 ${this.voice.inputLevel}%`)
          .fontSize(12).fontColor('#667085').width('100%')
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
