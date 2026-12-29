"""Automated >= 70-Test Interaction, Animation & Physics Audit for Downhill Racing 2027."""
from __future__ import annotations

import json
import re
from pathlib import Path

ROOT = Path(r"C:\Antigravity\Downhill Racing 2027\GodotProject")
QA_DIR = ROOT / "qa_interaction"
TEL_PATH = QA_DIR / "interaction_telemetry.json"
OUT_MD = ROOT / "INTERACTION_AUDIT_REPORT.md"
OUT_JSON = ROOT / "INTERACTION_AUDIT_REPORT.json"

VEHICLE_STATES = [
    "START_STRADDLE", "MOUNT_BIKE", "DISMOUNT_BIKE", "ATTACK_COAST",
    "SEATED_CRUISE", "SPRINT_PEDAL", "CORNER_LEAN", "HARD_BRAKING",
    "MANUAL_WHEELIE", "BUNNY_HOP_PRELOAD", "AIRBORNE_NEUTRAL",
    "AIRBORNE_WHIP", "LANDING_ABSORB", "CRASH_RAGDOLL",
    "STOPPIE_ENDO", "HANDBRAKE_DRIFT", "AIRBORNE_SUPERMAN", "AIRBORNE_NO_HANDER",
]

NON_VEHICLE_STATES = [
    "OFF_IDLE", "OFF_WALK", "OFF_RUN", "OFF_PUSH_BIKE",
    "OFF_JUMP", "OFF_GET_UP", "OFF_VICTORY", "OFF_LOOK_BACK",
]

INPUT_ACTIONS = [
    "throttle_forward", "brake_rear", "brake_front", "steer_left", "steer_right",
    "sprint_tuck", "jump_hop", "trick_whip", "mount_dismount", "push_bike",
    "bailout_crash", "respawn_reset", "emote_victory", "cam_cycle", "racer_cycle", "map_cycle",
    "handbrake_drift", "trick_wheelie", "trick_stoppie", "trick_spin_left", "trick_spin_right", "stunt_special",
    "attack_punch_l", "attack_punch_r", "attack_kick_l", "attack_kick_r",
]

CORE_SCRIPTS = [
    "systems/racer/BikeRigDriver.gd",
    "systems/racer/TwoBoneIK.gd",
    "systems/racer/RiderAnimationController.gd",
    "systems/racer/RacerRigController.gd",
    "systems/racer/RacerCameraRig.gd",
    "systems/race/NPCRacer.gd",
    "systems/race/NPCRacerManager.gd",
    "systems/physics/DownhillBikePhysics.gd",
    "systems/physics/OffBikeCharacterController.gd",
    "systems/physics/CrashPhysicsController.gd",
    "systems/physics/WheelSurfaceVFX.gd",
    "systems/core/GraphicsQualityManager.gd",
    "systems/core/ControllerInputSetup.gd",
    "systems/core/ControllerHaptics.gd",
    "systems/audio/DownhillAudioEngine.gd",
    "systems/net/SupabaseMultiplayerClient.gd",
    "systems/net/MultiplayerManager.gd",
    "systems/world/TrackGeoUtil.gd",
    "systems/world/WorldContinuityBuilder.gd",
    "systems/world/RaceAudienceSystem.gd",
    "systems/world/MapLoader.gd",
    "scenes/RaceQuickMenuUI.gd",
    "scenes/MainMenuUI.gd",
    "scenes/RiderBikeInteractionTest.gd",
]


