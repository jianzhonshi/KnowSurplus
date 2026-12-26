/** Domain amounts are positive integer cents; yuan text exists only at UI boundaries. */
export class Money {
  static parse(text: string): number {
    const value = text.trim();
    if (!/^(0|[1-9]\d{0,6})(\.\d{1,2})?$/.test(value)) {
      throw new Error('请输入有效金额，最多两位小数，且不超过 9,999,999.99 元');
    }
    return Money.fromLegacyYuan(value);
  }

  // Historical manual entries had no size limit. Preserve exactly representable values.
  static fromLegacyYuan(text: string): number {
    if (!/^\d+(\.\d{1,2})?$/.test(text)) throw new Error('旧金额无法精确转换为分');
    const parts = text.split('.');
    const minor = Number(parts[0]) * 100 + Number(((parts[1] ?? '') + '00').slice(0, 2));
    Money.validateMinor(minor);
    return minor;
  }

  static validateMinor(minor: number): void {
    if (!Number.isSafeInteger(minor) || minor <= 0) throw new Error('金额必须为有效的正整数分');
  }

  static format(minor: number): string {
    const absolute = Math.abs(minor);
    const cents = absolute % 100;
    return `${minor < 0 ? '-' : ''}${Math.floor(absolute / 100)}.${cents < 10 ? '0' : ''}${cents}`;
  }
}
