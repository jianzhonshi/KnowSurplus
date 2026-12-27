import { AssistantDraft } from '../domain/AssistantModels';
import { AssistantViewModel } from './AssistantViewModel';
import { AssistantDraftCard } from './AssistantDraftCard';
import { VoiceViewModel } from '../../voice/presentation/VoiceViewModel';
import { VoiceInputPanel } from '../../voice/presentation/VoiceInputPanel';

@Component
export struct AssistantPanel {
  @ObjectLink model: AssistantViewModel;
  @ObjectLink voice: VoiceViewModel;
  @State private serverUrl: string = '';
  @State private accessToken: string = '';
  @State private settingsVisible: boolean = false;

  async aboutToAppear(): Promise<void> {
    await this.model.restore();
    this.serverUrl = this.model.connection.serverUrl;
    this.accessToken = this.model.connection.accessToken;
  }

  build() {
    Column({ space: 10 }) {
      Row() {
        Text('AI 记账').fontSize(23).fontWeight(FontWeight.Bold).layoutWeight(1)
        Button('连接设置').fontSize(12).enabled(!this.model.busy).onClick(() => this.settingsVisible = !this.settingsVisible)
      }.width('100%')
      Scroll() {
        Column({ space: 12 }) {
          if (this.settingsVisible) {
            Column({ space: 8 }) {
              Text('DeepSeek 密钥只配置在服务端。模拟器本机联调需建立 HDC 反向端口。').fontSize(12).fontColor('#667085')
              TextInput({ text: this.serverUrl, placeholder: '解析服务地址' }).enabled(!this.model.busy)
                .onChange((value: string) => this.serverUrl = value)
              TextInput({ text: this.accessToken, placeholder: '服务访问令牌（可选，非模型密钥）' })
                .type(InputType.Password).enabled(!this.model.busy).onChange((value: string) => this.accessToken = value)
              Button('保存连接').enabled(!this.model.busy).onClick(() => this.model.configure(this.serverUrl, this.accessToken))
            }.width('100%').padding(12).backgroundColor(Color.White).borderRadius(12)
          }
          Text('点击解析会将本次文字和参考日期发送至你配置的服务端，由 DeepSeek 提取账目信息；不上传已有流水。请核对卡片，确认后才保存。')
            .fontSize(12).fontColor('#667085').width('100%')
          VoiceInputPanel({ voice: this.voice, ledger: this.model })
          TextArea({ text: this.model.text, placeholder: '例如：昨天午饭十八块五，今天打车二十元' })
            .height(112).maxLength(2000).enabled(!this.model.busy)
            .onChange((value: string) => this.model.text = value)
          Button(this.model.busy ? '处理中…' : '解析为待确认账目').width('100%').enabled(!this.model.busy && !this.voice.active)
            .onClick(() => this.model.parse())
          if (this.model.errorMessage !== '') {
            Text(this.model.errorMessage).fontSize(13).fontColor('#B42318').width('100%')
          }
          if (this.model.notice !== '') {
            Text(this.model.notice).fontSize(13).fontColor('#245BDB').width('100%')
          }
          if (this.model.session) {
            Text(`参考日期：${this.model.session.referenceDate} · ${this.model.session.mode === 'test' ? '联调桩（非真实模型）' : 'DeepSeek Flash'}`)
              .fontSize(12).fontColor('#667085').width('100%')
            ForEach(this.model.session.warnings, (warning: string) => {
              Text(warning).fontSize(12).fontColor('#B54708').width('100%')
            }, (warning: string) => warning)
            ForEach(this.model.session.entries, (entry: AssistantDraft) => {
              AssistantDraftCard({ draft: entry, locked: this.model.busy || this.model.saved,
                onChange: (field: string, value: string) => this.model.edit(entry.id, field, value) })
            }, (entry: AssistantDraft) => entry.id)
            Button(this.model.saved ? '本批次已入账' : '确认勾选账目入账').width('100%')
              .enabled(!this.model.busy && !this.model.saved && this.model.session.entries.length > 0)
              .onClick(() => this.model.confirm())
            Button(this.model.saved ? '清除卡片，开始下一批' : '放弃本批次（不入账）').width('100%')
              .backgroundColor('#98A2B3').enabled(!this.model.busy).onClick(() => this.model.discard())
          }
        }.width('100%').padding({ bottom: 16 })
      }.width('100%').layoutWeight(1).align(Alignment.TopStart)
    }.width('100%').height('100%').padding(14).backgroundColor('#F1F3F5')
  }
}
