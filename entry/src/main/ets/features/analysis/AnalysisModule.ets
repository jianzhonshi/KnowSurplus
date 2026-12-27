import { DatabaseConnection } from '../../common/database/DatabaseConnection';
import { RdbAssistantRepository } from '../assistant/data/RdbAssistantRepository';
import { RdbAnalysisRepository } from './data/RdbAnalysisRepository';
import { DeepSeekAnalysisGateway } from './data/DeepSeekAnalysisGateway';
import { AnalysisViewModel } from './presentation/AnalysisViewModel';

export function createAnalysisViewModel(): AnalysisViewModel {
  const database = DatabaseConnection.shared();
  return new AnalysisViewModel(new DeepSeekAnalysisGateway(), new RdbAnalysisRepository(database), new RdbAssistantRepository(database));
}
