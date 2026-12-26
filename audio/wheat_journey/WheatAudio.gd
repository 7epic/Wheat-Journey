extends Node
## 全局音频接入层（Autoload: JourneyAudio）
## 主菜单：BGM_MENU（BGM01_travel_first_light.ogg，《第一束麦光》）
## 旅行/游玩：BGM01（BGM_travel_twilight_wind.ogg，《暮光写给风》）
## 环境：AMB01（户外风草）、AMB02（溪流瀑布 3D）、AMB03（篝火 3D）、AMB04（城镇生活）
## 短音效：SFX07（掉落/丢弃）、SFX10（制作/拆解）、SFX11（金币收付）、SFX13（闭睁眼转场）
signal one_shot_finished(asset_id: String, transaction_key: String)

const MANIFEST := "res://audio/wheat_journey/audio_manifest.json"
const SILENT_DB := -60.0
var manifest: Dictionary = {}
var _streams: Dictionary = {}
var _bindings: Dictionary = {}
var _globals: Dictionary = {}
var _wanted: Dictionary = {}
var _positions: Dictionary = {}
var _tweens: Dictionary = {}
var _world: Dictionary = {}
var _world_fades: Dictionary = {}
var _world_active: Dictionary = {}
var _played: Dictionary = {}
var _voices: int = 0
var _music_duck := false
var _music_mode: String = "" # "" | "menu" | "travel"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not FileAccess.file_exists(MANIFEST):
		push_warning("WheatAudio: manifest not found: " + MANIFEST)
		return
	var text := FileAccess.get_file_as_string(MANIFEST)
	var decoded: Variant = JSON.parse_string(text)
	if not decoded is Dictionary:
		push_error("WheatAudio: invalid manifest")
		return
	manifest = decoded
	for bus_key in manifest["bus_db_starter"].keys():
		var bus := str(bus_key)
		if AudioServer.get_bus_index(bus) == -1:
			var i := AudioServer.get_bus_count()
			AudioServer.add_bus()
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_volume_db(i, float(manifest["bus_db_starter"][bus]))
	var zip_reader: ZIPReader = _open_bundle_zip()
	for id_key in manifest["assets"].keys():
		var id := str(id_key)
		var info: Dictionary = manifest["assets"][id]
		var stream: AudioStream = _load_asset_stream(id, info, zip_reader)
		if stream == null:
			push_warning("WheatAudio: audio file missing: " + str(info["path"]))
			continue
		if stream is AudioStreamOggVorbis:
			stream.loop = bool(info["loop"])
			stream.loop_offset = float(info["loop_offset_seconds"])
		elif stream is AudioStreamWAV:
			stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
		_streams[id] = stream
	if zip_reader != null:
		zip_reader.close()
	for row_v in manifest["bindings"]:
		if row_v is Dictionary:
			var row: Dictionary = row_v
			_bindings[str(row["binding_key"])] = row


func _open_bundle_zip() -> ZIPReader:
	for zp in [
		"res://audio/麦穗之旅_Godot音频资产9项_接入包.zip",
		"res://audio/wheat_journey/麦穗之旅_Godot音频资产9项_接入包.zip",
	]:
		var abs_p := ProjectSettings.globalize_path(zp)
		if FileAccess.file_exists(abs_p):
			var zr := ZIPReader.new()
			if zr.open(abs_p) == OK:
				return zr
	return null


func _load_asset_stream(asset_id: String, info: Dictionary, zip_reader: ZIPReader) -> AudioStream:
	var res_path := _resolve_asset_path(asset_id, str(info["path"]))
	if res_path != "":
		var loaded := load(res_path) as AudioStream
		if loaded != null:
			return loaded
		# 兼容刚放入磁盘、Godot 尚未生成 .import 的情况
		var abs_disk := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_disk):
			var raw := FileAccess.get_file_as_bytes(abs_disk)
			return _decode_audio_bytes(raw, res_path.get_extension().to_lower())
	if zip_reader != null:
		var fname := str(info["path"]).get_file()
		var zip_entry := "project_audio/audio/wheat_journey/" + fname
		if zip_reader.file_exists(zip_entry):
			var raw := zip_reader.read_file(zip_entry)
			return _decode_audio_bytes(raw, fname.get_extension().to_lower())
	return null


func _decode_audio_bytes(raw: PackedByteArray, ext: String) -> AudioStream:
	if raw.is_empty():
		return null
	if ext == "ogg":
		return AudioStreamOggVorbis.load_from_buffer(raw)
	if ext == "wav":
		return _parse_pcm_wav(raw)
	return null


