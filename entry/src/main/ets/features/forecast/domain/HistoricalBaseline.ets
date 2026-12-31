import { ForecastExpense, HistoricalSample } from './ForecastModels';
import { ForecastCalendar } from './ForecastCalendar';

// Only the previous complete calendar month supplies the daily baseline.
export class HistoricalBaseline {
  static samples(expenses: ForecastExpense[], asOf: string): HistoricalSample[] {
    const period = ForecastCalendar.shiftPeriod(asOf.slice(0, 7), -1);
    const startsOn = period + '-01';
    const endsOn = period + '-' + ForecastCalendar.daysInMonth(period).toString();
    if (!expenses.some((expense: ForecastExpense) => expense.date >= startsOn && expense.date <= endsOn)) return [];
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
    return [sample];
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
