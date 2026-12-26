export interface MonthlySummary {
  year: number;
  month: number;
  incomeMinor: number;
  expenseMinor: number;
}

export interface CategoryTotal {
  category: string;
  amountMinor: number;
}

export interface AnnualMonthTotal {
  month: number;
  incomeMinor: number;
  expenseMinor: number;
}

export interface LedgerStatistics {
  summary: MonthlySummary;
  categories: CategoryTotal[];
  annual: AnnualMonthTotal[];
}

export interface StatisticsRepository {
  read(year: number, month: number): Promise<LedgerStatistics>;
}

export function emptyLedgerStatistics(year: number, month: number): LedgerStatistics {
  const annual: AnnualMonthTotal[] = [];
  for (let index = 1; index <= 12; index++) annual.push({ month: index, incomeMinor: 0, expenseMinor: 0 });
  return { summary: { year: year, month: month, incomeMinor: 0, expenseMinor: 0 }, categories: [], annual: annual };
}
