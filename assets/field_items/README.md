# 麦穗与爱情 · 道具美术与物理背包

## 运行和操作

在本工程打开 [field_items.tscn](../../scenes/field_items.tscn)，按 F6。也可从工程根目录运行下面的命令。

```powershell
& 'D:\Godot\Godot_v4.7.2-stable_win64_console.exe' --path . res://scenes/field_items.tscn
```

验收场景采用正式场景的天空、光照、道路、角色与 CameraRig，默认停步，使用独立的临时会话。角色和道路下的拾取通过正式 PickupController 处理。切换组别会重新布置该组演示物，便于反复检查。场景退出后不保存试装结果。

| 操作 | 效果 |
| --- | --- |
| 左键单击路边道具 | 从袋口中央试放 |
| 左键按住并拖入袋内 | 在袋区切换同 ID 图像，按鼠标横坐标从袋口落下 |
| 按住袋内实物拖动，滚轮旋转 | 只对抓住的刚体施加平移和角速度。松手后恢复重力 |
| 右键拖动，世界区域滚轮 | 环绕角色和缩放镜头 |
| 上一组、下一组，R | 切换六组道具，或重置当前组 |
| 左右方向键，Enter | 浏览 65 件物品，投放当前试件。此处允许反复取样 |
| 1、2、3 | 切到小、中、大包，清空试装物品 |
| 开合，F3，Esc | 切换袋口边界、查看组合碰撞轮廓、取消当前操作 |
| 空格 | 继续或暂停沿路行走 |

在溪岸组点击黏土堆，在旅途材料组点击晾皮架和树桩。演示使用固定种子和已配置的匹配工具，有高级工具时优先试用高级工具。产物调用 `ItemsCatalog.roll_tool_node_yield`，按实际结果逐件放到地面，不消耗玩家物品和耐久。节点被移除一次。未收下的产物留在原地。

## 接入范围

按 F5 运行 [正式游戏](../../scenes/main.tscn)。地图使用 [AssetRegistry](../../presentation/asset_registry.gd) 映射的 30 份 GLB。右侧 [实物背包](../../presentation/ui/physical_bag_view.gd) 使用独立二维世界。只缩放视口的显示纹理，物理坐标和碰撞体不随窗口尺寸变化。正式游戏的换包、购买、装备、制作、拆解、事件奖励和旅伴转移均由 [BagInteraction](../../presentation/ui/bag_interaction.gd) 接入。详见 [接入与复测记录](../../qa/bag_integration/README.md)。

点击路边物品从中央试放，拖到袋区松手可指定落点。按住袋内物品滚轮旋转，松手落下。Esc 或窗口失焦可取消。合上袋口会锁定整理和入包。工具节点需要角色实际装备对应工具，采集时整批产物成功入包后才扣耐久。

配置表仍为 [items_v12.json](../../data/items_v12.json)，节点和工具关系来自 [ItemsCatalog](../../data/items_catalog.gd)。[field_art.tres](../../data/field_art.tres) 索引外观和实际碰撞，包含 65 个物品 ID 与 3 个节点 ID。节点没有背包碰撞。地图不从美术目录枚举生成池。

| 类别 | 稳定 ID | 说明 |
| --- | --- | --- |
| 饮食 | W01、W02、W03、W04、W08、W09 | 直接拾取 6 种 |
| 植物 | P01–P10 | 直接拾取 10 种 |
| 材料 | B01、M01–M05、M09–M12 | 直接拾取 10 种。散落皮革使用原名皮革材料 M04 |
| 木材点 | NODE_W | T01 / T02 产出 M06 木料。M06 只作为产物出现在地图上 |
| 动物素材点 | NODE_A | T03 / T04 产出 M04，可额外产出 M05 |
| 黏土点 | NODE_C | T05 产出 M09 |
| 其余物品 | 见统一映射 | 同样具备 2D 图及碰撞，不参与直接拾取池 |

### 3D 地图

- `models/<ID>.glb` 使用米制、Y 向上、最低点落地。每件一个网格，包含顶点色、法线、UV 和嵌入的水粉笔触纹理。另附 [笔触原图](texture/dry_brush.png)。同目录下的 `*_Linen_*.png` 是 Godot 导入 GLB 时抽出的材质纹理。
- 用 `AssetRegistry.instantiate_pickup(id)` 实例化，启用顶点色与底色贴图相乘。模型缺失时继续走旧注册表的回退。地图模型的可读尺度与袋内物理尺度分别控制。
- `FieldArt.roadside_x` 根据溪岸线、麦田分布侧及林缘调整横向展示，仍使用原地形采样。世界生成时刻、数量、权重和纵向位置沿用原工程。布置与环境使用已有地形和植被信息，个别机位可能出现前景草叶局部遮挡。
- 选择时检查 6.5 米距离，并以相机射线测试模型三角网格。细茎有相邻采样，低矮物保留接地点容差。场景背景植被不注册为道具。

