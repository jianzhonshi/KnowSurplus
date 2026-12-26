import { DatabaseConnection } from '../../common/database/DatabaseConnection';
import { RdbStatisticsRepository } from './data/RdbStatisticsRepository';
import { LedgerStatisticsService } from './application/LedgerStatisticsService';

export function createLedgerStatisticsService(): LedgerStatisticsService {
  return new LedgerStatisticsService(new RdbStatisticsRepository(DatabaseConnection.shared()));
}
