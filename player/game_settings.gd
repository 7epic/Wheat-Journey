class_name GameSettings
extends RefCounted
## PC 端图形、声音与操作设置管理器（支持原子持久化、恢复默认、15 秒显示变更回退与真实引擎参数接入）

const DEFAULT_SETTINGS_PATH: String = "user://wheat_love_settings.json"

const DISPLAY_MODES: Array[String] = ["windowed", "borderless", "fullscreen"]
const QUALITY_PRESETS: Array[String] = ["low", "medium", "high", "ultra", "custom"]
const MSAA_OPTIONS: Array[int] = [0, 1, 2, 3] # 0=关闭, 1=2X, 2=4X, 3=8X
const SHADOW_QUALITY_OPTIONS: Array[String] = ["low", "medium", "high", "ultra"]
const SHADOW_CASCADE_OPTIONS: Array[int] = [2, 4]
const SSAO_MODES: Array[String] = ["off", "half", "full"]
const FPS_OPTIONS: Array[int] = [30, 60, 120, 0] # 0 表示不限
const STANDARD_RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1366, 768),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
	Vector2i(3840, 2160),
]

var settings_path: String = DEFAULT_SETTINGS_PATH
var data: Dictionary = {}


func _init(p_path: String = DEFAULT_SETTINGS_PATH) -> void:
	settings_path = p_path
	data = make_defaults()


static func get_preset_graphics(preset: String) -> Dictionary:
	match preset:
		"low":
			return {
				"render_scale": 85,
				"msaa_3d": 0,
				"shadow_quality": "low",
				"shadow_cascades": 2,
				"shadow_distance": 40,
				"ssao_mode": "off",
			}
		"high":
			return {
				"render_scale": 100,
				"msaa_3d": 2,
				"shadow_quality": "high",
				"shadow_cascades": 4,
				"shadow_distance": 65,
				"ssao_mode": "half",
			}
		"ultra":
			return {
				"render_scale": 125,
				"msaa_3d": 3,
				"shadow_quality": "ultra",
				"shadow_cascades": 4,
				"shadow_distance": 75,
				"ssao_mode": "full",
			}
		_: # medium（默认推荐：原生 1.0 缩放 + 2× MSAA + 中阴影 + 2 级联 55m + 半分辨率 SSAO）
			return {
				"render_scale": 100,
				"msaa_3d": 1,
				"shadow_quality": "medium",
				"shadow_cascades": 2,
				"shadow_distance": 55,
				"ssao_mode": "half",
			}


static func make_defaults() -> Dictionary:
	var def_res := get_default_window_resolution()
	var gfx := get_preset_graphics("medium")
	return {
		"display_mode": "windowed",
		"resolution_w": def_res.x,
		"resolution_h": def_res.y,
		"quality": "medium",
		"render_scale": int(gfx["render_scale"]),
		"msaa_3d": int(gfx["msaa_3d"]),
		"shadow_quality": String(gfx["shadow_quality"]),
		"shadow_cascades": int(gfx["shadow_cascades"]),
		"shadow_distance": int(gfx["shadow_distance"]),
		"ssao_mode": String(gfx["ssao_mode"]),
		"fps_limit": 60,
		"vsync": true,
		"master_volume": 100,
		"music_volume": 70,
		"ambient_volume": 85,
		"sfx_volume": 85,
		"camera_rotate_sensitivity": 100,
		"camera_zoom_sensitivity": 100,
		"invert_y": false,
	}


static func get_default_window_resolution() -> Vector2i:
	var screen_size := _safe_screen_size()
	if screen_size.x >= 1920 and screen_size.y >= 1080:
		return Vector2i(1920, 1080)
	if screen_size.x >= 1600 and screen_size.y >= 900:
		return Vector2i(1600, 900)
	return Vector2i(1280, 720)


static func _safe_screen_size() -> Vector2i:
	if DisplayServer.get_name() == "headless":
		return Vector2i(1920, 1080)
	var idx := DisplayServer.window_get_current_screen()
	var sz := DisplayServer.screen_get_size(idx)
	if sz.x <= 0 or sz.y <= 0:
		return Vector2i(1920, 1080)
	return sz


