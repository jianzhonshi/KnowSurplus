# 账目展示与统计

- `LedgerDate` 负责解析原有日期字符串及显示格式；编辑弹窗只维护一个日期值，确认时原样写入提交对象。
- `LedgerEntryOrder` 将流水按记账日期倒序排列，同日按自增 ID 倒序（后入库在前）；先解析日期，兼容未补零的历史记录，无效日期排在末尾。全部账目与金额搜索使用同一规则，编辑不改变原有入库顺序。
- `RdbStatisticsRepository` 使用 SQLite 的 `SUM`、`CASE` 与 `GROUP BY` 汇总月收支、月分类支出和年度各月收支，兼容原数据库未补零日期。
- `LedgerStatisticsService` 验证查询年月。
- `LedgerStatisticsViewModel` 接收数据库结果，管理加载状态与过期响应；不遍历流水求和。
- `LedgerHeader`、`LedgerMonthSummary`、`LedgerEntryCard` 各自负责标题、月汇总及带日期的单笔记录。
- `LedgerStatisticsPanel` 与首页共享同一个统计 ViewModel。`LedgerChartOptions` 仅做图表格式适配与元/分转换，不汇总流水。

首页月卡片支持切换月份；下方“全部账目”仍保留全部流水，金额搜索只筛选列表，不改变统计口径。保存后汇总切换到该笔记录所属月份；删除或从周期账单返回后重新查询数据库。

新增／删除按钮保留原来的浮动位置，列表不再为按钮预留整行高度。列表末尾提供滚动余量，最后一笔记录可滚动至按钮上方查看和操作。

不新增 HTTP 服务，统计结果由本地 RDB 数据层统一返回。新统计接口只读，不修改历史数据。
