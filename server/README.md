# DeepSeek 文字记账服务

## 模拟器语音演示

已支持 Audio Kit 录音 → 电脑本地转写，不需真机或额外语音 API Key。首页松手转写成功后自动调用 DeepSeek 提取账目，确认卡片后才入账。

首次在工程根目录初始化（需联网下载依赖和模型；当前开发电脑已完成）：

```powershell
python -m venv server/.venv
& ./server/.venv/Scripts/python.exe -m pip install -r server/requirements-voice.txt
& ./server/.venv/Scripts/python.exe -m server.setup_voice
```

如下载需要代理，在当前终端设置自己的 `HTTPS_PROXY` 后重试。模型准备后识别可离线运行，模型和虚拟环境不提交仓库。

启动：

```powershell
& ./server/start_voice.ps1
# 建议传入 HDC 路径，持续检测设备晚连接、重启并补建 8765 反向端口
# & ./server/start_voice.ps1 -HdcPath <SDK目录>/default/openharmony/toolchains/hdc.exe
# 等效于：& ./server/.venv/Scripts/python.exe -m server.app --host 127.0.0.1 --port 8765
```

若旧的 8765 服务还在运行，请先停止；使用系统 Python 启动的旧服务可能没有语音依赖。语音版仍读取 `server/.env`，不需重填 DeepSeek 密钥。初始化脚本默认下载速度优先的 `base` 模型，也可运行 `python -m server.setup_voice --model small`。默认优先使用 `server/models/faster-whisper-base`，没有 base 时兼容已有 small；`KNOWSURPLUS_ASR_MODEL` 可明确指定原有模型目录，优先于默认选择。模型运行期间不会自动下载。

服务启动时自动加载模型并预热推理，录音结束后使用单路、固定温度解码，避免多路搜索及温度回退。识别文本经 OpenCC `t2s` 统一为简体中文，再发送给 AI 提取账目。更新后请重装 `requirements-voice.txt`（新增 OpenCC 依赖）。`/health` 的 `speech.warming` 表示预热尚未完成，`speech.profile` 显示 base／small／custom。base 更快，部分词可能比 small 更容易听错；金额、日期和类别始终在确认卡片中核对修改。

传入 `-HdcPath` 或通过 `DEVECO_SDK_HOME`／PATH 找到 HDC 后，服务每 3 秒检查一次已连接的 USB 真机及 TCP 模拟器，仅补建缺失的 `tcp:8765 tcp:8765 [Reverse]`，不改动 IDE 调试端口。设备可以晚于服务启动，也可断开后重连。命令行直接启动 Python 时可传 `--hdc-path <hdc.exe路径>`，或者配置 `KNOWSURPLUS_HDC`。无设备和 HDC 短暂重启不会停止服务。

应用中的 `127.0.0.1` 是设备自身，必须通过 HDC 转发才能连接电脑。USB 真机也需要开启并授权设备调试；脱离电脑使用时应配置可访问的 HTTPS 服务。首页语音浮层的“设置 → 检测连接”由设备实际请求 `/health`，可区分连接失败、模型未配置和 DeepSeek 配置缺失；访问令牌仍以实际业务请求校验为准。

按下文建立 HDC 8765 反向转发，在记账首页长按麦克风、口述普通话、松手结束并识别，在首页浮层直接查看识别文字与待确认账目。首次授权后需重新长按。电脑需要可用麦克风，Windows 设置需允许桌面应用使用麦克风；静音或没说话时可能没有文字。首次识别会加载模型，可等待几秒至数十秒，客户端最多等待 120 秒。

`GET /health` 的 `speech` 独立报告语音模型状态，不代表 DeepSeek 余额充足。语音转写无需等待 DeepSeek 额度恢复；后续解析入账仍需额度。详见[本地语音验收](../docs/validation-local-voice.md)。

## 文字与分析服务

文字与分析接口使用 Python 3.11+ 标准库即可运行；语音使用上面的可选依赖。客户端只调用此服务；DeepSeek 密钥只存放在服务端。默认调用 `https://api.deepseek.com/chat/completions`，模型标识为 `deepseek-flash`，对应 DeepSeek V4.1 Flash。模型名称和服务地址可以在服务端配置。

