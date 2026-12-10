# 小企鹅咕咕：智能家居大作战（Gugu Penguin: HomeOS Heist）

<p align="center">
  <a href="README.md">English</a> &nbsp;|&nbsp; <a href="README.zh-CN.md"><b>简体中文</b></a>
</p>

<p align="center">
  <img src="guide/ctrl_view.jpg" alt="小企鹅咕咕 3D 和风微缩宅邸全景" width="760">
</p>

## 项目简介

**Gugu Penguin: HomeOS Heist（小企鹅咕咕：智能家居大作战）** 是一款结合 **SWI-Prolog 逻辑编程**、**PDDL STRIPS 经典规划求解器（Pyperplan）** 与 **Three.js 3D 渲染** 的回合制潜行解谜冒险游戏。

主人临时出门，距离回家仅剩 **24 回合**。玩家将扮演穿着企鹅兜帽的迷你小企鹅 **咕咕（Gugu）**，从榻榻米地板下的杉木小窝潜出，在全屋智能管家 **HomeOS**（由空中侦察无人机 **Kumo-Cam** 与地面巡逻扫地机器人 **Maru-Bot** 联合作战）收走零食并耗尽咕咕的体力之前，成功将冬日零食运回小窝。

### 核心特色
- **SWI-Prolog 原生驱动 3D 网页端**：无需 Node.js 或外部后端，SWI-Prolog 内置 HTTP/JSON 服务（`gugu_web_ui.pl`）直接托管全部前端页面、Three.js 离线依赖与 3D 模型，开箱即玩。
- **实时多智能体 PDDL 联合规划**：无人机与扫地机共享**每回合 1 步联合 STRIPS 动作**，由 Pyperplan 实时规划，完整支持前置条件校验、动态重规划、阶段目标演进以及无解降级兜底策略。
- **胜利条件**：在主人回家前，把厨房的小鱼干（180g）和书房的薯片（80g）都送回小窝。
- **关闭中枢**：在玄关使用断电拉钩，永久停止两台机器人、打开未被卡住的智能门，并让机器人吐出储物盒里的零食。主人回家倒计时继续。
- **现实克制负重与概率潜行**：最大负重 `300g`，攀爬高处家具与钻金属风管上限 `150g`。背上 `180g` 的小鱼干后无法爬高或走风管，必须走地面路线周旋，并配合青瓷茶杯躲藏（`Hide`）与合成小道具脱险。
- **王国保卫战风手绘漫画过场与卡通音效**：首次进入自动播放 2×2 逐格手绘开场漫画，配胜负结局插画卡与纯 Web Audio 卡通音效（支持一键静音）；5 页图文指南（含道具用法）可用 `?` 随时查看，并预留 `/intro.mp4` 开场视频槽位。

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
├── guide/                   # 图文指南使用的 13 张 16:9 实机 3D 配图
│   ├── snack_fish.jpg       # 第 1 页：小鱼干束（180g）
│   ├── snack_chips.jpg      # 第 1 页：酥脆薯片（80g）
│   ├── hub_step1_parts.jpg  # 第 2 页：收集回形针与橡皮筋
│   ├── hub_step2_craft.jpg  # 第 2 页：背包合成断电拉钩
│   ├── hub_step3_trip.jpg   # 第 2 页：玄关拉闸断电效果
│   ├── bot_drone.jpg        # 第 3 页：Kumo-Cam 无人机
│   ├── bot_roomba.jpg       # 第 3 页：Maru-Bot 扫地机器人
│   └── ctrl_*.jpg           # 第 5 页：WASD、Q/E、F/Tab、B、H/R、V/? 六项按键独立配图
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

Windows 下运行 `start_game.bat`，即可打开 SWI-Prolog 和 3D 游戏。也可以在项目目录运行下面的命令。

```bash
swipl -s gugu_penguin.pl
```

然后在 SWI-Prolog 的 `?-` 提示符后输入下面的命令。

```prolog
?- start.
```

浏览器和 SWI-Prolog 共同控制同一局游戏。如果浏览器没有自动打开，就手动访问 SWI-Prolog 打印的网址。再次输入 `start.` 会重开这一局，输入 `halt.` 可以退出。

常用指令有 `n.`、`s.`、`e.`、`w.`、`up.`、`down.`、`take(Item).`、`drop(Item).`、`deliver.`、`craft(Gadget).`、`use(Gadget).`、`hide.`、`rest.`、`inv.`、`look.`、`help.`。输入 `debug_on.` 可查看每回合的 HomeOS 规划详情。

### 用终端跟进 Render 上的游戏

打开 https://penguinfight.onrender.com/，在项目目录的 PowerShell 中运行下面的命令。联机模式需要 Python 3。

```powershell
.\start_game.bat render
```

终端会自动显示线上同一局的变化。按 Ctrl+C 可回到指令提示符，输入 `look.` 查看或输入 `up.` 等指令操作。输入 `watch.` 可继续观察，输入 `quit.` 可退出。用终端操作后，刷新 Render 网页即可看到最新状态。同一个 Render 游戏地址上的玩家共享进度。


### 手动指定网页端口

在 SWI-Prolog 中输入 `start_web(8088).` 可指定端口，输入 `stop_web.` 可停止网页服务。

```bash
swipl -q -s gugu_penguin.pl -g "start_web(8080), thread_get_message(_)."
```

> 如需添加开场视频，可将 `intro.mp4` 放在项目目录。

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
- **质量守恒合成**：合成道具消耗 `1` 点体力、不消耗 AI 回合，且成品质量严格等于原料之和。道具成功使用后，材料会回到原来的房间，可以再次拾取。

