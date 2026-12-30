import { relationalStore } from '@kit.ArkData';
import CommonConstants from '../constants/CommonConstants';
import { Money } from '../utils/Money';
import { LedgerDate } from '../../features/ledger/domain/LedgerDate';

/** Called inside DatabaseSchema's transaction. Preserves IDs and related tables. */
export class LedgerMigrationV1 {
  static async apply(store: relationalStore.RdbStore): Promise<void> {
    const columns = await store.querySql("SELECT name FROM pragma_table_info('accountTable')");
    let legacy = false;
    try {
      if (columns.goToFirstRow()) do {
        if (columns.getString(columns.getColumnIndex('name')) === 'amount') legacy = true;
      } while (columns.goToNextRow());
    } finally { columns.close(); }
    if (!legacy) return;

    let sequence = 0;
    const sequences = await store.querySql("SELECT seq FROM sqlite_sequence WHERE name = 'accountTable'");
    try { if (sequences.goToFirstRow()) sequence = sequences.getLong(0); }
    finally { sequences.close(); }

    const entries: relationalStore.ValuesBucket[] = [];
    const rows = await store.querySql('SELECT id, accountType, typeText, CAST(amount AS TEXT) AS yuan, time FROM accountTable ORDER BY id');
    try {
      while (rows.goToNextRow()) {
        const id = rows.getLong(rows.getColumnIndex('id'));
        const time = rows.getString(rows.getColumnIndex('time'));
        const date = LedgerDate.parse(time);
        let minor: number;
        try { minor = Money.fromLegacyYuan(rows.getString(rows.getColumnIndex('yuan'))); }
        catch (_) { throw new Error(`账目 ${id} 的旧金额无法转换，数据库升级已取消，原数据保留`); }
        entries.push({ id: id, accountType: rows.getLong(rows.getColumnIndex('accountType')),
          typeText: rows.getString(rows.getColumnIndex('typeText')), amount_minor: minor,
          time: date ? LedgerDate.storage(date) : time });
      }
    } finally { rows.close(); }

    await store.executeSql(CommonConstants.ACCOUNT_TABLE.sqlCreate.replace('accountTable', 'accountTable_v1'));
    for (const entry of entries) await store.insert('accountTable_v1', entry);
    await store.executeSql('DROP TABLE accountTable');
    await store.executeSql('ALTER TABLE accountTable_v1 RENAME TO accountTable');
    // Preserve deleted high IDs too, so historical bill associations cannot point at new entries.
    await store.executeSql("INSERT INTO sqlite_sequence(name, seq) SELECT 'accountTable', ? " +
      "WHERE NOT EXISTS (SELECT 1 FROM sqlite_sequence WHERE name = 'accountTable')", [sequence]);
    await store.executeSql("UPDATE sqlite_sequence SET seq = MAX(seq, ?) WHERE name = 'accountTable'", [sequence]);
  }
}