官方依据：[模型标识](https://api-docs.deepseek.com/quick_start/pricing/)、[JSON 输出](https://api-docs.deepseek.com/guides/json_mode/)、[思考模式开关](https://api-docs.deepseek.com/guides/thinking_mode/)。请求启用 JSON 输出、关闭思考模式并限制输出长度；不读取或返回模型的 reasoning 内容。

## 启动

在项目根目录执行：

```powershell
Copy-Item server/.env.example server/.env
# 在本机编辑 server/.env，填写 DEEPSEEK_API_KEY
python -m server.app --host 127.0.0.1 --port 8765
```

`server/.env` 已被 Git 忽略。不要把密钥放进 ArkTS、截图或提交记录。环境变量优先于 `.env`。未配置密钥时服务仍可启动，解析请求会明确返回配置缺失；不会使用其他模型或规则解析替代。

本机检查：`GET http://127.0.0.1:8765/health`。健康检查返回模型名称、是否配置、运行模式，不返回密钥。

## 鸿蒙模拟器连接

模拟器连接 HDC 后，使用 DevEco SDK 自带的 `hdc` 执行：

```powershell
hdc -t 127.0.0.1:5555 rport tcp:8765 tcp:8765
```

如果设备地址不同，先用 `hdc list targets -v` 查看。长按首页麦克风打开首页浮层后，点击“设置”，服务地址填 `http://127.0.0.1:8765`。此地址通过反向端口连接电脑上的服务，不是直接寻找手机上的 Python 进程。SDK 或模拟器不支持反向端口时，使用部署后的 HTTPS 服务地址。

远程部署应置于 HTTPS 反向代理之后，并配置 `KNOWSURPLUS_TOKEN`，客户端填写相同的“服务访问令牌”。这是访问本项目服务的令牌，不是 DeepSeek 模型密钥。服务默认只监听本机；绑定其他网卡时未配置令牌会拒绝启动。客户端只接受远程 HTTPS，HTTP 仅允许回环地址用于联调。客户端连接配置保存在本地应用数据库，勿将数据库中的访问令牌作为模型密钥使用。

## 使用流程

1. 输入“昨天午饭十八块五，今天打车二十元”，点击解析。
2. 服务收到本次文字和设备参考日期，向 DeepSeek 请求结构化结果；不接收已有流水，也没有写入设备数据库的接口。
3. 检查每张卡片的金额、日期、收支类型、分类和备注，可修改、取消勾选。
4. 缺少信息的字段留空并提示补充；客户端再次校验。未确认、放弃或解析失败均不产生流水。
5. 点击确认后，以本地事务整批入库，金额单位为整数分，保存备注与 assistant 来源。相同批次重试不会重复插入；同一批次修改内容后不能再次入账，需要重新解析新批次。
6. 草稿和修改暂存在本地，切换页面或重启可恢复。上次已成功入账但未收到界面反馈时，恢复后会标记已入账。清除卡片不删除已有记录。

此版本支持 19 个支出、6 个收入预设及人民币金额；预设分类与客户端目录保持测试校验一致。AI 解析只提取预设类别，用户可在卡片中选择本机保存的自定义分类；自定义名称 1–16 字，按收支分开。无法归类、退款、借贷、转账、外币和含糊金额需用户补充，不能依赖模型推定。消费分析支持明确指定自定义类别的查询，并分别汇总；用户确认始终是入账前提。

## 接口

`POST /v1/voice/transcribe`：`Content-Type: audio/pcm`，原始二进制 16kHz／单声道／16bit 小端 PCM，0.5 至 55 秒，沿用服务访问令牌。返回 `{schemaVersion:1,mode:"local",text:"识别文字"}`，无语音时 text 为空；不调用 DeepSeek。音频只在内存处理；依赖缺失、模型未准备或繁忙均明确提示。

`POST /v1/ledger/parse`，`Content-Type: application/json`；服务配置了访问令牌时需 `Authorization: Bearer <服务访问令牌>`。

```json
{"text":"昨天午饭十八块五，今天打车二十元","referenceDate":"2026-12-27","requestId":"text_example_123"}
```

返回包含 `schemaVersion:1`、原请求编号、`mode`、`entries` 和 `warnings`。每笔草稿包括收支类型、分类、字符串元金额、规范日期、备注、勾选状态及缺失字段提示。单次最多 2000 字、20 笔，服务同时最多处理四个解析请求。错误以 `error.code` 和 `error.message` 返回；不将模型错误原文、密钥或消费内容写入服务日志。

## 测试与限制

```powershell
python -m unittest server.tests.test_app -v
node --test tests/data-foundation.test.cjs tests/reliability.test.cjs tests/assistant.test.cjs
python -m server.tests.smoke_http
```

Node 测试需 Node 22.13+，设置 `DEVECO_SDK_HOME`。最后一条命令在同一进程树启动本机模型桩和 HTTP 服务，执行实际 ArkTS 网关到 Python 服务再到 SQLite 入库的完整联调，然后关闭测试服务。使用 8765、8766 端口，测试前请停止占用这些端口的其他服务。

模型桩仅用于测试，响应和客户端会明确标记 `test`，不声称调用了 DeepSeek。早期已用本机配置的真实密钥验证合成文字记账与消费分析请求；密钥不随仓库分发。最新模拟器验收已验证 HDC 反向端口、卡片和草稿恢复，但本次真实接口返回余额不足，成功链路需恢复余额后复验。仍需核对真实输入生成的卡片后再保存，详见[验收记录](../docs/validation-device-2026-12-27.md)。

命令行入口的错误回归：`python -m unittest server.tests.test_cli -v`。它实际启动 `python -m server.app` 子进程，验证分析模块与入口共享异常类型，已知模型／校验错误不会退化为通用 500。

## AI 消费分析接口

- `POST /v1/analysis/plan`：沿用文字记账的 `text`、`referenceDate`、`requestId` 请求结构，返回受限查询条件。客户端独立校验后在本地查询；模型不能提供可执行 SQL。
- `POST /v1/analysis/explain`：上述结构另加 `facts`（查询条件、完整匹配笔数、整数分总额、分类和逐月汇总）。服务端只接受白名单汇总字段，核对合计后要求模型选择已核验结论和建议；不接受模型编造的新金额或新结论。

页面会展示当前范围和筛选条件；单笔相关记录只在本地显示。用户单独点击生成解读后才发送汇总，已有流水／备注不会自动上传。无数据不请求解读。连接配置、鉴权与日志规则同文字解析接口。服务更新后需重启原来的 `python -m server.app` 进程才能提供新路由。

新增测试：

```powershell
node --test tests/analysis.test.cjs
python -m unittest server.tests.test_analysis -v
python -m server.tests.smoke_analysis
# 显式真实模型验证：仅发送测试内存库的合成数据，会调用模型 API。
python -m server.tests.smoke_analysis --live
```

完整范围与限制见[消费分析模块](../entry/src/main/ets/features/analysis/README.md)和[验收记录](../docs/validation-ai-analysis.md)。
