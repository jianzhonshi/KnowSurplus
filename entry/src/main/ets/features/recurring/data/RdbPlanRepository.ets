import { relationalStore } from '@kit.ArkData';
import { DatabaseConnection } from '../../../common/database/DatabaseConnection';
import { PlanRepository } from '../domain/RecurringRepositories';
import { PlanStatus, RecurringPlan } from '../domain/RecurringModels';
import { findPlan, readPlan } from './RecurringRows';

export class RdbPlanRepository implements PlanRepository {
  private database: DatabaseConnection;

  constructor(database: DatabaseConnection) {
    this.database = database;
  }

  list(): Promise<RecurringPlan[]> {
    return this.database.run(async (store: relationalStore.RdbStore): Promise<RecurringPlan[]> => {
      const rows = await store.query(new relationalStore.RdbPredicates('recurring_plans').orderByDesc('id'));
      const result: RecurringPlan[] = [];
      try {
        while (rows.goToNextRow()) {
          result.push(readPlan(rows));
        }
      } finally {
        rows.close();
      }
      return result;
    });
  }

  get(id: number): Promise<RecurringPlan> {
    return this.database.run((store: relationalStore.RdbStore): Promise<RecurringPlan> => findPlan(store, id));
  }

  save(plan: RecurringPlan): Promise<void> {
    return this.database.transaction(async (store: relationalStore.RdbStore): Promise<void> => {
      const values: relationalStore.ValuesBucket = {
        name: plan.name, amount_minor: plan.amountMinor, category: plan.category,
        day_of_month: plan.dayOfMonth, starts_on: plan.startsOn, ends_on: plan.endsOn
      };
      if (plan.id === 0) {
        values.status = PlanStatus.Active;
        values.next_period = plan.nextPeriod;
        await store.insert('recurring_plans', values);
      } else {
        const existing = await findPlan(store, plan.id);
        if (existing.status === PlanStatus.Cancelled) {
          throw new Error('已取消的计划不能修改，请新建计划');
        }
        if (existing.startsOn !== plan.startsOn) {
          throw new Error('创建后不能修改起始日期，请新建计划');
        }
        // Preserve the generation cursor and lifecycle; edit only future snapshots.
        await store.update(values, new relationalStore.RdbPredicates('recurring_plans').equalTo('id', plan.id));
      }
    });
  }

  changeStatus(id: number, status: PlanStatus, today: string): Promise<void> {
    return this.database.transaction(async (store: relationalStore.RdbStore): Promise<void> => {
      const plan = await findPlan(store, id);
      if (plan.status === status) return;
      if (plan.status === PlanStatus.Cancelled) {
        throw new Error('已取消的计划不能恢复，请新建计划');
      }
      const values: relationalStore.ValuesBucket = { status: status };
      if (status === PlanStatus.Active && plan.status === PlanStatus.Paused) {
        const currentPeriod = today.slice(0, 7);
        // Months spent paused are deliberately not backfilled upon resumption.
        values.next_period = plan.nextPeriod > currentPeriod ? plan.nextPeriod : currentPeriod;
      }
      await store.update(values, new relationalStore.RdbPredicates('recurring_plans').equalTo('id', id));
    });
  }
}
