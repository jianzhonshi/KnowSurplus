# 文字 AI 记账

- domain：草稿和连接协议、字段校验、分类及整数分转换。
- data/DeepSeekGateway：只请求自有服务端，不保存模型密钥；网络资源请求后销毁。
- data/RdbAssistantRepository：连接设置与本地草稿、事务批次入库和持久去重。
- presentation：可编辑卡片、草稿恢复、解析与保存操作锁；失败保留卡片，确认前不会写流水。
- AssistantModule：装配网关、公共数据库连接与 ViewModel。

数据库版本 2 为流水增加默认空备注和 manual 来源，并新增 assistant_state、assistant_batches；旧流水金额、ID 和周期关联不变。客户端与服务端均校验格式，最终入账再次校验所选草稿。批次和流水在同一事务提交，重复同一批次返回原 ID；事务失败不保留半批记录。用户清除卡片只清除草稿，不删除批次去重或流水。

启动、接口、模型配置和测试限制详见根目录 `server/README.md`。
