import { MonthlySchedule } from '../../recurring/domain/MonthlySchedule';

export class ForecastCalendar {
  static normalizeLedgerDate(text: string): string {
    const token = text.trim().split(' ')[0];
    if (!/^\d{4}-\d{1,2}-\d{1,2}$/.test(token)) return '';
    const parts = token.split('-').map((value: string) => Number(value));
    const date = new Date(parts[0], parts[1] - 1, parts[2]);
    if (parts[0] < 2000 || parts[0] > 2100 || date.getMonth() + 1 !== parts[1] || date.getDate() !== parts[2]) return '';
    return MonthlySchedule.dateKey(date);
  }

  static shiftPeriod(period: string, offset: number): string {
    const parts = period.split('-');
    return MonthlySchedule.dateKey(new Date(Number(parts[0]), Number(parts[1]) - 1 + offset, 1)).slice(0, 7);
  }

  static daysInMonth(period: string): number {
    const parts = period.split('-');
    return new Date(Number(parts[0]), Number(parts[1]), 0).getDate();
  }

  static daysInclusive(start: string, end: string): number {
    const first = start.split('-').map((part: string) => Number(part));
    const last = end.split('-').map((part: string) => Number(part));
    // UTC calendar arithmetic keeps daylight-saving changes out of the divisor.
    return (Date.UTC(last[0], last[1] - 1, last[2]) - Date.UTC(first[0], first[1] - 1, first[2])) / 86400000 + 1;
  }
}
