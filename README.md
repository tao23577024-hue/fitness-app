# 燃脂健身（FitnessApp）v2.0.3（ui-pastel-v2 分支，粉彩多巴胺 UI）

v2.0.3：液态玻璃调清爽（薄玻璃、弱高光、无彩色反光、细描边、淡背景）；
设置新增「玻璃效果」开关（关=纯色清爽卡片，全 app 生效含底栏/模块/弹窗）；
iOS 26+ 走苹果原生 glassEffect / GlassEffectContainer 接口，低版本回退清爽材质，
GO 弹窗为系统原生 alert（iOS 26 自动液态玻璃）。
v2.0.2：小人不再当全屏背景，限定在首页左上舞台区完整显示、自动变化，
点人物触发弹跳互动；碎碎念恢复正常手绘云朵气泡比例。右侧阶段卡删除，
改为今日热量卡正上方右侧的夸张扁平大字 GO（手绘涂鸦字+手绘箭头+运动图标，
无按钮框）；人物脚下两条线马路与 GO 箭头同斜向。点 GO 弹窗确认
「是否进入训练？」，确认后小人沿跑道加速跑出屏幕消失并跳转训练界面，
训练页里小人继续跑；取消小人原地，返回今日页小人跑回。
背景为主题粉彩渐变，液态玻璃模块三尺寸与微信式液态底栏保留。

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
- **拟人小人（v1.1）**：今日页黑白简笔画小人（SwiftUI 矢量绘制），体型随身高/体重 BMI 变化，
  每减 5 斤一个阶段、体重更新后一点点变瘦；头顶想法气泡显示已减/还差与激励话语（结合连续记录、
  训练完成、蛋白达标等真实数据）；随机轮换打电脑、坐着、躺平、跑步、举哑铃、拉伸、喝水、挥手等动作，点按切换。
- **训练计时（v1.1）**：按今日/所选日计划或动作库自选动作序列，每组时长或次数、组间/动作间休息、
  循环轮数可调；大倒计时+进度环+演示图+下一动作预告，休息时小人休息；震动/音效/本地通知提醒，
  练满后自动勾选今日训练。
- **教练人格（v1.1）**：设置里自定义 AI 教练人格（语气/称呼/口头禅），预置严厉教练/温柔陪伴/
  毒舌损友/专业理性模板一键填入可再改，可恢复默认；系统数据与动作协议不受人格覆盖。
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
- **Apple Watch（watchOS 10+）**：今日剩余热量环、蛋白进度、小人阶段；
  快速记水 +250ml、表冠/步进记体重、训练计时（开始/暂停/休息 30·60·90 秒，
  休息到点震动）。详见下方「Apple Watch 端」。

## Apple Watch 端

手表 App（`FitnessWatch/`，Bundle ID `com.fitness.app.watchkitapp`）随手机 App
一起打包嵌入，装好手机 App 后在 iPhone 的 Watch App 里开启安装即可（或自动安装）。
三页上下滑切换，GYM Paper 青柠黑底：

1. **今日**：剩余热量大数字进度环（已吃/目标）、蛋白质进度条、小人阶段
   （SF Symbol 人形按圆肚子→清瘦缩放 + 4 档阶段条 + 已减/还差斤数，
   口径与手机小人一致：每减 5 斤一个阶段）、手机连接状态点。
2. **记录**：记水 +250ml 一键；记体重转 Digital Crown 或点 +/− 步进
   （斤制 0.1 斤/步、kg 制 0.1kg/步，跟随手机单位设置），保存同步手机。
3. **训练计时**：开始/暂停/继续/停止 + 休息 30/60/90 秒倒计时，休息结束
   震动并自动回到训练计时。手表计时是本地独立的，不驱动手机的组间计时器；
   开始/休息/暂停/停止指令会同步给手机切换运动模式（小人跑步/休息姿态）。

### 同步方式（WatchConnectivity，无需任何账号/能力开关）

- **手机 → 手表**：手机数据一变（记餐/记水/记体重/改目标）就用
  `updateApplicationContext` 推送今日摘要（剩余热量、蛋白、喝水、体重与阶段
  所需的初始/目标体重、单位）。系统只保留最新一份，手表打开即是最新，
  不需要手机 App 在前台；手表还会缓存上次摘要，离线也能看。
- **手表 → 手机**：记水/记体重/计时指令。手机可达时即时送达
  （`sendMessage`），不可达时系统排队（`transferUserInfo`），手机 App
  下次打开/激活时自动入账，不丢数据；入账后手机立刻回推新摘要对齐手表显示。
- **无配对/手机不在身边**：手表完全本地可用——喝水、体重、计时本机生效，
  今日页显示上次同步缓存（有连接状态提示区分），指令排队等配对后送达。

### 签名限制（自签必读）

- 手表 App 是嵌入手机 App 的**独立 target**，签名时必须和手机 App 一起签：
  你的证书/描述文件需要同时覆盖 `com.fitness.app` 和
  `com.fitness.app.watchkitapp` 两个 App ID。只签手机 App、漏签手表 App，
  手机能装但手表装不上（Watch App 里看不到或安装失败）。
  - 免费个人 Apple ID（AltStore/SideStore 等）：一般会自动为两个 App ID
    生成描述文件，但免费账号有 App ID 数量上限（7 天内新建数量受限），
    手表 App 会多占一个名额。
  - 付费开发者证书/企业证书：需在开发者后台为
    `com.fitness.app.watchkitapp` 建 App ID 并生成包含它的描述文件，
    签名工具要选对两个描述文件分别签两个 App。
  - 若改了手机 Bundle ID，手表 ID 必须是「手机 ID + `.watchkitapp`」，
    且 `project.yml` 里手表的 `WKCompanionAppBundleIdentifier` 要同步改，
    否则手表 App 装不上。
- **HealthKit / App Group 限制**：手表端**没有**声明 HealthKit 和 App Group
  能力（entitlements 为空），所以手表签名不需要任何特殊能力，普通证书即可；
  代价是手表不直接读写苹果健康、也不与手机共享文件，所有数据只走
  WatchConnectivity。手机端的 HealthKit 能力要求不变（见下方编译章节）。
  将来若要手表直读心率/写锻炼记录，需给手表 target 加 HealthKit
  entitlements，且签名证书的描述文件必须带 HealthKit 能力，免费个人证书
  通常不支持。
- **嵌入目录说明**：`project.yml` 里有一行 `postGenCommand`，把手表 App
  的嵌入目录从 `Watch/` 改为 `PlugIns/`，绕开 XcodeGen 在 Xcode 26
  真机安装时的已知问题（yonaskolb/XcodeGen#1613）。自签侧载用这个没问题；
  若将来要上传 App Store Connect，需删掉这行（ASC 要求 `Watch/` 目录）。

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
├── FitnessWatch/                # Apple Watch 端（watchOS 10+，嵌入手机 App）
│   ├── FitnessWatchApp.swift    # 手表入口 + 青柠色板
│   ├── ContentView.swift        # 今日/记录/训练计时三页
│   ├── WatchStore.swift         # 手表状态、本地计时、WatchConnectivity
│   └── Assets.xcassets/         # 手表图标（与手机同图，b64 存储）
└── FitnessApp/
    ├── FitnessAppApp.swift      # 入口（含 WatchConnectivity 接线）
    ├── WatchSync.swift          # 手机↔手表同步（闭包注入，不依赖 AppStore）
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
