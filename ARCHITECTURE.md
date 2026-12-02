# FunTR 架构建模与 AI 协作开发指南

本文件面向后续接手维护 `/Users/admin/work/mac-thermalright-ai-monitor`（GitHub: `mikufanliu/FunTR`）的 AI Agent（Claude Code / Codex / Antigravity）与开发者，完整记录项目的当前代码结构、19 套显示场景（`DisplaySet`）、硬件与色彩校准细节、明日方舟资源烘焙链路以及运行规范。

---

## 1. 硬件规格与核心约束

| 项目 | 详情 |
|---|---|
| **目标硬件** | 利民 Thermalright Trofeo Vision 9.16" USB LCD（`1920 × 480`，`VID=0x0416`, `PID=0x5408`，LY Bulk 协议） |
| **单帧 JPEG 上限** | **严禁超过 `340 KB`**（`JPEGEncoder.encode` 内置自适应质量降级兜底）。利民 MCU 在单帧超过 `360 KB` 或进程被异常强杀在分片态时会死锁。 |
| **USB 死锁硬件自愈** | 若 USB 写超时或设备卡死，`USBDevice.swift` 会自动定位上游 VIA Labs USB2.0 Hub（`VID=0x2109, PID=0x2815`）Port 4 发送 `PORT_POWER (8)` 的 `CLEAR_FEATURE` / `SET_FEATURE` 物理断电重上电自愈。 |
| **副屏硬件色彩校准** | 利民副屏原生色域偏窄且泛白偏冷，`JPEGEncoder.swift` 与 `AppState.lcdColorProfile` 提供 5 档硬件色彩预设（默认 **`拟真校准 (对齐Mac)`**：Gamma `1.14` + 对比度 `1.16` + 饱和度 `1.22` + 暖色温补偿）。 |
| **AI 终端常驻启动方式** | **必须使用 `open -a /Users/admin/work/mac-thermalright-ai-monitor/dist/FunTR.app --args ...`** 启动！切勿在 AI 工具子 shell 中直接 `nohup ./dist/... &`（工具调用结束时子 shell 进程组会被清理导致副屏断流）。 |

---

## 2. 全部 19 套显示场景（`DisplaySet`）与分组/轮播速查表

入口定义在 `Sources/MacTR/App/AppState.swift` 的 `enum DisplayGroup` 与 `enum DisplaySet`，由 `Sources/MacTR/Rendering/MonitorRenderer.swift` 统一分发渲染，并在 `Sources/MacTR/UI/SettingsView.swift` 提供专属配置项。

菜单栏与设置面板按三大主题分组折叠收纳，避免平铺 19 项过长：
- `🖥️ 系统监控 (System Monitor)`
- `🕹️ AI 游戏厅 (10 场景)` — 支持组内定时轮播或「每喷发 N 次自动切换下一台街机」，开机播放赛博霓虹街机 POST 自检启动动画
- `◆ 明日方舟展馆 (8 场景)` — 支持组内定时轮播或「播完 N 个展示单元自动切换下一馆」，开机播放罗德岛 PRTS 神经连接启动动画；其中时装橱窗支持独立背景切换频率与背景池多选，唱片机/领袖/家具均支持各自的展品池多选

场景切换与开机动画由 `Sources/MacTR/Rendering/BootIntroRenderer.swift` 统一绘制（支持 `--boot-intro --snapshot <path.png>` 离线快照验证）。可通过菜单栏或命令行 `--agent-view <commandName>` 启动：

### A. 系统监控与 AI 街机/机械互动舞台（11 套，实时响应 Claude/Codex 工具调用）

