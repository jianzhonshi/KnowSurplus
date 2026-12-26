import { relationalStore } from '@kit.ArkData';
import Logger from '../utils/Logger';
import { DatabaseConnection } from './DatabaseConnection';

/** Adapter for the original callback-based ledger API; schema and connection live elsewhere. */
export default class Rdb {
  private database: DatabaseConnection = DatabaseConnection.shared();

  private tableName: string;
  private sqlCreateTable: string;
  private columns: string[];

  constructor(tableName: string, sqlCreateTable: string, columns: string[]) {
    this.tableName = tableName;
    this.sqlCreateTable = sqlCreateTable;
    this.columns = columns;
  }

  getRdbStore(callback: () => void = () => {}, onError: (error: Error) => void = () => {}): void {
    this.database.run(async (store: relationalStore.RdbStore): Promise<void> => {
      await store.executeSql(this.sqlCreateTable);
    }).then(callback).catch((error: Error) => { Logger.error('Database initialization failed', error.message); onError(error); });
  }

  insertData(data: relationalStore.ValuesBucket, callback: (id: number) => void = () => {}): void {
    this.database.run((store: relationalStore.RdbStore): Promise<number> => store.insert(this.tableName, data))
      .then(callback).catch((error: Error) => { Logger.error('Insert failed', error.message); callback(-1); });
  }

  deleteData(predicates: relationalStore.RdbPredicates, callback: (success: boolean) => void = () => {}): void {
    this.database.run((store: relationalStore.RdbStore): Promise<number> => store.delete(predicates))
      .then((count: number) => callback(count > 0))
      .catch((error: Error) => { Logger.error('Delete failed', error.message); callback(false); });
  }

  updateData(predicates: relationalStore.RdbPredicates, data: relationalStore.ValuesBucket,
    callback: (success: boolean) => void = () => {}): void {
    this.database.run((store: relationalStore.RdbStore): Promise<number> => store.update(data, predicates))
      .then((count: number) => callback(count > 0))
      .catch((error: Error) => { Logger.error('Update failed', error.message); callback(false); });
  }

  query(predicates: relationalStore.RdbPredicates, callback: (rows: relationalStore.ResultSet) => void,
    onError: (error: Error) => void = () => {}): void {
    this.database.run(async (store: relationalStore.RdbStore): Promise<void> => {
      const rows = await store.query(predicates, this.columns);
      try { callback(rows); } finally { rows.close(); }
    }).catch((error: Error) => { Logger.error('Query failed', error.message); onError(error); });
  }
}
