# FunTR —— 利民 LCD 上的 AI Agent 控制塔

[中文](README.md) · [English](README.en.md)

把利民 CPU 散热器上的 1920×480 LCD 变成一块实时仪表盘,既显示 Mac 的系统状态,**又能看到你的 AI 编程助手此刻在干什么** —— 全部原生运行于 macOS,无需 Windows。

![真机实拍](img/photo.jpg)

<sub>装在利民 Trofeo Vision 9.16 散热器上的实拍效果。</sub>

![仪表盘](img/dashboard.gif)

<sub>实时演示(假数据)。**注意:这两张图拍摄于旧版本**,当时的布局是 CPU｜AGENTS｜内存,还有 Bongo Cat 和皮卡丘;两者现已移除,布局也变了 —— 见下面的说明。</sub>

> 基于 [beret21/MacTR](https://github.com/beret21/MacTR) 改造。上游是一个纯粹的
> LCD 驱动 + 系统监控;本项目把重心整体挪到了一块实时追踪
> [Claude Code](https://claude.com/claude-code) 与 [Codex](https://openai.com/codex)
> 会话的 **AI Agents 控制塔**上,并加了主题系统、干员立绘和锁屏屏保。

## 布局

三块面板,合计 1920×480:

```
┌──────────────┬──────────────────────────────────────┬──────────────┐
│   OPERATOR   │            AI AGENTS                 │    STATUS    │
│              │        (三倍宽,核心面板)              │              │
│  斯卡蒂立绘   │  左:会话列表   右:聚焦会话详情        │  时钟 / 日期  │
│  随状态动作   │                                      │  农历 / 网络  │
│              │  ────────────────────────────────    │  CPU/内存/温度 │
│              │  底部:今日 Token · Codex 额度         │              │
└──────────────┴──────────────────────────────────────┴──────────────┘
```

## 亮点

### 🕹️ 19 套显示场景（AI 街机舞台 + 明日方舟原生图鉴馆）

菜单栏原生菜单或 `Settings → Display → 显示场景`（以及命令行 `--agent-view <name>`）现已支持 **19 套完整场景**（详细架构与各文件职责见 [`ARCHITECTURE.md`](ARCHITECTURE.md)）：

- **系统监控与 10 套 AI 机械/街机互动舞台**（实时读取 Claude Code / Codex 工具调用信号驱动物理与街机演出）：
  - `system`（System Monitor 经典三栏控制塔）、`reels`（废土滚筒）、`slots`（美漫老虎机）、`roulette`（街机水果机）、`fighter`（AI 格斗擂台）、`bartender`（赛博调酒馆）、`pusher`（黄金推币机）、`fishing`（深海捕鱼机）、`claw`（街机抓娃娃机）、`rhythm`（音游太鼓机）、`gacha`（赛博扭蛋机）。
- **8 套明日方舟官方原生资源主题展馆**（均支持在设置面板中切换版式、筛选分类与调节滚动速度）：
  - `modules`（**方舟模组画廊**：88 个六星干员模组 + 职业/分支/方向标全图标）
  - `medals`（**方舟蚀刻章墙**：136 枚蚀刻章 + 12 张活动套组横幅，支持满屏蜂窝混排与分组模式）
  - `relics`（**方舟肉鸽藏品柜**：159 件五大肉鸽秘宝 + 5 大肉鸽官方主题背景/套组铭牌/源石锭标价/六边形主章）
  - `skins`（**方舟时装橱窗**：19 套全画幅 Spine 3.8 真动态立绘 + 12 套官方主界面主题背景 + 头部防裁切安全锚点）
  - `materials`（**方舟材料蓝图**：48 种 T5 金 / T4 紫 / T3 蓝工业材料，支持「罗德岛加工站 3 阶全链路合成蓝图台」与「双排图鉴 + 迷你合成公式条」双模式）
  - `music`（**塞壬黑胶唱机**：48 张塞壬唱片-MSR 官方代表专辑，QQ 音乐风全屏封面毛玻璃背景 + 跟随封面自动取色的半透明彩胶大转盘 + 286px 圆形旋转封面 + 单列 308px 巨幅封面长卷，纯视觉不发声）
  - `enemies`（**方舟红门领袖**：48 位传奇敌方 BOSS 高清头像 + 官方生/攻/防/抗四维评级雷达图与机制档案）
  - `furnitures`（**方舟基建家具**：44 套基建宿舍主题 `1:1` 原生锐度总览 + 263 张原生超清 `226×169` 单件家具立绘 `3×2` 展柜）

```bash
.build/release/FunTR --agent-view reels              # 废土滚筒，真实事件 + USB
.build/release/FunTR --agent-view system             # 系统监控
.build/release/FunTR --agent-view materials          # 方舟高阶材料 3 阶合成蓝图
.build/release/FunTR --agent-view music              # 塞壬唱片 QQ 音乐风毛玻璃主题彩胶唱机
.build/release/FunTR --agent-view enemies            # 罗德岛敌方领袖红门档案
.build/release/FunTR --agent-view furnitures         # 罗德岛基建家具 1:1 超清单品展柜
.build/release/FunTR --agent-view skins              # 方舟全画幅动态皮肤陈列馆
.build/release/FunTR --agent-view relics             # 方舟肉鸽藏品陈列柜
.build/release/FunTR --agent-view medals             # 方舟蚀刻章蜂窝陈列墙
.build/release/FunTR --agent-view modules            # 方舟六星模组画廊
.build/release/FunTR --agent-view reels --preview    # 真实事件，本机预览，不占 USB
.build/release/FunTR --agent-demo --preview          # 显著标记 DEMO 的模拟事件
.build/release/FunTR --agent-demo --agent-view reels --gif /tmp/reels.gif --frames 720 --fps 15 --scale 1 --keyframes /tmp/existing-directory
```

每 20 个新观察到的去重工具调用充满一轮能量，16 格进入临界；满值预兆 1 秒，喷发 2.4 秒，再回落 1.4 秒。废土滚筒经皮带驱动、三个滚筒逐个制动后联锁开阀，释放金色细喷流。停位冻结本轮最后观察到的三个工具类别 READ/EDIT/RUN/SEARCH，未知类别显示 TOOL；喷发期间的新调用不会改变当前停位。滚筒符号表示观察过的类别。左轮标签是固定工具类别，转动不证明其所对单词对应的命令正在执行。

约每 2 秒增量读取本地工具 ID/名称；每个会话最多扫描新追加的 256 KiB、保留近期 128 个调用。首次连接、重连基线与日志截断不回放历史；相同 ID、结果更新、状态切换不充能。喷发／回落时最多保留 40 个调用的类别供后续两轮使用，超过窗口的短调用或超大突发可能漏掉，因此只称“能量”，不是完整调用统计。Agent 视图不显示私人对话、命令、路径或输出；原 System Monitor 的控制塔功能保持不变。

真实模式不注入模拟事件。DEMO 每 16 秒一轮，使用明确模拟调用和不同类别序列；GIF 时长按最终每帧 delay 累计，不代表真实任务耗时。复用 CoreGraphics → JPEG → USB，Agent 场景常驻目标 15fps；减少动态时停转、取消飞散和震动，保留压力及停位。屏保、旋转、亮度及系统监控仍走原通路；同一时刻只允许一个进程占用 USB。

### 🤖 AI Agents 控制塔

读取**本地**的 Claude Code 和 Codex 会话记录(只读、不联网):

- **多会话并列** —— 每个近期活跃的会话一张卡片,同一项目开多个窗口也会分别显示(`项目 #2`),不会折叠成一个。
- **自动聚焦详情** —— 最需要你注意的那个会话展开在右侧,显示它完整的最后发言。消息里的 Markdown 表格会渲染成对齐表格,而不是原始 `| … |`。
- **在跑什么模型** —— 卡片标题旁显示当前模型(`Opus 5`、`GPT-5.6` 等),中途 `/model` 切换会跟着变。
- **计划步骤** —— `步骤 4/6` 徽章 + 分段进度条,来自 Codex 的 `update_plan` 和 Claude 的 `TodoWrite`;上一轮的旧计划会自动消失。当前步骤上有一个音符播放头。
- **区分「在忙」和「等你」** —— 权限确认提示和正在运行的工具在 transcript 里长得一模一样,所以额外读取 Claude Code 写的会话状态文件,能真正区分出**待授权 / 待输入 / 待确认**,并持续闪烁直到你处理。进程已死的记录会被跳过,崩掉的 CLI 不会把卡片永久钉住。
- **跨会话活动流** —— 底部滚动显示状态变化(开始 / 完成一轮 / 等你输入)。
- **今日 Token 与 Codex 额度** —— `万 / 亿` 格式,额度跨所有近期会话取最新有效读数。额度每 20 秒刷新一次，未找到也节流；未变化文件复用结果，缓存最多保留 256 个近期文件，每个变化文件最多尾扫 4MiB。Token 仍按新增完整行增量统计。

### 🎨 主题系统

三套皮肤,菜单栏设置里切换:**经典**、**初音未来**、**罗德岛**。

主题不只是换色 —— 它还决定**画什么**。初音未来这套用的是 Vocaloid 本质就是个 DAW 的隐喻:

| 元素 | 做法 |
|---|---|
| 底纹 | 钢琴卷帘,每 4 拍加重的小节线 + 黑键分层 |
| 分隔线 | 收尾归零的声波形,取代直线 |
| 弧形仪表 | 外圈加头梁 + 耳罩,做成她的耳机 |
| 进度条 | 当前计划步骤标一个音符头 |
| 图标 | 面板标题前八分音符、面板左下角大葱、名字后 `01` 干员编号 |

图标是离线生成后 base64 内嵌的(见 [`tools/bake-glyphs/`](tools/bake-glyphs/)),没有烘焙图时自动回退到代码路径绘制,所以主题本身不依赖生成资源。

### 🐧 干员立绘

左面板是斯卡蒂的行动人偶,动作跟着实际状态走:agent 在跑时进战斗动作、有会话等你输入时向你打招呼、完成一轮时来个庆祝、都闲着就回基地踱步;系统在放音乐时她会随乐而动,脚下还有频谱。

动画是从 Spine 骨骼离线烘焙成精灵条的(见 [`tools/bake-operator/`](tools/bake-operator/)),换成别的角色只需替换素材。

### 🌙 锁屏屏保

Mac 锁屏后 LCD 切换成环境画面(宽幅壁纸 + 飘动星点),解锁即恢复。设置里可以指定某一张或自动轮换。

### 📌 Dynamic Island 推送

任何脚本或 agent 都能往 LCD 上推一条临时消息:

```bash
tools/mactr-pin '{"title":"部署完成","body":"prod 已上线","icon":"✅","secs":12}'
```

### ⚙️ 底层

- **自适应帧率** —— 只有真的有动画时(agent 工作、屏保、推送动画)才跑约 15fps,其余降到 2fps 省电。
- **USB 热插拔** —— 插拔、睡眠/唤醒后自动重连。
- **本机预览** —— 没接 LCD 时渲染到窗口,方便无硬件调试。
- **菜单栏应用** —— 后台运行,无 Dock 图标。
- 亮度用 gamma 曲线调整,亮壁纸不会过曝成白块;可 180° 旋转。

## 硬件

| | |
|---|---|
| **产品** | [利民 Trofeo Vision 9.16 LCD](https://www.thermalright.com/product/trofeo-vision-9-16-lcd-black/) |
| **屏幕** | 9.16" IPS,1920 × 480 |
| **接口** | USB Type-C(USB 2.0) |
| **设备** | `0416:5408`(LY Bulk 协议) |

## 环境要求

- Apple Silicon Mac(M1–M5)
- macOS 15(Sequoia)或更新

下载安装包的话到此为止 —— libusb 已经打进 App 里,不需要装 Homebrew。
只有想从源码构建时才另外需要 `libusb` 和 Swift 6.1+ 工具链。

## 安装

从 [Releases](https://github.com/mikufanliu/FunTR/releases)
下载 `.dmg`,打开后把 **FunTR** 拖进「应用程序」。

> **首次打开会被 Gatekeeper 拦下。** 这个 App 没买 Apple 开发者证书(99 美元/年),
> 只做了 ad-hoc 签名,所以 macOS 会说「无法验证开发者」。
> 在「应用程序」里 **右键点图标 → 打开**,弹窗里再点一次「打开」就行,只需一次。
>
> 命令行等价写法:
>
> ```bash
> xattr -dr com.apple.quarantine "/Applications/FunTR.app"
> ```

装好后从菜单栏图标进入设置,可以打开「开机自启」。

## 从源码构建

```bash
brew install libusb pkg-config

git clone https://github.com/mikufanliu/FunTR.git
cd FunTR
swift build -c release

.build/release/FunTR          # 菜单栏应用;驱动 LCD,或没接 LCD 时弹预览窗口
```

> 如果系统的 Command Line Tools 损坏、`swift build` 在解析包清单时报错,
> 装 Homebrew 的 Swift 工具链(`brew install swift`),改用
> `/opt/homebrew/opt/swift/bin/swift build -c release`,
> 或给下面的打包脚本传 `SWIFT=/opt/homebrew/opt/swift/bin/swift`。

### 自己打包成 .app / .dmg

```bash
./packaging/build-app.sh      # → dist/FunTR.app(自带 libusb,已 ad-hoc 签名)
./packaging/make-dmg.sh       # → dist/FunTR-<版本>-arm64.dmg
```

`build-app.sh` 会自动把二进制引用的所有非系统 dylib 复制进 `Contents/Frameworks`
并改写 install name,最后校验产物里没有残留构建机的本地路径。

版本号以 git tag 为准:推一个 `v*` tag 就会触发
[Release 流水线](.github/workflows/release.yml),由 CI 构建并把 DMG 传到 GitHub Release。

### 开机(登录)自启

推荐用 App 内设置里的开关(基于 `SMAppService`)。

如果你还想要「崩溃后自动拉起」,改用 LaunchAgent:

```bash
cp packaging/com.mikufanliu.FunTR.plist ~/Library/LaunchAgents/
launchctl load -w ~/Library/LaunchAgents/com.mikufanliu.FunTR.plist
```

两者只能选一个,同时开会启动两份实例互抢 USB 设备。

## 运行模式

```bash
.build/release/FunTR                 # 菜单栏应用(有 LCD 走 LCD,没有则预览窗口)
.build/release/FunTR --preview       # 强制打开本机预览窗口
.build/release/FunTR --theme miku    # 指定主题启动(会写入设置)
.build/release/FunTR --demo          # 用精美假数据驱动 LCD(方便拍照 / 展示)
.build/release/FunTR --snapshot x.png            # 渲染当前真实数据到 PNG
.build/release/FunTR --snapshot x.png --cores 10 # 模拟 N 核渲染一帧
.build/release/FunTR --gif x.gif --frames 48 --fps 12 --scale 2   # 生成演示 GIF
.build/release/FunTR --benchmark 120 # 测量 LCD 可达帧率
.build/release/FunTR --test-flash 30 # 强制所有卡片进入提醒态,预览告警视觉
.build/release/FunTR --rotate        # 画面旋转 180°
.build/release/FunTR --cli           # 在终端里打印一次指标,不碰 LCD
```

装好的 App 里同样的入口是 `/Applications/FunTR.app/Contents/MacOS/FunTR`。

同一时刻只能有一个进程占用 USB 设备 —— 用 `--demo` / `--benchmark` 前先停掉正在运行的实例。

> 改完代码记得**重启进程**:正在运行的实例持有旧二进制的 inode,`swift build` 不会影响它。

## Agent 数据怎么读取

FunTR 从不访问任何网络或 API,只读取这些 CLI 本来就写到本地磁盘的记录:

| Agent | 来源 | 解析内容 |
|---|---|---|
| Claude Code | `~/.claude/projects/*/*.jsonl` | 助手消息、`usage` token、`TodoWrite`、`message.model` |
| Claude Code | `~/.claude/sessions/*.json` | 会话实时状态(busy / waiting / idle)与等待原因 |
| Codex | `~/.codex/sessions/YYYY/MM/DD/*.jsonl` | agent 消息、`token_count`、`rate_limits`、`update_plan`、`turn_context` |

Token 总量按本地自然日统计;某个 agent 今天还没跑过时,面板会优雅地显示它上一次会话的上下文。
transcript 只从尾部按需读取,不整文件加载。

## 隐私

一切都在本地、只读。无遥测、无网络请求,没有任何数据离开你的 Mac。

唯一的例外是**你自己主动跑** `tools/bake-glyphs/bake.sh` 时会调用图像生成接口 —— 那是可选的开发工具,应用运行时完全不涉及。

## 致谢

- [beret21/MacTR](https://github.com/beret21/MacTR) —— 本项目所基于的原版 macOS 驱动
- [thermalright-trcc-linux](https://github.com/Lexonight1/thermalright-trcc-linux) —— LY Bulk 协议逆向
- [fermion-star/apple_sensors](https://github.com/fermion-star/apple_sensors) —— IOHIDEventSystemClient 温度读取
- 干员立绘出自《明日方舟》,版权归 © Hypergryph / Studio Montagne 所有
- 初音未来相关元素版权归 © Crypton Future Media 所有

> 内嵌美术素材纯属装饰,版权归各自所有者。要分发构建产物请自行确认相关条款,
> 或替换掉 `Sources/MacTR/Rendering/*Asset.swift` 里的内容。

## 许可证

本仓库尚未附带许可证文件。上游 [beret21/MacTR](https://github.com/beret21/MacTR)
同样没有 LICENSE,因此并未给出明确的再分发授权 —— 这一点在你 fork 或分发前需要自行判断。

---

用 Swift + libusb 构建。与 [Claude Code](https://claude.com/claude-code) 协作开发。
