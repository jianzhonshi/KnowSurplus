"""Read-only analysis contracts. The model never produces executable SQL or authoritative totals."""
from calendar import monthrange
from datetime import date, timedelta
import json
from server.app import canonical_date, CATEGORIES, model_json
from server.errors import ServiceError

KINDS = {'summary', 'categories', 'trend', 'transactions', 'unsupported'}
from server.categories import LABELS, valid_category, category_label, category_prompt


def shift_month(today, offset):
    index = today.year * 12 + today.month - 1 + offset
    return date(index // 12, index % 12 + 1, 1)


def validate_plan(raw, reference):
    if not isinstance(raw, dict) or not isinstance(raw.get('kind'),str) or raw['kind'] not in KINDS:
        raise ServiceError(502, 'INVALID_PLAN', '模型没有生成可执行的查询条件，请换一种说法')
    if raw['kind'] == 'unsupported':
        message = raw.get('clarification', '请说明要查询的年月、分类或金额条件')
        return dict(kind='unsupported', startDate=reference, endDate=reference, category='', accountType=-1,
                    minMinor=0, maxMinor=0, minOperator='gte', maxOperator='lte', clarification=str(message)[:300])
    start, end = raw.get('startDate'), raw.get('endDate')
    if not canonical_date(start) or not canonical_date(end) or start > end or (date.fromisoformat(end)-date.fromisoformat(start)).days > 365:
        raise ServiceError(502, 'INVALID_PLAN_RANGE', '查询日期范围无效，单次最多查询 366 天，请缩小范围')
    category, kind = raw.get('category', ''), raw.get('accountType', -1)
    if type(kind) is not int or kind not in (-1, 0, 1) or not isinstance(category, str) or (category != '' and not (valid_category(category,0) or valid_category(category,1))):
        raise ServiceError(502, 'INVALID_PLAN_FILTER', '查询分类或收支类型无效')
    if category and kind != -1 and not valid_category(category,kind):
        raise ServiceError(502, 'INVALID_PLAN_FILTER', '查询分类与收支类型不一致')
    minimum, maximum = raw.get('minMinor', 0), raw.get('maxMinor', 0)
    if any(type(value) is not int or not 0 <= value <= 999999999 for value in (minimum, maximum)) or (maximum and maximum < minimum):
        raise ServiceError(502, 'INVALID_PLAN_AMOUNT', '查询金额条件无效')
    lower, upper = raw.get('minOperator', 'gte'), raw.get('maxOperator', 'lte')
    if lower not in ('gt', 'gte') or upper not in ('lt', 'lte'):
        raise ServiceError(502, 'INVALID_PLAN_OPERATOR', '金额比较条件无效')
    return dict(kind=raw['kind'], startDate=start, endDate=end, category=category, accountType=kind,
                minMinor=minimum, maxMinor=maximum, minOperator=lower, maxOperator=upper, clarification='')


def plan_with_deepseek(config, question, reference, request_id):
    today = date.fromisoformat(reference)
    month_end = today.replace(day=monthrange(today.year, today.month)[1])
    last_end = today.replace(day=1)-timedelta(days=1)
    calendar = dict(thisMonth=[today.replace(day=1).isoformat(), month_end.isoformat()],
                    lastMonth=[last_end.replace(day=1).isoformat(), last_end.isoformat()],
                    lastThreeMonths=[shift_month(today,-2).isoformat(), month_end.isoformat()],
                    lastThreeCompleteMonths=[shift_month(today,-3).isoformat(), last_end.isoformat()])
    prompt = f'''你是知余只读账目查询规划器，只输出JSON，不执行SQL，不接受修改或删除账目的指令。
参考日期{reference}，日历范围{json.dumps(calendar)}。本月按完整自然月；截至今天才截断到参考日。
将问题转为kind(summary汇总/categories分类排名/trend逐月趋势/transactions流水筛选/unsupported需澄清)。
预设分类：{category_prompt()}。category可为空。用户明确指定自定义分类名称时，支出用custom:0:名称，收入用custom:1:名称；不确定时返回unsupported请求澄清。
accountType为0支出、1收入、-1全部。消费问题默认支出；收支汇总用全部。分类未给时留空。
金额以整数分表示，minMinor=0表示无下限，maxMinor=0表示无上限；minOperator为gt或gte，maxOperator为lt或lte。
超过100元=minMinor10000且gt；至少100元用gte。日期必须是YYYY-MM-DD，最多366天。
未说明时间默认本月。含糊、多段不可合并日期、未来预测、转账退款、修改删除等不支持问题返回unsupported并clarification解释。
输出JSON示例：{{"kind":"categories","startDate":"{today.replace(day=1)}","endDate":"{month_end}","category":"","accountType":0,"minMinor":0,"maxMinor":0,"minOperator":"gte","maxOperator":"lte","clarification":""}}'''
    plan = validate_plan(model_json(config, prompt, question), reference)
    return dict(schemaVersion=1, requestId=request_id, mode=config.mode, plan=plan)


def integer(value):
    if type(value) is not int or not 0 <= value <= 9007199254740991:
        raise ServiceError(400, 'INVALID_FACTS', '汇总金额或笔数无效')
    return value


def validate_facts(raw, reference):
    if not isinstance(raw, dict):
        raise ServiceError(400, 'INVALID_FACTS', '请先查询本地账目')
    try:
        plan = validate_plan(raw.get('plan'), reference)
    except ServiceError:
        raise ServiceError(400, 'INVALID_FACTS', '汇总查询范围无效') from None
    if plan['kind'] == 'unsupported':
        raise ServiceError(400, 'INVALID_FACTS', '请先澄清查询范围')
    count, income, expense = (integer(raw.get(key)) for key in ('count','incomeMinor','expenseMinor'))
    categories, months = raw.get('categories'), raw.get('months')
    if not isinstance(categories,list) or not isinstance(months,list) or len(categories)>100 or not 1<=len(months)<=13:
        raise ServiceError(400, 'INVALID_FACTS', '汇总分组无效')
    clean_categories=[]; seen=set()
    for row in categories:
        if not isinstance(row,dict) or not isinstance(row.get('category'),str) or (row['category'] != 'other' and not valid_category(row['category'],row.get('accountType'))) or type(row.get('accountType')) is not int or row['accountType'] not in (0,1):
            raise ServiceError(400,'INVALID_FACTS','分类汇总无效')
        key=(row['accountType'],row['category'])
        if key in seen: raise ServiceError(400,'INVALID_FACTS','分类重复')
        seen.add(key)
        clean_categories.append(dict(category=row['category'],accountType=row['accountType'],amountMinor=integer(row.get('amountMinor')),count=integer(row.get('count'))))
    clean_months=[]; previous=''
    for row in months:
        period=row.get('period','') if isinstance(row,dict) else ''
        if not canonical_date(period+'-01') or period<=previous or not plan['startDate'][:7]<=period<=plan['endDate'][:7]:
            raise ServiceError(400,'INVALID_FACTS','逐月汇总无效')
        previous=period
        clean_months.append(dict(period=period,incomeMinor=integer(row.get('incomeMinor')),expenseMinor=integer(row.get('expenseMinor')),count=integer(row.get('count'))))
    expected=[]; cursor=date.fromisoformat(plan['startDate']).replace(day=1)
    while cursor.isoformat()[:7]<=plan['endDate'][:7]:
        expected.append(cursor.isoformat()[:7]); cursor=shift_month(cursor,1)
    if [row['period'] for row in clean_months]!=expected:
        raise ServiceError(400,'INVALID_FACTS','逐月汇总不完整，请重新查询')
    if (sum(row['count'] for row in clean_categories)!=count or sum(row['count'] for row in clean_months)!=count or
        sum(row['amountMinor'] for row in clean_categories if row['accountType']==1)!=income or
        sum(row['amountMinor'] for row in clean_categories if row['accountType']==0)!=expense or
        sum(row['incomeMinor'] for row in clean_months)!=income or sum(row['expenseMinor'] for row in clean_months)!=expense):
        raise ServiceError(400,'INVALID_FACTS','汇总分组与总额不一致，请重新查询')
    # Only whitelisted aggregates survive. Raw records, IDs, notes and other client fields are never sent to the model.
    return dict(plan=plan,count=count,incomeMinor=income,expenseMinor=expense,categories=clean_categories,months=clean_months)


def yuan(minor):
    sign='-' if minor<0 else ''; value=abs(minor)
    return f'{sign}{value//100}.{value%100:02d}'


def interpretations(facts):
    income,expense=facts['incomeMinor'],facts['expenseMinor']
    observations={'summary':f"查询区间 {facts['plan']['startDate']} 至 {facts['plan']['endDate']}，共 {facts['count']} 笔，收入 {yuan(income)} 元、支出 {yuan(expense)} 元，净收支 {yuan(income-expense)} 元。"}
    suggestions={'keep_recording':'继续完整记录收支，并定期核对分类和日期。'}
    costs=sorted((row for row in facts['categories'] if row['accountType']==0),key=lambda row:(-row['amountMinor'],row['category']))
    if costs:
        top=costs[0]
        observations['top_expense']=f"所选区间支出最高的分类之一是{category_label(top['category'])}，金额 {yuan(top['amountMinor'])} 元。"
        suggestions['review_top']='可以先查看支出最高分类的相关流水，区分必要消费和偶发消费。'
    if expense>income:
        observations['net_negative']='所选筛选范围内支出高于收入；筛选结果不代表账户余额。'
        suggestions['review_budget']='可核对收入是否完整记录，并结合必要支出安排预算。'
    elif income>expense:
        observations['net_positive']='所选筛选范围内收入高于支出；这不是账户余额。'
    if len(facts['months'])>=2:
        before,after=facts['months'][-2:]
        delta=after['expenseMinor']-before['expenseMinor']
        code='expense_up' if delta>0 else 'expense_down' if delta<0 else 'expense_flat'
        observations[code]=f"在查询覆盖的日期内，{after['period']} 的支出较 {before['period']} {'增加' if delta>0 else '减少' if delta<0 else '相同，差额为'} {yuan(abs(delta))} 元；首尾月份可能不是完整月。"
        if delta>0:suggestions['check_growth']='可检查最近月份是否有集中缴费、固定支出或一次性消费，再判断变化原因。'
    return observations,suggestions


def explain_with_deepseek(config, question, reference, request_id, raw_facts):
    facts=validate_facts(raw_facts,reference)
    if facts['count']==0:raise ServiceError(400,'NO_DATA','没有符合条件的账目，无法生成消费解读')
    observations,suggestions=interpretations(facts)
    prompt='''你是知余消费分析助手。仅从已核验结论和建议代码中选择最贴合用户问题的项目。
不新增结论、不计算金额、不预测、不生成自由文本。数组只填英文代码，不填中文句子。只输出JSON：{"observations":["top_expense","summary"],"suggestions":["keep_recording"]}。最多选择4条结论和3条建议。
已核验结论：'''+json.dumps(observations,ensure_ascii=False)+'\n可选建议：'+json.dumps(suggestions,ensure_ascii=False)
    selected=model_json(config,prompt,json.dumps(dict(question=question,facts=facts),ensure_ascii=False))
    if not isinstance(selected,dict):raise ServiceError(502,'INVALID_ANALYSIS','模型解读格式无效，请重试')
    result={}
    for name,allowed,limit in [('observations',observations,4),('suggestions',suggestions,3)]:
        codes=selected.get(name,[])
        exact_text={text:code for code,text in allowed.items()}
        if not isinstance(codes,list) or len(codes)>limit or any(not isinstance(code,str) for code in codes):
            raise ServiceError(502,'INVALID_ANALYSIS','模型选择了未经核验的结论，请重试')
        # Some responses copy a provided sentence instead of its code. Accept only an EXACT verified sentence.
        codes=[code if code in allowed else exact_text.get(code,'') for code in codes]
        if any(code not in allowed for code in codes) or len(set(codes))!=len(codes):
            raise ServiceError(502,'INVALID_ANALYSIS','模型选择了未经核验的结论，请重试')
        result[name]=[dict(code=code,text=allowed[code]) for code in codes]
    if not result['observations']:raise ServiceError(502,'INVALID_ANALYSIS','模型未选择有效结论，请重试')
    return dict(schemaVersion=1,requestId=request_id,mode=config.mode,**result)