| 枚举名 (`DisplaySet`) | 中文名称 | `--agent-view` 参数 | 渲染器与资源文件 | 核心机制说明 |
|---|---|---|---|---|
| `.systemMonitor` | `System Monitor` | `system` | `MonitorRenderer.swift` + `SkadiAsset.swift` | 经典三栏仪表盘：`OPERATOR (斯卡蒂 Spine 动作人偶)` \| `AI AGENTS 控制塔` \| `STATUS (时钟/农历/网络/温度)` |
| `.wastelandReels` | `废土滚筒` | `reels` | `AgentStageRenderer.swift` + `CrewPassAsset.swift` | 蒸汽朋克三滚筒 + 涡轮压力表，每 20 次真实工具调用触发联锁开阀与金色细喷流 |
| `.comicSlots` | `美漫老虎机` | `slots` | `ComicSlotRenderer.swift` + `ComicSlotAsset.swift` | 美式复古机械老虎机，随 AI 会话工具调用转动并触发连线大奖 |
| `.arcadeRoulette` | `街机水果机` | `roulette` | `ArcadeRouletteRenderer.swift` | 24 格环状跑马灯街机盘 + 中央双联数码管与筹码倍率 |
| `.fighterArena` | `AI格斗擂台` | `fighter` | `FighterArenaRenderer.swift` + `FighterArenaAsset.swift` | 16-bit 街机格斗擂台，AI 工具调用驱动角色出招、波升连段、KO 与血条 |
| `.cyberBartender` | `赛博调酒馆` | `bartender` | `CyberBartenderRenderer.swift` + `CyberBartenderAsset.swift` | 赛博朋克霓虹吧台（参考 VA-11 Hall-A），点单、Shaker 摇酒、彩虹分层注入与干员顾客 |
| `.coinPusher` | `黄金推币机` | `pusher` | `CoinPusherRenderer.swift` + `CoinPusherAsset.swift` | 重型黄铜物理推币机，工具调用投币、钉阵弹跳、往复推板与金币瀑布掉落 |
| `.oceanFishing` | `深海捕鱼机` | `fishing` | `OceanFishingRenderer.swift` + `OceanFishingAsset.swift` | 双联重型电磁炮台 + 多层深海鱼群（含黄金巨鲸 BOSS）+ 锁定激光与爆金 |
| `.clawCrane` | `街机抓娃娃机` | `claw` | `ClawCraneRenderer.swift` + `ClawCraneAsset.swift` | 赛博天车机械爪，含天车横移、缆绳下放、三指闭合抓取玩偶与出奖洞口 |
| `.rhythmTaiko` | `音游太鼓机` | `rhythm` | `RhythmTaikoRenderer.swift` + `RhythmTaikoAsset.swift` | 双轨道音游街机，AI 工具调用化为 Дон/Ка 音符高速飞入判定圈并累加 Combo |
| `.gachaCapsule` | `赛博扭蛋机` | `gacha` | `GachaCapsuleRenderer.swift` + `GachaCapsuleAsset.swift` | 透明球舱 + 棘轮旋钮 + 螺旋滑道 + 扭蛋弹开揭晓 SSR/SR 藏品 |

### B. 明日方舟原生美术与图鉴展馆（8 套，100% PRTS / 塞壬唱片官方原生资源）

| 枚举名 (`DisplaySet`) | 中文名称 | `--agent-view` 参数 | 渲染器与资源文件 | 收录规模与双模式亮点 |
|---|---|---|---|---|
| `.arknightsModules` | `方舟模组画廊` | `modules` | `ArknightsModuleRenderer.swift` + `ArknightsModuleAsset.swift` | **88 个六星干员专属模组**：含 88 张干员头像、8 大主职业图标、59 个分支子职业图标、66 个官方模组方向标（`TAC Δ` / `MSC Δ` / `CSR X`）与模组大图 |
| `.arknightsMedals` | `方舟蚀刻章墙` | `medals` | `ArknightsMedalRenderer.swift` + `ArknightsMedalAsset.swift` | **136 枚官方蚀刻章 + 12 张活动套组横幅（`medal_diy`）**：支持「自定义满屏蜂窝混排墙」与「套组横幅 + 蜂窝章陈列」双模式 |
| `.arknightsRelics` | `方舟肉鸽藏品柜` | `relics` | `ArknightsRelicRenderer.swift` + `ArknightsRelicAsset.swift` | **159 件五大肉鸽秘宝藏品**（傀影/水月/萨米/萨卡兹/界园）：开屏置顶名藏品（金酒之杯、文明的存续、大静谧、国王套等），含 **5 大肉鸽官方主题背景、套组徽章铭牌卡、源石锭标价（16/12/8）、六边形肉鸽主章与旋转星轨底座** |
| `.arknightsSkins` | `方舟时装橱窗` | `skins` | `ArknightsSkinRenderer.swift` + `ArknightsSkinAsset.swift` | **19 套真·全画幅 Spine 3.8 动态立绘 + 12 套官方主界面主题背景**（彼端·莱茵生命、秘海·伊比利亚、山岳·炎国等）：1x 原速 14 帧 Ping-Pong 跨帧插值播放，内置 `headAnchorRatio` 防切头安全锚点 |
| `.arknightsMaterials` | `方舟材料蓝图` | `materials` | `ArknightsMaterialRenderer.swift` + `ArknightsMaterialAsset.swift` | **48 种 T5 金材 / T4 紫材 / T3 蓝材**（已剔除芯片）：支持 **「罗德岛加工站 · 3 阶全链路合成蓝图台（左 T3 原矿 ➔ 中 T4 精炼 ➔ 右 T5 成品特写）」** 与 **「双排高阶材料陈列柜（带迷你图标合成公式条）」** 双模式 |
| `.arknightsMusic` | `塞壬黑胶唱机` | `music` | `ArknightsMusicRenderer.swift` + `ArknightsMusicAsset.swift` | **48 张塞壬唱片-MSR 官方代表专辑**（纯视觉，不放声音）：**QQ 音乐风全屏封面高斯毛玻璃背景 + 跟随封面自动取色的半透明彩胶大转盘（452px）+ 286px 超大圆形旋转封面 + 主题色卡拉 OK 扫光曲目行 + 单列 308px 巨幅封面长卷** |
| `.arknightsEnemies` | `方舟红门领袖` | `enemies` | `ArknightsEnemyRenderer.swift` + `ArknightsEnemyAsset.swift` | **48 位传奇敌方领袖（BOSS）**（爱国者、霜星、塔露拉、奎隆、伊莎玛拉等）：红门威胁聚焦台 + 官方四维属性评级（`生 S+ / 攻 S+ / 防 S / 抗 A`）雷达图与机制档案 |
| `.arknightsFurnitures` | `方舟基建家具` | `furnitures` | `ArknightsFurnitureRenderer.swift` + `ArknightsFurnitureAsset.swift` | **44 套官方基建宿舍主题 + 263 张原生超清（226×169）单件家具立绘**：左侧以 `1:1` 原生点对点尺寸（`532×178`）渲染全景房间（杜绝拉伸模糊），右侧 `3×2` 展柜陈列 6 大核心家具单品、单件氛围加成与设定文案 |