static func get_available_resolutions() -> Array[Vector2i]:
	var screen_size := _safe_screen_size()
	var out: Array[Vector2i] = []
	for r in STANDARD_RESOLUTIONS:
		if r.x <= screen_size.x and r.y <= screen_size.y:
			out.append(r)
	if not out.has(screen_size) and screen_size.x >= 1024 and screen_size.y >= 600:
		out.append(screen_size)
	if out.is_empty():
		out.append(Vector2i(1280, 720))
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.x < b.x if a.x != b.x else a.y < b.y
	)
	return out


static func has_audio_bus(bus_name: String) -> bool:
	return AudioServer.get_bus_index(bus_name) >= 0


static func has_audio_assets() -> bool:
	for res_path in [
		"res://audio/wheat_journey/BGM01_travel_first_light.ogg",
		"res://audio/wheat_journey/AMB01_outdoor_wind.ogg",
		"res://audio/wheat_journey/SFX07_item_drop.wav",
	]:
		if ResourceLoader.exists(res_path):
			return true
	for res_dir in ["res://audio/wheat_journey", "res://audio", "res://assets/audio"]:
		var da: DirAccess = DirAccess.open(res_dir)
		if da == null:
			continue
		da.list_dir_begin()
		var fname: String = da.get_next()
		while fname != "":
			if not da.current_is_dir():
				var clean_name: String = fname.trim_suffix(".import").trim_suffix(".remap")
				var ext: String = clean_name.get_extension().to_lower()
				if ext == "ogg" or ext == "wav" or ext == "mp3":
					da.list_dir_end()
					return true
			fname = da.get_next()
		da.list_dir_end()
	return false


func snapshot() -> Dictionary:
	return data.duplicate(true)


func load_from_dict(src: Dictionary) -> void:
	var def := make_defaults()
	var mode := String(src.get("display_mode", def["display_mode"]))
	if not DISPLAY_MODES.has(mode):
		mode = String(def["display_mode"])

	var rw := clampi(int(src.get("resolution_w", def["resolution_w"])), 1024, 7680)
	var rh := clampi(int(src.get("resolution_h", def["resolution_h"])), 600, 4320)

	var qual := String(src.get("quality", def["quality"]))
	if not QUALITY_PRESETS.has(qual):
		qual = String(def["quality"])

	var preset_gfx := get_preset_graphics("medium" if qual == "custom" else qual)
	var render_scale := clampi(int(src.get("render_scale", preset_gfx["render_scale"])), 75, 125)
	render_scale = int(round(float(render_scale) / 5.0)) * 5

	var msaa_val := int(src.get("msaa_3d", preset_gfx["msaa_3d"]))
	if not MSAA_OPTIONS.has(msaa_val):
		msaa_val = int(preset_gfx["msaa_3d"])

	var shadow_q := String(src.get("shadow_quality", preset_gfx["shadow_quality"]))
	if not SHADOW_QUALITY_OPTIONS.has(shadow_q):
		shadow_q = String(preset_gfx["shadow_quality"])

	var shadow_c := int(src.get("shadow_cascades", preset_gfx["shadow_cascades"]))
	if not SHADOW_CASCADE_OPTIONS.has(shadow_c):
		shadow_c = int(preset_gfx["shadow_cascades"])

	var shadow_d := clampi(int(src.get("shadow_distance", preset_gfx["shadow_distance"])), 35, 80)
	shadow_d = int(round(float(shadow_d) / 5.0)) * 5

	var ssao_m := String(src.get("ssao_mode", preset_gfx["ssao_mode"]))
	if not SSAO_MODES.has(ssao_m):
		ssao_m = String(preset_gfx["ssao_mode"])

	var fps := int(src.get("fps_limit", def["fps_limit"]))
	if not FPS_OPTIONS.has(fps):
		fps = 60

	data = {
		"display_mode": mode,
		"resolution_w": rw,
		"resolution_h": rh,
		"quality": qual,
		"render_scale": render_scale,
		"msaa_3d": msaa_val,
		"shadow_quality": shadow_q,
		"shadow_cascades": shadow_c,
		"shadow_distance": shadow_d,
		"ssao_mode": ssao_m,
		"fps_limit": fps,
		"vsync": bool(src.get("vsync", def["vsync"])),
		"master_volume": clampi(int(src.get("master_volume", def["master_volume"])), 0, 100),
		"music_volume": clampi(int(src.get("music_volume", def["music_volume"])), 0, 100),
		"ambient_volume": clampi(int(src.get("ambient_volume", def["ambient_volume"])), 0, 100),
		"sfx_volume": clampi(int(src.get("sfx_volume", def["sfx_volume"])), 0, 100),
		"camera_rotate_sensitivity": clampi(int(src.get("camera_rotate_sensitivity", def["camera_rotate_sensitivity"])), 50, 200),
		"camera_zoom_sensitivity": clampi(int(src.get("camera_zoom_sensitivity", def["camera_zoom_sensitivity"])), 50, 200),
		"invert_y": bool(src.get("invert_y", def["invert_y"])),
	}


