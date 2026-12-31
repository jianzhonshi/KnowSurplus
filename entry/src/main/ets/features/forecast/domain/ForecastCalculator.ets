import { ForecastExpense, ForecastReport, ForecastSource, MonthlyForecast, FixedExpenseItem } from './ForecastModels';
import { ForecastCalendar } from './ForecastCalendar';
import { HistoricalBaseline } from './HistoricalBaseline';
import { FixedExpenseProjection } from './FixedExpenseProjection';

export class ForecastCalculator {
  static calculate(source: ForecastSource, asOf: string): ForecastReport {
    const currentPeriod = asOf.slice(0, 7);
    const samples = HistoricalBaseline.samples(source.expenses, asOf);
    const days = HistoricalBaseline.days(samples);
    const historyTotal = HistoricalBaseline.total(samples);
    const dailyAverage = HistoricalBaseline.dailyAverage(samples);
    const months: MonthlyForecast[] = [];
    for (let offset = 1; offset <= 3; offset++) {
      const period = ForecastCalendar.shiftPeriod(currentPeriod, offset);
      const fixedItems = FixedExpenseProjection.forPeriod(period, source.plans, source.bills);
      const fixed = fixedItems.reduce((sum: number, item: FixedExpenseItem) => sum + item.amountMinor, 0);
      const monthDays = ForecastCalendar.daysInMonth(period);
      const variable = days === 0 ? 0 : Math.round(historyTotal * monthDays / days);
      months.push({ period: period, days: monthDays, fixedMinor: fixed, variableMinor: variable,
        totalMinor: fixed + variable, fixedItems: fixedItems });
    }
    const earliest = samples.length === 0 ? '' : samples[0].startsOn;
    const latest = samples.length === 0 ? '' : samples[0].endsOn;
    const expenses = source.expenses.filter((expense: ForecastExpense) =>
      earliest !== '' && expense.date >= earliest && expense.date <= latest)
      .sort((left: ForecastExpense, right: ForecastExpense) => right.date.localeCompare(left.date) || right.id - left.id);
    return { asOf: asOf, hasHistory: days > 0, dailyAverageMinor: dailyAverage,
      historyVariableMinor: historyTotal, historyDays: days, historyStartsOn: earliest,
      historyEndsOn: latest,
      samples: samples, months: months, expenses: expenses, invalidRecords: source.invalidRecords };
  }
}
