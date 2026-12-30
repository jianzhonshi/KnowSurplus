import re
from pathlib import Path
import unittest
from server.categories import BUILTINS, valid_category, category_label
from server.analysis import validate_plan,validate_facts,interpretations
from server.tests.test_analysis import facts,plan
from server.errors import ServiceError

class CategoryTests(unittest.TestCase):
    def test_client_server_presets_match(self):
        text=(Path(__file__).resolve().parents[2]/'entry/src/main/ets/common/categories/Categories.ets').read_text(encoding='utf-8')
        client={key:(label,int(kind)) for key,label,kind in re.findall(r"key: '([^']+)', label: '([^']+)', accountType: ([01])",text)}
        self.assertEqual(client,BUILTINS)
    def test_custom_filters_validate_kind_and_name(self):
        self.assertTrue(valid_category('custom:0:露营',0));self.assertFalse(valid_category('custom:0:露营',1))
        self.assertEqual(category_label('custom:0:露营'),'露营')
        self.assertEqual(validate_plan(plan(category='custom:0:露营'),'2026-12-28')['category'],'custom:0:露营')
        with self.assertRaises(ServiceError):validate_plan(plan(category='custom:1:露营'),'2026-12-28')
    def test_custom_totals_remain_separate_in_verified_explanation(self):
        raw=facts();raw['categories'][0]['category']='custom:0:露营'
        clean=validate_facts(raw,'2026-12-28');observations,_=interpretations(clean)
        self.assertIn('48.79',observations['summary'])
        raw['categories'][0]['category']='shopping';validate_facts(raw,'2026-12-28')
