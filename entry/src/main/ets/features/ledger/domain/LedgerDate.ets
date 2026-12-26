export class LedgerDate {
  static parse(text: string): Date | undefined {
    const token = text.trim().split(' ')[0];
    if (!/^\d{4}-\d{1,2}-\d{1,2}$/.test(token)) return undefined;
    const parts = token.split('-').map((value: string) => Number(value));
    const date = new Date(parts[0], parts[1] - 1, parts[2]);
    if (date.getFullYear() !== parts[0] || date.getMonth() + 1 !== parts[1] || date.getDate() !== parts[2]) return undefined;
    return date;
  }

  static storage(date: Date): string {
    const weekdays = ['星期日', '星期一', '星期二', '星期三', '星期四', '星期五', '星期六'];
    return `${date.getFullYear()}-${date.getMonth() + 1}-${date.getDate()} ${weekdays[date.getDay()]}`;
  }

  static caption(text: string): string {
    const date = LedgerDate.parse(text);
    if (!date) return '日期未记录';
    const weekdays = ['星期日', '星期一', '星期二', '星期三', '星期四', '星期五', '星期六'];
    return `${date.getFullYear()}年${date.getMonth() + 1}月${date.getDate()}日 ${weekdays[date.getDay()]}`;
  }
}
