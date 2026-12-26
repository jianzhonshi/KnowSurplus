import { common } from '@kit.AbilityKit';
import { relationalStore } from '@kit.ArkData';
import CommonConstants from '../constants/CommonConstants';
import { DatabaseSchema } from './DatabaseSchema';

// One connection/initialization promise and a shared queue for legacy and new writes.
// A confirmation transaction cannot accidentally include another UI operation.
export class DatabaseConnection {
  private static instance: DatabaseConnection = new DatabaseConnection();
  private context?: common.Context;
  private opening?: Promise<relationalStore.RdbStore>;
  private queue: Promise<void> = Promise.resolve();

  static shared(): DatabaseConnection {
    return DatabaseConnection.instance;
  }

  configure(context: common.Context): void {
    this.context = context;
  }

  private open(): Promise<relationalStore.RdbStore> {
    if (!this.opening) {
      this.opening = this.initialize().catch((error: Error) => {
        this.opening = undefined;
        throw new Error((error as Error).message);
      });
    }
    return this.opening;
  }

  private async initialize(): Promise<relationalStore.RdbStore> {
    if (!this.context) {
      throw new Error('数据库尚未配置应用上下文');
    }
    const store = await relationalStore.getRdbStore(this.context, CommonConstants.STORE_CONFIG);
    await DatabaseSchema.ensure(store);
    return store;
  }

  run<T>(operation: (store: relationalStore.RdbStore) => Promise<T>): Promise<T> {
    const task = this.queue.then(async (): Promise<T> => operation(await this.open()));
    this.queue = task.then(() => {}, () => {});
    return task;
  }

  transaction<T>(operation: (store: relationalStore.RdbStore) => Promise<T>): Promise<T> {
    return this.run(async (store: relationalStore.RdbStore): Promise<T> => {
      store.beginTransaction();
      try {
        const result = await operation(store);
        store.commit();
        return result;
      } catch (error) {
        store.rollBack();
        throw new Error((error as Error).message);
      }
    });
  }
}
