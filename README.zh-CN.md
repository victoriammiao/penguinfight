# 小企鹅咕咕：智能家居大作战（Gugu Penguin: HomeOS Heist）

<p align="center">
  <a href="README.md">English</a> &nbsp;|&nbsp; <a href="README.zh-CN.md"><b>简体中文</b></a>
</p>

<p align="center">
  <img src="guide/ctrl_view.jpg" alt="小企鹅咕咕 3D 和风微缩宅邸全景" width="760">
</p>

## 项目简介

**Gugu Penguin: HomeOS Heist（小企鹅咕咕：智能家居大作战）** 是一款结合 **SWI-Prolog 逻辑编程**、**PDDL STRIPS 经典规划求解器（Pyperplan）** 与 **Three.js 3D 渲染** 的回合制潜行解谜冒险游戏。

主人临时出门，距离回家仅剩 **24 回合**。玩家将扮演穿着企鹅兜帽的迷你小企鹅 **咕咕（Gugu）**，从榻榻米地板下的杉木小窝潜出，在全屋智能管家 **HomeOS**（由空中侦察无人机 **Kumo-Cam** 与地面巡逻扫地机器人 **Maru-Bot** 联合作战）吸走零食或把咕咕收进回收箱之前，成功将冬日零食运回小窝。

### 核心特色
- **SWI-Prolog 原生驱动 3D 网页端**：无需 Node.js 或外部后端，SWI-Prolog 内置 HTTP/JSON 服务（`gugu_web_ui.pl`）直接托管全部前端页面、Three.js 离线依赖与 3D 模型，开箱即玩。
- **实时多智能体 PDDL 联合规划**：无人机与扫地机共享**每回合 1 步联合 STRIPS 动作**，由 Pyperplan 实时规划，完整支持前置条件校验、动态重规划、阶段目标演进以及无解降级兜底策略。
- **双胜利路线**：
  - **主胜利（冬日囤粮）**：将厨房的 **小鱼干束（180g）** 与书房的 **酥脆薯片（80g）** 全部运回小窝。
  - **备选胜利（智取停机）**：合成 **断电拉钩（Switch Hook，15g）** 拉断 **玄关智能中枢电闸**，并把 **小鱼干束** 安全送回小窝（无需再去书房偷薯片）。
- **现实克制负重与概率潜行**：最大负重 `300g`，攀爬高处家具与钻金属风管上限 `150g`。背上 `180g` 的小鱼干后无法爬高或走风管，必须走地面路线周旋，并配合青瓷茶杯躲藏（`Hide`）与合成小道具脱险。
- **王国保卫战风手绘漫画过场与卡通音效**：首次进入自动播放 2×2 逐格手绘开场漫画，配胜负结局插画卡与纯 Web Audio 卡通音效（支持一键静音）；4 页图文操作指南保留在 `?` 随时查看，并预留 `/intro.mp4` 开场视频槽位。

---

## 目录结构

```text
game/
├── gugu_penguin.pl          # SWI-Prolog 核心知识库、规则、背包合成、PDDL 调度与终端 CLI 界面
├── gugu_web_ui.pl           # SWI-Prolog 原生 HTTP 服务、JSON 接口与全屏 3D HUD 前端页面
├── diorama_3d.js            # Three.js 日式微缩宅邸 3D 渲染、FBX 模型加载、动画与视角切换
├── adversary_domain.pddl    # 纯 STRIPS PDDL 域文件（无人机与扫地机 9 个协作算子）
├── adversary_problem.pddl   # 默认初始 PDDL 问题文件
├── gugu.fbx                 # 压缩优化后的主角 3D 模型（4.33 MB，内嵌 1K 贴图）
├── three.min.js             # 本地离线 Three.js r128 核心库
├── FBXLoader.js             # Three.js FBX 模型加载器
├── GLTFLoader.js            # Three.js GLTF/GLB 可选加载器
├── fflate.min.js            # FBXLoader 所需的二进制解压依赖
├── guide/                   # 4 页图文操作指南使用的 13 张 16:9 实机 3D 配图
│   ├── snack_fish.jpg       # 第 1 页：小鱼干束（180g）
│   ├── snack_chips.jpg      # 第 1 页：酥脆薯片（80g）
│   ├── hub_step1_parts.jpg  # 第 2 页：收集回形针与橡皮筋
│   ├── hub_step2_craft.jpg  # 第 2 页：背包合成断电拉钩
│   ├── hub_step3_trip.jpg   # 第 2 页：玄关拉闸断电效果
│   ├── bot_drone.jpg        # 第 3 页：Kumo-Cam 无人机
│   ├── bot_roomba.jpg       # 第 3 页：Maru-Bot 扫地机器人
│   └── ctrl_*.jpg           # 第 4 页：WASD、Q/E、F/Tab、B、H/R、V/? 六项按键独立配图
├── story/                   # 6 张王国保卫战风手绘开场漫画与结局插画
│   ├── intro_1.jpg..4.jpg   # 2×2 逐格展开开场剧情漫画
│   ├── end_victory.jpg      # 胜利结局插画卡
│   └── end_defeat.jpg       # 失败结局插画卡
├── transcript.txt           # 完整的 SWI-Prolog 终端通关运行记录
├── .gitignore               # 忽略运行时生成的 *.soln 与 *_live.pddl 临时规划文件
├── README.md                # 英文说明文档
└── README.zh-CN.md          # 中文说明文档（本文件）
```

