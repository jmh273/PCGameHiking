class_name WeatherView
extends Node3D
## 以霧、粒子與光線呈現天氣和天色。只讀規則的結果,不影響規則。

## 霧的起點與終點(公尺)。
const FOG := {
	Weather.Kind.CLEAR: Vector2(300, 6500), Weather.Kind.FOG: Vector2(4, 110),
	Weather.Kind.RAIN: Vector2(20, 1100), Weather.Kind.GALE: Vector2(80, 3200),
}
const SPEED := 0.6
const DAY_SKY := Color(0.13, 0.29, 0.58)
const DAY_HAZE := Color(0.62, 0.73, 0.83)
const GREY := Color(0.66, 0.70, 0.72)
const LOW_SUN := Color(1.0, 0.55, 0.28)
const HIGH_SUN := Color(1.0, 0.95, 0.88)
const NIGHT_SKY := Color(0.02, 0.03, 0.07)
const NIGHT_HAZE := Color(0.07, 0.095, 0.16)

var environment: Environment
var sun: DirectionalLight3D
var lamp: SpotLight3D
## 濕地面用的地表材質。
var ground: ShaderMaterial
## 在隧道裡:沒有雨和風,有頭燈就點亮。
var covered := false

var _fog := FOG[Weather.Kind.CLEAR] as Vector2
var _cloud := 0.0
var _wet := 0.0
var _wind := 0.0
var _drift := 0.0
var _rain: CPUParticles3D
var _gale: CPUParticles3D


func _ready() -> void:
	_rain = _particles(Vector3(0.012, 0.55, 0.012), Vector3(0.1, -1, 0), 24.0, 900)
	_gale = _particles(Vector3(0.8, 0.012, 0.012), Vector3(1, -0.05, 0.2), 26.0, 160)


func show_weather(kind: int, clock: float, focus: Vector3, has_lamp: bool, delta: float) -> void:
	var blend := 1.0 if delta <= 0.0 else 1.0 - exp(-delta * SPEED)
	_fog = _fog.lerp(FOG[kind], blend)
	_cloud = lerpf(_cloud, 0.0 if kind == Weather.Kind.CLEAR else 1.0, blend)
	_wet = lerpf(_wet, 1.0 if kind == Weather.Kind.RAIN else 0.0, blend)
	_wind = lerpf(_wind, 1.0 if kind == Weather.Kind.GALE else 0.12, blend)
	_drift += delta * (0.002 + _wind * 0.008)
	RenderingServer.global_shader_parameter_set("wind_force", _wind)
	ground.set_shader_parameter("wetness", _wet)
	var hour := fmod(clock / 60.0, 24.0)
	var light := smoothstep(4.5, 6.5, hour) * (1.0 - smoothstep(17.0, 19.0, hour))
	# 太陽由東(+x)經南(+z)到西;高度最低留 4 度,影子才不會拉到無限長。
	var day := clampf((hour - 5.0) / 13.5, 0.0, 1.0)
	var elevation := maxf(sin(day * PI) * 62.0, 4.0)
	sun.rotation_degrees = Vector3(-elevation, lerpf(100.0, -100.0, day), 0)
	var low := 1.0 - smoothstep(8.0, 30.0, elevation)
	var warm := HIGH_SUN.lerp(LOW_SUN, low)
	var haze := NIGHT_HAZE.lerp(DAY_HAZE.lerp(LOW_SUN, low * 0.35).lerp(GREY, _cloud), light)
	environment.fog_depth_begin = _fog.x
	environment.fog_depth_end = _fog.y
	environment.fog_light_color = haze
	environment.ambient_light_color = haze.lerp(Color(0.5, 0.6, 0.9), 0.3 * (1.0 - light))
	environment.ambient_light_energy = lerpf(4.0, lerpf(0.85, 1.35, _cloud), light)
	var sky := environment.sky.sky_material as ShaderMaterial
	sky.set_shader_parameter("top_color", NIGHT_SKY.lerp(DAY_SKY.lerp(GREY, _cloud), light))
	sky.set_shader_parameter("haze_color", haze)
	sky.set_shader_parameter("sun_color", warm)
	sky.set_shader_parameter("cloud", lerpf(0.35, 1.0, _cloud))
	sky.set_shader_parameter("light", light)
	sky.set_shader_parameter("drift", _drift)
	sun.light_color = warm
	sun.light_energy = 2.2 * light * lerpf(1.0, 0.18, _cloud)
	sun.visible = light > 0.01
	lamp.visible = has_lamp and (light < 0.35 or covered)
	_rain.emitting = kind == Weather.Kind.RAIN and not covered
	_gale.emitting = kind == Weather.Kind.GALE and not covered
	_rain.global_position = focus + Vector3.UP * 7.0
	_gale.global_position = focus + Vector3(-9, 2, 0)


func _particles(size: Vector3, direction: Vector3, speed: float, amount: int) -> CPUParticles3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.85, 0.90, 0.95, 0.32)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# 太靠近鏡頭的粒子淡出,否則會變成粗柱子。
	material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	material.distance_fade_min_distance = 2.0
	material.distance_fade_max_distance = 4.5
	mesh.material = material
	var particles := CPUParticles3D.new()
	particles.mesh = mesh
	particles.amount = amount
	particles.lifetime = 0.7
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	particles.emission_box_extents = Vector3(9, 2, 9)
	particles.direction = direction
	particles.spread = 2.0
	particles.gravity = Vector3.ZERO
	particles.initial_velocity_min = speed * 0.8
	particles.initial_velocity_max = speed
	particles.emitting = false
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(particles)
	return particles
