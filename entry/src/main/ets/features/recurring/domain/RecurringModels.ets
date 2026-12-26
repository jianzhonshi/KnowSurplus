export enum PlanStatus {
  Active = 'active',
  Paused = 'paused',
  Cancelled = 'cancelled'
}

export enum BillStatus {
  Pending = 'pending',
  Confirmed = 'confirmed',
  Skipped = 'skipped'
}

export interface PlanDraft {
  name: string;
  amountText: string;
  category: string;
  dayOfMonth: number;
  startsOn: string;
  endsOn: string;
}

export interface RecurringPlan {
  id: number;
  name: string;
  amountMinor: number;
  category: string;
  dayOfMonth: number;
  startsOn: string;
  endsOn: string;
  status: PlanStatus;
  nextPeriod: string;
}

// Immutable snapshot: editing a plan must not rewrite bills already generated.
export interface RecurringBill {
  id: number;
  planId: number;
  period: string;
  dueDate: string;
  name: string;
  amountMinor: number;
  category: string;
  status: BillStatus;
  accountId: number;
}

export interface GenerationBatch {
  bills: RecurringBill[];
  nextPeriod: string;
}

export interface RecurringSnapshot {
  plans: RecurringPlan[];
  pending: RecurringBill[];
  history: RecurringBill[];
}
