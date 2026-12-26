# 麦穗之旅 · Godot 音频资源包

本包完整对应用户最后选定的 V1.2 资源清单：**9 项、9 个游戏音频文件。** 01 保留已选无缝旅行曲的原 OGG 字节、旋律和混音。四种环境声与四个短音效为本轮新制作。取消的项目不在本包中。没有改动正式游戏及任何数值规则。

## 1. 程序如何直接接入

把本包 project_audio/audio/wheat_journey/ 目录复制到 Godot 工程的 res://audio/wheat_journey/（即项目根 audio/wheat_journey），保持文件名。

- audio_manifest.json：统一九个稳定音频ID、路径、格式、循环、总线、时长、空间参数、触发绑定、校验值。程序直接读取。
- docs/audio_bindings.csv：同一触发绑定的表格版本，放在工程外供程序/AI核对，避免 CSV 被 Godot 当翻译表导入。
- WheatAudio.gd：可选接入层，已通过独立运行测试。项目已有音频全局管理器时优先沿用并读取 manifest；没有时可把该脚本作为 Autoload（例如 JourneyAudio）或在根节点实例化一次，跨场景保留。不要每个场景创建一份。
- 伴随的 .ogg.import 和 .wav.import 已配置循环、一次性无损 PCM。Godot 自行生成 .godot/imported 缓存，不复制测试工程缓存。如果项目已导入过 BGM01，本包一致，不是第二首曲，只保留一个全局旅行音乐播放器。
- 如果 PC 导出时运行时直接读取 JSON，导出预设的非资源文件包含过滤器需纳入 audio/wheat_journey/audio_manifest.json，保证离线导出包也有原始 JSON；已有配置系统亦可直接映射九项。

### 文件及格式

目录均为 res://audio/wheat_journey/。

| ID | 文件名 | 时长（秒） | 格式 | 循环 |
|---|---|---:|---|---|
| BGM01 | BGM01_travel_first_light.ogg | 147.692 | 44.1kHz 双声道 OGG，原曲 | 是，0秒起 |
| AMB01 | AMB01_outdoor_wind.ogg | 64 | 44.1kHz 双声道 OGG | 是，0秒起 |
| AMB02 | AMB02_stream_waterfall.ogg | 48 | 44.1kHz 单声道 OGG | 是，0秒起 |
| AMB03 | AMB03_campfire.ogg | 42 | 44.1kHz 单声道 OGG | 是，0秒起 |
| AMB04 | AMB04_town_life.ogg | 44 | 44.1kHz 双声道 OGG | 是，0秒起 |
| SFX07 | SFX07_item_drop.wav | 0.34 | 48kHz 16bit 单声道 PCM WAV | 否 |
| SFX10 | SFX10_craft_disassemble.wav | 0.73 | 48kHz 16bit 单声道 PCM WAV | 否 |
| SFX11 | SFX11_coins.wav | 0.37 | 48kHz 16bit 单声道 PCM WAV | 否 |
| SFX13 | SFX13_eyelid_transition.wav | 0.61 | 48kHz 16bit 单声道 PCM WAV | 否 |

导入后核对五个 OGG：Loop=On、Loop Offset=0。四个 WAV：Loop Mode=Disabled、Compress Mode=Disabled、48kHz 16bit、不启用 Trim 或 Normalize。如果当前版本或工程设置重建 sidecar，按上述配置 Reimport。音源已经处理了原始循环首尾，不需要另剪头、补静音或每圈再做交叉淡化。

## 2. 已有玩法的触发绑定

下列 binding_key 是本交付定义的建议音频键（见 JSON、CSV），不是声称正式工程已有同名函数，也不是新玩法 ID。将现有业务的真实事件映射到这些键，其他业务逻辑照旧。

### 音乐和环境