### C. 菜单分组、自动轮播与主题启动动画 (`DisplayGroup` / `AutoRotateMode` / `BootIntroRenderer`)

- **3 级菜单分类 (`DisplayGroup`)**：
  - `🖥️ 系统监控`（`.systemMonitor`）
  - `🕹️ AI 游戏厅`（10 套街机互动场景）
  - `◆ 明日方舟展馆`（8 套方舟原生图鉴场景）
- **双模式组内自动轮播 (`AutoRotateMode`)**：
  - `.off`：关闭自动轮播
  - `.timer`：按固定时间间隔切换（30s / 1m / 3m / 5m / 10m）
  - `.smartEvent`：智能节奏切换——**AI 游戏厅**按累计喷发次数（`arcadeEruptionsPerSwitch`，等待当前喷发完整回落到充能态再切机台）；**明日方舟展馆**按展示单元播完计数（`arknightsUnitsPerSwitch`，如时装/唱机/材料/家具/领袖聚焦播完 N 个或长卷滚完 N 屏后自动切换下一展馆）。
  - 支持在 Settings 中勾选参与轮播的场景池（`enabledArcadeScenes` / `enabledArknightsScenes`），以及时装背景池（`enabledUIThemeIDs`）与背景独立切换频率（`backgroundSwitchIntervalSec`）。
- **主题自适应启动动画与场景切换转场 (`BootIntroRenderer.swift`)**：
  - 启动或重播时根据当前分组自动播放 **3.4 秒** 1920×480 启动动画（方舟/系统监控播 **罗德岛 PRTS 神经连接启动**；AI 游戏厅播 **赛博霓虹街机开机自检**），可通过 `--boot-intro --snapshot <path.png>` 离线快照或在菜单栏一键重播。

---

## 3. 代码目录与职责边界

```text
Sources/MacTR/
├── App/
│   ├── MacTRApp.swift          # CLI 参数解析 (--agent-view, --snapshot, --preview, --gif, --pin) 与菜单栏入口
│   └── AppState.swift          # DisplaySet 枚举、LCDColorProfile 枚举、USB 帧循环与设置持久化
├── USB/
│   ├── USBDevice.swift         # libusb 设备通信、热插拔与 VIA Hub Port 4 断电自愈
│   ├── LYProtocol.swift        # 利民 0416:5408 LY Bulk 协议封包
│   └── JPEGEncoder.swift       # CoreGraphics -> JPEG 编码、5 档副屏硬件色彩校准与 340KB 体积保护
├── Collectors/
│   ├── AgentUsageCollector.swift # 增量读取 ~/.claude 与 ~/.codex 会话状态、Token、额度与工具调用信号
│   ├── SystemMetricsCollector.swift # CPU / 内存 / IOHID 温度 / 网络速率采集
│   └── AudioService.swift      # 系统音频播放状态检测
├── Rendering/
│   ├── MonitorRenderer.swift   # 顶层渲染调度器，持有所有子场景 Renderer 实例并复用 CGContext
│   ├── AgentStageState.swift   # 街机/机械舞台共用的工具调用充能、队列与爆发状态机
│   ├── *Renderer.swift         # 各主题独立渲染器（纯 CoreGraphics 高帧率绘制）
│   └── *Asset.swift            # Base64 内嵌的高清切图/精灵条，带 NSLock 线程安全 CGImage 缓存
└── UI/
    ├── SettingsView.swift      # SwiftUI 设置面板（含每个明日方舟视图的版式切换、速度调节、筛选与多选开关）
    ├── MenuBarView.swift       # 状态栏下拉菜单
    └── LayoutEditorView.swift  # System Monitor 网格拖拽编辑器
```