func restore_defaults() -> void:
	data = make_defaults()


func load_from_disk() -> bool:
	if not FileAccess.file_exists(settings_path):
		data = make_defaults()
		return false
	var f := FileAccess.open(settings_path, FileAccess.READ)
	if f == null:
		data = make_defaults()
		return false
	var txt := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Dictionary:
		load_from_dict(parsed as Dictionary)
		return true
	data = make_defaults()
	return false


func save_to_disk() -> Dictionary:
	var abs_path := ProjectSettings.globalize_path(settings_path)
	var parent_dir := abs_path.get_base_dir()
	if not DirAccess.dir_exists_absolute(parent_dir):
		DirAccess.make_dir_recursive_absolute(parent_dir)

	var tmp_path := settings_path + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "reason": "无法写入设置文件"}
	f.store_string(JSON.stringify(data, "\t"))
	f.flush()
	f.close()

	var abs_tmp := ProjectSettings.globalize_path(tmp_path)
	if FileAccess.file_exists(settings_path):
		DirAccess.remove_absolute(abs_path)
	var err := DirAccess.rename_absolute(abs_tmp, abs_path)
	if err != OK:
		return {"ok": false, "reason": "替换设置文件失败，错误码=%d" % err}
	return {"ok": true, "reason": ""}


static func display_changed(a: Dictionary, b: Dictionary) -> bool:
	return (
		String(a.get("display_mode", "")) != String(b.get("display_mode", ""))
		or int(a.get("resolution_w", 0)) != int(b.get("resolution_w", 0))
		or int(a.get("resolution_h", 0)) != int(b.get("resolution_h", 0))
	)


