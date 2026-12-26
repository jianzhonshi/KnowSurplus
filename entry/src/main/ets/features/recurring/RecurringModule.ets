import { DatabaseConnection } from '../../common/database/DatabaseConnection';
import { RdbPlanRepository } from './data/RdbPlanRepository';
import { RdbBillRepository } from './data/RdbBillRepository';
import { RecurringBillingService } from './application/RecurringBillingService';

// Composition root: no UI or SQL in the application service.
export function createRecurringBillingService(): RecurringBillingService {
  const database = DatabaseConnection.shared();
  return new RecurringBillingService(new RdbPlanRepository(database), new RdbBillRepository(database));
}
