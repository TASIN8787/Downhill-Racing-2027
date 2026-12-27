class_name WeatherPreset
extends Resource

## Data-driven weather preset definition for Downhill Racing 2027.
## Drives volumetric clouds, lighting, volumetric fog, valley FogVolumes, GPU rain/snow particles,
## wet mud darkening/gloss, road puddle accumulation, and dynamic snow cover.

@export var id: String = "clear"
@export var display_name: String = "Clear Alpine"

@export_range(0.0, 1.0) var cloud_coverage: float = 0.36
@export_range(0.0, 1.5) var cloud_density: float = 0.62
@export var wind_vec: Vector3 = Vector3(5.0, 0.0, 2.0)

@export_range(0.0, 1.0) var wetness: float = 0.0
@export_range(0.0, 1.0) var puddle_level: float = 0.0
@export_range(0.0, 1.0) var rain_intensity: float = 0.0
@export_range(0.0, 1.0) var snow_cover: float = 0.0
@export_range(0.0, 1.0) var snowfall_rate: float = 0.0

@export var sun_energy: float = 1.45
@export var sun_color: Color = Color(1.0, 0.96, 0.89)
@export var sun_pitch_deg: float = -36.0
@export var sun_yaw_deg: float = -48.0

@export var fog_enabled: bool = true
@export var fog_color: Color = Color(0.68, 0.78, 0.90)
@export var fog_density: float = 0.00028

@export var vol_fog_enabled: bool = true
@export var vol_fog_density: float = 0.0012
@export var vol_fog_albedo: Color = Color(0.84, 0.89, 0.95)
@export var valley_cloud_density: float = 0.14
@export var exposure: float = 1.02

static func make_preset(
	p_id: String,
	p_name: String,
	p_cloud_cov: float,
	p_cloud_den: float,
	p_wind: Vector3,
	p_wet: float,
	p_puddle: float,
	p_rain: float,
	p_snow_cov: float,
	p_snow_rate: float,
	p_sun_e: float,
	p_sun_c: Color,
	p_sun_pitch: float,
	p_sun_yaw: float,
	p_fog_c: Color,
	p_fog_d: float,
	p_vfog_d: float,
	p_vfog_a: Color,
	p_valley_d: float,
	p_exp: float = 1.02
) -> WeatherPreset:
	var p := WeatherPreset.new()
	p.id = p_id
	p.display_name = p_name
	p.cloud_coverage = p_cloud_cov
	p.cloud_density = p_cloud_den
	p.wind_vec = p_wind
	p.wetness = p_wet
	p.puddle_level = p_puddle
	p.rain_intensity = p_rain
	p.snow_cover = p_snow_cov
	p.snowfall_rate = p_snow_rate
	p.sun_energy = p_sun_e
	p.sun_color = p_sun_c
	p.sun_pitch_deg = p_sun_pitch
	p.sun_yaw_deg = p_sun_yaw
	p.fog_color = p_fog_c
	p.fog_density = p_fog_d
	p.vol_fog_density = p_vfog_d
	p.vol_fog_albedo = p_vfog_a
	p.valley_cloud_density = p_valley_d
	p.exposure = p_exp
	return p
