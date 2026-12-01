extends Node3D
## Sky, sun, moon, fog, GI and post-processing driven by Game.time_of_day and Game.weather.

var env: Environment
var world_env: WorldEnvironment
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var sky_mat: ShaderMaterial
var cam_attr: CameraAttributesPractical

var sun_dir := Vector3(0, 0.5, 0.8)
var day := 1.0            # 0 night .. 1 day
var sunset := 0.0
var overcast := 0.0       # smoothed weather greyness
var mist := 0.0
var rain := 0.0
var _target_overcast := 0.0
var _target_mist := 0.0
var _target_rain := 0.0


func _ready() -> void:
	_make_sky()
	_make_lights()
	Game.weather_changed.connect(_on_weather)
	_on_weather(Game.weather)
	overcast = _target_overcast
	mist = _target_mist
	rain = _target_rain
	_update(0.0)


func _noise_tex(size: int, freq: float, octaves: int, ntype: FastNoiseLite.NoiseType, seed_: int) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = ntype
	n.frequency = freq
	n.fractal_octaves = octaves
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.seed = seed_
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.noise = n
	t.generate_mipmaps = true
	return t


func _make_sky() -> void:
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	sky_mat.set_shader_parameter("cloud_noise", _noise_tex(512, 0.006, 6, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 11))
	sky_mat.set_shader_parameter("cloud_detail", _noise_tex(256, 0.02, 4, FastNoiseLite.TYPE_PERLIN, 12))
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_REALTIME

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.82
	env.tonemap_white = 6.0

	env.ssao_enabled = true
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.4
	env.ssao_power = 1.6
	env.ssao_detail = 0.6
	env.ssao_light_affect = 0.15
	env.ssil_enabled = true
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.9
	env.ssr_enabled = true
	env.ssr_max_steps = 96
	env.ssr_fade_in = 0.1
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.3

	env.sdfgi_enabled = true
	env.sdfgi_use_occlusion = true
	env.sdfgi_read_sky_light = true
	env.sdfgi_cascades = 6
	env.sdfgi_min_cell_size = 0.25
	env.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_75_PERCENT
	env.sdfgi_energy = 1.15
	env.sdfgi_bounce_feedback = 0.5
	env.sdfgi_normal_bias = 1.1
	env.sdfgi_probe_bias = 1.1

	env.glow_enabled = true
	env.glow_normalized = false
	env.glow_intensity = 0.55
	env.glow_strength = 1.0
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 0.6)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, 0.8)
	env.set_glow_level(4, 0.6)
	env.set_glow_level(5, 0.4)

	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.0011
	env.fog_aerial_perspective = 0.35
	env.fog_sky_affect = 0.25
	env.fog_height_density = 0.0

	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.006
	env.volumetric_fog_albedo = Color(0.78, 0.8, 0.82)
	env.volumetric_fog_anisotropy = 0.78
	env.volumetric_fog_length = 180.0
	env.volumetric_fog_detail_spread = 2.0
	env.volumetric_fog_gi_inject = 0.35
	env.volumetric_fog_ambient_inject = 0.05
	env.volumetric_fog_sky_affect = 0.15
	env.volumetric_fog_temporal_reprojection_enabled = true
	env.volumetric_fog_temporal_reprojection_amount = 0.92

	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.08

	cam_attr = CameraAttributesPractical.new()
	cam_attr.auto_exposure_enabled = true
	cam_attr.auto_exposure_scale = 0.25
	cam_attr.auto_exposure_speed = 0.6
	cam_attr.auto_exposure_min_sensitivity = 40.0
	cam_attr.auto_exposure_max_sensitivity = 900.0

	world_env = WorldEnvironment.new()
	world_env.environment = env
	world_env.camera_attributes = cam_attr
	add_child(world_env)


func _make_lights() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 190.0
	sun.directional_shadow_split_1 = 0.05
	sun.directional_shadow_split_2 = 0.16
	sun.directional_shadow_split_3 = 0.42
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.85
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.2
	sun.light_angular_distance = 0.6
	sun.light_volumetric_fog_energy = 1.6
	add_child(sun)
	moon = DirectionalLight3D.new()
	moon.name = "Moon"
	moon.shadow_enabled = true
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	moon.directional_shadow_max_distance = 120.0
	moon.light_color = Color(0.62, 0.72, 1.0)
	moon.light_energy = 0.0
	moon.light_volumetric_fog_energy = 2.0
	moon.shadow_blur = 2.0
	add_child(moon)


func _on_weather(w: String) -> void:
	_target_overcast = {"clear": 0.0, "mist": 0.45, "rain": 0.9}.get(w, 0.0)
	_target_mist = {"clear": 0.0, "mist": 1.0, "rain": 0.35}.get(w, 0.0)
	_target_rain = 1.0 if w == "rain" else 0.0


