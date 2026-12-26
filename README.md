# 麦穗之旅（Wheat Journey）

一款基于 **Godot 4.7.2（Forward+ / Jolt Physics）** 打造的 3D 手绘绘本风人生旅行游戏。

从十岁背起小布皮背包踏上麦田小路出发，在四季更迭与悠扬乐声中前行至八十岁归途——沿途拾取物资、在敞口 2D 物理背包里摆位堆叠、于路边篝火手作休整、在整十年城镇逛集市与存仓、邂逅性格各异的旅伴并肩同行，直至抵达属于你的终点或「麦穗之约」。

---

## 核心特色

- **手绘水粉 3D 旅途世界**：起伏蜿蜒的麦田土路、溪流瀑布与水车、游鱼飞鸟、路边篝火与整十年城镇广场，随春 / 夏 / 秋 / 冬与人生阶段自然流转。
- **敞口 2D 物理背包与城镇共享仓库**：
  - 小布皮（30×29）、中旅行（35×35）、大帆布（41×44）三档真实 2D 刚体物理背包，支持自由拖拽、滚轮旋转、重力堆叠与塞满滑落。
  - 城镇共享物理仓库（20×20 → 25×25 → 30×30），支持与玩家背包跨窗拖拽存取。
- **四维生存与低值边缘预警**：饮水、饱腹、体力、精神随路程与季节持续消耗；任一项过低时，屏幕极窄四缘呈现柔和泛红呼吸提醒，顶栏同步标红提示。
- **3D 旅伴互动与逐框漫画对话**：
  - 风格化 3D 角色配备路边拾取、牵手（持续同行可随时松开）、拥抱、摸头、背靠背休息等真实互动动作。
  - 交流采用贴近 3D 人物头部的尖尾漫画对话框逐框弹出；点击旅伴或展开路途主动事件时，世界整体平滑缓速至 `0.1×`，方便从容思考。
- **10 项全链路空间音频**：
  - 主菜单循环《第一束麦光》，进入建档与正式旅途后平滑切至《暮光写给风》，跨年度、站点与暂停菜单不中断；闭睁眼转场自动轻降 `-5 dB`。
  - 户外风草与城镇生活交叉淡入淡出，溪流瀑布与篝火挂载 3D 空间衰减，配套制作/拆解、金币、掉落与闭睁眼音效及四分轨实时设置滑块。
- **完整 PC 体验**：启程三幕（人物建档 + 童年手记）、独立「旅途教程」、多槽位存档与导入/导出、画质/声音/操作设置面板及局内 ESC 暂停。

---

## 基础操作

| 操作 | 说明 |
| --- | --- |
| **左键点击 / 拖拽路边道具** | 拾取并投入右下角物理背包（无距离限制）；需对应工具方可采集木材/动物/黏土节点 |
| **Shift + 左键点击食物/清水** | 当场享用路边补给，不占背包空间 |
| **背包内左键拖拽 + 滚轮** | 自由摆位与旋转物品；右键点击包内物品可食用、穿戴、出售或拆解 |
| **画面空白处右键拖拽 / 滚轮** | 360° 自由环绕 3D 镜头与缩放；按 `R` / `Home` / 鼠标中键或顶栏「回正」恢复默认视角 |
| **左键点击 3D 旅伴 / 路边篝火 / 偶遇旅人** | 打开贴身交互菜单、停步落座或展开路途主动事件（事件与旅伴操作期间全局 `0.1×` 缓速） |
| **ESC** | 关闭当前浮窗/对话，或呼出局内暂停菜单（自动安全存档） |

---

## 下载与运行

### 直接游玩（Windows 独立可执行版）
- 前往本仓库右侧 [**Releases**](https://github.com/7epic/Wheat-Journey/releases) 页面下载 `麦穗之旅.exe`（Windows x64 独立单文件，双击即可运行，无需安装 Godot）。

### 从源码运行（Godot 编辑器）
- **引擎版本**：Godot Engine **4.7.2-stable**（Forward+，Windows 推荐 D3D12）
- **步骤**：
  1. 克隆本仓库：
     ```bash
     git clone https://github.com/7epic/Wheat-Journey.git
     ```
  2. 用 Godot 4.7.2 打开根目录的 `project.godot`。
  3. 等待首次资源导入完成后，按 **F5** 运行主场景 `scenes/main.tscn`。
- **独立调试场景**（在编辑器中打开后按 **F6**）：
  - `scenes/travelers.tscn`：双人动作与角色模型独立预览（数字键 1–7 切换动作）
  - `scenes/field_items.tscn`：道具与 2D 物理背包独立验收场景（1/2/3 切换三档背包，F3 查看碰撞）
  - `scenes/art_benchmark_summer.tscn`：夏季手绘美术标杆场景

---

## 目录结构

```text
.
├── audio/wheat_journey/   # 全局音频管理器 (WheatAudio.gd)、清单与 10 项 .ogg/.wav 资产
├── assets/                # 3D 角色与环境模型、2D 道具贴图、自定义手绘与 UI 着色器
├── data/                  # 规则配置 (.tres)、65 件道具、38 条配方、童年与 80 个特殊事件表
├── gameplay/              # 纯玩法状态机：生存、物理背包、仓库、合成、旅伴、站点与事件系统
├── player/                # 存档读写与版本迁移 (save_manager / save_schema)、设置管理 (game_settings)
├── presentation/          # 3D 道路流式世界、镜头、动作编排器与全部 UI 界面组件
├── scenes/                # 主场景 (main.tscn)、独立 UI 场景与预览场景
└── tests/                 # 无头自动化冒烟与回归测试套件
```

---

## 自动化校验（Headless Smoke Tests）

在项目根目录使用 Godot 4.7.2 控制台可执行无头回归校验（请将 `godot` 替换为本机 Godot 控制台可执行文件路径）：

```bash
godot --headless --import --quit --path .
godot --headless --fixed-fps 60 --path . --script res://tests/boot_smoke.gd
godot --headless --fixed-fps 60 --path . --script res://tests/audio_integration_smoke.gd
godot --headless --fixed-fps 60 --path . --script res://tests/menu_tutorial_smoke.gd
godot --headless --fixed-fps 60 --path . --script res://tests/danger_vignette_smoke.gd
godot --headless --fixed-fps 60 --path . --script res://tests/restart_bag_cleanup_smoke.gd
godot --headless --fixed-fps 60 --path . --script res://tests/focus_slowmo_and_campfire_ui_smoke.gd
godot --headless --fixed-fps 60 --path . --script res://tests/speech_bubble_dialogue_smoke.gd
godot --headless --fixed-fps 60 --path . --script res://tests/companion_interaction_smoke.gd
godot --headless --fixed-fps 60 --path . --script res://tests/field_visit_smoke.gd
```

---

## 说明

- 本地构建产物（`*.exe` / `*.pck`）、引擎导入缓存（`.godot/`）、大型 Blender 工程源文件（`assets/3d/sources/`、`assets/travelers/source/`）及本地录屏验证目录（`qa/`）均通过 `.gitignore` 排除，以保持源码仓库轻量；可直接游玩的 Windows 可执行版请前往 [Releases](https://github.com/7epic/Wheat-Journey/releases) 下载。
