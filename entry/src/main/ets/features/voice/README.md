# 语音录入

入口：底部“AI助手”→“文字/语音记账”→“开始语音录入”。首次点击才请求麦克风权限；允许后可口述普通话，点击“结束并识别”或等待系统检测停顿结束。单次最多 55 秒。

识别文字先单独展示，结束后可以编辑，点击“加入下方输入框”追加到现有文字。不会自动调用 DeepSeek 或入库。核对输入后点击解析，再核对卡片并确认入账。清除识别文字、取消录入均不删除已有输入和待确认卡片；合并超过 2000 字时保留两边内容并提示先缩短输入。

## 实现

- `data/HarmonyVoicePlatform`：Core Speech Kit，`zh-CN`、`online: 1`（离线）、`recognizerMode: short`；`recognitionMode: 0` 明确使用系统麦克风，PCM 16kHz／16bit／单声道。只声明前台麦克风权限，不保存音频文件，不上传录音。
- `presentation/VoiceViewModel`：权限、准备、聆听、结束状态；初始化 15 秒、录音 55 秒和整理结果 8 秒超时。最终文字需核对，错误时已有识别文字保留供核对。
- `VoiceLifecycle`：同一时刻仅一个语音会话。组件离开、窗口销毁、应用后台和 Ability 销毁时取消；不会自动恢复。许可或引擎创建尚未返回时也会使会话失效，迟到的引擎只释放、不启动；过期回调无法覆盖新会话。
- `VoiceInputPanel`：结果编辑、追加、清除和状态提示，复用文字记账的确认流程。正在识别时禁用解析。

若设备缺少 `SystemCapability.AI.SpeechRecognizer`，显示不支持提示并保留文字入口。电脑模拟器型号包含 `emulator` 时直接拦截；即使声明该 syscap，也不能代表具备实际识别能力。[对应 SDK 的官方指南](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides-V5/speechrecognizer-guide-V5)明确不支持模拟器，应在支持该能力的鸿蒙真机测试。系统服务启动失败、无结果或拒绝权限时也保留文字入口；权限可在系统应用设置中手动开启。没有云端语音兜底或第二个语音服务密钥。

接口约定依据[鸿蒙语音识别 API](https://developer.huawei.com/consumer/cn/doc/harmonyOS-references/hms-ai-speechrecognizer/)和[开发指南](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/speechrecognizer-guide/)，并使用本机 SDK 类型编译验证。语音输入只负责转文字，金额、相对日期和分类由现有 DeepSeek 解析链路处理。

## 验证

设置 `DEVECO_SDK_HOME` 后执行 `node --test tests/voice.test.cjs`。测试使用可控的权限、时钟和识别回调，验证实际 ViewModel、平台参数适配和 SQLite 确认入账，不能替代真实麦克风识别验收。完整范围与设备操作步骤见根目录 [docs/validation-voice.md](../../../../../../docs/validation-voice.md)。
