export interface Category { key: string; label: string; accountType: number; }
export const BUILTIN_CATEGORIES: Category[] = [
  { key: 'foods', label: '餐饮', accountType: 0 }, { key: 'snacks', label: '零食饮品', accountType: 0 },
  { key: 'fuel', label: '汽车加油', accountType: 0 }, { key: 'travel', label: '交通出行', accountType: 0 },
  { key: 'games', label: '休闲娱乐', accountType: 0 }, { key: 'pets', label: '宠物', accountType: 0 },
  { key: 'shopping', label: '日用购物', accountType: 0 }, { key: 'clothes', label: '服饰美容', accountType: 0 },
  { key: 'housing', label: '房租房贷', accountType: 0 }, { key: 'utilities', label: '水电燃气', accountType: 0 },
  { key: 'health', label: '医疗健康', accountType: 0 }, { key: 'education', label: '学习教育', accountType: 0 },
  { key: 'communication', label: '话费网络', accountType: 0 }, { key: 'social', label: '人情往来', accountType: 0 },
  { key: 'gifts', label: '礼物捐赠', accountType: 0 }, { key: 'sport', label: '运动健身', accountType: 0 },
  { key: 'digital', label: '数码家电', accountType: 0 }, { key: 'trip', label: '旅游度假', accountType: 0 },
  { key: 'otherexpense', label: '其他支出', accountType: 0 },
  { key: 'income', label: '工资收入', accountType: 1 }, { key: 'invest', label: '投资收益', accountType: 1 },
  { key: 'bonus', label: '奖金补贴', accountType: 1 }, { key: 'parttime', label: '兼职副业', accountType: 1 },
  { key: 'giftincome', label: '红包礼金', accountType: 1 }, { key: 'otherincome', label: '其他收入', accountType: 1 }
];

export class Categories {
  static custom(name: string, accountType: number): Category {
    const label = name.trim();
    if ((accountType !== 0 && accountType !== 1) || !/^[^\x00-\x1F\x7F:]{1,16}$/.test(label)) {
      throw new Error('分类名称请输入 1 至 16 个字符，不含冒号或控制字符');
    }
    const builtin = BUILTIN_CATEGORIES.find((item: Category) => item.accountType === accountType && item.label.toLowerCase() === label.toLowerCase());
    if (builtin) return builtin;
    return { key: `custom:${accountType}:${label}`, label: label, accountType: accountType };
  }
  static valid(key: string, accountType: number): boolean {
    if (BUILTIN_CATEGORIES.some((item: Category) => item.key === key && item.accountType === accountType)) return true;
    if (!key.startsWith(`custom:${accountType}:`)) return false;
    const label = key.substring(9);
    return label === label.trim() && /^[^\x00-\x1F\x7F:]{1,16}$/.test(label) && (accountType === 0 || accountType === 1);
  }
  static label(key: string): string {
    const builtin = BUILTIN_CATEGORIES.find((item: Category) => item.key === key);
    if (builtin) return builtin.label;
    return Categories.valid(key, 0) || Categories.valid(key, 1) ? key.substring(9) : '其他／未分类';
  }
}
