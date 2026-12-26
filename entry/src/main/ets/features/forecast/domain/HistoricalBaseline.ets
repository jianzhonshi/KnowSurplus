import { ForecastExpense, HistoricalSample } from './ForecastModels';
import { ForecastCalendar } from './ForecastCalendar';

// No database or UI dependencies. The current partial month never enters the mean.
export class HistoricalBaseline {
  static samples(expenses: ForecastExpense[], currentPeriod: string, lookback: number): HistoricalSample[] {
    let firstPeriod = '';
    for (const expense of expenses) {
      const period = expense.date.slice(0, 7);
      if (period < currentPeriod && (firstPeriod === '' || period < firstPeriod)) firstPeriod = period;
    }
    if (firstPeriod === '') return [];
    const windowStart = ForecastCalendar.shiftPeriod(currentPeriod, -lookback);
    let period = firstPeriod > windowStart ? firstPeriod : windowStart;
    const result: HistoricalSample[] = [];
    while (period < currentPeriod) {
      const sample: HistoricalSample = {
        period: period, totalMinor: 0, recurringMinor: 0, excludedMinor: 0, variableMinor: 0
      };
      for (const expense of expenses) {
        if (expense.date.slice(0, 7) !== period) continue;
        sample.totalMinor += expense.amountMinor;
        if (expense.recurring) sample.recurringMinor += expense.amountMinor;
        else if (expense.excluded) sample.excludedMinor += expense.amountMinor;
        else sample.variableMinor += expense.amountMinor;
      }
      result.push(sample);
      period = ForecastCalendar.shiftPeriod(period, 1);
    }
    return result;
  }

  static mean(samples: HistoricalSample[]): number {
    if (samples.length === 0) return 0;
    return Math.round(samples.reduce((total: number, sample: HistoricalSample) => total + sample.variableMinor, 0) / samples.length);
  }
}
