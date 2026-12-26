import { relationalStore } from '@kit.ArkData';
import { DatabaseConnection } from '../../../common/database/DatabaseConnection';
import { emptyLedgerStatistics, LedgerStatistics, StatisticsRepository } from '../domain/LedgerStatistics';

// SQLite performs all aggregation. Date parts accept both legacy unpadded and padded dates.
const LEDGER_CTE = `WITH ledger AS (
  SELECT accountType, typeText,
    CAST(substr(time, 1, 4) AS INTEGER) AS year,
    CAST(substr(time, 6, instr(substr(time, 6), '-') - 1) AS INTEGER) AS month,
    CAST(ROUND(amount * 100) AS INTEGER) AS minor
  FROM accountTable WHERE accountType IN (0, 1)
) `;

export class RdbStatisticsRepository implements StatisticsRepository {
  private database: DatabaseConnection;
  constructor(database: DatabaseConnection) { this.database = database; }

  read(year: number, month: number): Promise<LedgerStatistics> {
    return this.database.run(async (store: relationalStore.RdbStore): Promise<LedgerStatistics> => {
      const result = emptyLedgerStatistics(year, month);
      const monthly = await store.querySql(LEDGER_CTE + `SELECT
        COALESCE(SUM(CASE WHEN accountType = 1 THEN minor ELSE 0 END), 0) AS income,
        COALESCE(SUM(CASE WHEN accountType = 0 THEN minor ELSE 0 END), 0) AS expense
        FROM ledger WHERE year = ? AND month = ?`, [year, month]);
      try {
        if (monthly.goToFirstRow()) {
          result.summary.incomeMinor = monthly.getLong(monthly.getColumnIndex('income'));
          result.summary.expenseMinor = monthly.getLong(monthly.getColumnIndex('expense'));
        }
      } finally { monthly.close(); }
      const categories = await store.querySql(LEDGER_CTE + `SELECT typeText, SUM(minor) AS total
        FROM ledger WHERE year = ? AND month = ? AND accountType = 0 GROUP BY typeText ORDER BY total DESC`, [year, month]);
      try {
        while (categories.goToNextRow()) {
          result.categories.push({ category: categories.getString(categories.getColumnIndex('typeText')),
            amountMinor: categories.getLong(categories.getColumnIndex('total')) });
        }
      } finally { categories.close(); }
      const annual = await store.querySql(LEDGER_CTE + `SELECT month,
        SUM(CASE WHEN accountType = 1 THEN minor ELSE 0 END) AS income,
        SUM(CASE WHEN accountType = 0 THEN minor ELSE 0 END) AS expense
        FROM ledger WHERE year = ? AND month BETWEEN 1 AND 12 GROUP BY month`, [year]);
      try {
        while (annual.goToNextRow()) {
          const index = annual.getLong(annual.getColumnIndex('month')) - 1;
          result.annual[index] = { month: index + 1,
            incomeMinor: annual.getLong(annual.getColumnIndex('income')),
            expenseMinor: annual.getLong(annual.getColumnIndex('expense')) };
        }
      } finally { annual.close(); }
      return result;
    });
  }
}