func _parse_pcm_wav(raw: PackedByteArray) -> AudioStreamWAV:
	if raw.size() < 44 or raw.slice(0, 4).get_string_from_ascii() != "RIFF":
		return null
	var channels := 1
	var sample_rate := 48000
	var bits_per_sample := 16
	var pcm_data := PackedByteArray()
	var pos := 12
	while pos + 8 <= raw.size():
		var chunk_id := raw.slice(pos, pos + 4).get_string_from_ascii()
		var chunk_sz := raw.decode_u32(pos + 4)
		var data_start := pos + 8
		var data_end := mini(raw.size(), data_start + chunk_sz)
		if chunk_id == "fmt " and chunk_sz >= 16 and data_end >= data_start + 16:
			channels = raw.decode_u16(data_start + 2)
			sample_rate = raw.decode_u32(data_start + 4)
			bits_per_sample = raw.decode_u16(data_start + 14)
		elif chunk_id == "data":
			pcm_data = raw.slice(data_start, data_end)
		pos = data_start + chunk_sz + (chunk_sz & 1)
	if pcm_data.is_empty():
		return null
	var wav := AudioStreamWAV.new()
	wav.data = pcm_data
	wav.mix_rate = sample_rate
	wav.stereo = (channels >= 2)
	wav.format = AudioStreamWAV.FORMAT_16_BITS if bits_per_sample == 16 else AudioStreamWAV.FORMAT_8_BITS
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return wav


func _resolve_asset_path(asset_id: String, primary_path: String) -> String:
	var candidates: Array[String] = [primary_path]
	if asset_id == "BGM01":
		candidates.append("res://audio/wheat_journey/暮光写给风-钢琴与中提琴-Godot循环.ogg")
		candidates.append("res://audio/暮光写给风-钢琴与中提琴-Godot循环.ogg")
	for p in candidates:
		if ResourceLoader.exists(p) or FileAccess.file_exists(ProjectSettings.globalize_path(p)):
			return p
	return ""

func get_stream(asset_id: String) -> AudioStream:
	return _streams.get(asset_id, null) as AudioStream

func get_global_player(asset_id: String) -> AudioStreamPlayer:
	return _globals.get(asset_id, null) as AudioStreamPlayer

func _kill_tween(key: String) -> void:
	if _tweens.has(key):
		var prev: Tween = _tweens[key]
		if prev and prev.is_valid():
			prev.kill()
		_tweens.erase(key)

func _global_fade(asset_id: String, active: bool, target_db: float) -> void:
	var p := get_global_player(asset_id)
	if not is_instance_valid(p):
		return
	_kill_tween(asset_id)
	var t := create_tween()
	_tweens[asset_id] = t
	var duration := float(manifest["assets"][asset_id].get("fade_seconds", 1.2))
	t.tween_property(p, "volume_db", target_db, duration)
	if not active:
		t.tween_callback(_finish_global_stop.bind(asset_id, p))

func _finish_global_stop(asset_id: String, p: AudioStreamPlayer) -> void:
	if not _wanted.get(asset_id, false) and is_instance_valid(p):
		_positions[asset_id] = p.get_playback_position()
		p.stop()

func set_global_loop(asset_id: String, active: bool) -> bool:
	if not manifest.has("assets") or not manifest["assets"].has(asset_id):
		return false
	var info: Dictionary = manifest["assets"][asset_id]
	if str(info["scope"]) != "global" or get_stream(asset_id) == null:
		return false
	var p := get_global_player(asset_id)
	if not is_instance_valid(p):
		if not active:
			return true
		p = AudioStreamPlayer.new()
		p.name = asset_id
		p.bus = StringName(info["bus"])
		p.stream = get_stream(asset_id)
		p.volume_db = SILENT_DB
		add_child(p)
		_globals[asset_id] = p
	if _wanted.get(asset_id, false) == active and (not active or p.playing):
		return true
	_wanted[asset_id] = active
	var target := float(info["volume_db"])
	if (asset_id == "BGM01" or asset_id == "BGM_MENU") and _music_duck:
		target += float(info["duck_db"])
	if active:
		if not p.playing:
			p.volume_db = SILENT_DB
			p.play(float(_positions.get(asset_id, 0.0)))
		_global_fade(asset_id, true, target)
	elif p.playing:
		_global_fade(asset_id, false, SILENT_DB)
	return true

## 切换主菜单音乐（BGM_MENU=《第一束麦光》）与旅行音乐（BGM01=《暮光写给风》）
## 同模式重复调用不会重启，跨年度/站点/暂停菜单持续播放。
func set_music_mode(mode: String) -> void:
	if mode == _music_mode:
		return
	_music_mode = mode
	if mode == "menu":
		set_global_loop("BGM01", false)
		set_global_loop("BGM_MENU", true)
	elif mode == "travel":
		set_global_loop("BGM_MENU", false)
		set_global_loop("BGM01", true)
	else:
		set_global_loop("BGM_MENU", false)
		set_global_loop("BGM01", false)

