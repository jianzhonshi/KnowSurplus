import { BillStatus, PlanStatus, RecurringBill, RecurringPlan } from './RecurringModels';

// Application services depend on these contracts rather than SQL or UI classes.
export interface PlanRepository {
  list(): Promise<RecurringPlan[]>;
  get(id: number): Promise<RecurringPlan>;
  save(plan: RecurringPlan): Promise<void>;
  changeStatus(id: number, status: PlanStatus, today: string): Promise<void>;
}

export interface BillRepository {
  generate(planId: number, today: string): Promise<void>;
  list(status: BillStatus, history: boolean): Promise<RecurringBill[]>;
  confirm(id: number): Promise<void>;
  skip(id: number): Promise<void>;
}
