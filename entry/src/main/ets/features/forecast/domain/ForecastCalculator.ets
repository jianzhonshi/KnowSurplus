import { ForecastExpense, ForecastReport, ForecastSource, MonthlyForecast, FixedExpenseItem } from './ForecastModels';
import { ForecastCalendar } from './ForecastCalendar';
import { HistoricalBaseline } from './HistoricalBaseline';
import { FixedExpenseProjection } from './FixedExpenseProjection';

export class ForecastCalculator {
  static calculate(source: ForecastSource, asOf: string, lookback: number): ForecastReport {
    const currentPeriod = asOf.slice(0, 7);
    const samples = HistoricalBaseline.samples(source.expenses, currentPeriod, lookback);
    const mean = HistoricalBaseline.mean(samples);
    const months: MonthlyForecast[] = [];
    for (let offset = 1; offset <= 3; offset++) {
      const period = ForecastCalendar.shiftPeriod(currentPeriod, offset);
      const fixedItems = FixedExpenseProjection.forPeriod(period, source.plans, source.bills);
      const fixed = fixedItems.reduce((sum: number, item: FixedExpenseItem) => sum + item.amountMinor, 0);
      months.push({ period: period, fixedMinor: fixed, variableMinor: mean, totalMinor: fixed + mean, fixedItems: fixedItems });
    }
    const earliest = samples.length === 0 ? currentPeriod : samples[0].period;
    const expenses = source.expenses.filter((expense: ForecastExpense) =>
      expense.date.slice(0, 7) >= earliest && expense.date.slice(0, 7) < currentPeriod)
      .sort((left: ForecastExpense, right: ForecastExpense) => right.date.localeCompare(left.date) || right.id - left.id);
    return { asOf: asOf, lookback: lookback, hasHistory: samples.length > 0, baselineMinor: mean,
      samples: samples, months: months, expenses: expenses, invalidRecords: source.invalidRecords };
  }
}
