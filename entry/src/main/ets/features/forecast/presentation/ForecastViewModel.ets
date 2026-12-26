import { ExpenseForecastService } from '../application/ExpenseForecastService';
import { emptyForecastReport, ForecastReport } from '../domain/ForecastModels';

@Observed
export class ForecastViewModel {
  report: ForecastReport = emptyForecastReport();
  loaded: boolean = false;
  busy: boolean = false;
  lookback: number = 3;
  errorMessage: string = '';
  private service: ExpenseForecastService;

  constructor(service: ExpenseForecastService) { this.service = service; }

  private async perform(operation: () => Promise<ForecastReport>): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    this.errorMessage = '';
    try {
      this.report = await operation();
      this.loaded = true;
    } catch (error) {
      this.errorMessage = (error as Error).message || '预测失败，请重新计算';
    } finally {
      this.busy = false;
    }
  }

  async refresh(lookback: number = this.lookback): Promise<void> {
    await this.perform(() => this.service.forecast(lookback));
    if (this.loaded) this.lookback = this.report.lookback;
  }

  exclude(accountId: number, excluded: boolean): Promise<void> {
    return this.perform(() => this.service.setExcluded(accountId, excluded, this.lookback));
  }
}
