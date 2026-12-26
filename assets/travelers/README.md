# 旅人模型与动画

打开 [Travelers.blend](source/Travelers.blend) 查看双人动作。文件包含两套身体动作、共享姿势的模块骨架、表情和衣摆形态键、摄影机与预览灯。时间轴每秒 60 帧，各段按展示需要切换站位。行进动作原地循环，实际沿路移动由游戏控制。

| 起始帧 | 动作 | 检查重点 |
| ---: | --- | --- |
| 1 | 待机 | 五官、雀斑、发束、披肩、麦穗刺绣和袖口内衬 |
| 181 | 行走 | 抬膝、衣摆与鞋底支撑 |
| 309 | 牵手 | 第 340 帧可看掌心和两手的前后错位 |
| 437 | 交谈 | 轮流开口，游戏里额外按站位转头和续接步态 |
| 517 | 拾取 | 左右手镜像下探，衣摆随屈膝收起 |
| 577 | 拥抱 | 高低手臂交错，闭眼和侧头 |
| 673 | 席地休息 | 髋部降低，衣摆可以盖住弯曲的双腿 |

## 资源与原始 ID

[资源注册表](../../presentation/asset_registry.gd) 以原 ID 优先读取本目录的 [models](models)。缺少某个新模型或新着色器时回退至原来的 `assets/3d/characters` 资源。原版身体、骨架和动作是此次调整的基础，脸、头发和服装按原接口重新建模。模块源文件在 [source](source) 的同名子目录中，Godot 会跳过该目录。单件模块是 Blender 资源库，适合用“追加”载入。整套预览使用上面的双人文件。

| 字段 | 范围 | 模块 |
| --- | --- | --- |
| `body_type` | 0–5 | `bodies/char_body_{m,f}_{slim,med,full}.glb`，先男后女 |
| `face_id` | 0–19 | `faces/char_face_00.glb` 至 `char_face_19.glb` |
| `gender`、`hair_id` | 0 或 1，各 0–9 | `hair/char_hair_{m,f}_00.glb` 至 `_09.glb` |
| `outfit_id` | 0–19 | `outfits/char_outfit_00.glb` 至 `char_outfit_19.glb` |

每套身体使用 73 根骨骼，保留原 20 个动作名，增加 `SitGround_Rest`。路上休息选用新片段，篝火长凳继续选用 `SitBack_Rest`。造型用顶点色和 [水粉着色器](gouache.gdshader) 表现底色、笔触和高光。导出材质的 `Atelier_` 前缀供注册表识别，去掉前缀后沿用上衣、裤子、鞋、肤色和发色的调色入口。

[人物表现组件](../../presentation/world/character_rig_view.gd) 在动画更新后调用 [动作脚本](../../presentation/world/traveler_motion.gd)。后者混合聊天下半身步态、转头、表情和衣摆，并在牵手时让两条手臂跟随道路提供的目标。掌心错开是为了给两只手保留厚度。这里使用骨骼、形态键和双骨逆向运动学，没有逐指接触求解或实时布料模拟。

## 重建与检查

在项目根目录运行以下 PowerShell 命令。第一条只重建双人预览。第二条从原始模型和 [制作脚本](../../tools/traveler_studio/build.py) 重建 66 个模块及预览，输出均在 `.dsh-tmp/traveler_studio/rehearsal/`。重建不会替换正式资源。手工编辑过的 Blender 文件请另存并独立管理。

```powershell
& 'D:\Blender\blender.exe' --background --factory-startup --disable-autoexec --python-exit-code 1 --python tools/traveler_studio/build.py
& 'D:\Blender\blender.exe' --background --factory-startup --disable-autoexec --python-exit-code 1 --python tools/traveler_studio/build.py -- --all
```

查看 [人物实测记录](../../qa/travelers/README.md) 了解运行方式与已验证的组合。
