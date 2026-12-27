import { HarmonyVoicePlatform, SystemVoiceClock } from './data/HarmonyVoicePlatform';
import { VoiceViewModel } from './presentation/VoiceViewModel';

export function createVoiceViewModel(): VoiceViewModel {
  return new VoiceViewModel(new HarmonyVoicePlatform(), new SystemVoiceClock());
}