### 2D 物件与容器

[BagGeometry](../../data/bag_geometry.gd) 按 ID 读取 [FieldFootprint](../../data/types/field_footprint.gd)。每个 `shapes/<ID>.tres` 包含对应 PNG 路径、图上锚点 `anchor_px`、可见尺寸 `visible_size`、图像缩放 `sprite_scale` 与一组 `ConvexPolygonShape2D`。65 件共 839 个凸片。轮廓由透明度遮罩提取并简化，保留主分叉和大孔，细芒和毛边有近似。透明留白不计入占用。

图像为 Blender 直接正交渲染的 512×512 RGBA PNG。由不同观察面决定宽高比，以原表最长尺寸按 10 逻辑像素每厘米换算。锚点取可见像素质心。在袋内局部坐标下用 `(原图像素 - anchor_px) × sprite_scale` 计算点位。碰撞顶点已经完成这一变换，刚体保持单位缩放。图录为便于查看做了版面缩放，实际尺寸见 [逐件记录](../../qa/field_items/dimensions.md)。

| 容器 | 外观 | 内宽 × 高 | 袋口净宽 |
| --- | --- | --- | --- |
| E09 | [小布皮背包](bags/E09.svg) | 300 × 290 | 290 |
| E10 | [中旅行背包](bags/E10.svg) | 350 × 350 | 340 |
| E11 | [大帆布背包](bags/E11.svg) | 410 × 440 | 400 |

`FieldBag.setup(id)` 读取原 `inner_x_cm`、`inner_y_cm`、`mouth_x_cm`，生成底、左右墙、两端袋唇和可开合顶边。图上内腔左上角为 (72, 110)，对应物理容器局部原点。无格子、重量或件数限制。

```gdscript
var bag := FieldBag.new()
add_child(bag)
bag.position = Vector2(1400, 420)
if bag.setup("E10"):
    bag.committed.connect(on_item_settled)
    bag.reverted.connect(on_drop_cancelled)
    var started := bag.offer("W01", 160.0, 0.12)
```

- `offer(id, local_x, angle_radians)` 返回是否成功开始试放。调用方在收到 `committed(id)` 前保留来源。拒收、失焦、越界和超时由 `cancel()` 恢复先前姿态并发出 `reverted(id)`。袋内整理取消时 ID 为空。每次只允许一个在途操作。
- `grab(local_point)`、`drag(local_point)`、`turn(radians)`、`release()` 接收本地输入。[FieldPiece](../../presentation/field_items/field_piece.gd) 使用低弹性、组合凸体和按速度切换的连续碰撞检测。受力过程由 Godot 2D 求解器计算，落稳后检查越界和接触深度，容差 1.6 逻辑像素。静止 0.35 秒后冻结，下一次操作解冻，5 秒未稳则回退。
- 独立场景中的 `source` 持有准确的路边节点引用。接入其他业务时，应由调用方持有实例 UID 及耐久等状态，避免把可重复的物品种类 ID 当成实例身份。

## 美术源与复核

[Blender 源库](../../tools/prop_atelier/source/trail_library.blend) 有 68 个带名称与 ID 的可编辑网格，笔触图已打包。源库按观察尺寸排列，地图跨度见每件对象的 `display_metres`。只用于图标的网格该值为 0。源库与截图目录用 `.gdignore` 隔离。

[制作脚本](../../tools/prop_atelier/) 分为建模配方、Blender 摄影棚与导出、背包绘制和轮廓提取。运行现有工程不需要 Python 或 Blender。重做时可在 Blender 5.3 使用 MCP 调用下列 Python，结果写入工程的临时工作目录。

```python
import runpy
root = "D:/godot/AI"
studio = runpy.run_path(root + "/tools/prop_atelier/studio.py", init_globals={"ROOT": root})
studio["batch"](["W01", "W02", "M01", "M02", "P09"])
```

全量重建时给 `batch` 传入全部 68 个键，`source_library()` 另存源库。在工程根目录用 Python 运行 `tools/prop_atelier/satchels.py` 和 `tools/prop_atelier/trace.py`。轮廓工具需要 NumPy、Pillow、Shapely 2.1。默认只写 `.dsh-tmp/prop_atelier/`。检查图形后再发布，避免把样件索引替换到正式工程。

[实机检查记录与复测命令](../../qa/field_items/README.md)