| 物品 / 道具 | 重量 | 分类 | 位置 / 合成配方与效果 |
| :--- | :---: | :---: | :--- |
| **Dried Fish Pack（小鱼干束）** | `180g` | 目标零食 | 厨房地板 — 超过 `150g` 攀爬/风管限制。 |
| **Crispy Potato Chips（酥脆薯片）** | `80g` | 目标零食 | 书房地板 — 拾取时偷吃一片恢复 `+3` 净体力。 |
| **Bent Paperclip（回形针）** | `10g` | 基础材料 | 榻榻米地板 |
| **Soft Cotton Tuft（棉花团）** | `10g` | 基础材料 | 沙发顶部 |
| **Elastic Rubber Band（橡皮筋）** | `5g` | 基础材料 | 玄关 |
| **Shiny Foil Wrapper（糖果锡纸）** | `5g` | 基础材料 | 厨房台面 |
| **Flash Decoy Marble（闪光诱饵）** | `10g` | 合成道具 | `foil_scrap + rubber_band` — 致盲无人机 2 回合，并立即把警戒值清零。 |
| **Breaker Switch Hook（断电拉钩）** | `15g` | 合成道具 | `paperclip + rubber_band` — 在玄关拉断 **Smart Hub 总闸**，或手动拨动相邻未卡死的智能门。 |
| **Wheel & Gate Jammer（卡轮/卡门器）** | `20g` | 合成道具 | `cotton_tuft + paperclip` — 卡住附近扫地机 2 回合，或把相邻智能门固定在当前状态。 |

### 网页端键鼠操作
- **键盘**即时响应；**鼠标**采用 **单击预览、双击确认** 防误触保护。
- `W A S D`：北 / 西 / 南 / 东移动 &nbsp;|&nbsp; `Q / E`：向上攀爬 / 向下离开
- `F`：拾取当前选中物品或在小窝交付零食 &nbsp;|&nbsp; `Tab`：同房间多物品切换选中
- `B`：打开背包与快捷合成面板 &nbsp;|&nbsp; `H`：青瓷茶杯潜行躲藏 &nbsp;|&nbsp; `R` / `Space`：原地休息回体
- `V`：切换 3D 镜头（房间跟随 ↔ 全屋俯视） &nbsp;|&nbsp; `?`：随时重新打开 5 页图文指南

---

## AI 规划架构（SWI-Prolog × PDDL STRIPS）

HomeOS 使用 [STRIPS 规划域](adversary_domain.pddl)。开局由 Pyperplan 规划无人机巡查。无人机可以在同一回合飞到相邻房间并立即扫描，只有实际看到咕咕或零食才报告位置。规划器根据报告行动。

发现目标后，Maru-Bot 下一回合行动，随后与 Kumo-Cam 交替。Maru-Bot 优先前往 Gugu 最后被看到的地点，其次才收集已报告且可达的零食。轮到 Kumo-Cam 时，它会协助打开挡路的门，或复查 Gugu 最后被看到的房间。机器人确认目标房间已经落空时会清除旧报告。没有有效报告时，Kumo-Cam 会继续巡逻。

开局警戒值为 0。无人机首次发现咕咕时，警戒值加 10，之后每次发现加 15。每次被扫描发现都扣 4 点体力。受到机器人伤害后的两回合内，新的碰撞不扣体力。成功躲藏可避开扫描。Pyperplan 不可用或无解时，机器人会按本地路线行动，也能协作打开未卡住的门。

吸走的零食进入储物盒。任意合成道具成功使用后，机器人会在自己的房间吐出全部零食。之后五个玩家回合内不能吸回，期满也要等无人机再次发现。体力耗尽、时间用尽，或确认被吸走的食物无法救回时，游戏失败。

点击网页底部的 **HomeOS PDDL Planner Live Inspector**（默认折叠，不遮挡主画面），即可实时查看当前 AI 阶段、战略目标、动作校验日志与剩余 PDDL 规划队列。

---

## 素材与开源组件引用

- **主角 3D 模型（`gugu.fbx`）**：“咕咕嘎嘎”企鹅兜帽 Q 版角色模型素材来源：**爱给网（Aigei.com）** — https://www.aigei.com/。为适配本地离线 Web 流畅加载，已将模型内嵌贴图由 `4096×4096` 压缩至 `1024×1024`（文件体积由 28.47 MB 优化至 4.33 MB）。
- **Three.js 与模型加载器（`three.min.js`、`FBXLoader.js`、`GLTFLoader.js`）**：Three.js WebGL 3D 引擎（MIT 协议）— https://threejs.org/。
- **fflate（`fflate.min.js`）**：`FBXLoader` 所依赖的高性能 JavaScript 解压缩库（MIT 协议）— https://github.com/101arrowz/fflate。
- **Pyperplan**：轻量级 Python STRIPS PDDL 规划求解器（GPL-3.0 协议）— Alkhazraji 等 (2020), *Pyperplan*, https://github.com/aibasel/pyperplan。
- **SWI-Prolog**：逻辑编程运行时及内置 HTTP 服务库（BSD-2-Clause 协议）— https://www.swi-prolog.org/。
- **操作指南与漫画插画（`guide/*.jpg`、`story/*.jpg`）**：`guide/*.jpg` 截取自本项目实机 Three.js 3D 场景渲染画面；`story/*.jpg` 为参照咕咕角色设定专门创作的手绘绘本风格漫画与结局插画。
