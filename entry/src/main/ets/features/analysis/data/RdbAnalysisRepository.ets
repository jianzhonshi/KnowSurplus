import { BUILTIN_CATEGORIES, Category } from '../../../common/categories/Categories';
import { relationalStore } from '@kit.ArkData';
import { DatabaseConnection } from '../../../common/database/DatabaseConnection';
import AccountData from '../../../viewmodel/AccountData';
import { AnalysisMonth, AnalysisPlan, AnalysisReport, AnalysisRepository } from '../domain/AnalysisModels';
import { AnalysisValidation } from '../domain/AnalysisValidation';

const VALID = "accountType IN (0,1) AND typeof(amount_minor) = 'integer' AND amount_minor > 0 AND amount_minor <= 9007199254740991 " +
  "AND length(time) = 10 AND time GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND date(time, '+0 days') = time";
const LEDGER = `WITH ledger AS (SELECT id,accountType,amount_minor,time,note,source,
  CASE WHEN (accountType=0 AND typeText IN (${BUILTIN_CATEGORIES.filter((item: Category) => item.accountType === 0).map((item: Category) => "'" + item.key + "'").join(',')})) OR
    (accountType=1 AND typeText IN (${BUILTIN_CATEGORIES.filter((item: Category) => item.accountType === 1).map((item: Category) => "'" + item.key + "'").join(',')})) OR
    (substr(typeText,1,9) = 'custom:' || accountType || ':' AND length(substr(typeText,10)) BETWEEN 1 AND 16) THEN typeText ELSE 'other' END AS category
  FROM accountTable WHERE ${VALID}) `;

export class RdbAnalysisRepository implements AnalysisRepository {
  private database: DatabaseConnection;
  constructor(database: DatabaseConnection) { this.database = database; }

  read(plan: AnalysisPlan): Promise<AnalysisReport> {
    AnalysisValidation.plan(plan);
    if (plan.kind === 'unsupported') throw new Error(plan.clarification || '请补充查询条件');
    return this.database.run(async (store: relationalStore.RdbStore): Promise<AnalysisReport> => {
      // Conditions and operators are selected by code, never executed from model SQL.
      let where = ' WHERE time >= ? AND time <= ?';
      const values: (string | number)[] = [plan.startDate, plan.endDate];
      if (plan.accountType !== -1) { where += ' AND accountType = ?'; values.push(plan.accountType); }
      if (plan.category !== '') { where += ' AND category = ?'; values.push(plan.category); }
      if (plan.minMinor > 0) { where += plan.minOperator === 'gt' ? ' AND amount_minor > ?' : ' AND amount_minor >= ?'; values.push(plan.minMinor); }
      if (plan.maxMinor > 0) { where += plan.maxOperator === 'lt' ? ' AND amount_minor < ?' : ' AND amount_minor <= ?'; values.push(plan.maxMinor); }
      const result: AnalysisReport = { plan: plan, count: 0, incomeMinor: 0, expenseMinor: 0,
        categories: [], months: [], records: [], truncated: false, invalidCount: 0 };
      const totals = await store.querySql(LEDGER + `SELECT COUNT(*) AS count,
        COALESCE(SUM(CASE WHEN accountType=1 THEN amount_minor ELSE 0 END),0) AS income,
        COALESCE(SUM(CASE WHEN accountType=0 THEN amount_minor ELSE 0 END),0) AS expense FROM ledger` + where, values);
      try {
        if (totals.goToFirstRow()) {
          result.count = totals.getLong(0); result.incomeMinor = totals.getLong(1); result.expenseMinor = totals.getLong(2);
          if (!Number.isSafeInteger(result.incomeMinor) || !Number.isSafeInteger(result.expenseMinor)) throw new Error('汇总金额超出安全范围，请缩小查询区间');
        }
      } finally { totals.close(); }
      const groups = await store.querySql(LEDGER + 'SELECT category,accountType,SUM(amount_minor) AS amount,COUNT(*) AS count FROM ledger' + where +
        ' GROUP BY accountType,category ORDER BY amount DESC,category ASC', values);
      try {
        while (groups.goToNextRow()) result.categories.push({ category: groups.getString(0), accountType: groups.getLong(1), amountMinor: groups.getLong(2), count: groups.getLong(3) });
      } finally { groups.close(); }
      const start = new Date(Number(plan.startDate.slice(0, 4)), Number(plan.startDate.slice(5, 7)) - 1, 1);
      while (true) {
        const month = start.getMonth() + 1;
        const period = `${start.getFullYear()}-${month < 10 ? '0' : ''}${month}`;
        if (period > plan.endDate.slice(0, 7)) break;
        result.months.push({ period: period, incomeMinor: 0, expenseMinor: 0, count: 0 });
        start.setMonth(start.getMonth() + 1);
      }
      const months = await store.querySql(LEDGER + `SELECT substr(time,1,7) AS period,
        SUM(CASE WHEN accountType=1 THEN amount_minor ELSE 0 END),SUM(CASE WHEN accountType=0 THEN amount_minor ELSE 0 END),COUNT(*) FROM ledger` + where + ' GROUP BY period ORDER BY period', values);
      try {
        while (months.goToNextRow()) {
          const index = result.months.findIndex((month: AnalysisMonth) => month.period === months.getString(0));
          if (index >= 0) result.months[index] = { period: months.getString(0), incomeMinor: months.getLong(1), expenseMinor: months.getLong(2), count: months.getLong(3) };
        }
      } finally { months.close(); }
      const records = await store.querySql(LEDGER + 'SELECT id,accountType,category,amount_minor,time,note,source FROM ledger' + where + ' ORDER BY time ASC,id ASC LIMIT 50', values);
      try {
        while (records.goToNextRow()) {
          const account: AccountData = { id: records.getLong(0), accountType: records.getLong(1), typeText: records.getString(2),
            amountMinor: records.getLong(3), time: records.getString(4), note: records.getString(5), source: records.getString(6) };
          result.records.push(account);
        }
      } finally { records.close(); }
      result.truncated = result.count > result.records.length;
      const invalid = await store.querySql(`SELECT COUNT(*) FROM accountTable WHERE COALESCE((${VALID}),0) = 0`);
      try { if (invalid.goToFirstRow()) result.invalidCount = invalid.getLong(0); }
      finally { invalid.close(); }
      return result;
    });
  }
}
