# 燃脂健身（FitnessApp）

面向大众、可定制的 iOS 运动健康 App：AI 教练智能体 + 饮食记录 + AI 估算（自带 Key）+ 训练计划 + 动作库 + 体重趋势 + 苹果健康同步。
GYM Paper 式视觉语言（青柠页眉洗色、墨色大卡、不透明纸白卡、斜体粗标题与重斜体数字、青柠胶囊主按钮、一周日期条）+ Loopr 式今日数据瓷砖（热量/蛋白/步数/睡眠/恢复/体重，状态点+小趋势，点开详情）+ 悬浮 Tab 栏；部署目标 iOS 17+。

> 本工程未在真机验证，首次编译/安装后请按下方步骤自测；热量与营养估算仅供参考，不构成医疗建议。

## 功能

- **首次引导**：性别 / 年龄 / 身高 / 体重 / 目标体重 / 目标类型（减脂·增肌·维持）/ 活动水平 / 训练分化，
  用 Mifflin-St Jeor 公式自动算每日热量与蛋白质目标，可手动覆盖。
- **今日**：Hero 大标题问候 + 剩余热量大数字进度环、蛋白质/碳水/脂肪进度、喝水打卡、
  AI 每日建议（无接口时本地规则）、苹果健康步数/活动/心率/睡眠、今日餐食列表。
- **AI 教练「瑞安」**：对话式智能体，结合你的真实数据（剩余热量/蛋白缺口/训练完成/体重趋势/
  步数睡眠）回答；能帮你记一餐、把动作加入今日训练、调整热量/蛋白目标、记录体重、
  生成今日训练安排——每项动作都先弹确认卡，点确认才执行。用你已配置的 AI 预设/Key
  （硅基流动/百炼/DeepSeek/智谱等），打字机回复、快捷指令、对话历史本地保存可清空；
  无 Key 时本地规则兜底（关键词指令 + 数据问答）。
- **记餐**：四种方式——手动填写、食物库按克计算、文字描述估算、拍照+文字估算；
  估算结果先进入可编辑确认区，确认后才入账；餐食照片随餐存档在本机。
- **训练**：分化自选（推拉腿 / 上下肢 / 全身 / 部位分化），动作可增删改组数、次数、重量，
  按日期勾选完成；可从动作库选动作添加/替换，点动作名看演示与要领。
- **动作库**：130+ 常见动作（数据来自开源 free-exercise-db，公有领域），按部位分类、
  搜索、器械筛选；详情含两帧循环演示动画、中文动作要领、主要/辅助肌群、常见错误，
  可一键加入今日训练，也可跳转哔哩哔哩看真人演示视频。
- **体重**：记录体重与可选体脂、趋势曲线与目标线、累计变化，保存后目标公式自动重算。
- **设置**：档案与目标预算、主题强调色（6 色）、斤/kg 切换、喝水/步数目标、
  食物库增删改、AI 接口设置、苹果健康授权、重新引导。
- **苹果健康（HealthKit）**：读取步数/活动消耗/静息心率/睡眠/体重；
  把饮食（热量/蛋白质/碳水/脂肪）与体重写回，样本带 UUID 标记防重复。

## 定制

所有个人化都在 App 内完成，不写死任何个人数据：档案、目标、主题色、单位、
训练分化与动作、食物库、AI 接口均可改。改显示名/Bundle ID 请编辑 `project.yml`
（默认显示名「燃脂健身」，Bundle ID `com.fitness.app`）。

## AI 设置（BYOK，自带 Key）

路径：设置 → AI 接口设置。支持任意 OpenAI 兼容接口：

1. 填接口地址（如 `https://api.openai.com/v1`，或局域网 `http://192.168.x.x:7863/v1`；
   只填域名会自动补 `/v1`）。
