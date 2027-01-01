import { VoiceViewModel } from './VoiceViewModel';
import { AssistantViewModel } from '../../assistant/presentation/AssistantViewModel';

@Observed
export class HomeVoiceFlow {
  visible: boolean = false;
  processing: boolean = false;
  private revision: number = 0;
  private voice: VoiceViewModel;
  private assistant: AssistantViewModel;

  constructor(voice: VoiceViewModel, assistant: AssistantViewModel) {
    this.voice = voice;
    this.assistant = assistant;
  }

  begin(): void {
    if (this.processing || this.assistant.busy || this.voice.active) return;
    this.visible = true;
    if (this.assistant.session && !this.assistant.saved && this.assistant.session.entries.length > 0) {
      this.assistant.notice = '请先确认或放弃已有待确认账目，再开始下一次录音。';
      return;
    }
    this.assistant.errorMessage = '';
    this.assistant.notice = '';
    this.voice.discard();
    this.voice.beginHold();
  }

  async release(): Promise<void> {
    if (!this.voice.releaseHold() || this.processing) return;
    this.processing = true;
    const revision = ++this.revision;
    try {
      const text = await this.voice.waitForResult();
      if (revision !== this.revision || text === '') return;
      await this.assistant.restore();
      if (revision !== this.revision) return;
      this.assistant.text = text;
      await this.assistant.parse();
    } finally {
      if (revision === this.revision) this.processing = false;
    }
  }

  close(): void {
    ++this.revision;
    this.voice.cancel();
    this.processing = false;
    this.visible = false;
  }

  async confirm(): Promise<boolean> {
    if (this.assistant.busy || this.processing || !this.assistant.session || this.assistant.saved) return false;
    await this.assistant.confirm();
    if (!this.assistant.saved) return false;
    this.voice.discard();
    this.close();
    return true;
  }
}