func apply_to_engine(root_viewport: Viewport, camera_rig: CameraRig = null, apply_window: bool = true, sun_light: DirectionalLight3D = null, world_env: WorldEnvironment = null) -> void:
	# 1. 帧率上限与垂直同步
	Engine.max_fps = int(data.get("fps_limit", 60))
	var is_headless := DisplayServer.get_name() == "headless"
	if not is_headless:
		var vsync_on := bool(data.get("vsync", true))
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if vsync_on else DisplayServer.VSYNC_DISABLED
		)

	# 2. 显示模式与分辨率（非无头环境生效）
	if apply_window and not is_headless:
		var mode := String(data.get("display_mode", "windowed"))
		var rw := int(data.get("resolution_w", 1920))
		var rh := int(data.get("resolution_h", 1080))
		var screen_idx := DisplayServer.window_get_current_screen()
		var screen_pos := DisplayServer.screen_get_position(screen_idx)
		var screen_sz := DisplayServer.screen_get_size(screen_idx)
		match mode:
			"fullscreen":
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
			"borderless":
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
				DisplayServer.window_set_size(screen_sz)
				DisplayServer.window_set_position(screen_pos)
			_:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
				var target_sz := Vector2i(mini(rw, screen_sz.x), mini(rh, screen_sz.y))
				DisplayServer.window_set_size(target_sz)
				var centered := screen_pos + (screen_sz - target_sz) / 2
				DisplayServer.window_set_position(centered)

	# 3. 精细画质参数（3D 缩放、MSAA、软阴影与图集、级联数、阴影距离、SSAO）
	if root_viewport != null:
		var msaa_val := int(data.get("msaa_3d", 1))
		match msaa_val:
			0:
				root_viewport.msaa_3d = Viewport.MSAA_DISABLED
			1:
				root_viewport.msaa_3d = Viewport.MSAA_2X
			2:
				root_viewport.msaa_3d = Viewport.MSAA_4X
			3:
				root_viewport.msaa_3d = Viewport.MSAA_8X
			_:
				root_viewport.msaa_3d = Viewport.MSAA_2X

		var rs_pct := clampi(int(data.get("render_scale", 100)), 75, 125)
		root_viewport.scaling_3d_scale = float(rs_pct) / 100.0

		var shadow_q := String(data.get("shadow_quality", "medium"))
		match shadow_q:
			"low":
				RenderingServer.directional_shadow_atlas_set_size(1024, true)
				RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
			"high":
				RenderingServer.directional_shadow_atlas_set_size(2048, true)
				RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
			"ultra":
				RenderingServer.directional_shadow_atlas_set_size(4096, true)
				RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
			_:
				RenderingServer.directional_shadow_atlas_set_size(2048, true)
				RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)

		# 自动回退定位场景中的 Sun 与 WorldEnvironment（兼容旧调用方）
		var cur_scene: Node = root_viewport.get_tree().current_scene if root_viewport.get_tree() != null else null
		if sun_light == null and cur_scene != null:
			sun_light = cur_scene.get_node_or_null("Sun") as DirectionalLight3D
		if world_env == null and cur_scene != null:
			world_env = cur_scene.get_node_or_null("WorldEnvironment") as WorldEnvironment

		if sun_light != null:
			var cascades := int(data.get("shadow_cascades", 2))
			sun_light.directional_shadow_mode = (
				DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if cascades >= 4 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			)
			sun_light.directional_shadow_max_distance = float(clampi(int(data.get("shadow_distance", 55)), 35, 80))

		if world_env != null and world_env.environment != null:
			var ssao_m := String(data.get("ssao_mode", "half"))
			match ssao_m:
				"off":
					world_env.environment.ssao_enabled = false
				"full":
					world_env.environment.ssao_enabled = true
					RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM, false, 0.5, 2, 50.0, 300.0)
				_:
					world_env.environment.ssao_enabled = true
					RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_LOW, true, 0.5, 2, 50.0, 300.0)

	# 4. 声音总线（Master 真实生效；其余总线同步接入 Music / Ambience / SFX / UI）
	_apply_bus_volume("Master", int(data.get("master_volume", 100)))
	if has_audio_assets():
		if has_audio_bus("Music"):
			_apply_bus_volume("Music", int(data.get("music_volume", 70)))
		if has_audio_bus("Ambience"):
			_apply_bus_volume("Ambience", int(data.get("ambient_volume", 85)))
		elif has_audio_bus("Ambient"):
			_apply_bus_volume("Ambient", int(data.get("ambient_volume", 85)))
		if has_audio_bus("SFX"):
			_apply_bus_volume("SFX", int(data.get("sfx_volume", 85)))
		if has_audio_bus("UI"):
			_apply_bus_volume("UI", int(data.get("sfx_volume", 85)))

	# 5. 操作参数（接入第三人称镜头控制器）
	if camera_rig != null:
		camera_rig.apply_control_settings(
			int(data.get("camera_rotate_sensitivity", 100)),
			int(data.get("camera_zoom_sensitivity", 100)),
			bool(data.get("invert_y", false))
		)


const BUS_BASE_DB: Dictionary = {
	"Master": 0.0,
	"Music": -6.0,
	"Ambience": -14.0,
	"Ambient": -14.0,
	"SFX": -12.0,
	"UI": -12.0,
}


static func _apply_bus_volume(bus_name: String, pct: int) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	var clamped := clampi(pct, 0, 100)
	AudioServer.set_bus_mute(idx, clamped <= 0)
	if clamped > 0:
		var base_db := float(BUS_BASE_DB.get(bus_name, 0.0))
		AudioServer.set_bus_volume_db(idx, base_db + linear_to_db(float(clamped) / 100.0))
	else:
		AudioServer.set_bus_volume_db(idx, -80.0)
