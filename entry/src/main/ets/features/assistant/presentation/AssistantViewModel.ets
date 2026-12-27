import { AssistantConnection, AssistantDraft, AssistantParser, AssistantRepository, AssistantSession } from '../domain/AssistantModels';
import { AssistantValidation } from '../domain/AssistantValidation';
import { LedgerDate } from '../../ledger/domain/LedgerDate';

@Observed
export class AssistantViewModel {
  connection: AssistantConnection = { serverUrl: 'http://127.0.0.1:8765', accessToken: '' };
  text: string = '';
  session?: AssistantSession;
  busy: boolean = false;
  saved: boolean = false;
  errorMessage: string = '';
  notice: string = '';
  private parser: AssistantParser;
  private repository: AssistantRepository;
  private initialized: boolean = false;

  constructor(parser: AssistantParser, repository: AssistantRepository) { this.parser = parser; this.repository = repository; }

  async restore(): Promise<void> {
    if (this.busy || this.initialized) return;
    this.busy = true;
    try {
      this.connection = await this.repository.loadConnection();
      this.session = await this.repository.loadDraft();
      if (this.session) {
        this.text = this.session.text;
        this.saved = (await this.repository.savedIds(this.session.batchId)).length > 0;
        this.notice = this.saved ? '上次批次已入账，不会重复保存' : '已恢复待确认账目';
      }
      this.initialized = true;
    } catch (error) { this.errorMessage = (error as Error).message; }
    finally { this.busy = false; }
  }

  async configure(serverUrl: string, accessToken: string): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    this.errorMessage = '';
    try {
      const connection = AssistantValidation.connection({ serverUrl: serverUrl, accessToken: accessToken });
      await this.repository.saveConnection(connection);
      this.connection = connection;
      this.notice = '连接设置已保存；这里填写服务访问令牌，不要填写模型密钥';
    } catch (error) { this.errorMessage = (error as Error).message; }
    finally { this.busy = false; }
  }

  async parse(): Promise<void> {
    if (this.busy) return;
    if (!this.initialized) {
      await this.restore();
      if (!this.initialized) return;
    }
    this.errorMessage = '';
    this.notice = '';
    const text = this.text.trim();
    if (text.length === 0 || text.length > 2000) { this.errorMessage = '请输入 1 至 2000 个字符'; return; }
    if (this.session && !this.saved && this.session.entries.length > 0) {
      this.errorMessage = '请先确认或放弃当前待确认批次，再解析新内容'; return;
    }
    this.busy = true;
    try {
      const id = `text_${Date.now()}_${Math.floor(Math.random() * 1000000000)}`;
      const result = await this.parser.parse(text, LedgerDate.storage(new Date()), id, this.connection);
      AssistantValidation.checkSession(result);
      await this.repository.saveDraft(result);
      this.session = result;
      this.saved = false;
      this.notice = result.mode === 'test' ? '当前为本机联调桩，未调用真实模型' : '已生成待确认账目，请逐笔核对后入账';
    } catch (error) { this.errorMessage = (error as Error).message || '解析失败，请重试'; }
    finally { this.busy = false; }
  }

  async edit(id: string, field: string, value: string): Promise<void> {
    if (!this.session || this.busy || this.saved) return;
    const entries = this.session.entries.map((entry: AssistantDraft): AssistantDraft => {
      if (entry.id !== id) return entry;
      const next: AssistantDraft = { id: entry.id, accountType: entry.accountType, category: entry.category,
        amountText: entry.amountText, date: entry.date, note: entry.note, selected: entry.selected, issues: [] };
      if (field === 'accountType') { next.accountType = Number(value); next.category = ''; }
      else if (field === 'category') next.category = value;
      else if (field === 'amountText') next.amountText = value;
      else if (field === 'date') next.date = value;
      else if (field === 'note') next.note = value;
      else if (field === 'selected') next.selected = value === 'true';
      return next;
    });
    this.session = { batchId: this.session.batchId, text: this.session.text, referenceDate: this.session.referenceDate,
      mode: this.session.mode, entries: entries, warnings: this.session.warnings };
    try { await this.repository.saveDraft(this.session); }
    catch (_) { this.errorMessage = '草稿暂存失败，当前修改仍在页面中，请确认前重试'; }
  }

  async confirm(): Promise<void> {
    if (!this.session || this.busy || this.saved) return;
    this.busy = true;
    this.errorMessage = '';
    try {
      AssistantValidation.entries(this.session);
      await this.repository.saveDraft(this.session);
      const ids = await this.repository.importEntries(this.session);
      this.saved = true;
      this.notice = `已保存 ${ids.length} 笔账目，可切换记账页查看对应月份`;
    } catch (error) { this.errorMessage = (error as Error).message || '入账失败，草稿保留，可重试'; }
    finally { this.busy = false; }
  }

  async discard(): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    try {
      await this.repository.discardDraft();
      this.session = undefined;
      this.saved = false;
      this.errorMessage = '';
      this.notice = '已清除待确认卡片，已入账记录保持不变';
    } catch (error) { this.errorMessage = (error as Error).message; }
    finally { this.busy = false; }
  }
}