func _process(delta: float) -> void:
	_update(delta)


func _sun_direction(t: float) -> Vector3:
	# sunrise 06:00 in the east (+X), noon to the south (+Z), sunset 19:00 in the west
	var a := (t - 6.0) / 13.0 * PI
	var el := sin(a) * deg_to_rad(58.0)
	if t < 6.0 or t > 19.0:
		var nt := t - 19.0 if t > 19.0 else t + 5.0          # 0..11 hours of night
		el = -sin(nt / 11.0 * PI) * deg_to_rad(40.0) - 0.02
	return Vector3(cos(a) * cos(el), sin(el), sin(a) * cos(el)).normalized()


func _update(delta: float) -> void:
	var k := 1.0 - exp(-delta * 0.35)
	overcast = lerpf(overcast, _target_overcast, k)
	mist = lerpf(mist, _target_mist, k)
	rain = lerpf(rain, _target_rain, k)
	var t := Game.time_of_day
	sun_dir = _sun_direction(t)
	var el_deg := rad_to_deg(asin(clampf(sun_dir.y, -1.0, 1.0)))
	day = smoothstep(-7.0, 6.0, el_deg)
	sunset = (1.0 - smoothstep(4.0, 24.0, el_deg)) * smoothstep(-9.0, 1.0, el_deg)
	var moon_dir := Vector3(-sun_dir.x * 0.8, maxf(-sun_dir.y, 0.05) * 0.9 + 0.1, -sun_dir.z * 0.6 + 0.3).normalized()

	# sun light colour/energy from elevation, dimmed by clouds
	var warm := Color(1.0, 0.5, 0.26).lerp(Color(1.0, 0.8, 0.6), smoothstep(2.0, 26.0, el_deg))
	var sun_col := warm.lerp(Color(1.0, 0.96, 0.91), smoothstep(26.0, 50.0, el_deg))
	var sun_e := smoothstep(-2.5, 6.0, el_deg) * lerpf(1.25, 3.0, smoothstep(8.0, 50.0, el_deg)) * (1.0 - overcast * 0.78)
	sun.light_color = sun_col
	sun.light_energy = sun_e
	sun.visible = sun_e > 0.01
	if sun_dir.y > -0.2:
		sun.basis = Basis.looking_at(-sun_dir, Vector3.UP if absf(sun_dir.y) < 0.98 else Vector3.FORWARD)
	moon.basis = Basis.looking_at(-moon_dir, Vector3.UP)
	moon.light_energy = (1.0 - day) * 0.32 * (1.0 - overcast * 0.7)
	moon.visible = moon.light_energy > 0.01

	sky_mat.set_shader_parameter("sun_dir", sun_dir)
	sky_mat.set_shader_parameter("moon_dir", moon_dir)
	sky_mat.set_shader_parameter("sun_color", Vector3(sun_col.r, sun_col.g, sun_col.b))
	sky_mat.set_shader_parameter("sun_energy", clampf(sun_e / 2.5, 0.0, 1.2))
	sky_mat.set_shader_parameter("day", day)
	sky_mat.set_shader_parameter("sunset", sunset)
	sky_mat.set_shader_parameter("overcast", overcast)
	sky_mat.set_shader_parameter("cloud_cover", 0.5 + mist * 0.15)

	# ambient and fog follow the sky
	var hor_day := Color(0.62, 0.74, 0.88).lerp(Color(0.95, 0.62, 0.42), sunset * 0.8)
	var hor := Color(0.035, 0.05, 0.085).lerp(hor_day, day).lerp(Color(0.46, 0.49, 0.53) * lerpf(0.12, 1.0, day), overcast * 0.7)
	env.ambient_light_energy = lerpf(0.5, 0.82, day)
	env.fog_light_color = hor
	var indoor := 0.0
	if Game.world and Game.world.has_node("Props"):
		indoor = Game.world.get_node("Props").indoor_amount
	env.fog_density = (lerpf(0.0003, 0.0026, mist) + overcast * 0.0007) * (1.0 - indoor)
	env.volumetric_fog_density = (lerpf(0.0005, 0.018, mist) + rain * 0.005 + sunset * 0.002 + (1.0 - day) * 0.0025) * (1.0 - indoor)
	env.tonemap_exposure = lerpf(0.82, 0.68, overcast)
	env.volumetric_fog_albedo = Color(0.78, 0.8, 0.82).lerp(Color(0.55, 0.6, 0.72), 1.0 - day)
	env.volumetric_fog_ambient_inject = lerpf(0.25, 0.03, day)
	env.adjustment_saturation = lerpf(1.08, 0.88, overcast)
	env.glow_intensity = lerpf(0.75, 0.55, day)
	cam_attr.auto_exposure_max_sensitivity = lerpf(2400.0, 900.0, day)
