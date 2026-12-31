import { ForecastReport, ForecastRepository } from '../domain/ForecastModels';
import { ForecastCalculator } from '../domain/ForecastCalculator';
import { MonthlySchedule } from '../../recurring/domain/MonthlySchedule';

export class ExpenseForecastService {
  private repository: ForecastRepository;

  constructor(repository: ForecastRepository) { this.repository = repository; }

  async forecast(asOf: string = MonthlySchedule.dateKey(new Date())): Promise<ForecastReport> {
    MonthlySchedule.parseDate(asOf);
    return ForecastCalculator.calculate(await this.repository.read(), asOf);
  }

  async setExcluded(accountId: number, excluded: boolean): Promise<void> {
    if (!Number.isSafeInteger(accountId) || accountId <= 0) throw new Error('无效账目');
    await this.repository.setExcluded(accountId, excluded);
  }
}
