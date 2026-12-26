import { DatabaseConnection } from '../../common/database/DatabaseConnection';
import { RdbForecastRepository } from './data/RdbForecastRepository';
import { ExpenseForecastService } from './application/ExpenseForecastService';

export function createExpenseForecastService(): ExpenseForecastService {
  return new ExpenseForecastService(new RdbForecastRepository(DatabaseConnection.shared()));
}