---

## 4. 明日方舟原生资源缓存与离线烘焙目录

为了不污染 Git 仓库体积，下载的原始 JSON 表与中间图片统一存放在以下本地目录（构建产物已将最终优化后的图片以 Base64 内嵌进 `*Asset.swift`，因此 `FunTR.app` 运行时完全离线独立）：

1. **游戏数据表与烘焙脚本目录**：`/Users/admin/work/tmp/arknights-assets/`
   - `character_table.json`、`uniequip_table.json`、`medal_table.json`、`roguelike_topic_table_cn.json`、`skin_table_cn.json`、`item_table_cn.json`、`building_data_cn.json`、`enemy_handbook_table.json`
2. **已下载的 PRTS / MSR 原生图片缓存**：`/Users/admin/.mactr/arknights/`
   - `uniequip_img/`、`uniequip_direction/`、`profession_icon/`、`subprofession_icon/`、`char_avatar/`（模组画廊）
   - `medal_icon/`、`medal_diy/`（蚀刻章墙）
   - `rogue_relic/`、`rogue_ui/`（肉鸽藏品柜）
   - `ui_themes/`、`dyn_full_strips_v2/`、`skin_portrait/`（动态皮肤陈列馆）
   - `material_icon/`（高阶材料蓝图）
   - `msr_covers/`、`msr_albums.json`（塞壬唱片黑胶台）
   - `enemy_icon/`（红门敌方领袖档案）
   - `furniture_pano/`、`furniture_pieces/`、`furniture_badges/`（基建家具样板间）
3. **全画幅动态立绘 Spine 3.8 烘焙器**：`/Users/admin/work/arkdock/web/_bake_dyn.html`
   - 骨骼模型目录：`/Users/admin/work/arkdock/web/model/dyn_full/dyn_illust_*/`
   - 采样规则：固定 `maxsec=2.6` 秒（1x 真实时间窗口）采样 14 帧 `520×450` 透明序列帧，在 `ArknightsSkinRenderer.swift` 中以 `5.4 fps` Ping-Pong 往复 + 相邻帧 Alpha 混合播放，确保所有不同周期（4s~18.67s）的 Spine 模型都以自然 1x 原速运动。

---

## 5. 常用开发、验证与截图命令

```bash
cd /Users/admin/work/mac-thermalright-ai-monitor

# 1. 编译打包 Release 版 FunTR.app 并运行全部单元测试
./packaging/build-app.sh && swift test

# 2. 为任意视图生成 1920×480 离线 PNG 快照（无需占用 USB 副屏）
./dist/FunTR.app/Contents/MacOS/FunTR --agent-view materials  --snapshot /tmp/materials.png
./dist/FunTR.app/Contents/MacOS/FunTR --agent-view music      --snapshot /tmp/music.png
./dist/FunTR.app/Contents/MacOS/FunTR --agent-view enemies    --snapshot /tmp/enemies.png
./dist/FunTR.app/Contents/MacOS/FunTR --agent-view furnitures --snapshot /tmp/furnitures.png
./dist/FunTR.app/Contents/MacOS/FunTR --agent-view skins      --snapshot /tmp/skins.png
./dist/FunTR.app/Contents/MacOS/FunTR --agent-view relics     --snapshot /tmp/relics.png
./dist/FunTR.app/Contents/MacOS/FunTR --agent-view medals     --snapshot /tmp/medals.png
./dist/FunTR.app/Contents/MacOS/FunTR --agent-view modules    --snapshot /tmp/modules.png

# 3. 重启常驻进程并切换到指定视图（必须用 open -a 交给 LaunchServices 托管）
killall FunTR 2>/dev/null || true; sleep 0.5
open -a /Users/admin/work/mac-thermalright-ai-monitor/dist/FunTR.app --args --agent-view music
```
