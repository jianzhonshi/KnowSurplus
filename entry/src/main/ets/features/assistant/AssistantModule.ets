import { DatabaseConnection } from '../../common/database/DatabaseConnection';
import { DeepSeekGateway } from './data/DeepSeekGateway';
import { RdbAssistantRepository } from './data/RdbAssistantRepository';
import { AssistantViewModel } from './presentation/AssistantViewModel';

export function createAssistantViewModel(): AssistantViewModel {
  return new AssistantViewModel(new DeepSeekGateway(), new RdbAssistantRepository(DatabaseConnection.shared()));
}
