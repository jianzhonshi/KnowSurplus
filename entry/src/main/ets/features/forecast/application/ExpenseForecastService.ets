import { ForecastReport, ForecastRepository } from '../domain/ForecastModels';
import { ForecastCalculator } from '../domain/ForecastCalculator';
import { MonthlySchedule } from '../../recurring/domain/MonthlySchedule';

export class ExpenseForecastService {
  private repository: ForecastRepository;

  constructor(repository: ForecastRepository) { this.repository = repository; }

  async forecast(lookback: number, asOf: string = MonthlySchedule.dateKey(new Date())): Promise<ForecastReport> {
    if (lookback !== 3 && lookback !== 6) throw new Error('历史窗口只支持 3 或 6 个月');
    MonthlySchedule.parseDate(asOf);
    return ForecastCalculator.calculate(await this.repository.read(), asOf, lookback);
  }

  async setExcluded(accountId: number, excluded: boolean, lookback: number): Promise<ForecastReport> {
    if (!Number.isSafeInteger(accountId) || accountId <= 0) throw new Error('无效账目');
    await this.repository.setExcluded(accountId, excluded);
    return this.forecast(lookback);
  }
}
