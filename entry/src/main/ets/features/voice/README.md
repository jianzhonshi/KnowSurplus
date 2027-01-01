# 语音录入：模拟器与电脑本地转写

当前默认入口使用 Audio Kit 录音，不依赖模拟器不支持的 Core Speech Kit 识别引擎。

流程：电脑麦克风 → 模拟器 AudioCapturer → 松手释放麦克风 → 本地 faster-whisper 转写 → 自动 DeepSeek 解析 → 首页浮层核对卡片 → 确认入账。

首页“＋”上方为麦克风悬浮按钮，按住约 200ms 开始录音，松手后仍留在首页，等待转写完成才自动解析。显示录音秒数、实际音量、无声提示、识别结果和可编辑待确认账目，不再打开原来的文字输入面板。需要连接设置时在首页浮层点击“设置”。语音文字会自动发送到已配置的记账服务用于提取账目；已有流水不上传。

首次授权／准备未完成就松手会取消，授权后需重新按住，不会延迟开始录音。松手事件重复触发只处理一次；没有文字、转写失败或被取消时不会请求账目解析。已有未确认批次先确认或放弃。录音最多 55 秒，达到上限自动转写后仍可松手进入解析。关闭浮层、切换标签或进入后台会取消录音，并忽略迟到结果。识别及解析均不自动写流水，只有确认卡片后才入账。

`HomeVoiceFlow` 组织录音结束、等待有效识别结果与自动解析；`HomeVoicePanel` 负责首页录音状态、结果、卡片、连接设置及错误重试。`VoiceViewModel.waitForResult()` 在成功完成、取消、失败或超时时结束等待，失败的部分文字不会自动解析。

## 运行

电脑需提前安装依赖和下载模型，见根目录 [server/README.md](../../../../../../server/README.md)。使用 server/.venv 启动服务，地址沿用文字解析的连接设置，模拟器通过 HDC 反向端口访问电脑。当前电脑已准备模型；其他电脑克隆后需单独初始化，模型与虚拟环境不提交 Git。

## 职责与约束

- AudioVoicePlatform：检查 Audio Capturer 能力，开始录音时通过 MicrophoneAccess 申请权限，读取最新连接设置，创建 16kHz／单声道／16bit 小端 PCM 采集器。模拟器可使用此能力。
- PcmVoiceEngine：有界内存缓冲，最多 55 秒，显示实际采集秒数和峰值音量；结束后先停止并释放麦克风，再上传二进制音频；不足半秒不上传。
- LocalVoiceGateway：沿用服务令牌及 HTTPS／回环地址校验，请求最长等待 120 秒，校验 local 标识、版本及文字长度，取消销毁请求。
- VoiceViewModel／VoiceLifecycle：准备 15 秒、录音 55 秒、转写等待 125 秒；离开页面或后台取消；迟到结果不能覆盖新会话。
- server/speech.py：本地 CPU int8、中文和语音活动检测，单次只处理一段；音频仅在内存处理，不保存文件，不发给 DeepSeek，不打印识别文字。

录音时取消／离开页面会丢弃音频，不上传。转写阶段取消中止客户端请求并忽略迟到结果；已在电脑开始的计算可能运行到该段结束，但不会写流水。使用远程连接时，音频会发给用户配置的服务；课程演示推荐经 HDC 连接本机。

旧 HarmonyVoicePlatform 保留为系统识别参考，默认入口不选用它；其模拟器限制仍有效。实现依据[模拟器音频输入说明](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-emulator-more-features/)和 [faster-whisper](https://github.com/SYSTRAN/faster-whisper)。

## 验证

状态、缓冲、二进制上传、取消、迟到响应及用户确认有自动化覆盖；真实本地模型通过中文合成录音验证，模拟器实际收到电脑麦克风 PCM 数据。完整范围及待验收项见 [docs/validation-local-voice.md](../../../../../../docs/validation-local-voice.md)。
