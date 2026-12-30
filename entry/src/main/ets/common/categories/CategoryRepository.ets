import { relationalStore } from '@kit.ArkData';
import { DatabaseConnection } from '../database/DatabaseConnection';
import { BUILTIN_CATEGORIES, Categories, Category } from './Categories';

export class CategoryRepository {
  private database: DatabaseConnection;
  constructor(database: DatabaseConnection = DatabaseConnection.shared()) { this.database = database; }
  private async read(store: relationalStore.RdbStore): Promise<Category[]> {
    const rows = await store.querySql('SELECT value FROM assistant_state WHERE key = ?', ['categories']);
    let text = '';
    try { if (rows.goToFirstRow()) text = rows.getString(0); } finally { rows.close(); }
    const saved: Category[] = text === '' ? [] : JSON.parse(text) as Category[];
    if (!Array.isArray(saved) || saved.length > 50 || saved.some((item: Category) =>
      !item || typeof item.key !== 'string' || !item.key.startsWith('custom:') || !Categories.valid(item.key, item.accountType) || item.label !== Categories.label(item.key))) {
      throw new Error('自定义分类读取失败，请保留数据后重试');
    }
    return saved;
  }
  list(): Promise<Category[]> {
    return this.database.run(async (store: relationalStore.RdbStore): Promise<Category[]> => BUILTIN_CATEGORIES.concat(await this.read(store)));
  }
  add(name: string, accountType: number): Promise<Category> {
    const item = Categories.custom(name, accountType);
    return this.database.transaction(async (store: relationalStore.RdbStore): Promise<Category> => {
      const saved = await this.read(store);
      const existing = BUILTIN_CATEGORIES.concat(saved).find((entry: Category) => entry.accountType === accountType && entry.label.toLowerCase() === item.label.toLowerCase());
      if (existing) return existing;
      if (saved.length >= 50) throw new Error('自定义分类最多 50 个');
      saved.push(item);
      await store.executeSql('INSERT OR REPLACE INTO assistant_state(key,value) VALUES (?,?)', ['categories', JSON.stringify(saved)]);
      return item;
    });
  }
}
