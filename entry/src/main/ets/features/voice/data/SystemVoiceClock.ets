import { VoiceClock } from '../domain/VoicePorts';

export class SystemVoiceClock implements VoiceClock {
  after(milliseconds: number, callback: () => void): number { return setTimeout(callback, milliseconds); }
  clear(id: number): void { clearTimeout(id); }
}