2. 填 API Key（只存本机钥匙串 Keychain，不上传、不进源码；本地无鉴权接口可留空）。
3. 填模型名，或点「获取模型列表」从 `/v1/models` 拉取后点选；点「测试连接」验证。
4. 拍照估算需要视觉（多模态）模型；纯文字模型只能做文字估算。
5. 不配置也能用：文字估算与每日建议自动改用本地规则，完全离线免费。

### 局域网本地接口

电脑上跑的 OpenAI 兼容服务（LM Studio、Ollama 网关、自建服务等）可用局域网地址。
手机需与电脑同一 Wi-Fi，首次连接允许「本地网络」授权，电脑防火墙放行对应端口。
App 已声明 `NSAllowsLocalNetworking`，允许局域网 HTTP。

### 预设一：硅基流动 SiliconFlow（免费额度）

设置页点「一键填入硅基流动接口」，自动填入 `https://api.siliconflow.cn/v1`
与视觉模型 `Qwen/Qwen2.5-VL-72B-Instruct`（以下架情况以平台在架列表为准，
可在「获取模型列表」里换 Qwen VL 型号）。到
[硅基流动控制台](https://cloud.siliconflow.cn) 注册（新用户通常赠送约 14 元
余额 / 约 2000 万 token，以平台活动为准），创建 API Key 填进来保存即可。

### 预设二：阿里云百炼（免费额度）

设置页点「一键填入阿里云百炼接口」，自动填入
`https://dashscope.aliyuncs.com/compatible-mode/v1` 与视觉模型 `qwen3-vl-plus`。
新用户开通百炼后自动发放免费额度（每模型约 100 万 token、90 天有效、
华北 2 北京地域，以控制台为准），在
[百炼控制台](https://bailian.console.aliyun.com) 创建 API Key 填进来保存即可。
提醒：在控制台打开「免费额度用完即停」，避免额度用完后自动转按量付费。

### 预设三：DeepSeek 官方

设置页点「一键填入 DeepSeek 官方接口」，自动填入 `https://api.deepseek.com/v1`
与模型 `deepseek-flash`（支持图片输入，适合拍照估热量）。无需部署任何设备：
在 [DeepSeek 开放平台](https://platform.deepseek.com) 注册、充值少量金额、
创建 API Key 填进来保存，再点「测试连接」/「获取模型列表」即可。
按量计费、费用极低，一次估算通常只需几分钱。

### 预设四：智谱 GLM 免费视觉（免费）

设置页点「一键填入智谱 GLM 免费视觉接口」，自动填入
`https://open.bigmodel.cn/api/paas/v4` 与模型 `glm-4.6v-flash`
（也可点「切换为 glm-4v-flash」换用同系模型）。到
[智谱开放平台](https://open.bigmodel.cn) 注册并实名认证，创建 API Key
填进来保存，再点「测试连接」/「获取模型列表」即可，无需充值、无需部署。
Flash 系视觉模型官方定价为免费（以智谱官方页面为准），适合拍照估热量；
免费档有限流，高峰时可能排队或暂时不可用，介意稳定性可改用硅基流动/百炼免费额度预设。

### 预设五：WorkBuddy 反代（局域网）

设置页有「WorkBuddy 反代」预设入口，一键填入地址模板 `http://电脑局域网IP:7863/v1`，
把 IP 部分改成你电脑的实际局域网 IP，再填 Key（如反代要求）与模型名，测试连接即可。

用法：先在电脑上运行 WorkBuddy 反代项目（如
[baiyea/workbuddy2api-ui](https://github.com/baiyea/workbuddy2api-ui)），
手机与电脑连同一 Wi-Fi 后填地址，即可用你账号的积分跑 AI 估算与建议。

⚠️ **风险提示**：这是非官方第三方方案，可能违反上游平台规则，存在封号、积分失效、
数据经第三方等风险。本 App 不内置反代代码、账号登录或自动签到/刷积分功能，
是否使用由你自行决定并承担后果。官方 API / 本地模型无此风险。

## 编译、签名、安装

### 方式一：GitHub Actions 出未签名 IPA（推荐，无需 Mac）

1. 在 GitHub 新建一个**空的私有仓库**，名字建议 `fitness-app`（不要勾选自动生成 README/.gitignore）。
2. 把本工程推上去，并确认授权 Actions 运行（仓库 Settings → Actions → 允许运行；
   推送时如需登录授权，按 GitHub 提示勾选授权即可）。
3. 推送到 `main` 或在 Actions 页手动运行 `Build Unsigned IPA`。
4. 构建完成后在该次运行页下载 artifact **`FitnessApp-unsigned-ipa`**，解压得 `FitnessApp-unsigned.ipa`。
5. 用你自己的证书/签名工具（如爱思助手、AltStore、自有开发者证书）签名后安装到 iPhone。
   注意：HealthKit 需要签名证书带 HealthKit 能力（entitlements 已声明），
   普通免费个人证书可能无法启用健康同步，其余功能不受影响。

工作流说明：`.github/workflows/build-ipa.yml` 使用 `macos-latest` + 最新 Xcode（iOS 26 SDK，
编译液态玻璃 API 必需），图标由 `icon-1024.png.b64` 解码还原，`CODE_SIGNING_ALLOWED=NO` 出未签名包。

### 方式二：本地 Xcode

```bash
brew install xcodegen
xcodegen generate
open FitnessApp.xcodeproj   # 选你的签名团队后真机运行
```

## 工程结构

```
fitness-app/
├── project.yml                  # XcodeGen 工程定义（Info.plist/entitlements 在此声明）
├── .github/workflows/build-ipa.yml
├── THIRD_PARTY_NOTICES.md       # fud-ai MIT 全文与署名
└── FitnessApp/
    ├── FitnessAppApp.swift      # 入口
    ├── Models.swift             # 档案/目标公式/主题/单位/训练分化/食物库
    ├── AppStore.swift           # 本地存储（UserDefaults）
    ├── AIService.swift          # BYOK AI：Keychain、模型列表、估算、本地兜底
    ├── HealthKitManager.swift   # 苹果健康读写（UUID 标记）
    ├── FitnessApp.entitlements  # HealthKit 能力
    ├── Assets.xcassets/         # 黑底正展二头图标
    └── Views/                   # 引导/今日/AI教练/记餐/训练/动作库/体重/设置/设计系统
```

## 开源致谢

AI 思路借鉴开源项目 [apoorvdarshan/fud-ai](https://github.com/apoorvdarshan/fud-ai)
（MIT，作者 Apoorv Darshan）：BYOK 自带 Key、拍照/文字估算先确认再入账、
目标公式与本地规则兜底、HealthKit 样本 UUID 标记。详见 `THIRD_PARTY_NOTICES.md`。

## 下一步（需你操作）

1. 在 GitHub 建空私有仓库 `fitness-app` 并勾选授权（Actions 允许运行）。
2. 推送本工程，下载 `FitnessApp-unsigned-ipa`，用自己的证书签名安装。
3. 真机自测：引导、记餐四方式、AI 接口（硅基流动/百炼免费额度/DeepSeek/智谱免费/WorkBuddy 预设）、动作库选动作与详情演示、健康授权、训练勾选。


## 教练日程权限与定制化

- AI 教练可排整周计划并一键写入训练日程（按周一至周日对应日期），
  可改某天动作、加动作、调整组数次数；排计划前会读取整周日程。
  无 AI 接口时本地规则也能排一周（按当前分化模板）。
- 底部悬浮选项栏：内容预留安全区，滚动时收起为小胶囊，
  教练页键盘弹出时自动隐藏，不遮挡输入框与按钮。
- 设置「定制化」：五套主题配色、深浅外观、液态玻璃透明度滑杆
  （实时生效）、今日页卡片拖动排序与显隐、数据瓷砖与卡片尺寸，
  全部本地持久化。
