import { SystemVoiceClock } from './data/SystemVoiceClock';
import { AudioVoicePlatform } from './data/AudioVoicePlatform';
import { RdbAssistantRepository } from '../assistant/data/RdbAssistantRepository';
import { DatabaseConnection } from '../../common/database/DatabaseConnection';
import { VoiceViewModel } from './presentation/VoiceViewModel';

export function createVoiceViewModel(): VoiceViewModel {
  return new VoiceViewModel(new AudioVoicePlatform(new RdbAssistantRepository(DatabaseConnection.shared())), new SystemVoiceClock());
}