---

## 环境配置

### 前置依赖
1. **SWI-Prolog**（建议 v9.0 及以上，已在 `11.0.1` 测试通过）
   - 官方下载：[swi-prolog.org](https://www.swi-prolog.org/Download.html)（支持 Windows / macOS / Linux）。
   - 验证安装：
     ```bash
     swipl --version
     ```
2. **Python 3.8+** 与 **Pyperplan**（STRIPS PDDL 规划求解器）
   - 使用 `pip` 安装：
     ```bash
     pip install pyperplan
     ```
   - 验证安装：
     ```bash
     pyperplan --help
     ```
   - *跨平台自动适配*：`gugu_penguin.pl` 通过 `prolog_load_context(directory, Dir)` 自动定位同目录资源，并自动依次探测 `pyperplan`、`pyperplan.exe`、`python3 -m pyperplan` 或 `python -m pyperplan`。若未安装 Pyperplan，系统会自动优雅降级为本地启发式巡逻模式。

---

## 启动方式

### 方式一：3D 网页可视化模式（推荐）

在项目根目录 `game/` 下执行：

```bash
swipl -s gugu_penguin.pl
```

进入 SWI-Prolog 交互提示符后输入：

```prolog
?- start_web.          % 启动 3D 网页端（默认端口 8080）
?- start_web(8088).    % 可选：指定自定义端口
?- stop_web.           % 关闭本地 Web 服务
```

也可通过单条命令直接后台驻留启动：

```bash
swipl -q -s gugu_penguin.pl -g "start_web(8080), thread_get_message(_)."
```

随后在任意现代浏览器（Chrome / Edge / Firefox / Safari）打开 **http://localhost:8080/** 即可游玩。

> **自定义开场视频扩展**：只需将视频命名为 `intro.mp4` 放入 `game/` 目录，首次打开页面将自动优先播放开场视频，播完后平滑衔接操作指南。

### 方式二：经典终端纯文字模式（CLI）

```bash
swipl -s gugu_penguin.pl
```

```prolog
?- start.        % 显示玩法说明、2.5D ASCII 宅邸地图并开始游戏
?- debug_on.     % 开启每回合 HomeOS PDDL 规划阶段、校验状态与动作队列调试输出
```

常用 Prolog 指令：`n.`、`s.`、`e.`、`w.`、`up.`、`down.`、`take(Item).`、`drop(Item).`、`deliver.`、`craft(Gadget).`、`use(Gadget).`、`hide.`、`rest.`、`inv.`、`look.`、`help.`。

---

## 核心玩法、负重体系与操作说明

### 三层 9 区域宅邸拓扑
| 层级 | 区域节点 | 机制说明 |
| :--- | :--- | :--- |
| **高处（High）** | `study_shelf`、`sofa_top`、`counter_top` | 扫地机无法到达的安全高台；向上攀爬需满足负重 `≤ 150g`；`rest` 回复 `+3` 体力。 |
| **地面（Floor）** | `study_floor`、`living_floor`、`kitchen_floor`、`hallway`、`tatami_floor` | 含两道智能宠物门 **G1**（客厅↔榻榻米，初始开启）与 **G2**（客厅↔厨房，初始关闭），以及仅限咕咕通行的 **实心金属风管**（榻榻米↔厨房，限重 `≤ 150g`）；`rest` 回复 `+2` 体力。 |
| **巢穴（Nest）** | `gugu_den` | 榻榻米下方安全大本营；在此交付零食，进入即回 `+3` 体力，`rest` 回复 `+6` 体力。 |

### 现实克制重量表与合成配方
- **最大负重**：`300g` &nbsp;|&nbsp; **攀爬与风管限重**：`150g`（底部负重条正中 `50%` 白色刻度线）。
- **超重惩罚**：负重 `> 150g` 时每步消耗 `2` 点体力，且降低茶杯潜行成功率（`P = clamp(0.88 - 0.002 × 负重 - 0.003 × 警戒度, 0.25, 0.90)`）。
- **质量守恒合成**：合成道具消耗 `1` 点体力、不消耗 AI 回合，且成品质量严格等于原料之和。

| 物品 / 道具 | 重量 | 分类 | 位置 / 合成配方与效果 |
| :--- | :---: | :---: | :--- |
| **Dried Fish Pack（小鱼干束）** | `180g` | 目标零食 | 厨房地板 — 超过 `150g` 攀爬/风管限制；拾取后触发 HomeOS 二阶段围捕。 |
| **Crispy Potato Chips（酥脆薯片）** | `80g` | 目标零食 | 书房地板 — 拾取时偷吃一片恢复 `+3` 净体力。 |
| **Bent Paperclip（回形针）** | `10g` | 基础材料 | 榻榻米地板 |
| **Soft Cotton Tuft（棉花团）** | `10g` | 基础材料 | 沙发顶部 |
| **Elastic Rubber Band（橡皮筋）** | `5g` | 基础材料 | 玄关 |
| **Shiny Foil Wrapper（糖果锡纸）** | `5g` | 基础材料 | 厨房台面 |
| **Flash Decoy Marble（闪光诱饵）** | `10g` | 合成道具 | `foil_scrap + rubber_band` — 致盲无人机 2 回合，并清除房间扫描锁定。 |
| **Breaker Switch Hook（断电拉钩）** | `15g` | 合成道具 | `paperclip + rubber_band` — 在玄关拉断 **Smart Hub 总闸**，或手动拨动相邻未卡死的智能门。 |
| **Wheel & Gate Jammer（卡轮/卡门器）** | `20g` | 合成道具 | `cotton_tuft + paperclip` — 卡住附近扫地机 2 回合，或永久楔死一道关闭中的智能门。 |

### 网页端键鼠操作
- **键盘**即时响应；**鼠标**采用 **单击预览、双击确认** 防误触保护。
- `W A S D`：北 / 西 / 南 / 东移动 &nbsp;|&nbsp; `Q / E`：向上攀爬 / 向下离开
- `F`：拾取当前选中物品或在小窝交付零食 &nbsp;|&nbsp; `Tab`：同房间多物品切换选中
- `B`：打开背包与快捷合成面板 &nbsp;|&nbsp; `H`：青瓷茶杯潜行躲藏 &nbsp;|&nbsp; `R` / `Space`：原地休息回体
- `V`：切换 3D 镜头（房间跟随 ↔ 全屋俯视） &nbsp;|&nbsp; `?`：随时重新打开 4 页图文指南

---

## AI 规划架构（SWI-Prolog × PDDL STRIPS）

HomeOS 的智能体决策基于纯 STRIPS 规划域 [adversary_domain.pddl](adversary_domain.pddl)，采用互补正谓词（`gate_open`/`gate_closed`、`room_scanned`/`room_unscanned`、`hub_online`/`hub_offline`）定义 **9 个协作动作**：
`fly_drone`、`move_roomba_free`、`move_roomba_gated`、`open_gate`、`close_gate`、`scan_room`、`vacuum_item`、`contain_gugu`、`reboot_hub`。

1. **多智能体协同规划**：扫地机无法独立打开关闭的智能门或扫描房间；Pyperplan 自动规划出“无人机先飞往厨房打开 G2 并扫描锁定 → 扫地机经客厅进入厨房吸走小鱼干”的跨体协作序列。
2. **前置条件校验与动态重规划**：每回合执行队列动作前，Prolog 都会对照最新动态事实校验合法性。当玩家在玄关用 `Switch Hook` 拉断总闸后，无人机的开门/扫描前置条件失效，系统立刻拦截并重规划，迫使无人机飞回玄关执行 `reboot_hub`。
3. **目标动态演进**：当咕咕拾取小鱼干后，HomeOS 自动由一阶段清扫（`phase1_clean`）切换至二阶段围捕（`phase2_contain`），目标变为封锁 G1 退路并捕获咕咕。
4. **无解兜底机制**：当关键门被永久楔死或目标不可达时，每次求解前先清理旧 `.soln` 文件，Pyperplan 返回无解后自动切入 `backup_patrol` 兜底巡逻。

点击网页底部的 **HomeOS PDDL Planner Live Inspector**（默认折叠，不遮挡主画面），即可实时查看当前 AI 阶段、战略目标、动作校验日志与剩余 PDDL 规划队列。

---

## 素材与开源组件引用

- **主角 3D 模型（`gugu.fbx`）**：“咕咕嘎嘎”企鹅兜帽 Q 版角色模型素材来源：**爱给网（Aigei.com）** — https://www.aigei.com/。为适配本地离线 Web 流畅加载，已将模型内嵌贴图由 `4096×4096` 压缩至 `1024×1024`（文件体积由 28.47 MB 优化至 4.33 MB）。
- **Three.js 与模型加载器（`three.min.js`、`FBXLoader.js`、`GLTFLoader.js`）**：Three.js WebGL 3D 引擎（MIT 协议）— https://threejs.org/。
- **fflate（`fflate.min.js`）**：`FBXLoader` 所依赖的高性能 JavaScript 解压缩库（MIT 协议）— https://github.com/101arrowz/fflate。
- **Pyperplan**：轻量级 Python STRIPS PDDL 规划求解器（GPL-3.0 协议）— Alkhazraji 等 (2020), *Pyperplan*, https://github.com/aibasel/pyperplan。
- **SWI-Prolog**：逻辑编程运行时及内置 HTTP 服务库（BSD-2-Clause 协议）— https://www.swi-prolog.org/。
- **操作指南与漫画插画（`guide/*.jpg`、`story/*.jpg`）**：`guide/*.jpg` 截取自本项目实机 Three.js 3D 场景渲染画面；`story/*.jpg` 为参照咕咕角色设定专门创作的手绘绘本风格漫画与结局插画。
