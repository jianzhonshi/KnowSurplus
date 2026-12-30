import re

BUILTINS = {'foods': ('餐饮', 0), 'snacks': ('零食饮品', 0), 'fuel': ('汽车加油', 0), 'travel': ('交通出行', 0), 'games': ('休闲娱乐', 0), 'pets': ('宠物', 0), 'shopping': ('日用购物', 0), 'clothes': ('服饰美容', 0), 'housing': ('房租房贷', 0), 'utilities': ('水电燃气', 0), 'health': ('医疗健康', 0), 'education': ('学习教育', 0), 'communication': ('话费网络', 0), 'social': ('人情往来', 0), 'gifts': ('礼物捐赠', 0), 'sport': ('运动健身', 0), 'digital': ('数码家电', 0), 'trip': ('旅游度假', 0), 'otherexpense': ('其他支出', 0), 'income': ('工资收入', 1), 'invest': ('投资收益', 1), 'bonus': ('奖金补贴', 1), 'parttime': ('兼职副业', 1), 'giftincome': ('红包礼金', 1), 'otherincome': ('其他收入', 1)}
LABELS = {key: value[0] for key,value in BUILTINS.items()}
LABELS['other'] = '其他／未分类'
CATEGORIES = {kind: {key for key,value in BUILTINS.items() if value[1] == kind} for kind in (0,1)}
def valid_category(key, kind):
    if not isinstance(key,str) or kind not in (0,1): return False
    if key in CATEGORIES[kind]: return True
    if not key.startswith(f'custom:{kind}:'): return False
    name=key[9:]
    return name == name.strip() and bool(re.fullmatch(r'[^\x00-\x1F\x7F:]{1,16}',name))
def category_label(key):
    return LABELS.get(key,key[9:] if valid_category(key,0) or valid_category(key,1) else '其他／未分类')
def category_prompt():
    return '；'.join(f'{key}={label}（'+('支出' if kind==0 else '收入')+'）' for key,(label,kind) in BUILTINS.items())
