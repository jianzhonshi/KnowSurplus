

export default class AccountData {
  id: number = -1;
  accountType: number = 0;
  typeText: string = '';
  // Integer cents, never yuan.
  amountMinor: number = 0;
  time: string = '';
  note?: string;
  source?: string;
}
