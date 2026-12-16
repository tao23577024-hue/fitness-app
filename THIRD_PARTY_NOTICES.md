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

## free-exercise-db（动作库数据）

- 项目：free-exercise-db
- 作者：yuhonas
- 来源：https://github.com/yuhonas/free-exercise-db
- 许可证：The Unlicense（数据释放至公有领域）

### 复用说明

动作库的动作条目（id、英文名、肌群/器械/难度分类）与演示图片
取自该数据集，中文名、动作要领与常见错误为本项目整理翻译。
数据集维护者说明：JSON 数据为公有领域；图片源自上游项目，
其原始版权归属未经完全核实，商业或公开分发使用前请自行评估。
演示图通过 GitHub raw 远程加载，未打包进 App。

### The Unlicense 全文

```
This is free and unencumbered software released into the public domain.

Anyone is free to copy, modify, publish, use, compile, sell, or
distribute this software, either in source code form or as a compiled
binary, for any purpose, commercial or non-commercial, and by any
means.

In jurisdictions that recognize copyright laws, the author or authors
of this software dedicate any and all copyright interest in the
software to the public domain. We make this dedication for the benefit
of the public at large and to the detriment of our heirs and
successors. We intend this dedication to be an overt act of
relinquishment in perpetuity of all present and future rights to this
software under copyright law.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.
IN NO EVENT SHALL THE AUTHORS BE LIABLE FOR ANY CLAIM, DAMAGES OR
OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE,
ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR
OTHER DEALINGS IN THE SOFTWARE.
```

## GYM Paper（界面设计思路借鉴）

- 项目：GYM Paper
- 作者：Metehan Kaya（designermetehan-coder）
- 来源：https://github.com/designermetehan-coder/gym-paper
- 许可证：MIT License

### 借鉴说明

本 App 的界面视觉语言对齐 GYM Paper 的设计（对照其仓库截图与
DESIGN.md 提炼）：青柠绿只标记主行动、页眉青柠渐变洗色、墨色大卡、
不透明纸白卡片、Bold Italic 标题与 Heavy Italic 等宽数字、宏量营养
固定色（蛋白玫红/碳水橄榄/脂肪蓝）、一周日期条、设计 token 化
（其原项目为 Figma 变量镜像 SwiftUI tokens）、触控目标不小于 44pt。
相关代码为本项目独立实现，未复制其源码、图标与品牌资产
（其名称与图标不在 MIT 授权范围内，本 App 使用自有名称与图标）。

## Loopr（数据瓷砖思路借鉴）

- 项目：Loopr Longevity
- 作者：datPascal
- 来源：https://github.com/datPascal/Loopr
- 许可证：MIT License

### 借鉴说明

今日页「数据瓷砖」借鉴了 Loopr 的信息架构：睡眠/恢复/训练等数据
做成瓷砖卡片，带状态色与小趋势，点开进对应详情页。相关代码为
本项目独立实现，未复制其源码与素材；恢复分为本项目按睡眠/静息心率/
活动做的粗略估算，仅供参考，不是医疗结论。

## 悬浮选项栏与定制化（思路借鉴）

- union-tab-view（unionst，MIT）：液态玻璃悬浮 tab 栏与 safe area 处理思路。
- LiquidGlassKit（muhittincamdali）：悬浮 tab 栏与主题预设思路。
- 可定制仪表盘通用思路：卡片拖拽重排、尺寸切换、显隐与预设本地保存。

本 App 的底部选项栏收起/键盘隐藏、玻璃透明度、主题配色与今日页
卡片排序/显隐/尺寸均为独立实现，未复制上述项目源码与素材。
