# AI 消费分析验收记录

## 已完成

- 文字记账：使用本机配置的真实 DeepSeek 密钥，合成描述“昨天午饭十八块五，今天打车二十元”正确返回两笔待确认草稿，金额为 18.50、20.00。没有写入设备数据库。
- 消费分析：真实 DeepSeek 正确规划固定年月的支出分类排名；实际 ArkTS 网关经过 Python HTTP 服务取得规划，本地 SQLite 使用合成账目计算结果，再由真实 DeepSeek 选择核验结论。
- 另行使用真实接口验证“最近三个月餐饮支出有什么变化”和“上个月超过一百元的消费”，分类、日期范围及严格大于金额条件符合约定。
- 查询和解读前后比较合成数据库，所有流水不变；检查网络上传结构中没有单笔记录和备注。
- 48 项客户端／数据库测试和 16 项 Python 服务测试均通过，合计 64 项自动化测试。
- 保留文字记账的 HTTP 桩联调，新增消费分析的 HTTP 桩联调；真实消费分析链路以 `--live` 显式触发。
- HarmonyOS `assembleHap` 编译通过。

## 复现

设置 `DEVECO_SDK_HOME` 后，在项目根目录执行：

```powershell
node --test tests/data-foundation.test.cjs tests/reliability.test.cjs tests/assistant.test.cjs tests/analysis.test.cjs
python -m unittest server.tests.test_app server.tests.test_analysis -v
python -m server.tests.smoke_http
python -m server.tests.smoke_analysis
```

真实接口测试需要本机 `server/.env` 中已配置密钥，会产生模型 API 调用：

```powershell
python -m server.tests.smoke_analysis --live
```

真实测试只创建临时内存 SQLite 数据，发送固定合成问题与汇总，不读取设备流水，不输出密钥。服务和桩服务在测试退出时关闭。

## 待完成

模拟器当前离线，新增 AI 助手分栏、分析结果、关联流水弹层和 HDC 转发的实际设备验收仍待进行。真实接口用例只是有限样例，不代表任意自然语言问题都能准确理解；用户应核对页面中的日期与筛选条件。