| 资源 | 真实触发 | 说明 |
|---|---|---|
| BGM01 | 主菜单、童年和正常旅途；站点继续共用 | 全局唯一播放器。跨年度、站点、换伴、换季、打开或关闭菜单不重启。实际交互/闭睁眼演出可降约5dB，结束恢复。不新增菜单或结局音乐。 |
| AMB01 | 已有实际户外行路/篝火环境 | 基础风草层，进入城镇1.5秒淡出；离开城镇1.5秒淡入；不按年、路段重启。若做季节滤波，只在真实换季后更新。 |
| AMB02 | 已存在的河溪/瀑布空间锚 | 单声道 AudioStreamPlayer3D，最大听距24m、unit_size=5m为初值。同一水域只挂必要锚点，不为每块水面叠播；水瓶物品不触发流水。 |
| AMB03 | 真实普通篝火空间锚 | AudioStreamPlayer3D，最大听距12m、unit_size=3m。同一火源一播放器；城镇优先时没有篝火源，不凭空发声。 |
| AMB04 | 实际城镇区 | 全局城镇环境层，与户外基础层交替淡入/淡出。五个实际闲逛地点共用，不新增地点音乐或酒饮声，无可辨识人声。 |

### 一次性触发

| 资源 | JSON中的绑定键 | 调用时点 |
|---|---|---|
| SFX07 | commit.item_fall、commit.item_discard | 玩家实际物品越出开放袋侧/底边且掉落事务已提交，或合法主动丢弃完成。顶部向上堆叠、微碰撞、试放、取消不响。 |
| SFX10 | commit.craft、commit.disassemble、commit.npc_craft | 玩家合法制作、拆解或NPC真实自主加工事务提交后。一次制作只播一声，不按原料或产出数叠加。 |
| SFX11 | commit.buy、commit.sell、commit.town_rest_fee、commit.town_stroll_fee、commit.warehouse_upgrade、commit.moneybag_pickup | 实际金币变动的买卖、城镇付费休息/闲逛、仓库升档、钱袋拾取到账后。免费篝火、放弃钱袋、后台年度收入、失败或取消不播。一次成交一声。 |
| SFX13 | transition.rest、transition.confession、transition.death_rescue | 实际合法休息的闭眼动画、已提交表白的黑幕开始、真实判死进入濒死闭睁眼演出。闭→黑→睁是一段演出，同一真实事务仅一声；后续同一死因获救睁眼不再播放。健康80岁自然终局不强行起死亡转场音。 |

已取消的 UI 轻响、普通脚步、采集/碰撞、吃喝、动作专属音效和独立结局曲均未制作。NPC纯提示仍用现有文案，本包不新增配音、额外弹窗或隐性好感反馈。

## 3. 最小可用代码

将 WheatAudio.gd 添加 Autoload，名称例如 JourneyAudio。下面 run_id、txn_id、item_uid、实际空间锚点均是示例，请用当前工程的真实业务标识及节点替换。

~~~gdscript
# 真实菜单/游戏会话初始化。跨场景只用一个播放器。
JourneyAudio.set_music(true)

# 只在实际环境切换时调用，不每帧调用。
JourneyAudio.set_region(true, false)  # 户外
JourneyAudio.set_region(false, true)  # 城镇
# 两项都为false则不播放这两种全局环境。

# 已有实际水体、篝火锚点。相同anchor和ID不会重复生成播放器。
var water_player: AudioStreamPlayer3D = JourneyAudio.attach_world_loop(
    "AMB02", water_anchor
)
var camp_player: AudioStreamPlayer3D = JourneyAudio.attach_world_loop(
    "AMB03", campfire_anchor
)
# 现有场景树删除anchor时自动移除声音，或主动淡出卸载。
JourneyAudio.detach_world_loop(water_player)

# 先确认原业务真实成功，再发音频事件。
JourneyAudio.play_commit("commit.item_fall", run_id + ":" + txn_id + ":" + item_uid)
JourneyAudio.play_commit("commit.craft", run_id + ":" + craft_txn_id)
JourneyAudio.play_commit("commit.buy", run_id + ":" + market_txn_id)

# 实际合法休息事务与闭睁眼演出
JourneyAudio.set_music_duck(true)
JourneyAudio.play_commit("transition.rest", run_id + ":" + rest_txn_id)
# 实际演出结束后还原音乐音量
JourneyAudio.set_music_duck(false)
~~~

play_commit 返回 true 代表已开始播放，false 代表无效键、重复事务或达到并发限制。不允许用音频返回值改变资源、金币、状态、关系或重新执行业务事务。

