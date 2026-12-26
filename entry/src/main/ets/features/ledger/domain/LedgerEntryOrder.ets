import AccountData from '../../../viewmodel/AccountData';
import { LedgerDate } from './LedgerDate';

export class LedgerEntryOrder {
  static compare(left: AccountData, right: AccountData): number {
    // Legacy dates are not zero-padded, so comparing their text would misorder months and days.
    const leftTime = LedgerDate.parse(left.time)?.getTime() ?? Number.POSITIVE_INFINITY;
    const rightTime = LedgerDate.parse(right.time)?.getTime() ?? Number.POSITIVE_INFINITY;
    if (leftTime !== rightTime) return leftTime < rightTime ? -1 : 1;
    // AUTOINCREMENT preserves insertion order even when an existing entry is edited.
    return left.id - right.id;
  }
}
