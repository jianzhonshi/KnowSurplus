import { ExpenseForecastService } from '../application/ExpenseForecastService';
import { emptyForecastReport, ForecastReport } from '../domain/ForecastModels';

@Observed
export class ForecastViewModel {
  report: ForecastReport = emptyForecastReport();
  loaded: boolean = false;
  busy: boolean = false;
  stale: boolean = true;
  lookback: number = 3;
  errorMessage: string = '';
  private service: ExpenseForecastService;

  constructor(service: ExpenseForecastService) { this.service = service; }

  private async perform(operation: () => Promise<ForecastReport>, committed: () => boolean = () => false): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    this.errorMessage = '';
    try {
      this.report = await operation();
      this.loaded = true;
      this.stale = false;
    } catch (error) {
      this.stale = true;
      this.errorMessage = committed() ? '样本设置已保存，但预测刷新失败，请重新计算。' :
        (error as Error).message || '预测失败，请重新计算';
    } finally {
      this.busy = false;
    }
  }

  async refresh(lookback: number = this.lookback): Promise<void> {
    await this.perform(() => this.service.forecast(lookback));
    if (this.loaded) this.lookback = this.report.lookback;
  }

  exclude(accountId: number, excluded: boolean): Promise<void> {
    if (this.stale) return Promise.resolve();
    let stored = false;
    return this.perform(async (): Promise<ForecastReport> => {
      await this.service.setExcluded(accountId, excluded);
      stored = true;
      return this.service.forecast(this.lookback);
    }, () => stored);
  }
}
