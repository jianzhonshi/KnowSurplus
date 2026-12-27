import unittest
from unittest.mock import patch
from server.app import Config,ServiceError
from server.analysis import validate_plan,validate_facts,interpretations,plan_with_deepseek,explain_with_deepseek

def plan(**overrides):
    return dict(kind='categories',startDate='2026-12-01',endDate='2026-12-31',category='',accountType=0,
                minMinor=0,maxMinor=0,minOperator='gte',maxOperator='lte',clarification='',**overrides) if not overrides else {**plan(),**overrides}
def facts():return dict(plan=plan(),count=3,incomeMinor=0,expenseMinor=4879,
    categories=[dict(category='foods',accountType=0,amountMinor=1879,count=2),dict(category='fuel',accountType=0,amountMinor=3000,count=1)],
    months=[dict(period='2026-12',incomeMinor=0,expenseMinor=4879,count=3)])

class AnalysisTests(unittest.TestCase):
    def test_plan_validation(self):
        for value in [plan(startDate='2026-02-30'),plan(startDate='2025-01-01'),plan(category="foods' OR 1=1"),plan(minMinor=True),plan(minOperator='delete')]:
            with self.assertRaises(ServiceError):validate_plan(value,'2026-12-27')
        self.assertEqual(validate_plan(plan(minMinor=10000,minOperator='gt'),'2026-12-27')['minOperator'],'gt')
    def test_unsupported(self):
        result=validate_plan(dict(kind='unsupported',clarification='需要澄清'),'2026-12-27')
        self.assertEqual(result['clarification'],'需要澄清')
    def test_fact_consistency_and_privacy(self):
        raw=facts();raw['records']=[dict(note='DO_NOT_SEND')];clean=validate_facts(raw,'2026-12-27');self.assertNotIn('records',clean)
        for modified in [{**facts(),'count':4},{**facts(),'expenseMinor':4880},{**facts(),'months':[]}]:
            with self.assertRaises(ServiceError):validate_facts(modified,'2026-12-27')
    def test_month_coverage(self):
        raw=facts();raw['plan']=plan(startDate='2026-11-01')
        with self.assertRaises(ServiceError):validate_facts(raw,'2026-12-27')
    def test_interpretations_are_derived_from_numbers(self):
        observations,suggestions=interpretations(facts())
        self.assertIn('48.79',observations['summary']);self.assertIn('加油',observations['top_expense']);self.assertIn('30.00',observations['top_expense'])
        self.assertIn('net_negative',observations)
    def test_planner_uses_model_without_executing_sql(self):
        with patch('server.analysis.model_json',return_value=plan()) as model:
            response=plan_with_deepseek(Config(),'本月哪个分类支出最多','2026-12-27','analysis_test_123')
            self.assertEqual(response['plan']['kind'],'categories');self.assertIn('JSON',model.call_args.args[1])
    def test_model_cannot_invent_figures_or_unverified_claims(self):
        with patch('server.analysis.model_json',return_value=dict(observations=['invented_total_999999'],suggestions=[])):
            with self.assertRaises(ServiceError):explain_with_deepseek(Config(),'查询','2026-12-27','analysis_test_123',facts())
        with patch('server.analysis.model_json',return_value=dict(observations=['summary','top_expense'],suggestions=['review_top'])):
            response=explain_with_deepseek(Config(),'查询','2026-12-27','analysis_test_123',facts());self.assertIn('48.79',response['observations'][0]['text'])
        observations,_=interpretations(facts())
        with patch('server.analysis.model_json',return_value=dict(observations=[observations['top_expense']],suggestions=[])):
            response=explain_with_deepseek(Config(),'查询','2026-12-27','analysis_test_123',facts());self.assertEqual(response['observations'][0]['code'],'top_expense')
    def test_empty_data_never_calls_model(self):
        raw=facts();raw.update(count=0,expenseMinor=0,categories=[],months=[dict(period='2026-12',incomeMinor=0,expenseMinor=0,count=0)])
        with patch('server.analysis.model_json') as model:
            with self.assertRaises(ServiceError):explain_with_deepseek(Config(),'查询','2026-12-27','analysis_test_123',raw)
            model.assert_not_called()

if __name__=='__main__':unittest.main()
