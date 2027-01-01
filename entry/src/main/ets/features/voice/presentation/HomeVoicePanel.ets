import { HomeVoiceFlow } from './HomeVoiceFlow';
import { VoiceViewModel } from './VoiceViewModel';
import { AssistantViewModel } from '../../assistant/presentation/AssistantViewModel';
import { AssistantDraftCard } from '../../assistant/presentation/AssistantDraftCard';
import { AssistantDraft } from '../../assistant/domain/AssistantModels';
import { VoiceServiceCheck } from '../data/VoiceServiceCheck';

@Component
export struct HomeVoicePanel {
  @ObjectLink flow: HomeVoiceFlow;
  @ObjectLink voice: VoiceViewModel;
  @ObjectLink model: AssistantViewModel;
  @State private settings: boolean = false;
  @State private url: string = '';
  @State private token: string = '';
  @State private connectionCheck: VoiceServiceCheck = new VoiceServiceCheck();
  onSaved: () => void = () => {};

  build() {
    Column({ space: 8 }) {
      Row() {
        Text('语音记账').fontSize(19).fontWeight(FontWeight.Bold).layoutWeight(1)
        Button('设置').fontSize(12).enabled(!this.voice.active && !this.flow.processing && !this.model.busy)
          .onClick(() => { this.url = this.model.connection.serverUrl; this.token = this.model.connection.accessToken; this.settings = !this.settings; })
        Button('关闭').fontSize(12).enabled(!this.model.busy).onClick(() => this.flow.close())
      }.width('100%')
      Scroll() {
        Column({ space: 10 }) {
          if (this.settings) {
            TextInput({ text: this.url, placeholder: '语音与记账服务地址' }).onChange((value: string) => this.url = value)
            TextInput({ text: this.token, placeholder: '服务访问令牌' }).type(InputType.Password).onChange((value: string) => this.token = value)
            Button('保存连接').enabled(!this.model.busy).onClick(() => this.model.configure(this.url, this.token))
            Button('检测连接').enabled(!this.connectionCheck.busy)
              .onClick(() => this.connectionCheck.check({ serverUrl: this.url, accessToken: this.token }))
          }
          if (this.voice.active) {
            Text(this.voice.phase === 'listening' ? `正在录音 ${this.voice.recordedSeconds.toFixed(1)} 秒 · 松手识别` : this.voice.message || '正在准备麦克风…')
              .fontSize(15).fontColor('#245BDB').width('100%')
            if (this.voice.phase === 'listening') {
              Progress({ value: this.voice.inputLevel, total: 100 }).width('100%')
              Text(this.voice.inputLevel > 0 ? '已收到麦克风声音' : '暂未收到声音，请检查电脑麦克风和模拟器音频输入').fontSize(12).fontColor('#667085')
            }
          } else if (this.voice.message !== '') {
            Text(this.voice.message).fontSize(13).fontColor('#667085').width('100%')
          }
          if (this.voice.transcript !== '') {
            Text('识别结果').fontSize(14).width('100%')
            Text(this.voice.transcript).fontSize(16).width('100%')
          }
          if (this.model.busy) { Text('正在提取金额、日期和分类…').fontColor('#245BDB') }
          if (this.model.errorMessage !== '') { Text(this.model.errorMessage).fontColor('#B42318').fontSize(13) }
          if (this.model.notice !== '') { Text(this.model.notice).fontColor('#245BDB').fontSize(13) }
          if (this.connectionCheck.message !== '') { Text(this.connectionCheck.message).fontSize(13).fontColor('#475467') }
          if (this.model.session && (!this.model.saved || this.model.session.text === this.voice.transcript) && !this.voice.active && !this.flow.processing) {
            ForEach(this.model.session.warnings, (warning: string) => { Text(warning).fontSize(12).fontColor('#B54708') })
            ForEach(this.model.session.entries, (entry: AssistantDraft) => {
              AssistantDraftCard({ draft: entry, locked: this.model.busy || this.model.saved,
                onChange: (field: string, value: string) => this.model.edit(entry.id, field, value) })
            }, (entry: AssistantDraft) => entry.id)
            Button(this.model.saved ? '已入账' : '确认入账').width('100%').enabled(!this.model.busy && !this.model.saved)
              .onClick(async () => { await this.model.confirm(); if (this.model.saved) this.onSaved(); })
            Button(this.model.saved ? '清除卡片，继续说话' : '放弃本批次').width('100%').enabled(!this.model.busy)
              .onClick(async () => { await this.model.discard(); this.voice.discard(); })
          } else if (!this.voice.active && !this.flow.processing && this.voice.transcript !== '') {
            Button('重试解析').onClick(() => this.model.parse())
          }
          if (!this.voice.active && !this.flow.processing) {
            Text('按住下方麦克风重新说话；识别后自动调用 AI 解析，核对并确认才入账。').fontSize(12).fontColor('#667085')
          }
        }.width('100%')
      }.layoutWeight(1).width('100%')
    }.padding(14).width('100%').height('100%').backgroundColor('#F8FAFF').borderRadius(18)
    .border({ width: 1, color: '#D6E0FF' })
  }
}
