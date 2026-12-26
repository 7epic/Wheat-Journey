# 麦穗之旅（Wheat Journey）

> **PC 单机离线 · Godot 4.7.2 · 3D 人生旅行与关系模拟**

## 创作立意

如果人生是一片不可回头的麦田，条件最好的那支麦穗，是否就是你最珍视的那一支？现实中，我们常有意无意地比较财富、外貌、性格与能力，试图找到自己的最优解。本作借此探讨爱情与量化之间的矛盾。游戏并不否定现实条件，而是希望玩家在生存压力和有限时间中，亲自体会一段关系无法被最优解完整衡量的部分。

---

## 游戏亮点

- **大量双向角色互动**：设计包含 60 组主动聊天、牵手 / 拥抱 / 摸头 / 背靠背坐、背包赠取与换物；11 类旅伴主动行为（请求、赠礼、安慰等）与 11 类纯对话提示。
- **多样人生分支**：配置 80 项路途事件、30 项城镇事件；隐藏性格和喜好随相处逐步揭露。
- **有触感的四季旅程**：3D 实物拾取、开放式 2D 物理背包、绘画风四季、自由镜头。
- **未来可期**：可探索大语言模型驱动对话与动态事件，或连接服务器拓展好友社交。

---

## 从人生旅行到情感陪伴

玩家在随机童年成长中塑造六项基础品质，10 岁踏上旅途，穿越四季直至 80 岁。正常行走约 20 秒推进一年，途中采集、制作、交易与休整，维持饮水、饱腹、精神和体力。篝火与城镇提供休息、制造和相遇的机会；自由镜头与三档步速让玩家控制旅行节奏。

- **有形的生存取舍**：树上的果实、水中的鱼和路边材料以 3D 实体呈现，拾取后进入可自由拖拽、旋转、碰撞、堆叠的开放式 2D 物理背包，不采用格子或负重设计。同一份食物可以留给自己、用于制作，或送给旅伴，物质选择自然进入情感关系。
- **逐渐了解一个人**：每位 NPC 具有独立能力、偏好、隐藏好感与 10 个性格天赋标签。玩家不能直接查看精确数值或告白概率，需要依据对话、礼物反馈和共同经历逐步判断，标签也随关系进展或实际行为而揭露。旅伴还能主动发起聊天、请求或赠送物品、安慰玩家，使陪伴不只是被动增加好感。
- **有限而不可逆的同行**：每年仅有一次正式关系互动，同一时间只有一位真正同行的旅伴。玩家仍可能遇见新人，并决定相守或更换。同行基础期限 20 年，符合条件可尝试挽留一次，成功最多延长 5 年；已经告别的人不能重逢。独立路途事件与濒死救援也会改变人生。

---

## 结局与表达

告白成功即结算，得分仅由旅伴能力与好感比例决定。愿玩家重新审视数字的意义。

温暖的手绘 3D 画面、四季景色与舒缓的原创音乐，共同营造平静而略带怀念的人生旅途。

- **AI 创作声明**：本作品的游戏代码与美术资产均由 AI 生成，未使用第三方素材。

*以上为作品设计与体验方向，具体实现及试玩以实际提交的客户端或工程为准。*

> 最高的得分，代表的就是你最爱的人生旅伴吗？  
> **可惜，人生没有试玩。**

---

## 运行说明

> 本作品为 **PC 单机离线游戏**，无需联网，无需配置任何外部服务、数据库或 API Key，也无需额外安装第三方依赖。

### 运行环境要求
- **操作系统**：Windows 10 / 11（64 位）
- **显卡**：支持 DirectX 12（Windows 默认）或 Vulkan 的独立显卡 / 核显
- **推荐分辨率**：1920 × 1080（支持窗口化与全屏切换）

### 方式一：直接运行 Windows 可执行版（推荐试玩）
1. 前往本仓库 [**Releases (v1.0)**](https://github.com/7epic/Wheat-Journey/releases/tag/v1.0) 页面。
2. 下载附件 **`Wheat-Journey-v1.0-win64.exe`**（页面显示为 `麦穗之旅 v1.0 (Windows x64)`，独立单文件，无需安装 Godot）。
3. 双击即可启动游玩；若首次运行弹出 Windows Defender SmartScreen 提示，点击「**更多信息**」→「**仍要运行**」即可（因个人独立作品未购置商业代码签名证书）。

### 方式二：从源码运行（Godot 编辑器）
1. **安装引擎**：前往 [Godot 官网](https://godotengine.org/download) 下载 **Godot Engine 4.7.2-stable（标准版 / GDScript，无需 .NET）**。
2. **获取源码**：
   ```bash
   git clone https://github.com/7epic/Wheat-Journey.git
   ```
3. **打开与导入**：启动 Godot 4.7.2，点击「导入」并选择仓库根目录下的 `project.godot`。首次打开会自动生成 `.godot/` 资源导入缓存（约需 10–30 秒），等待右下角导入进度条完成。
4. **运行游戏**：按 **F5**（或点击右上角运行按钮）启动主场景 `scenes/main.tscn`。
5. **命令行启动（可选）**：
   ```bash
   # 先执行一次无头资源导入，再启动游戏（请将 godot 替换为本机可执行文件路径）
   godot --headless --import --quit --path .
   godot --path .
   ```

### 独立调试与预览场景（编辑器内按 F6）
- `scenes/travelers.tscn`：双人动作与角色模型独立预览（数字键 `1–7` 切换动作）
- `scenes/field_items.tscn`：道具与 2D 物理背包独立验收场景（`1/2/3` 切换三档背包，`F3` 查看碰撞）
- `scenes/art_benchmark_summer.tscn`：夏季手绘美术标杆场景

### 存档位置
- 存档与画面/音量设置默认保存在 Godot 用户目录（Windows 下通常为 `%APPDATA%\Godot\app_userdata\麦穗之旅\`），游戏内也支持多槽位存/读档与文本导入/导出。

---

## 基础操作

| 操作 | 说明 |
| --- | --- |
| **左键点击 / 拖拽路边道具** | 拾取并投入右下角物理背包；木材/动物/黏土节点需持有对应工具方可采集 |
| **Shift + 左键点击食物/清水** | 当场享用路边补给，不占背包空间 |
| **背包内左键拖拽 + 滚轮** | 自由摆位与旋转物品；右键点击包内物品可食用、穿戴、出售或拆解 |
| **画面空白处右键拖拽 / 滚轮** | 360° 自由环绕 3D 镜头与缩放；按 `R` / `Home` / 鼠标中键或顶栏「回正」恢复默认视角 |
| **左键点击 3D 旅伴 / 路边篝火 / 偶遇旅人** | 打开贴身交互菜单、停步休整或展开路途主动事件（事件与旅伴操作期间全局 `0.1×` 缓速） |
| **ESC** | 关闭当前浮窗/对话，或呼出局内暂停菜单（自动安全存档） |

---

## 目录结构

```text
.
├── audio/wheat_journey/   # 全局音频管理器 (WheatAudio.gd)、清单与 10 项 .ogg/.wav 资产
├── assets/                # 3D 角色与环境模型、2D 道具贴图、自定义手绘与 UI 着色器
├── data/                  # 规则配置 (.tres)、65 件道具、38 条配方、童年与路途/城镇事件表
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
- `addons/` 目录仅包含开发阶段使用的 Godot 编辑器辅助插件，游戏本体运行完全离线，不依赖外部网络或接口。
