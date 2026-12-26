export interface ForecastExpense {
  id: number;
  date: string;
  category: string;
  amountMinor: number;
  recurring: boolean;
  excluded: boolean;
}

// Read models isolate prediction from the recurring feature's persistence objects.
export interface ForecastPlan {
  id: number;
  name: string;
  amountMinor: number;
  dayOfMonth: number;
  startsOn: string;
  endsOn: string;
  status: string;
  nextPeriod: string;
}

export interface ForecastBill {
  planId: number;
  period: string;
  dueDate: string;
  name: string;
  amountMinor: number;
  status: string;
}

export interface ForecastSource {
  expenses: ForecastExpense[];
  plans: ForecastPlan[];
  bills: ForecastBill[];
  invalidRecords: number;
}

export interface HistoricalSample {
  period: string;
  totalMinor: number;
  recurringMinor: number;
  excludedMinor: number;
  variableMinor: number;
}

export interface FixedExpenseItem {
  name: string;
  date: string;
  amountMinor: number;
  source: string;
}

export interface MonthlyForecast {
  period: string;
  fixedMinor: number;
  variableMinor: number;
  totalMinor: number;
  fixedItems: FixedExpenseItem[];
}

export interface ForecastReport {
  asOf: string;
  lookback: number;
  hasHistory: boolean;
  baselineMinor: number;
  samples: HistoricalSample[];
  months: MonthlyForecast[];
  expenses: ForecastExpense[];
  invalidRecords: number;
}

export interface ForecastRepository {
  read(): Promise<ForecastSource>;
  setExcluded(accountId: number, excluded: boolean): Promise<void>;
}

export function emptyForecastReport(): ForecastReport {
  return { asOf: '', lookback: 3, hasHistory: false, baselineMinor: 0,
    samples: [], months: [], expenses: [], invalidRecords: 0 };
}
