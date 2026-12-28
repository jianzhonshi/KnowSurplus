# 模拟器本地语音改造验收

## 已完成

- 默认入口改为 Audio Kit 录音，经现有服务连接发送给电脑本地 faster-whisper，模拟器可用。语音转写无需 API Key，不消耗 DeepSeek 额度。
- 本机独立 `server/.venv` 已安装依赖，small 多语言模型（约 484MB）已下载，CPU int8 加载成功。模型和虚拟环境忽略，不上传 Git。
- `/health` 独立报告语音状态；新版服务由虚拟环境启动，沿用原有 DeepSeek 配置。
- 采集界面显示实际秒数和峰值音量；结束时先释放麦克风，再上传和转写。录音／转写可取消，不自动解析或入账。
- 接口接受 0.5 至 55 秒的 16kHz、单声道、S16LE PCM；限制长度、并发并沿用服务鉴权。音频不保存文件、不发给 DeepSeek。

## 真实模型验证

Windows 自带 Huihui 中文声音合成固定素材：“昨天午饭十八块五，今天打车二十元。”这是合成录音，不是用户现场讲话，也不是返回固定文本的识别桩。

4.745 秒录音通过实际 ArkTS LocalVoiceGateway、HTTP 服务和真实本地 small 模型，返回：

> 昨天午飯18.5元,今天打車20元

首次请求约 8 秒，含模型加载。未调用 DeepSeek，未写入账目。模型可能返回繁体字或不同标点，仍需核对文字、金额和卡片。

## 模拟器验证

覆盖安装成功，原有数据库保留，已有 HDC 8765 反向转发可用。本地转写入口可操作，实际采集秒数从 0 增至 53.9 秒，环境低音量约 1%；结束后进入转写，随后提示无识别文字并恢复按钮。此项证明 PCM 采集、上传和空结果恢复，不代表现场中文识别准确率验收。

另外实际启动录音，切换到底部记账页再返回，页面提示“离开页面，已取消本次语音录入”，开始与解析按钮恢复可用，没有自动继续录音。

真实用户口述到设备确认入账的完整演示仍需用户现场说话。2026-12-28 额度恢复后，已完成合成录音、本地真实转写、真实 DeepSeek 解析和独立测试库确认去重，详见[复验记录](validation-deepseek-2026-12-28.md)。DeepSeek 沿用原服务，没有替换为其他模型；默认自动化确认测试仍使用明确的解析桩。

## 自动化复现

76 项客户端／SQLite 测试与 25 项 Python 测试通过，合计 101 项；HarmonyOS 编译和覆盖安装通过。逐表比较验收前后的流水、周期计划、账单、预测排除设置、迁移版本及自增序列均不变，仍为原有 7 笔流水。

设置 `DEVECO_SDK_HOME` 后：

```powershell
node --test tests/data-foundation.test.cjs tests/reliability.test.cjs tests/assistant.test.cjs tests/analysis.test.cjs tests/voice.test.cjs tests/pcm-voice.test.cjs tests/audio-adapter.test.cjs
python -m unittest server.tests.test_app server.tests.test_analysis server.tests.test_cli server.tests.test_speech -q
```

客户端覆盖缓冲复制、长度上限、禁止自动上传、取消释放、启动与转写迟到、短录音提示、服务错误、响应校验、鉴权及 CPU 等待。服务端覆盖鉴权、格式、长度、无 DeepSeek 调用、繁忙和模型未准备状态。

真实模型 HTTP 验收需先启动本机服务，准备自己的或合成的 16kHz 单声道 S16LE PCM 录音：

```powershell
node tests/voice-http-smoke.cjs <PCM文件路径>
```

此脚本调用实际识别模型，不模拟识别文字，不调用 DeepSeek 或写账。验收录音不随代码发布。
