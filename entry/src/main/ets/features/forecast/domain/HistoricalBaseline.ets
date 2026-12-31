import { ForecastExpense, HistoricalSample } from './ForecastModels';
import { ForecastCalendar } from './ForecastCalendar';

// Use calendar days, including zero-spend days and the current month through asOf.
export class HistoricalBaseline {
  static samples(expenses: ForecastExpense[], asOf: string, lookback: number): HistoricalSample[] {
    const currentPeriod = asOf.slice(0, 7);
    const windowStart = ForecastCalendar.shiftPeriod(currentPeriod, 1 - lookback) + '-01';
    let firstDate = '';
    for (const expense of expenses) {
      if (expense.date <= asOf && (firstDate === '' || expense.date < firstDate)) firstDate = expense.date;
    }
    if (firstDate === '') return [];
    const start = firstDate > windowStart ? firstDate : windowStart;
    let period = start.slice(0, 7);
    const result: HistoricalSample[] = [];
    while (period <= currentPeriod) {
      const startsOn = period === start.slice(0, 7) ? start : period + '-01';
      const endsOn = period === currentPeriod ? asOf : period + '-' + ForecastCalendar.daysInMonth(period).toString();
      const sample: HistoricalSample = {
        period: period, startsOn: startsOn, endsOn: endsOn,
        days: ForecastCalendar.daysInclusive(startsOn, endsOn),
        totalMinor: 0, recurringMinor: 0, excludedMinor: 0, variableMinor: 0
      };
      for (const expense of expenses) {
        if (expense.date < startsOn || expense.date > endsOn) continue;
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

  static days(samples: HistoricalSample[]): number {
    return samples.reduce((total: number, sample: HistoricalSample) => total + sample.days, 0);
  }

  static total(samples: HistoricalSample[]): number {
    return samples.reduce((total: number, sample: HistoricalSample) => total + sample.variableMinor, 0);
  }

  static dailyAverage(samples: HistoricalSample[]): number {
    const days = HistoricalBaseline.days(samples);
    // Retain fractional cents here; round only the projected monthly amount.
    return days === 0 ? 0 : HistoricalBaseline.total(samples) / days;
  }
}