func set_music(active: bool = true) -> bool:
	set_music_mode("travel" if active else "")
	return true

## 仅在进入/离开城镇或主菜单切换时调用；town=true 优先。
func set_region(outdoor: bool, town: bool) -> void:
	set_global_loop("AMB01", outdoor and not town)
	set_global_loop("AMB04", town)

func set_music_duck(enabled: bool) -> void:
	if _music_duck == enabled:
		return
	_music_duck = enabled
	for bgm_id in ["BGM01", "BGM_MENU"]:
		if bool(_wanted.get(bgm_id, false)) and manifest.has("assets") and manifest["assets"].has(bgm_id):
			var info: Dictionary = manifest["assets"][bgm_id]
			_global_fade(bgm_id, true, float(info["volume_db"]) + (float(info["duck_db"]) if enabled else 0.0))

func attach_world_loop(asset_id: String, anchor: Node3D) -> AudioStreamPlayer3D:
	if not is_instance_valid(anchor) or not manifest.has("assets") or not manifest["assets"].has(asset_id):
		return null
	var info: Dictionary = manifest["assets"][asset_id]
	if str(info["scope"]) != "world_3d" or get_stream(asset_id) == null:
		return null
	var key := asset_id + ":" + str(anchor.get_instance_id())
	var p := _world.get(key, null) as AudioStreamPlayer3D
	if is_instance_valid(p):
		if not bool(_world_active.get(key, true)):
			_world_active[key] = true
			_world_fade(key, p, true, float(info["fade_seconds"]), float(info["volume_db"]))
		return p
	p = AudioStreamPlayer3D.new()
	p.name = asset_id
	p.stream = get_stream(asset_id)
	p.bus = StringName(info["bus"])
	p.unit_size = float(info["unit_size_m"])
	p.max_distance = float(info["max_distance_m"])
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.volume_db = SILENT_DB
	anchor.add_child(p)
	_world[key] = p
	_world_active[key] = true
	p.set_meta("wheat_audio_key", key)
	p.tree_exited.connect(_forget_world.bind(key))
	p.play()
	_world_fade(key, p, true, float(info["fade_seconds"]), float(info["volume_db"]))
	return p

func _world_fade(key: String, p: AudioStreamPlayer3D, activate: bool, sec: float, db: float) -> void:
	if _world_fades.has(key):
		var old: Tween = _world_fades[key]
		if old and old.is_valid():
			old.kill()
	var fade := p.create_tween()
	_world_fades[key] = fade
	fade.tween_property(p, "volume_db", db, sec)
	if not activate:
		fade.tween_callback(_finish_world_stop.bind(key, p))

func _finish_world_stop(key: String, p: AudioStreamPlayer3D) -> void:
	if is_instance_valid(p) and not bool(_world_active.get(key, false)):
		p.queue_free()

func _forget_world(key: String) -> void:
	_world.erase(key)
	_world_active.erase(key)
	_world_fades.erase(key)

func detach_world_loop(p: AudioStreamPlayer3D) -> void:
	if not is_instance_valid(p):
		return
	var key := str(p.get_meta("wheat_audio_key", ""))
	if key.is_empty() or _world.get(key) != p or not bool(_world_active.get(key, false)):
		return
	_world_active[key] = false
	_world_fade(key, p, false, 1.0, SILENT_DB)

func play_commit(binding_key: String, transaction_key: String) -> bool:
	if transaction_key.is_empty() or not _bindings.has(binding_key):
		return false
	var rule: Dictionary = _bindings[binding_key]
	if str(rule["action"]) not in ["oneshot_commit", "oneshot_visual"]:
		return false
	var id: String = str(rule["asset_id"])
	if get_stream(id) == null:
		return false
	var key := id + ":" + transaction_key
	if _played.has(key):
		return false
	_played[key] = true
	if _voices >= int(manifest["one_shot_max_voices"]):
		return false
	var info: Dictionary = manifest["assets"][id]
	var p := AudioStreamPlayer.new()
	add_child(p)
	p.stream = get_stream(id)
	p.bus = StringName(info["bus"])
	p.volume_db = float(info["volume_db"])
	_voices += 1
	p.finished.connect(_finish_oneshot.bind(p, id, transaction_key), CONNECT_ONE_SHOT)
	p.play()
	return true

func _finish_oneshot(p: AudioStreamPlayer, id: String, key: String) -> void:
	_voices = maxi(0, _voices - 1)
	if is_instance_valid(p):
		p.queue_free()
	one_shot_finished.emit(id, key)

func reset_for_new_run() -> void:
	_played.clear()
