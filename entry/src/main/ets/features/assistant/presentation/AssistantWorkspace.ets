import { AssistantViewModel } from './AssistantViewModel';
import { AssistantPanel } from './AssistantPanel';
import { AnalysisViewModel } from '../../analysis/presentation/AnalysisViewModel';
import { AnalysisPanel } from '../../analysis/presentation/AnalysisPanel';
import { VoiceViewModel } from '../../voice/presentation/VoiceViewModel';

@Component
export struct AssistantWorkspace {
  @ObjectLink ledger: AssistantViewModel;
  @ObjectLink analysis: AnalysisViewModel;
  @ObjectLink voice: VoiceViewModel;
  @State private section: number = 0;
  build() {
    Column() {
      Row({ space: 8 }) {
        Button('文字/语音记账').layoutWeight(1).backgroundColor(this.section === 0 ? '#245BDB' : '#98A2B3').onClick(() => this.section = 0)
        Button('消费分析').layoutWeight(1).backgroundColor(this.section === 1 ? '#245BDB' : '#98A2B3').onClick(() => this.section = 1)
      }.width('100%').padding({ left: 14, right: 14, top: 8 })
      Column() {
        if (this.section === 0) { AssistantPanel({ model: this.ledger, voice: this.voice }) }
        else { AnalysisPanel({ model: this.analysis }) }
      }.width('100%').layoutWeight(1)
    }.width('100%').height('100%').backgroundColor('#F1F3F5')
  }
}
