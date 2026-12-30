import { VoiceViewModel } from './VoiceViewModel';

@Component
export struct HomeVoiceButton {
  @ObjectLink voice: VoiceViewModel;
  @Prop locked: boolean = false;
  onReview: () => void = () => {};
  aboutToDisappear(): void { this.voice.cancelHold(); }
  private release(): void { if (this.voice.releaseHold()) this.onReview(); }
  build() {
    Column({ space: 4 }) {
      Button({ type: ButtonType.Circle }) {
        Image($rawfile('microphone.svg')).width(27).height(27)
      }.width(48).height(48)
        .backgroundColor(this.voice.phase === 'listening' ? '#D04A35' : '#245BDB')
        .enabled(!this.locked)
        .accessibilityText('语音记账，长按录音，松手识别；轻点打开文字核对')
        .onClick(() => { if (!this.voice.active) this.onReview(); })
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Up) this.release();
          if (event.type === TouchType.Cancel) this.voice.cancelHold();
        })
        .gesture(LongPressGesture({ repeat: false, duration: 300 })
          .onAction(() => { if (this.voice.transcript.trim() !== '') this.onReview(); else this.voice.beginHold(); })
          .onActionEnd(() => this.release())
          .onActionCancel(() => this.voice.cancelHold()))
      Text(this.voice.phase === 'listening' ? `${this.voice.recordedSeconds.toFixed(1)}s · 松手识别` :
        this.voice.phase === 'preparing' || this.voice.phase === 'permission' ? '正在准备…' :
        this.voice.phase === 'finishing' ? '正在转写…' : '长按说话')
        .fontSize(10).fontColor('#475467').width(100).textAlign(TextAlign.Center)
    }.width(48).height(70)
  }
}