- 每次调用使用稳定的真实局号和事务 UID；相同 asset_id + transaction_key 仅播一次。短声总并发默认4，超过上限可静音舍弃，不排队重播。
- 读档恢复实际区域及播放状态，不派送已完成交易、掉落、制作及死亡演出历史。可选脚本的内存去重不是业务持久化，宿主的原事务账本仍负责跨读档幂等。
- 城镇付费休息可能各播一次金币声与闭眼声，两者用途不同；金币声在收费提交时、闭眼声贴转场起点。若完全重合则减轻金币声或让转场优先。
- 正常每年20秒及三档步速不由音频控制；不按现实计时触发采集、遇见、换季等业务。不改变现有优先级、年度名额和剧情演出时长。
- 不是每块水网格都开播放器，实际水体和篝火使用必要的空间锚点。NPC真实自主加工只在实际业务提交后响，不额外生成材料。
- 游戏已有管理器时，可只读取 manifest，程序加载对应 AudioStream 并挂接当前真实事件。不要另开一套状态机。

已有音频管理器的直接读取示例：

~~~gdscript
var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
    "res://audio/wheat_journey/audio_manifest.json"
))
var info: Dictionary = m["assets"]["AMB02"]
var stream := load(str(info["path"])) as AudioStreamOggVorbis
stream.loop = bool(info["loop"])
stream.loop_offset = float(info["loop_offset_seconds"])
# 由当前已有AudioStreamPlayer3D按真实水体锚点播放
~~~

## 4. 音量分组与同时播放

| 总线 | 建议起始增益 | 用途 |
|---|---:|---|
| Master | 0dB | 最终混音保留至少1dB峰值余量 |
| Music | -6dB | 旅行曲，正式交互时可再轻降约5dB |
| Ambience | -14dB | 自然环境分层，水/火按实际距离衰减 |
| SFX | -12dB | 掉落、手工制作、闭睁眼转场 |
| UI | -12dB | 金币收付提示 |

可选脚本只创建不存在的总线并设置初值，不覆盖工程已有总线音量。若当前工程总线名不同，程序将 JSON 的四组映射到现有音量滑块即可。上述是混音起点，仍需实际游戏场景调整，不是新游戏属性。背景环境不要带音乐，短声不要强到盖过旅行旋律。移出实际区域淡出，回到区域再淡入；不按每年度或普通菜单重复重启。

## 5. 试听索引与验收

单独提供 麦穗之旅_8个新音频串听_76秒.mp3，仅用于选听，不能导入游戏代替原始循环。

| 起点 | 音源 |
|---|---|
| 00:00 | AMB01 户外微风草叶 |
| 00:15 | AMB02 溪流瀑布 |
| 00:30 | AMB03 篝火 |
| 00:45 | AMB04 城镇生活 |
| 01:00 | SFX07 物件掉落 |
| 01:04 | SFX10 制作拆解 |
| 01:08 | SFX11 金币收付 |
| 01:12 | SFX13 闭睁眼 |

试听中每段环境14秒，短音各展示两次便于辨听；游戏原文件完整，事件只响一次。

**客观验收：** 9个文件均完整解码，采样数、格式、时长正确，无削波，五种循环各首尾样本变化均小于自身自然波形局部第99百分位斜率，环境无补静音。独立 Godot 4.8 真实加载五个 OGG、四个 PCM WAV，五个 OGG 均跨循环继续播放，实际混音样本与原文件波形对齐后均为0帧跨缝偏移，WAV播放完毕信号各一次。可选接入层验证音乐不重启、区域切换、世界锚不重复、重新进入锚点、一次性声音去重与无效键拒绝，见 QA。

**制作来源：** 已选BGM保持原字节。当前没有可调用Sound音频生成入口；8个新声采用原创程序声学设计（周期湍流、多层随机颗粒、非等距事件、受阻尼模态共振、空间声），没有下载、采样或复制任何外部音源/音乐。当前环境不能听取音频输入，未进行真人耳听判断；自然音色最终由用户试听和真实游戏场景确认。测试不等于用户正式工程的实测，未修改正式工程或HTML。

## 6. 独立验证工程

QA/standalone/ 提供 project.godot、verify.gd。创建全新临时测试目录，复制这两个文件和 project_audio/audio/（正确结构为 project.godot、verify.gd、audio/wheat_journey/...），不要覆盖用户正式工程。

~~~sh
godot --headless --audio-driver Dummy --path . --editor --import
godot --headless --audio-driver Dummy --path . --script res://verify.gd
~~~

Godot 4.8.0 实测成功；用户工程可能是4.7.2，如导入器设置差异按第1节核对。最终仍要在实际工程与 PC 导出包中试听。
