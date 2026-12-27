import { abilityAccessCtrl, common } from '@kit.AbilityKit';

export class MicrophoneAccess {
  private static context?: common.UIAbilityContext;
  static configure(context: common.UIAbilityContext): void { MicrophoneAccess.context = context; }
  static async authorize(): Promise<boolean> {
    if (!MicrophoneAccess.context) throw new Error('No active ability context');
    const result = await abilityAccessCtrl.createAtManager().requestPermissionsFromUser(
      MicrophoneAccess.context, ['ohos.permission.MICROPHONE']);
    return result.authResults.length === 1 && result.authResults[0] === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
  }
}
