import { LedgerStatisticsService } from '../application/LedgerStatisticsService';
import { emptyLedgerStatistics, LedgerStatistics } from '../domain/LedgerStatistics';

@Observed
export class LedgerStatisticsViewModel {
  year: number = new Date().getFullYear();
  month: number = new Date().getMonth() + 1;
  statistics: LedgerStatistics = emptyLedgerStatistics(this.year, this.month);
  busy: boolean = false;
  errorMessage: string = '';
  private revision: number = 0;
  private service: LedgerStatisticsService;

  constructor(service: LedgerStatisticsService) { this.service = service; }

  async selectMonth(year: number, month: number): Promise<void> {
    const revision = ++this.revision;
    if (year !== this.year || month !== this.month) this.statistics = emptyLedgerStatistics(year, month);
    this.year = year;
    this.month = month;
    this.busy = true;
    this.errorMessage = '';
    try {
      const result = await this.service.read(year, month);
      if (revision === this.revision) this.statistics = result;
    } catch (error) {
      if (revision === this.revision) this.errorMessage = (error as Error).message || '汇总读取失败';
    } finally {
      if (revision === this.revision) this.busy = false;
    }
  }

  refresh(): Promise<void> { return this.selectMonth(this.year, this.month); }

  shiftMonth(offset: number): void {
    const date = new Date(this.year, this.month - 1 + offset, 1);
    if (date.getFullYear() >= 2000 && date.getFullYear() <= 2100) this.selectMonth(date.getFullYear(), date.getMonth() + 1);
  }
}
