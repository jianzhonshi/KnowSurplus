import { AnalysisExplanation, AnalysisGateway, AnalysisReport, AnalysisRepository, AnalysisSettings } from '../domain/AnalysisModels';
import { AnalysisValidation } from '../domain/AnalysisValidation';
import { LedgerDate } from '../../ledger/domain/LedgerDate';

@Observed
export class AnalysisViewModel {
  question: string = '';
  answeredQuestion: string = '';
  referenceDate: string = '';
  report?: AnalysisReport;
  explanation?: AnalysisExplanation;
  busy: boolean = false;
  errorMessage: string = '';
  private gateway: AnalysisGateway;
  private repository: AnalysisRepository;
  private settings: AnalysisSettings;
  constructor(gateway: AnalysisGateway, repository: AnalysisRepository, settings: AnalysisSettings) {
    this.gateway = gateway; this.repository = repository; this.settings = settings;
  }

  async query(): Promise<void> {
    if (this.busy) return;
    this.errorMessage = '';
    const question = this.question.trim();
    if (question.length === 0 || question.length > 1000) { this.errorMessage = '请输入 1 至 1000 字的查询问题'; return; }
    this.busy = true; this.report = undefined; this.explanation = undefined;
    this.answeredQuestion = question;
    this.referenceDate = LedgerDate.storage(new Date());
    try {
      const connection = await this.settings.loadConnection();
      const plan = await this.gateway.plan(question, this.referenceDate, `plan_${Date.now()}_${Math.floor(Math.random() * 1000000)}`, connection);
      AnalysisValidation.plan(plan);
      if (plan.kind === 'unsupported') { this.errorMessage = plan.clarification || '请补充年月、分类或金额范围'; return; }
      this.report = await this.repository.read(plan);
    } catch (error) { this.errorMessage = (error as Error).message || '查询失败，请重试'; }
    finally { this.busy = false; }
  }

  async explain(): Promise<void> {
    if (this.busy || !this.report) return;
    if (this.report.count === 0) { this.errorMessage = '没有符合条件的账目，无需生成解读'; return; }
    this.busy = true; this.errorMessage = ''; this.explanation = undefined;
    try {
      this.explanation = await this.gateway.explain(this.answeredQuestion, this.referenceDate,
        `explain_${Date.now()}_${Math.floor(Math.random() * 1000000)}`, AnalysisValidation.facts(this.report), await this.settings.loadConnection());
    } catch (error) { this.errorMessage = (error as Error).message || 'AI 解读失败，本地查询结果仍可查看'; }
    finally { this.busy = false; }
  }
}
