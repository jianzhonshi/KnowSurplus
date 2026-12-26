import { LedgerStatistics, StatisticsRepository } from '../domain/LedgerStatistics';

export class LedgerStatisticsService {
  private repository: StatisticsRepository;
  constructor(repository: StatisticsRepository) { this.repository = repository; }

  read(year: number, month: number): Promise<LedgerStatistics> {
    if (!Number.isInteger(year) || year < 2000 || year > 2100 || !Number.isInteger(month) || month < 1 || month > 12) {
      return Promise.reject(new Error('请选择有效的统计月份'));
    }
    return this.repository.read(year, month);
  }
}