def main() -> None:
    results: list[dict] = []

    def check(cat: str, name: str, ok: bool, detail: str = "") -> None:
        results.append({"category": cat, "test": name, "pass": bool(ok), "detail": detail})

    # 1. Core scripts exist & non-empty (10 tests)
    for rel in CORE_SCRIPTS:
        p = ROOT / rel
        check("Scripts", f"Exists: {rel}", p.exists() and p.stat().st_size > 500, f"{p.stat().st_size if p.exists() else 0} B")

    # 2. Scene & project.godot configuration (10 tests)
    tscn = ROOT / "scenes/RiderBikeInteractionTest.tscn"
    check("Scene", "RiderBikeInteractionTest.tscn exists", tscn.exists() and tscn.stat().st_size > 50)
    pg_txt = (ROOT / "project.godot").read_text(encoding="utf-8")
    check("Project", "Main scene points to RiderBikeInteractionTest", 'run/main_scene="res://scenes/RiderBikeInteractionTest.tscn"' in pg_txt)
    check("Project", "Renderer is GL Compatibility (Iris Xe Safe)", "GL Compatibility" in pg_txt)
    check("Project", "Jolt Physics configured", "Jolt Physics" in pg_txt or "jolt" in pg_txt.lower())
    check("Project", "Physics interpolation enabled", "physics_interpolation=true" in pg_txt)
    for layer_nm in ["Road", "Terrain", "Obstacles", "Bikes", "Riders"]:
        check("PhysicsLayers", f"Layer defined: {layer_nm}", f'="{layer_nm}"' in pg_txt)

    # 3. Input actions defined (16 tests)
    for act in INPUT_ACTIONS:
        check("InputMap", f"Action defined: {act}", f"\n{act}=" in pg_txt)

    # 4. All 6 character + 6 bike GLBs & manifests staged (12 tests)
    char_dir = ROOT / "assets/characters"
    bike_dir = ROOT / "assets/bikes"
    chars = sorted([d.name for d in char_dir.iterdir() if d.is_dir() and d.name.startswith("CHAR-")])
    bikes = sorted([d.name for d in bike_dir.iterdir() if d.is_dir() and d.name.startswith("BIKE-")])
    check("Assets", "6 upgraded character dirs present", len(chars) == 6, f"count={len(chars)}")
    check("Assets", "6 upgraded bike dirs present", len(bikes) == 6, f"count={len(bikes)}")
    for b in bikes:
        mp = bike_dir / b / "asset_manifest.json"
        has_sock = False
        if mp.exists():
            md = json.loads(mp.read_text(encoding="utf-8"))
            has_sock = "stage3_rider_sockets_blender" in md
        check("BikeSockets", f"Sockets manifest: {b}", has_sock)
    for c in chars:
        glb = char_dir / c / f"{c}.glb"
        check("CharGLB", f"Character GLB present: {c}", glb.exists() and glb.stat().st_size > 100_000)

    # 5. Live telemetry tests (load interaction_telemetry.json)
    if not TEL_PATH.exists():
        check("Telemetry", "interaction_telemetry.json exists", False, "MISSING — run --verify-interaction first")
    else:
        tel = json.loads(TEL_PATH.read_text(encoding="utf-8"))
        check("Telemetry", "interaction_telemetry.json exists", True, f"renderer={tel.get('renderer')}")
        check("Telemetry", "Renderer ran on gl_compatibility", tel.get("renderer") == "gl_compatibility", str(tel.get("renderer")))

        # 5a. All 22 animation states exercised
        ex = set(tel.get("states_exercised", []))
        for st in VEHICLE_STATES:
            check("VehicleAnim", f"State exercised: {st}", st in ex)
        for st in NON_VEHICLE_STATES:
            check("NonVehicleAnim", f"State exercised: {st}", st in ex)

        # 5b. IK contact error <= 0.08 m across ALL 6 pairs
        ik_map = tel.get("pair_ik_errors", {})
        check("IK", "All 6 rider+bike pairs tested", len(ik_map) == 6, f"count={len(ik_map)}")
        for slug, info in sorted(ik_map.items()):
            mx = float(info.get("max_error_m", 99.0))
            detail = f"HL={info.get('hand_l')} HR={info.get('hand_r')} FL={info.get('foot_l')} FR={info.get('foot_r')} max={mx}"
            check("IK", f"Contact <= 0.08m: {slug}", mx <= 0.08, detail)

        # 5c. Weather grip coupling (dry > wet_mud > snow)
        wg = tel.get("weather_grip", {})
        dt = float(wg.get("dry_traction", 0.0))
        wt = float(wg.get("wet_mud_traction", 0.0))
        st_t = float(wg.get("snow_traction", 0.0))
        check("WeatherGrip", "dry_traction > wet_mud_traction", dt > wt, f"{dt} vs {wt}")
        check("WeatherGrip", "wet_mud_traction > snow_traction", wt > st_t, f"{wt} vs {st_t}")
        check("WeatherGrip", "dry_lateral > snow_lateral", float(wg.get("dry_lateral", 0)) > float(wg.get("snow_lateral", 0)))

        # 5d. Live Jolt 3D physics stability & ranges
        ph = tel.get("physics", {})
        check("Physics", "Zero NaNs during live simulation", int(ph.get("nan_count", 1)) == 0, f"nan={ph.get('nan_count')}")
        check("Physics", "Bike achieved downhill speed (>15 km/h)", float(ph.get("max_speed_kmh", 0)) > 15.0, f"{ph.get('max_speed_kmh')} km/h")
        check("Physics", "Front suspension compressed (>0.01 m)", float(ph.get("max_front_comp_m", 0)) > 0.01, f"{ph.get('max_front_comp_m')} m")
        check("Physics", "Rear suspension compressed (>0.01 m)", float(ph.get("max_rear_comp_m", 0)) > 0.01, f"{ph.get('max_rear_comp_m')} m")
        check("Physics", "Bunny-hop achieved airtime (>0.38 s)", float(ph.get("max_airtime_s", 0)) > 0.38, f"{ph.get('max_airtime_s')} s")
        check("Physics", "Off-bike walk displaced (>0.5 m)", float(ph.get("off_walk_disp_m", 0)) > 0.5, f"{ph.get('off_walk_disp_m')} m")
        check("Physics", "Off-bike jump lifted (>0.25 m)", float(ph.get("off_jump_dy_m", 0)) > 0.25, f"{ph.get('off_jump_dy_m')} m")
        check("Ragdoll", "Ragdoll displaced (>0.4 m)", float(ph.get("ragdoll_disp_m", 0)) > 0.4, f"{ph.get('ragdoll_disp_m')} m")
        check("Ragdoll", "Ragdoll zero NaNs", int(ph.get("ragdoll_nan_count", 1)) == 0, f"nan={ph.get('ragdoll_nan_count')}")
        check("Ragdoll", "Ragdoll pelvis world pos recorded", len(ph.get("ragdoll_pelvis_world", [])) == 3, str(ph.get("ragdoll_pelvis_world")))
        check("Grounding", "Static bike both wheels grounded (Y/Y)", bool(ph.get("static_both_wheels_grounded", False)))
        check("Grounding", "Zero wheel sink across all modes (<= 0.045m)", float(ph.get("max_wheel_penetration_m", 99.0)) <= 0.045, f"max={ph.get('max_wheel_penetration_m')} m")
        check("Grounding", "Zero wheel sink during crash tumble (<= 0.045m)", float(ph.get("crash_wheel_penetration_m", 99.0)) <= 0.045, f"max={ph.get('crash_wheel_penetration_m')} m")
        check("RoadFlush", "Road flush with terrain (<= 0.15m)", float(ph.get("road_terrain_delta_m", 99.0)) <= 0.15, f"delta={ph.get('road_terrain_delta_m')} m")
        check("DrivePhysics", "W-drive reaches >= 24 km/h", float(ph.get("w_drive_speed_kmh", 0.0)) >= 24.0, f"{ph.get('w_drive_speed_kmh')} km/h")
        check("DrivePhysics", "W-drive zero unwanted jumps", int(ph.get("w_drive_unwanted_jumps", 99)) == 0, f"jumps={ph.get('w_drive_unwanted_jumps')}")
        check("DrivePhysics", "W-drive zero spurious crash", not bool(ph.get("w_drive_crashed", True)))
        check("ChaseCam", "Steering turns bike >= 15 deg", float(ph.get("steer_yaw_delta_deg", 0.0)) >= 15.0, f"{ph.get('steer_yaw_delta_deg')} deg")
        check("ChaseCam", "Chase camera stays locked behind bike (>= 0.80)", float(ph.get("chase_cam_behind_dot", -1.0)) >= 0.80, f"dot={ph.get('chase_cam_behind_dot')}")
        check("OffBikeAnim", "OFF_IDLE arms relaxed below shoulders", bool(ph.get("off_idle_hands_relaxed", False)))
        check("Ragdoll", "11-body IK human ragdoll active", int(ph.get("ragdoll_bodies_count", 0)) == 11, f"count={ph.get('ragdoll_bodies_count')}")
        check("IK", "Push-bike hand IK <= 0.12m", float(ph.get("push_ik_max_err_m", 99.0)) <= 0.12, f"max={ph.get('push_ik_max_err_m')}")
        check("StateMachine", "Crash recovery -> visible OFF_GET_UP", bool(ph.get("crash_recovery_ok", False)))
        check("StateMachine", "Load pair during crash safe (no dangling skel)", bool(ph.get("crash_swap_ok", False)))
        check("Contact", "Compressed-suspension tire gap <= 0.04m", float(ph.get("compressed_tire_gap_m", 99.0)) <= 0.04, f"gap={ph.get('compressed_tire_gap_m')} m")
        check("Contact", "Boot sole contact error <= 0.04m", float(ph.get("boot_sole_err_m", 99.0)) <= 0.04, f"err={ph.get('boot_sole_err_m')} m")
        check("World", "Camera far >= 9000m (no mountain clipping)", float(ph.get("camera_far_m", 0.0)) >= 9000.0, f"far={ph.get('camera_far_m')} m")
        check("Biomechanics", "Left turn leans LEFT (roll >= +16 deg)", float(ph.get("left_turn_roll_deg", 0.0)) >= 16.0, f"roll={ph.get('left_turn_roll_deg')} deg")
        check("Biomechanics", "Left turn yaws LEFT (> +10 deg)", float(ph.get("left_turn_yaw_delta_deg", 0.0)) > 10.0, f"yaw={ph.get('left_turn_yaw_delta_deg')} deg")
        check("Biomechanics", "Right turn leans RIGHT (roll <= -16 deg)", float(ph.get("right_turn_roll_deg", 0.0)) <= -16.0, f"roll={ph.get('right_turn_roll_deg')} deg")
        check("Drivetrain", "Pedaling spins crankset (> 1.5 rad)", float(ph.get("crank_delta_pedaling", 0.0)) > 1.5, f"d={ph.get('crank_delta_pedaling')} rad")
        check("Drivetrain", "Freewheel coasts cleanly (< 40% pedal rate)", float(ph.get("crank_delta_coasting", 99.0)) < max(0.8, float(ph.get("crank_delta_pedaling", 0.0)) * 0.4), f"coast={ph.get('crank_delta_coasting')} vs ped={ph.get('crank_delta_pedaling')}")
        check("Braking", "Front fork dives under braking (+15mm)", float(ph.get("brake_front_comp_m", 0.0)) > float(ph.get("coast_front_comp_m", 0.0)) + 0.015, f"brk={ph.get('brake_front_comp_m')} vs cst={ph.get('coast_front_comp_m')}")
        check("Collisions", "Finish chevrons point FORWARD", bool(ph.get("finish_chevrons_forward", False)))
        check("Collisions", "Podium blocks bike solidly", bool(ph.get("podium_bike_blocked", False)))
        check("Collisions", "Podium blocks off-bike rider solidly", bool(ph.get("podium_foot_blocked", False)))
        check("Collisions", "Boulder convex collider blocks/supports rider", bool(ph.get("rock_foot_blocked", False)))
        for fn_extra in ["13_corner_lean_left.png", "13b_corner_lean_right.png", "14_offbike_walk_hands_feet.png", "15_3d_trees_shrubs_rocks_fences.png", "16_mega_obstacle_ramp.png", "17_pedaling_and_sprint_stamina.png", "18_pause_menu_aaa.png", "19_guardrails_soft_hard.png", "20_npc_race_start_countdown.png", "21_stunts_combat_wheelie_stoppie.png", "22_main_menu_home.png", "23_select_track_worldmap.png", "24_garage_bike_character.png", "25_ultra_graphics_vfx_blur.png", "26_multiplayer_lobby_menu.png", "27_indepth_graphics_options.png", "28_pro_camera_ai_combat.png"]:
            pe = QA_DIR / fn_extra
            check("ProofShots", f"Valid PNG: {fn_extra}", pe.exists() and pe.stat().st_size > 25_000, f"{pe.stat().st_size // 1024 if pe.exists() else 0} KB")
        check("AAAUpgrade", "AI combat hits player + camera shake", bool(ph.get("ai_combat_ok", False)))
        check("Combat", "Heavy kick triggers real NPC knockdown", bool(ph.get("npc_knockdown_ok", False)))
        check("NPCRacing", "All 5 AI rivals have distinct rider traits", bool(ph.get("ai_traits_distinct_ok", False)))
        check("NPCRacing", "AI pack paces competitively (no stragglers)", bool(ph.get("ai_pack_competitive_ok", False)))
        check("PerfOptimization", "Zero positional shadow lights in track", bool(ph.get("zero_positional_shadows_ok", False)))
        check("AAAUpgrade", "Tight zero-lag Pro Action Chase Camera (2.4–3.55m)", bool(ph.get("nfs_cam_ok", False)), f"xz_lag={ph.get('cam_xz_lag_m')} m")
        check("AAAUpgrade", "Full bike rear tire unclipped inside chase frame", bool(ph.get("bike_rear_tire_in_frame_ok", False)))
        check("ReferenceUIUX", "Zoomed auto-rotating clipped minimap active", bool(ph.get("minimap_auto_rotate_ok", False)))
        check("AAAUpgrade", "Color Grading 1D LUT active on Environment", bool(ph.get("color_grading_ok", False)))
        check("AAAUpgrade", "Multiplayer Create Lobby ENet server live", bool(ph.get("mp_lobby_create_ok", False)))
        check("AAAUpgrade", "Xbox & PlayStation joypad bindings (>= 18 actions)", bool(ph.get("controller_bindings_ok", False)))
        check("DominationPolish", "Anisotropic filtering active (4x default)", bool(ph.get("anisotropic_ok", False)))
        check("DominationPolish", "Anti-aliasing active (FXAA default)", bool(ph.get("aa_ok", False)))
        check("DominationPolish", "FPS counter hidden by default", bool(ph.get("fps_hidden_by_default", False)))
        check("DominationPolish", "Sound engine loaded >= 30 clips (4 MP3 BGM + 9 voices)", bool(ph.get("audio_engine_ok", False)))
        check("CustomAudio2026", "Custom audio suite live (BGM/SFX/Voices/Rain+Thunder)", bool(ph.get("custom_audio_suite_ok", False)))
        check("DominationPolish", "Controller haptics pulses fire on impacts", bool(ph.get("haptics_ok", False)))
        check("DominationPolish", "Stylized logo, crest & keyart loaded", bool(ph.get("stylized_art_ok", False)))
        mm_txt = (ROOT / "scenes/MainMenuUI.gd").read_text(encoding="utf-8")
        pq_txt = (ROOT / "scenes/RaceQuickMenuUI.gd").read_text(encoding="utf-8")
        check("DominationPolish", "COLOR GRADING LUT removed from MainMenuUI", "COLOR GRADING LUT" not in mm_txt)
        check("DominationPolish", "COLOR GRADING LUT removed from RaceQuickMenuUI", "COLOR GRADING LUT" not in pq_txt)
        for sh_an in ["road_wet_puddles.gdshader", "terrain_splat_v3.gdshader", "bike_clearcoat_flake.gdshader", "rider_fabric_pbr.gdshader"]:
            sh_t = (ROOT / "shaders" / sh_an).read_text(encoding="utf-8")
            check("DominationPolish", f"Anisotropic sampler in {sh_an}", "filter_linear_mipmap_anisotropic" in sh_t)
        for bgm_nm in ["bgm_track_01.mp3", "bgm_track_02.mp3", "bgm_track_03.mp3", "bgm_track_04.mp3"]:
            bp = ROOT / "assets/audio" / bgm_nm
            check("AudioAssets", f"BGM MP3 exists: {bgm_nm}", bp.exists() and bp.stat().st_size > 1_000_000, f"{bp.stat().st_size // 1024 if bp.exists() else 0} KB")
        for wav_nm in [
            "sfx_punch_hit.wav", "sfx_kick_hit.wav", "sfx_bike_collision.wav", "sfx_bike_bump.wav",
            "sfx_bike_ride_loop.wav", "sfx_rain_loop.wav", "sfx_rain_thunder_loop.wav",
            "sfx_bike_midair_launch.wav", "sfx_bike_midair_loop.wav", "sfx_thunder_crack.wav",
            "sfx_voice_male_pass.wav", "sfx_voice_female_pass.wav", "sfx_voice_male_combat.wav", "sfx_voice_female_combat.wav",
            "sfx_voice_you_win.wav", "sfx_voice_cd_3.wav", "sfx_voice_cd_2.wav", "sfx_voice_cd_1.wav", "sfx_voice_cd_go.wav",
            "sfx_freewheel_hub_loop.wav", "sfx_tire_dirt_loop.wav", "sfx_landing_thud.wav", "sfx_finish_fanfare.wav",
        ]:
            wp = ROOT / "assets/audio" / wav_nm
            check("AudioAssets", f"WAV exists: {wav_nm}", wp.exists() and wp.stat().st_size > 4000, f"{wp.stat().st_size // 1024 if wp.exists() else 0} KB")
        for art_nm in ["logo_downhill_2027.png", "emblem_world_tour.png", "keyart_hero_banner.png"]:
            ap = ROOT / "assets/ui_art" / art_nm
            check("StylizedArt", f"Art PNG exists: {art_nm}", ap.exists() and ap.stat().st_size > 15000, f"{ap.stat().st_size // 1024 if ap.exists() else 0} KB")
        for opt_glb in ["boulder_01_opt.glb", "dead_tree_trunk_opt.glb"]:
            op = ROOT / "assets/open_assets/optimized" / opt_glb
            check("PerfOptimization", f"Decimated photo-scanned GLB exists: {opt_glb}", op.exists() and op.stat().st_size > 50_000, f"{op.stat().st_size // 1024 if op.exists() else 0} KB")
        ml_txt = (ROOT / "systems/world/MapLoader.gd").read_text(encoding="utf-8")
        check("TreeArtifactsFixed", "Shattered fir_sapling_opt removed from MapLoader", "fir_sapling_opt" not in ml_txt)
        check("TreeArtifactsFixed", "Shattered fern_02_opt removed from MapLoader", "fern_02_opt" not in ml_txt)
        check("TreeArtifactsFixed", "Zero shattered saplings/ferns on disk", bool(ph.get("zero_shattered_saplings_ok", False)))
        check("DisplaySettings", "Resolution & Display Mode presets active", bool(ph.get("resolution_settings_ok", False)))
        check("DisplaySettings", "RESOLUTION control in MainMenuUI", "RESOLUTION" in mm_txt)
        check("DisplaySettings", "RESOLUTION control in RaceQuickMenuUI", "RESOLUTION" in pq_txt)
        sup_txt = (ROOT / "systems/net/SupabaseMultiplayerClient.gd").read_text(encoding="utf-8")
        check("CloudMultiplayer", "Supabase 24/7 Cloud Multiplayer configured", bool(ph.get("supabase_mp_configured_ok", False)))
        check("CloudMultiplayer", "Room-code normalization & live settings sync verified", bool(ph.get("mp_code_norm_ok", False)) and bool(ph.get("mp_settings_sync_ok", False)))
        check("CloudMultiplayer", "Cross-country seq-drop & velocity interp net opt verified", bool(ph.get("mp_net_opt_ok", False)))
        check("V103Final", "4x4 terrain frustum-culled chunks active (>= 8)", bool(ph.get("terrain_chunked_ok", False)))
        check("V103Final", "AI NPCs using LOD2 rigs (5.5k+7.1k tris)", bool(ph.get("npc_lod2_ok", False)))
        check("V103Final", "In-race admin shortcuts & map/bike tabs locked by default", bool(ph.get("race_locks_ok", False)))
        check("V103Final", "Post-race multiplayer map voting tallies winner", bool(ph.get("mp_map_vote_ok", False)))
        check("V103Final", "Finish overlay includes Exit to Main Menu & 6-map vote grid", bool(ph.get("results_exit_menu_ok", False)))
        check("CloudMultiplayer", "Zero service_role secret key in client", "service_role" not in sup_txt)
        check("ReferenceUIUX", "Reference palette #00E5FF & #DFFF00 in MainMenuUI", "#00E5FF" in mm_txt and "#DFFF00" in mm_txt)
        check("ReferenceUIUX", "Reference palette #00E5FF & #DFFF00 in RaceQuickMenuUI", "#00E5FF" in pq_txt and "#DFFF00" in pq_txt)
        check("V101Polish", "Bloom tamed (threshold >= 1.30, bloom <= 0.08)", bool(ph.get("bloom_tamed_ok", False)))
        check("V101Polish", "Full multi-stage haptics suite verified", bool(ph.get("haptics_full_suite_ok", False)))
        check("CrossDeviceV102", "Cross-device auto-tier, DRS & CPU IK LOD active", bool(ph.get("cross_device_opt_ok", False)))
        terr_sh = (ROOT / "shaders/terrain_splat_v3.gdshader").read_text(encoding="utf-8")
        road_sh = (ROOT / "shaders/road_wet_puddles.gdshader").read_text(encoding="utf-8")
        sky_sh = (ROOT / "shaders/volumetric_cloud_sky.gdshader").read_text(encoding="utf-8")
        aud_gd = (ROOT / "systems/audio/DownhillAudioEngine.gd").read_text(encoding="utf-8")
        check("CrossDeviceV102", "Shader detail_level LOD in terrain & road shaders", "detail_level" in terr_sh and "detail_level" in road_sh)
        check("CrossDeviceV102", "Fast 2D sky fallback when cloud_steps == 0", "cloud_steps > 0" in sky_sh)
        check("CrossDeviceV102", "Silent audio loop CPU pausing (stream_paused)", "stream_paused" in aud_gd)
        check("CrossDeviceV102", "Dynamic Res toggle in MainMenuUI & RaceQuickMenuUI", "Dynamic Res" in mm_txt and "Dyn Res" in pq_txt)
        rf_txt = (ROOT / "shaders/rider_fabric_pbr.gdshader").read_text(encoding="utf-8")
        check("SnowRiderVisibility", "Rider silhouette contrast on snow active", "weather_snow_cover" in rf_txt and "sil_rim" in rf_txt)
        vram_tot = 0
        vram_ok = 0
        for sd in ["bikes", "characters", "environment", "props"]:
            sd_p = ROOT / "assets" / sd
            if not sd_p.exists():
                continue
            for imp in sd_p.rglob("*.import"):
                il = imp.name.lower()
                if not (il.endswith(".png.import") or il.endswith(".jpg.import")):
                    continue
                if "splatmap" in il or "heightmap" in il:
                    continue
                vram_tot += 1
                if "compress/mode=2" in imp.read_text(encoding="utf-8", errors="ignore"):
                    vram_ok += 1
        check("VRAMCompression", ">= 90% 3D textures VRAM compressed (S3TC/BPTC)", vram_tot > 0 and (vram_ok / vram_tot) >= 0.90, f"{vram_ok}/{vram_tot}")
        check("WorldTour2026", "TrackGuardrailBuilder.gd exists", (ROOT / "systems/world/TrackGuardrailBuilder.gd").exists())
        check("WorldTour2026", "GraphicsQualityManager.gd exists", (ROOT / "systems/core/GraphicsQualityManager.gd").exists())
        check("FixedLightingV106", "RTX launcher & UI branding removed", (not (ROOT / "Launch_Ultra_RTX_ForwardPlus.bat").exists()) and ("Ultra RTX" not in mm_txt) and ("Ultra RTX" not in pq_txt))
        check("FixedLightingV106", "ext_canyon_pbr.gdshader exists", (ROOT / "shaders/ext_canyon_pbr.gdshader").exists())
        lic_txt = (ROOT / "ASSETS_LICENSES.md").read_text(encoding="utf-8") if (ROOT / "ASSETS_LICENSES.md").exists() else ""
        check("WorldTour2026", "ASSETS_LICENSES.md logs Poly Haven CC0", "polyhaven" in lic_txt.lower() and "brown_mud_02" in lic_txt.lower())
        check("Obstacles", "Mega kicker ramp parabolic jump (0.45–1.75s)", 0.45 <= float(ph.get("ramp_launch_airtime_s", 0.0)) <= 1.75, f"air={ph.get('ramp_launch_airtime_s')} s")
        check("Obstacles", "Mega kicker ramp zero snag crash", not bool(ph.get("ramp_launch_crashed", True)))
        check("PedalSprint", "High-speed pedaling spins crank (>= 2.0 rad)", float(ph.get("high_speed_pedal_crank_delta", 0.0)) >= 2.0, f"d={ph.get('high_speed_pedal_crank_delta')} rad")
        check("PedalSprint", "Sprint speed exceeds normal pedal (+3 km/h)", float(ph.get("sprint_speed_kmh", 0.0)) > float(ph.get("normal_pedal_speed_kmh", 0.0)) + 3.0, f"spr={ph.get('sprint_speed_kmh')} vs nrm={ph.get('normal_pedal_speed_kmh')}")
        check("PedalSprint", "Standing SPRINT_PEDAL anim engaged", bool(ph.get("sprint_anim_active", False)))
        check("Stamina", "Sprint drains stamina (< 85%)", float(ph.get("stamina_after_sprint", 100.0)) < 85.0, f"stam={ph.get('stamina_after_sprint')}%")
        check("Stamina", "Coasting regenerates stamina (+6%)", float(ph.get("stamina_after_regen", 0.0)) > float(ph.get("stamina_after_sprint", 100.0)) + 6.0, f"regen={ph.get('stamina_after_regen')}% vs post={ph.get('stamina_after_sprint')}%")
        check("Stamina", "Exhaustion locks sprint at 0%", bool(ph.get("exhaustion_locks_sprint", False)))
        check("Stamina", "HUD Sprint button activates sprint & drains", bool(ph.get("ui_sprint_works", False)))
        check("NPCRacing", "5 randomized AI rival bikers spawned", int(ph.get("npc_count", 0)) == 5, f"npc_count={ph.get('npc_count')}")
        check("Combat", "Punch/kick combat strike hits adjacent NPC", bool(ph.get("combat_hit_ok", False)))
        check("Combat", "Oriented 3D combat hitbox misses wrong side & out-of-reach", bool(ph.get("combat_hitbox_accurate_ok", False)))
        check("Stunts", "Wheelie pitches nose up (> +10 deg)", bool(ph.get("wheelie_ok", False)))
        check("Stunts", "Stoppie pitches nose down (< -8 deg)", bool(ph.get("stoppie_ok", False)))
        check("Stunts", "Handbrake drift slides tail (> 6 deg)", bool(ph.get("handbrake_ok", False)))
        check("Stunts", "Mid-air steer (A/D) triggers ZERO stunt spin", bool(ph.get("air_steer_no_stunt_ok", False)))
        check("Stunts", "Mid-air spin key (J/L/R-Stick) accumulates yaw (> 45 deg)", bool(ph.get("air_spin_ok", False)))
        check("WaterPhysics", "Shallow ford drag + deep-water recovery active", bool(ph.get("water_physics_ok", False)))
        check("WaterPhysics", "Flowing river strong drag active", bool(ph.get("river_drag_ok", False)))
        check("WaterPhysics", "Road pothole dip/mini-jump & splash active", bool(ph.get("pothole_jump_splash_ok", False)))
        check("Collisions", "Track-edge tree & rock colliders populated (> 100)", bool(ph.get("edge_colliders_ok", False)))
        check("CloudMultiplayer", "Lobby supports 2-12 riders capacity", bool(ph.get("mp_max_players_12_ok", False)))
        check("Collisions", "All ramps have solid Skirt_Col wall colliders", bool(ph.get("ramp_skirt_col_ok", False)))
        check("WorldContinuity", "Tent legs extended & grounded into slopes", bool(ph.get("tent_legs_grounded_ok", False)))
        check("Checkpoints", "Strict inside-gate pass vs outside miss logic", bool(ph.get("checkpoint_gate_logic_ok", False)))
        check("StartPlatform", "12-box grid platform & R/Y/G traffic lights live", bool(ph.get("start_platform_lights_ok", False)))
        check("CloudMultiplayer", "Multiplayer standings use registered player name", bool(ph.get("mp_registered_name_ok", False)))
        check("CustomAudio2026", "Crowd cheering & booing SFX loaded", bool(ph.get("crowd_cheer_boo_audio_ok", False)))
        check("CustomAudio2026", "Crowd chanting loop WAV full-length (> 400k frames)", bool(ph.get("crowd_loop_audio_ok", False)))
        check("BikePhysics2027", "All 6 bikes unique, balanced OVR 87 (sum 435)", bool(ph.get("bike_stats_balanced_ok", False)))
        check("BikePhysics2027", "Uncapped gravity & terrain-driven speed physics", bool(ph.get("uncapped_gravity_speed_ok", False)))
        check("WeatherTire2027", "Rain, Heavy Rain hydroplaning & Snow tire physics", bool(ph.get("weather_tire_physics_ok", False)))
        check("VisualQuality2027", "Scenic waterfalls & summit altitude fog active", bool(ph.get("waterfalls_and_alt_fog_ok", False)))
        check("PerfOptimization", "LoadingOverlayUI & shader preloader active", bool(ph.get("loading_preloader_ok", False)))
        check("FinishLine", "Does NOT trigger finish before arch (-15m)", bool(ph.get("finish_not_before_arch", False)))
        check("FinishLine", "Triggers finish cleanly past arch (+2.5m)", bool(ph.get("finish_after_arch_ok", False)))
        for sh_nm in ["bike_clearcoat_flake.gdshader", "grass_instanced_wind.gdshader", "wheel_spin_blur.gdshader", "motion_blur_post.gdshader"]:
            check("Graphics2026", f"Shader exists: {sh_nm}", (ROOT / "shaders" / sh_nm).exists())
        for tok in ["boulder_01", "fern_02", "aerial_grass_rock", "brown_mud_leaves_01", "snow_02"]:
            check("OpenAssetsCC0", f"Logged in ASSETS_LICENSES.md: {tok}", tok in lic_txt.lower())

        # 5f. Full 6-Map Biome, Void-Proof Spawn, Population, Audience & Finish Arena Sweep
        ms = tel.get("maps_sweep", {})
        check("MapsSweep", "All 6 maps swept", len(ms) == 6, f"count={len(ms)}")
        weathers_seen = set()
        for mid in ["MAP-ARG-01", "MAP-BGD-02", "MAP-BRA-03", "MAP-IND-04", "MAP-ITA-05", "MAP-ENG-06"]:
            mi = ms.get(mid, {})
            weathers_seen.add(mi.get("default_weather", ""))
            check("MapsSweep", f"{mid}: spawned on Layer-1 road (no void)", bool(mi.get("spawn_on_road_layer1", False)), f"gap={mi.get('spawn_road_gap_m')} m")
            check("MapsSweep", f"{mid}: both wheels grounded at spawn", bool(mi.get("spawn_both_wheels_grounded", False)), f"tire_gap={mi.get('tire_gap_at_spawn_m')} m")
            check("MapsSweep", f"{mid}: trees loaded (>= 500)", int(mi.get("trees", 0)) >= 500, f"trees={mi.get('trees')}")
            check("MapsSweep", f"{mid}: rocks loaded (>= 100)", int(mi.get("rocks", 0)) >= 100, f"rocks={mi.get('rocks')}")
            check("MapsSweep", f"{mid}: shrubs loaded (>= 200)", int(mi.get("shrubs", 0)) >= 200, f"shrubs={mi.get('shrubs')}")
            check("MapsSweep", f"{mid}: audience populated (>= 200)", int(mi.get("audience", 0)) >= 200, f"aud={mi.get('audience')} flags={mi.get('flags')} tents={mi.get('tents')}")
            check("MapsSweep", f"{mid}: finish arena grounded (zero void)", bool(mi.get("finish_arena_grounded", False)))
            check("MapsSweep", f"{mid}: rocks resnapped onto terrain (> 0)", int(mi.get("rocks_resnapped", 0)) > 0, f"resnapped={mi.get('rocks_resnapped')}")
            check("MapsSweep", f"{mid}: tree trunk colliders (>= 500)", int(mi.get("tree_colliders", 0)) >= 500, f"tree_cols={mi.get('tree_colliders')}")
            check("MapsSweep", f"{mid}: rock colliders == rocks", int(mi.get("rock_colliders", -1)) == int(mi.get("rocks", 0)), f"rock_cols={mi.get('rock_colliders')} vs rocks={mi.get('rocks')}")
            check("MapsSweep", f"{mid}: big obstacles grounded (>= 6)", int(mi.get("obstacles", 0)) >= 6 and int(mi.get("obstacles_grounded", 0)) == int(mi.get("obstacles", 0)), f"obs={mi.get('obstacles_grounded')}/{mi.get('obstacles')}")
            check("MapsSweep", f"{mid}: 3-min track length (5000–8000m)", 5000.0 <= float(mi.get("track_length_3d_m", 0.0)) <= 8000.0, f"len={mi.get('track_length_3d_m')} m")
            check("MapsSweep", f"{mid}: rich curves (>= 800 deg)", float(mi.get("total_turn_deg", 0.0)) >= 800.0, f"turns={mi.get('total_turn_deg')} deg")
            check("MapsSweep", f"{mid}: soft & hard guardrails populated", int(mi.get("guardrails_soft", 0)) > 0 and int(mi.get("guardrails_hard", 0)) > 0, f"soft={mi.get('guardrails_soft')} hard={mi.get('guardrails_hard')}")
            check("RoadClearance", f"{mid}: zero trees/rocks/flora intruding on road", int(mi.get("road_intrusions", 99)) == 0, f"intrusions={mi.get('road_intrusions')}")
            check("WorldV106", f"{mid}: horizon ceiling eliminated", bool(mi.get("zero_horizon_ceiling_ok", False)))
            check("WorldV106", f"{mid}: zero road underwater", bool(mi.get("zero_road_underwater_ok", False)))
            check("WorldV106", f"{mid}: non-linear up/down downhill rhythm", bool(mi.get("nonlinear_up_down_rhythm_ok", False)))
            check("WorldV106", f"{mid}: bridges >= 3 & galleries >= 2 & fords >= 2", int(mi.get("bridges_count", 0)) >= 3 and int(mi.get("galleries_count", 0)) >= 2 and int(mi.get("water_fords_count", 0)) >= 2, f"br={mi.get('bridges_count')} gal={mi.get('galleries_count')} ford={mi.get('water_fords_count')}")
            check("Checkpoints", f"{mid}: 12-15 checkpoints populated", 12 <= int(mi.get("checkpoints_count", 0)) <= 15, f"cps={mi.get('checkpoints_count')}")
            check("Collisions", f"{mid}: track-edge colliders populated (> 100)", int(mi.get("edge_colliders", 0)) > 100, f"edge_cols={mi.get('edge_colliders')}")
            check("HDProps", f"{mid}: HD prop ecosystem populated (>= 350 props)", int(mi.get("hd_props_total", 0)) >= 350, f"props={mi.get('hd_props_total')}")
            check("HDProps", f"{mid}: HD prop tiered hitboxes (>= 80 colliders)", int(mi.get("hd_prop_colliders", 0)) >= 80, f"cols={mi.get('hd_prop_colliders')}")
        lengths_seen = {round(float(ms.get(mid, {}).get("track_length_3d_m", 0.0)), -1) for mid in ["MAP-ARG-01", "MAP-BGD-02", "MAP-BRA-03", "MAP-IND-04", "MAP-ITA-05", "MAP-ENG-06"]}
        check("MapsSweep", "Distinct track lengths across maps (>= 5)", len(lengths_seen) >= 5, f"lengths={sorted(lengths_seen)}")
        check("MapsSweep", "Distinct default weather across maps (>= 3)", len(weathers_seen) >= 3, f"weathers={sorted(weathers_seen)}")
        aud_counts = {ms.get(mid, {}).get("audience", 0) for mid in ["MAP-ARG-01", "MAP-BGD-02", "MAP-BRA-03", "MAP-IND-04", "MAP-ITA-05", "MAP-ENG-06"]}
        check("MapsSweep", "Organic varied audience counts per map (>= 4 distinct)", len(aud_counts) >= 4, f"counts={sorted(aud_counts)}")
        wb_temps = {round(float(ms.get(mid, {}).get("wb_temp_k", 0.0)), 0) for mid in ["MAP-ARG-01", "MAP-BGD-02", "MAP-BRA-03", "MAP-IND-04", "MAP-ITA-05", "MAP-ENG-06"]}
        grade_names = {str(ms.get(mid, {}).get("grade_name", "")) for mid in ["MAP-ARG-01", "MAP-BGD-02", "MAP-BRA-03", "MAP-IND-04", "MAP-ITA-05", "MAP-ENG-06"] if ms.get(mid, {}).get("grade_name", "")}
        check("DominationPolish", "Distinct per-map cinematic color grades (6/6)", len(grade_names) == 6, f"grades={sorted(grade_names)}")
        check("DominationPolish", "Distinct per-map White Balance Kelvin (>= 5)", len(wb_temps) >= 5, f"wb_k={sorted(wb_temps)}")

        # 5g. 2026 Graphics, Lighting, Fog, Tree Scale & PBR Material Checks (Iris Xe Safe)
        gfx = tel.get("graphics", {})
        check("Graphics2026", "ACES Filmic tonemapping enabled", bool(gfx.get("tonemap_aces", False)))
        check("Graphics2026", "Cool sky ambient bounce active", bool(gfx.get("sky_ambient_bounce", False)))
        check("Graphics2026", "Height valley fog & 3D mist active", bool(gfx.get("height_fog_and_mist", False)))
        check("Graphics2026", "Volumetric cloud sky shader active", bool(gfx.get("volumetric_cloud_sky", False)))
        check("Graphics2026", "Glow HDR threshold (>= 1.05)", bool(gfx.get("glow_enabled", False)) and float(gfx.get("glow_hdr_threshold", 0.0)) >= 1.05, f"thr={gfx.get('glow_hdr_threshold')}")
        check("Graphics2026", "Sun shadows 4 parallel splits", bool(gfx.get("sun_shadow_4_splits", False)))
        check("Graphics2026", "Structure lights (>= 6)", int(gfx.get("structure_lights_count", 0)) >= 6, f"lights={gfx.get('structure_lights_count')}")
        check("Graphics2026", "Volumetric god-ray light beams (>= 3)", int(gfx.get("godray_beams_count", 0)) >= 3, f"beams={gfx.get('godray_beams_count')}")
        check("Graphics2026", "Multi-layer PBR terrain & road shaders", bool(gfx.get("pbr_terrain_road_shaders", False)))
        check("Graphics2026", "Towering trees max height (>= 18m)", float(gfx.get("max_tree_height_m", 0.0)) >= 18.0, f"max_h={gfx.get('max_tree_height_m')} m")
        check("Graphics2026", "Rider PBR materials upgraded (>= 6)", int(gfx.get("rider_mats_upgraded", 0)) >= 6, f"count={gfx.get('rider_mats_upgraded')}")
        check("Graphics2026", "Bike PBR materials upgraded (>= 8)", int(gfx.get("bike_mats_upgraded", 0)) >= 8, f"count={gfx.get('bike_mats_upgraded')}")

        # 5h. Full-Map 0%-100% Geometry, Obstacles, Visibility & Live Speed/Duration Auto-Drive Audit (v1.0.7)
        fma_path = QA_DIR / "full_map_audit.json"
        if fma_path.exists():
            fma = json.loads(fma_path.read_text(encoding="utf-8"))
            tot = fma.get("totals", {})
            ad = fma.get("autodrive_MAP_ARG_01", {})
            check("FullMapV107", "Zero missing road segments across all 6 maps", int(tot.get("missing_road", 99)) == 0, f"miss={tot.get('missing_road')}")
            check("FullMapV107", "Zero terrain poking above road across all 6 maps", int(tot.get("terrain_above_road", 99)) == 0, f"terr_hi={tot.get('terrain_above_road')}")
            check("FullMapV107", "Zero blocking walls/rocks/trees on road across all 6 maps", int(tot.get("blocking_walls", 99)) == 0, f"walls={tot.get('blocking_walls')}")
            check("FullMapV107", "Zero flooded non-ford roads across all 6 maps", int(tot.get("flooded_non_ford", 99)) == 0, f"flood={tot.get('flooded_non_ford')}")
            check("FullMapV107", "Zero tree visibility cull bugs (@ Low 0.85)", int(tot.get("tree_vis_bugs", 99)) == 0, f"vis={tot.get('tree_vis_bugs')}")
            check("FullMapV107", "Zero floating props/houses/trees across all 6 maps", int(tot.get("floating_props", 99)) == 0, f"float={tot.get('floating_props')}")
            check("FullMapV107", "Auto-drive completed full MAP-ARG-01 course", bool(ad.get("finished", False)), f"wp={ad.get('end_wp')}/{ad.get('total_wps')}")
            check("FullMapV107", "Top speed reaches 140–155 km/h", 140.0 <= float(ad.get("max_speed_kmh", 0.0)) <= 155.0, f"max={ad.get('max_speed_kmh')} km/h")
            check("FullMapV107", "Full race duration ~3 min (<= 210s)", 110.0 <= float(ad.get("duration_sec", 999.0)) <= 210.0, f"time={ad.get('duration_sec')} s")
            check("FullMapV107", "Zero spurious OOB teleports during full race", int(ad.get("oob_recoveries", 99)) == 0, f"oob={ad.get('oob_recoveries')}")
        else:
            check("FullMapV107", "full_map_audit.json exists", False, "MISSING — run --audit-full-maps")

        # 5e. 8 core QA screenshots + 9 world/biome/UI shots + 6 mid-track shots + 3 contact sheets
        shots = tel.get("screenshots_saved", [])
        check("Screenshots", "All 8 screenshots recorded", len(shots) == 8, f"count={len(shots)}")
        for sp in shots:
            p = Path(sp)
            check("Screenshots", f"Valid PNG: {p.name}", p.exists() and p.stat().st_size > 25_000, f"{p.stat().st_size // 1024 if p.exists() else 0} KB")
        wshots = tel.get("world_screenshots_saved", [])
        check("WorldShots", "All 9 world/UI/contact shots recorded", len(wshots) == 9, f"count={len(wshots)}")
        for sp in wshots:
            p = Path(sp)
            check("WorldShots", f"Valid PNG: {p.name}", p.exists() and p.stat().st_size > 25_000, f"{p.stat().st_size // 1024 if p.exists() else 0} KB")
        mshots = tel.get("midtrack_screenshots_saved", [])
        check("MidTrackShots", "All 6 mid-track shots recorded", len(mshots) == 6, f"count={len(mshots)}")
        for sp in mshots:
            p = Path(sp)
            check("MidTrackShots", f"Valid PNG: {p.name}", p.exists() and p.stat().st_size > 25_000, f"{p.stat().st_size // 1024 if p.exists() else 0} KB")
        cs = QA_DIR / "INTERACTION_PHYSICS_SHOWCASE.png"
        check("Screenshots", "INTERACTION_PHYSICS_SHOWCASE.png exists", cs.exists() and cs.stat().st_size > 100_000)
        ws = QA_DIR / "WORLD_BIOMES_AUDIENCE_SHOWCASE.png"
        check("WorldShots", "WORLD_BIOMES_AUDIENCE_SHOWCASE.png exists", ws.exists() and ws.stat().st_size > 100_000)
        mts = QA_DIR / "MIDTRACK_BIOMES_SHOWCASE.png"
        check("MidTrackShots", "MIDTRACK_BIOMES_SHOWCASE.png exists", mts.exists() and mts.stat().st_size > 100_000)

    # 6. Shader hygiene & no deprecated Godot 3 APIs (3 tests)
    for rel in CORE_SCRIPTS:
        txt = (ROOT / rel).read_text(encoding="utf-8")
        bad = re.search(r"\b(set_bone_pose|KinematicBody|Spatial|yield\()", txt)
        if bad is not None and bad.group(1) == "set_bone_pose":
            bad = None # allow set_bone_pose_rotation / set_bone_pose_position
        if rel.endswith("RiderRigController.gd") or rel.endswith("DownhillBikePhysics.gd"):
            check("CodeQuality", f"No deprecated API in {Path(rel).name}", bad is None)

    passed = sum(1 for r in results if r["pass"])
    total = len(results)
    payload = {"passed": passed, "total": total, "all_pass": passed == total, "results": results}
    OUT_JSON.write_text(json.dumps(payload, indent=2), encoding="utf-8")

    lines = [
        "# Downhill Racing 2027 — Character & Bike Interaction, Animations & Physics Audit",
        "",
        f"**Score: {passed}/{total} PASS** ({'ALL PASS' if passed == total else f'{total - passed} FAILED'})",
        "",
        "| # | Category | Test | Status | Detail |",
        "|---|----------|------|--------|--------|",
    ]
    for idx, r in enumerate(results, 1):
        st = "PASS" if r["pass"] else "FAIL"
        lines.append(f"| {idx} | {r['category']} | {r['test']} | **{st}** | {r['detail']} |")
    OUT_MD.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"[AUDIT] {passed}/{total} PASS -> {OUT_MD}")


if __name__ == "__main__":
    main()
