import { Categories } from '../../../common/categories/Categories';
import { ASSISTANT_CATEGORIES } from '../../assistant/domain/AssistantModels';
import { AssistantValidation } from '../../assistant/domain/AssistantValidation';
import { LedgerDate } from '../../ledger/domain/LedgerDate';
import { AnalysisFacts, AnalysisPlan, AnalysisReport } from './AnalysisModels';

export class AnalysisValidation {
  static plan(plan: AnalysisPlan): void {
    if (!plan || ['summary', 'categories', 'trend', 'transactions', 'unsupported'].indexOf(plan.kind) < 0 ||
      typeof plan.startDate !== 'string' || typeof plan.endDate !== 'string' || !AssistantValidation.isDate(plan.startDate) ||
      !AssistantValidation.isDate(plan.endDate) || plan.startDate > plan.endDate ||
      !Number.isInteger(plan.accountType) || [-1, 0, 1].indexOf(plan.accountType) < 0 ||
      typeof plan.category !== 'string' || (plan.category !== '' && !Categories.valid(plan.category, 0) && !Categories.valid(plan.category, 1)) ||
      (plan.category !== '' && plan.accountType !== -1 && !Categories.valid(plan.category, plan.accountType)) ||
      !Number.isSafeInteger(plan.minMinor) || !Number.isSafeInteger(plan.maxMinor) || plan.minMinor < 0 || plan.maxMinor < 0 ||
      plan.minMinor > 999999999 || plan.maxMinor > 999999999 || (plan.maxMinor > 0 && plan.maxMinor < plan.minMinor) ||
      ['gt', 'gte'].indexOf(plan.minOperator) < 0 || ['lt', 'lte'].indexOf(plan.maxOperator) < 0 ||
      typeof plan.clarification !== 'string' || plan.clarification.length > 300) throw new Error('查询条件无效，请重新提问');
    const start = LedgerDate.parse(plan.startDate)!;
    const end = LedgerDate.parse(plan.endDate)!;
    if (Date.UTC(end.getFullYear(), end.getMonth(), end.getDate()) - Date.UTC(start.getFullYear(), start.getMonth(), start.getDate()) > 365 * 86400000) {
      throw new Error('单次最多查询 366 天，请缩小日期范围');
    }
  }

  static facts(report: AnalysisReport): AnalysisFacts {
    // Deliberately omit record IDs, individual transactions, notes and source information.
    return { plan: report.plan, count: report.count, incomeMinor: report.incomeMinor, expenseMinor: report.expenseMinor,
      categories: report.categories, months: report.months };
  }
}
