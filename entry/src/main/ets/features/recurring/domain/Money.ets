// New recurring amounts are integer cents. The legacy ledger still stores yuan.
export class Money {
  static parse(text: string): number {
    const value = text.trim();
    if (!/^(0|[1-9]\d{0,6})(\.\d{1,2})?$/.test(value)) {
      throw new Error('请输入有效金额，最多两位小数，且不超过 9,999,999.99 元');
    }
    const parts = value.split('.');
    const minor = Number(parts[0]) * 100 + Number(((parts[1] ?? '') + '00').slice(0, 2));
    if (minor <= 0) {
      throw new Error('金额必须大于 0');
    }
    return minor;
  }

  static format(minor: number): string {
    return (minor / 100).toFixed(2);
  }
}
