# 第三方开源致谢与许可证

## fud-ai

- 项目：fud-ai
- 作者：Apoorv Darshan
- 来源：https://github.com/apoorvdarshan/fud-ai
- 许可证：MIT License

### 复用说明

本 App 在产品思路上借鉴了 fud-ai 的以下设计，相关代码为本项目独立实现；
如有与原项目相同或相近的代码片段，均按 MIT 许可证使用并保留上述署名：

1. **BYOK（Bring Your Own Key）**：用户自带 API Key / 自备 OpenAI 兼容接口，
   Key 只存本机钥匙串，开发者不设中转服务器、不收积分。
2. **拍照/文字估算先确认再入账**：AI 估算结果进入可编辑确认区，
   用户核对修改后才写入饮食记录，避免错误数据直接入账。
3. **目标公式兜底**：无 AI / 未配置接口时，用 Mifflin-St Jeor 公式计算
   热量与蛋白质目标，并用本地规则做食物粗估与每日建议，保证离线可用。
4. **HealthKit UUID 标记**：写入苹果健康的膳食样本用
   `HKMetadataKeySyncIdentifier` 标记本机记录 UUID，便于去重与日后同步。

### MIT License 全文

```
MIT License

Copyright (c) Apoorv Darshan

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## 其他说明

- 本 App 未内置任何第三方反代、账号登录或积分系统代码。
- 设置页提到的 WorkBuddy 反代项目 baiyea/workbuddy2api-ui
  （https://github.com/baiyea/workbuddy2api-ui）仅为用户可选的外部
  局域网接口来源说明，本仓库不包含其代码，也不对其可用性与合规性负责；
  使用第三方反代可能违反上游平台规则，存在封号风险，由用户自行决定。
