import { Options } from '@mcui/mccharts';
import { AnnualMonthTotal, CategoryTotal } from '../domain/LedgerStatistics';

interface CategoryValue { name: string; value: number; }

// Adapts database totals to chart options; does not aggregate ledger entries.
export class LedgerChartOptions {
  static categories(totals: CategoryTotal[], label: (key: string) => string): Options {
    const values = totals.map((total: CategoryTotal): CategoryValue => ({ name: label(total.category), value: total.amountMinor / 100 }));
    return new Options({
      legend: { show: true, left: '50%', top: '3%', itemWidth: 10, itemHeight: 10, textStyle: { fontSize: 32 } },
      tooltip: { backgroundColor: '#fff' },
      series: [{ data: values, label: { show: true, fontSize: 36 } }]
    });
  }

  static annual(totals: AnnualMonthTotal[]): Options {
    return new Options({
      legend: { show: true, left: '50%', top: '3%', textStyle: { fontSize: 30 } },
      xAxis: { type: 'category', data: totals.map((total: AnnualMonthTotal) => `${total.month}月`), axisLabel: { fontSize: 30 } },
      yAxis: { type: 'value', name: '金额（元）', axisLabel: { fontSize: 28 }, nameTextStyle: { fontSize: 28 } },
      series: [
        { name: '收入', data: totals.map((total: AnnualMonthTotal) => total.incomeMinor / 100), label: { show: false } },
        { name: '支出', data: totals.map((total: AnnualMonthTotal) => total.expenseMinor / 100), label: { show: false } }
      ],
      tooltip: { backgroundColor: '#fff', textStyle: { fontSize: 28 } }
    });
  }
}
