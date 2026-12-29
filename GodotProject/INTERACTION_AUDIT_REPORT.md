# Downhill Racing 2027 — Character & Bike Interaction, Animations & Physics Audit

**Score: 414/414 PASS** (ALL PASS)

| # | Category | Test | Status | Detail |
|---|----------|------|--------|--------|
| 1 | Scripts | Exists: systems/racer/BikeRigDriver.gd | **PASS** | 11477 B |
| 2 | Scripts | Exists: systems/racer/TwoBoneIK.gd | **PASS** | 17625 B |
| 3 | Scripts | Exists: systems/racer/RiderAnimationController.gd | **PASS** | 57937 B |
| 4 | Scripts | Exists: systems/racer/RacerRigController.gd | **PASS** | 26998 B |
| 5 | Scripts | Exists: systems/racer/RacerCameraRig.gd | **PASS** | 14931 B |
| 6 | Scripts | Exists: systems/race/NPCRacer.gd | **PASS** | 27616 B |
| 7 | Scripts | Exists: systems/race/NPCRacerManager.gd | **PASS** | 7178 B |
| 8 | Scripts | Exists: systems/physics/DownhillBikePhysics.gd | **PASS** | 49659 B |
| 9 | Scripts | Exists: systems/physics/OffBikeCharacterController.gd | **PASS** | 5695 B |
| 10 | Scripts | Exists: systems/physics/CrashPhysicsController.gd | **PASS** | 11549 B |
| 11 | Scripts | Exists: systems/physics/WheelSurfaceVFX.gd | **PASS** | 8849 B |
| 12 | Scripts | Exists: systems/core/GraphicsQualityManager.gd | **PASS** | 20145 B |
| 13 | Scripts | Exists: systems/core/ControllerInputSetup.gd | **PASS** | 6697 B |
| 14 | Scripts | Exists: systems/core/ControllerHaptics.gd | **PASS** | 8258 B |
| 15 | Scripts | Exists: systems/audio/DownhillAudioEngine.gd | **PASS** | 26152 B |
| 16 | Scripts | Exists: systems/net/SupabaseMultiplayerClient.gd | **PASS** | 13439 B |
| 17 | Scripts | Exists: systems/net/MultiplayerManager.gd | **PASS** | 33666 B |
| 18 | Scripts | Exists: systems/world/TrackGeoUtil.gd | **PASS** | 3132 B |
| 19 | Scripts | Exists: systems/world/WorldContinuityBuilder.gd | **PASS** | 64435 B |
| 20 | Scripts | Exists: systems/world/RaceAudienceSystem.gd | **PASS** | 49428 B |
| 21 | Scripts | Exists: systems/world/MapLoader.gd | **PASS** | 110568 B |
| 22 | Scripts | Exists: scenes/RaceQuickMenuUI.gd | **PASS** | 76809 B |
| 23 | Scripts | Exists: scenes/MainMenuUI.gd | **PASS** | 90395 B |
| 24 | Scripts | Exists: scenes/RiderBikeInteractionTest.gd | **PASS** | 160152 B |
| 25 | Scene | RiderBikeInteractionTest.tscn exists | **PASS** |  |
| 26 | Project | Main scene points to RiderBikeInteractionTest | **PASS** |  |
| 27 | Project | Renderer is GL Compatibility (Iris Xe Safe) | **PASS** |  |
| 28 | Project | Jolt Physics configured | **PASS** |  |
| 29 | Project | Physics interpolation enabled | **PASS** |  |
| 30 | PhysicsLayers | Layer defined: Road | **PASS** |  |
| 31 | PhysicsLayers | Layer defined: Terrain | **PASS** |  |
| 32 | PhysicsLayers | Layer defined: Obstacles | **PASS** |  |
| 33 | PhysicsLayers | Layer defined: Bikes | **PASS** |  |
| 34 | PhysicsLayers | Layer defined: Riders | **PASS** |  |
| 35 | InputMap | Action defined: throttle_forward | **PASS** |  |
| 36 | InputMap | Action defined: brake_rear | **PASS** |  |
| 37 | InputMap | Action defined: brake_front | **PASS** |  |
| 38 | InputMap | Action defined: steer_left | **PASS** |  |
| 39 | InputMap | Action defined: steer_right | **PASS** |  |
| 40 | InputMap | Action defined: sprint_tuck | **PASS** |  |
| 41 | InputMap | Action defined: jump_hop | **PASS** |  |
| 42 | InputMap | Action defined: trick_whip | **PASS** |  |
| 43 | InputMap | Action defined: mount_dismount | **PASS** |  |
| 44 | InputMap | Action defined: push_bike | **PASS** |  |
| 45 | InputMap | Action defined: bailout_crash | **PASS** |  |
| 46 | InputMap | Action defined: respawn_reset | **PASS** |  |
| 47 | InputMap | Action defined: emote_victory | **PASS** |  |
| 48 | InputMap | Action defined: cam_cycle | **PASS** |  |
| 49 | InputMap | Action defined: racer_cycle | **PASS** |  |
| 50 | InputMap | Action defined: map_cycle | **PASS** |  |
| 51 | InputMap | Action defined: handbrake_drift | **PASS** |  |
| 52 | InputMap | Action defined: trick_wheelie | **PASS** |  |
| 53 | InputMap | Action defined: trick_stoppie | **PASS** |  |
| 54 | InputMap | Action defined: stunt_special | **PASS** |  |
| 55 | InputMap | Action defined: attack_punch_l | **PASS** |  |
| 56 | InputMap | Action defined: attack_punch_r | **PASS** |  |
| 57 | InputMap | Action defined: attack_kick_l | **PASS** |  |
| 58 | InputMap | Action defined: attack_kick_r | **PASS** |  |
| 59 | Assets | 6 upgraded character dirs present | **PASS** | count=6 |
| 60 | Assets | 6 upgraded bike dirs present | **PASS** | count=6 |
| 61 | BikeSockets | Sockets manifest: BIKE-001_pessi_penlassino | **PASS** |  |
| 62 | BikeSockets | Sockets manifest: BIKE-002_shahi_padnan | **PASS** |  |
| 63 | BikeSockets | Sockets manifest: BIKE-003_tassi_junior | **PASS** |  |
| 64 | BikeSockets | Sockets manifest: BIKE-004_samira_samiri | **PASS** |  |
| 65 | BikeSockets | Sockets manifest: BIKE-005_anito_papareo | **PASS** |  |
| 66 | BikeSockets | Sockets manifest: BIKE-006_rijlo_puff | **PASS** |  |
| 67 | CharGLB | Character GLB present: CHAR-001_pessi_penlassino | **PASS** |  |
| 68 | CharGLB | Character GLB present: CHAR-002_shahi_padnan | **PASS** |  |
| 69 | CharGLB | Character GLB present: CHAR-003_tassi_junior | **PASS** |  |
| 70 | CharGLB | Character GLB present: CHAR-004_samira_samiri | **PASS** |  |
| 71 | CharGLB | Character GLB present: CHAR-005_anito_papareo | **PASS** |  |
| 72 | CharGLB | Character GLB present: CHAR-006_rijlo_puff | **PASS** |  |
| 73 | Telemetry | interaction_telemetry.json exists | **PASS** | renderer=gl_compatibility |
| 74 | Telemetry | Renderer ran on gl_compatibility | **PASS** | gl_compatibility |
| 75 | VehicleAnim | State exercised: START_STRADDLE | **PASS** |  |
| 76 | VehicleAnim | State exercised: MOUNT_BIKE | **PASS** |  |
| 77 | VehicleAnim | State exercised: DISMOUNT_BIKE | **PASS** |  |
| 78 | VehicleAnim | State exercised: ATTACK_COAST | **PASS** |  |
| 79 | VehicleAnim | State exercised: SEATED_CRUISE | **PASS** |  |
| 80 | VehicleAnim | State exercised: SPRINT_PEDAL | **PASS** |  |
| 81 | VehicleAnim | State exercised: CORNER_LEAN | **PASS** |  |
| 82 | VehicleAnim | State exercised: HARD_BRAKING | **PASS** |  |
| 83 | VehicleAnim | State exercised: MANUAL_WHEELIE | **PASS** |  |
| 84 | VehicleAnim | State exercised: BUNNY_HOP_PRELOAD | **PASS** |  |
| 85 | VehicleAnim | State exercised: AIRBORNE_NEUTRAL | **PASS** |  |
| 86 | VehicleAnim | State exercised: AIRBORNE_WHIP | **PASS** |  |
| 87 | VehicleAnim | State exercised: LANDING_ABSORB | **PASS** |  |
| 88 | VehicleAnim | State exercised: CRASH_RAGDOLL | **PASS** |  |
| 89 | VehicleAnim | State exercised: STOPPIE_ENDO | **PASS** |  |
| 90 | VehicleAnim | State exercised: HANDBRAKE_DRIFT | **PASS** |  |
| 91 | VehicleAnim | State exercised: AIRBORNE_SUPERMAN | **PASS** |  |
| 92 | VehicleAnim | State exercised: AIRBORNE_NO_HANDER | **PASS** |  |
| 93 | NonVehicleAnim | State exercised: OFF_IDLE | **PASS** |  |
| 94 | NonVehicleAnim | State exercised: OFF_WALK | **PASS** |  |
| 95 | NonVehicleAnim | State exercised: OFF_RUN | **PASS** |  |
| 96 | NonVehicleAnim | State exercised: OFF_PUSH_BIKE | **PASS** |  |
| 97 | NonVehicleAnim | State exercised: OFF_JUMP | **PASS** |  |
| 98 | NonVehicleAnim | State exercised: OFF_GET_UP | **PASS** |  |
| 99 | NonVehicleAnim | State exercised: OFF_VICTORY | **PASS** |  |
| 100 | NonVehicleAnim | State exercised: OFF_LOOK_BACK | **PASS** |  |
| 101 | IK | All 6 rider+bike pairs tested | **PASS** | count=6 |
| 102 | IK | Contact <= 0.08m: CHAR-001_pessi_penlassino | **PASS** | HL=0.0 HR=0.0 FL=0.0 FR=0.0 max=0.0 |
| 103 | IK | Contact <= 0.08m: CHAR-002_shahi_padnan | **PASS** | HL=0.0 HR=0.0 FL=0.0 FR=0.0 max=0.0 |
| 104 | IK | Contact <= 0.08m: CHAR-003_tassi_junior | **PASS** | HL=0.0 HR=0.0 FL=0.0 FR=0.0 max=0.0 |
| 105 | IK | Contact <= 0.08m: CHAR-004_samira_samiri | **PASS** | HL=0.0 HR=0.0 FL=0.0 FR=0.0 max=0.0 |
| 106 | IK | Contact <= 0.08m: CHAR-005_anito_papareo | **PASS** | HL=0.0 HR=0.0 FL=0.0 FR=0.0 max=0.0 |
| 107 | IK | Contact <= 0.08m: CHAR-006_rijlo_puff | **PASS** | HL=0.0 HR=0.0 FL=0.0 FR=0.0 max=0.0 |
| 108 | WeatherGrip | dry_traction > wet_mud_traction | **PASS** | 1.0 vs 0.7064 |
| 109 | WeatherGrip | wet_mud_traction > snow_traction | **PASS** | 0.7064 vs 0.5872 |
| 110 | WeatherGrip | dry_lateral > snow_lateral | **PASS** |  |
| 111 | Physics | Zero NaNs during live simulation | **PASS** | nan=0 |
| 112 | Physics | Bike achieved downhill speed (>15 km/h) | **PASS** | 62.72 km/h |
| 113 | Physics | Front suspension compressed (>0.01 m) | **PASS** | 0.0201 m |
| 114 | Physics | Rear suspension compressed (>0.01 m) | **PASS** | 0.0694 m |
| 115 | Physics | Bunny-hop achieved airtime (>0.38 s) | **PASS** | 0.717 s |
| 116 | Physics | Off-bike walk displaced (>0.5 m) | **PASS** | 1.893 m |
| 117 | Physics | Off-bike jump lifted (>0.25 m) | **PASS** | 1.085 m |
| 118 | Ragdoll | Ragdoll displaced (>0.4 m) | **PASS** | 3.36 m |
| 119 | Ragdoll | Ragdoll zero NaNs | **PASS** | nan=0 |
| 120 | Ragdoll | Ragdoll pelvis world pos recorded | **PASS** | [-626.47, 1708.88, 543.68] |
| 121 | Grounding | Static bike both wheels grounded (Y/Y) | **PASS** |  |
| 122 | Grounding | Zero wheel sink across all modes (<= 0.045m) | **PASS** | max=0.0381 m |
| 123 | Grounding | Zero wheel sink during crash tumble (<= 0.045m) | **PASS** | max=0.0063 m |
| 124 | RoadFlush | Road flush with terrain (<= 0.15m) | **PASS** | delta=0.1348 m |
| 125 | DrivePhysics | W-drive reaches >= 24 km/h | **PASS** | 54.6 km/h |
| 126 | DrivePhysics | W-drive zero unwanted jumps | **PASS** | jumps=0 |
| 127 | DrivePhysics | W-drive zero spurious crash | **PASS** |  |
| 128 | ChaseCam | Steering turns bike >= 15 deg | **PASS** | 33.2 deg |
| 129 | ChaseCam | Chase camera stays locked behind bike (>= 0.80) | **PASS** | dot=0.982 |
| 130 | OffBikeAnim | OFF_IDLE arms relaxed below shoulders | **PASS** |  |
| 131 | Ragdoll | 11-body IK human ragdoll active | **PASS** | count=11 |
| 132 | IK | Push-bike hand IK <= 0.12m | **PASS** | max=0.0 |
| 133 | StateMachine | Crash recovery -> visible OFF_GET_UP | **PASS** |  |
| 134 | StateMachine | Load pair during crash safe (no dangling skel) | **PASS** |  |
| 135 | Contact | Compressed-suspension tire gap <= 0.04m | **PASS** | gap=0.0046 m |
| 136 | Contact | Boot sole contact error <= 0.04m | **PASS** | err=0.0104 m |
| 137 | World | Camera far >= 9000m (no mountain clipping) | **PASS** | far=9500.0 m |
| 138 | Biomechanics | Left turn leans LEFT (roll >= +16 deg) | **PASS** | roll=29.7 deg |
| 139 | Biomechanics | Left turn yaws LEFT (> +10 deg) | **PASS** | yaw=33.2 deg |
| 140 | Biomechanics | Right turn leans RIGHT (roll <= -16 deg) | **PASS** | roll=-29.7 deg |
| 141 | Drivetrain | Pedaling spins crankset (> 1.5 rad) | **PASS** | d=7.47 rad |
| 142 | Drivetrain | Freewheel coasts cleanly (< 40% pedal rate) | **PASS** | coast=0.36 vs ped=7.47 |
| 143 | Braking | Front fork dives under braking (+15mm) | **PASS** | brk=0.1491 vs cst=0.0 |
| 144 | Collisions | Finish chevrons point FORWARD | **PASS** |  |
| 145 | Collisions | Podium blocks bike solidly | **PASS** |  |
| 146 | Collisions | Podium blocks off-bike rider solidly | **PASS** |  |
| 147 | Collisions | Boulder convex collider blocks/supports rider | **PASS** |  |
| 148 | ProofShots | Valid PNG: 13_corner_lean_left.png | **PASS** | 897 KB |
| 149 | ProofShots | Valid PNG: 13b_corner_lean_right.png | **PASS** | 800 KB |
| 150 | ProofShots | Valid PNG: 14_offbike_walk_hands_feet.png | **PASS** | 1507 KB |
| 151 | ProofShots | Valid PNG: 15_3d_trees_shrubs_rocks_fences.png | **PASS** | 1170 KB |
| 152 | ProofShots | Valid PNG: 16_mega_obstacle_ramp.png | **PASS** | 1371 KB |
| 153 | ProofShots | Valid PNG: 17_pedaling_and_sprint_stamina.png | **PASS** | 1244 KB |
| 154 | ProofShots | Valid PNG: 18_pause_menu_aaa.png | **PASS** | 991 KB |
| 155 | ProofShots | Valid PNG: 19_guardrails_soft_hard.png | **PASS** | 1419 KB |
| 156 | ProofShots | Valid PNG: 20_npc_race_start_countdown.png | **PASS** | 1220 KB |
| 157 | ProofShots | Valid PNG: 21_stunts_combat_wheelie_stoppie.png | **PASS** | 1278 KB |
| 158 | ProofShots | Valid PNG: 22_main_menu_home.png | **PASS** | 1075 KB |
| 159 | ProofShots | Valid PNG: 23_select_track_worldmap.png | **PASS** | 439 KB |
| 160 | ProofShots | Valid PNG: 24_garage_bike_character.png | **PASS** | 760 KB |
| 161 | ProofShots | Valid PNG: 25_ultra_graphics_vfx_blur.png | **PASS** | 1278 KB |
| 162 | ProofShots | Valid PNG: 26_multiplayer_lobby_menu.png | **PASS** | 623 KB |
| 163 | ProofShots | Valid PNG: 27_indepth_graphics_options.png | **PASS** | 553 KB |
| 164 | ProofShots | Valid PNG: 28_pro_camera_ai_combat.png | **PASS** | 1352 KB |
| 165 | AAAUpgrade | AI combat hits player + camera shake | **PASS** |  |
| 166 | Combat | Heavy kick triggers real NPC knockdown | **PASS** |  |
| 167 | NPCRacing | All 5 AI rivals have distinct rider traits | **PASS** |  |
| 168 | NPCRacing | AI pack paces competitively (no stragglers) | **PASS** |  |
| 169 | PerfOptimization | Zero positional shadow lights in track | **PASS** |  |
| 170 | AAAUpgrade | Tight zero-lag Pro Action Chase Camera (2.4–3.55m) | **PASS** | xz_lag=0.01 m |
| 171 | AAAUpgrade | Full bike rear tire unclipped inside chase frame | **PASS** |  |
| 172 | ReferenceUIUX | Zoomed auto-rotating clipped minimap active | **PASS** |  |
| 173 | AAAUpgrade | Color Grading 1D LUT active on Environment | **PASS** |  |
| 174 | AAAUpgrade | Multiplayer Create Lobby ENet server live | **PASS** |  |
| 175 | AAAUpgrade | Xbox & PlayStation joypad bindings (>= 18 actions) | **PASS** |  |
| 176 | DominationPolish | Anisotropic filtering active (4x default) | **PASS** |  |
| 177 | DominationPolish | Anti-aliasing active (FXAA default) | **PASS** |  |
| 178 | DominationPolish | FPS counter hidden by default | **PASS** |  |
| 179 | DominationPolish | Sound engine loaded >= 30 clips (4 MP3 BGM + 9 voices) | **PASS** |  |
| 180 | CustomAudio2026 | Custom audio suite live (BGM/SFX/Voices/Rain+Thunder) | **PASS** |  |
| 181 | DominationPolish | Controller haptics pulses fire on impacts | **PASS** |  |
| 182 | DominationPolish | Stylized logo, crest & keyart loaded | **PASS** |  |
| 183 | DominationPolish | COLOR GRADING LUT removed from MainMenuUI | **PASS** |  |
| 184 | DominationPolish | COLOR GRADING LUT removed from RaceQuickMenuUI | **PASS** |  |
| 185 | DominationPolish | Anisotropic sampler in road_wet_puddles.gdshader | **PASS** |  |
| 186 | DominationPolish | Anisotropic sampler in terrain_splat_v3.gdshader | **PASS** |  |
| 187 | DominationPolish | Anisotropic sampler in bike_clearcoat_flake.gdshader | **PASS** |  |
| 188 | DominationPolish | Anisotropic sampler in rider_fabric_pbr.gdshader | **PASS** |  |
| 189 | AudioAssets | BGM MP3 exists: bgm_track_01.mp3 | **PASS** | 4781 KB |
| 190 | AudioAssets | BGM MP3 exists: bgm_track_02.mp3 | **PASS** | 4680 KB |
| 191 | AudioAssets | BGM MP3 exists: bgm_track_03.mp3 | **PASS** | 4813 KB |
| 192 | AudioAssets | BGM MP3 exists: bgm_track_04.mp3 | **PASS** | 4594 KB |
| 193 | AudioAssets | WAV exists: sfx_punch_hit.wav | **PASS** | 97 KB |
| 194 | AudioAssets | WAV exists: sfx_kick_hit.wav | **PASS** | 105 KB |
| 195 | AudioAssets | WAV exists: sfx_bike_collision.wav | **PASS** | 158 KB |
| 196 | AudioAssets | WAV exists: sfx_bike_bump.wav | **PASS** | 83 KB |
| 197 | AudioAssets | WAV exists: sfx_bike_ride_loop.wav | **PASS** | 2308 KB |
| 198 | AudioAssets | WAV exists: sfx_rain_loop.wav | **PASS** | 1636 KB |
| 199 | AudioAssets | WAV exists: sfx_rain_thunder_loop.wav | **PASS** | 4754 KB |
| 200 | AudioAssets | WAV exists: sfx_bike_midair_launch.wav | **PASS** | 236 KB |
| 201 | AudioAssets | WAV exists: sfx_bike_midair_loop.wav | **PASS** | 144 KB |
| 202 | AudioAssets | WAV exists: sfx_thunder_crack.wav | **PASS** | 1076 KB |
| 203 | AudioAssets | WAV exists: sfx_voice_male_pass.wav | **PASS** | 304 KB |
| 204 | AudioAssets | WAV exists: sfx_voice_female_pass.wav | **PASS** | 294 KB |
| 205 | AudioAssets | WAV exists: sfx_voice_male_combat.wav | **PASS** | 270 KB |
| 206 | AudioAssets | WAV exists: sfx_voice_female_combat.wav | **PASS** | 189 KB |
| 207 | AudioAssets | WAV exists: sfx_voice_you_win.wav | **PASS** | 213 KB |
| 208 | AudioAssets | WAV exists: sfx_voice_cd_3.wav | **PASS** | 120 KB |
| 209 | AudioAssets | WAV exists: sfx_voice_cd_2.wav | **PASS** | 120 KB |
| 210 | AudioAssets | WAV exists: sfx_voice_cd_1.wav | **PASS** | 137 KB |
| 211 | AudioAssets | WAV exists: sfx_voice_cd_go.wav | **PASS** | 155 KB |
| 212 | AudioAssets | WAV exists: sfx_freewheel_hub_loop.wav | **PASS** | 82 KB |
| 213 | AudioAssets | WAV exists: sfx_tire_dirt_loop.wav | **PASS** | 196 KB |
| 214 | AudioAssets | WAV exists: sfx_landing_thud.wav | **PASS** | 38 KB |
| 215 | AudioAssets | WAV exists: sfx_finish_fanfare.wav | **PASS** | 142 KB |
| 216 | StylizedArt | Art PNG exists: logo_downhill_2027.png | **PASS** | 213 KB |
| 217 | StylizedArt | Art PNG exists: emblem_world_tour.png | **PASS** | 115 KB |
| 218 | StylizedArt | Art PNG exists: keyart_hero_banner.png | **PASS** | 1724 KB |
| 219 | PerfOptimization | Decimated photo-scanned GLB exists: boulder_01_opt.glb | **PASS** | 2208 KB |
| 220 | PerfOptimization | Decimated photo-scanned GLB exists: dead_tree_trunk_opt.glb | **PASS** | 1824 KB |
| 221 | TreeArtifactsFixed | Shattered fir_sapling_opt removed from MapLoader | **PASS** |  |
| 222 | TreeArtifactsFixed | Shattered fern_02_opt removed from MapLoader | **PASS** |  |
| 223 | TreeArtifactsFixed | Zero shattered saplings/ferns on disk | **PASS** |  |
| 224 | DisplaySettings | Resolution & Display Mode presets active | **PASS** |  |
| 225 | DisplaySettings | RESOLUTION control in MainMenuUI | **PASS** |  |
| 226 | DisplaySettings | RESOLUTION control in RaceQuickMenuUI | **PASS** |  |
| 227 | CloudMultiplayer | Supabase 24/7 Cloud Multiplayer configured | **PASS** |  |
| 228 | CloudMultiplayer | Room-code normalization & live settings sync verified | **PASS** |  |
| 229 | CloudMultiplayer | Cross-country seq-drop & velocity interp net opt verified | **PASS** |  |
| 230 | V103Final | 4x4 terrain frustum-culled chunks active (>= 8) | **PASS** |  |
| 231 | V103Final | AI NPCs using LOD2 rigs (5.5k+7.1k tris) | **PASS** |  |
| 232 | V103Final | In-race admin shortcuts & map/bike tabs locked by default | **PASS** |  |
| 233 | V103Final | Post-race multiplayer map voting tallies winner | **PASS** |  |
| 234 | V103Final | Finish overlay includes Exit to Main Menu & 6-map vote grid | **PASS** |  |
| 235 | CloudMultiplayer | Zero service_role secret key in client | **PASS** |  |
| 236 | ReferenceUIUX | Reference palette #00E5FF & #DFFF00 in MainMenuUI | **PASS** |  |
| 237 | ReferenceUIUX | Reference palette #00E5FF & #DFFF00 in RaceQuickMenuUI | **PASS** |  |
| 238 | V101Polish | Bloom tamed (threshold >= 1.30, bloom <= 0.08) | **PASS** |  |
| 239 | V101Polish | Full multi-stage haptics suite verified | **PASS** |  |
| 240 | CrossDeviceV102 | Cross-device auto-tier, DRS & CPU IK LOD active | **PASS** |  |
| 241 | CrossDeviceV102 | Shader detail_level LOD in terrain & road shaders | **PASS** |  |
| 242 | CrossDeviceV102 | Fast 2D sky fallback when cloud_steps == 0 | **PASS** |  |
| 243 | CrossDeviceV102 | Silent audio loop CPU pausing (stream_paused) | **PASS** |  |
| 244 | CrossDeviceV102 | Dynamic Res toggle in MainMenuUI & RaceQuickMenuUI | **PASS** |  |
| 245 | SnowRiderVisibility | Rider silhouette contrast on snow active | **PASS** |  |
| 246 | VRAMCompression | >= 90% 3D textures VRAM compressed (S3TC/BPTC) | **PASS** | 740/740 |
| 247 | WorldTour2026 | TrackGuardrailBuilder.gd exists | **PASS** |  |
| 248 | WorldTour2026 | GraphicsQualityManager.gd exists | **PASS** |  |
| 249 | WorldTour2026 | Launch_Ultra_RTX_ForwardPlus.bat exists | **PASS** |  |
| 250 | WorldTour2026 | ASSETS_LICENSES.md logs Poly Haven CC0 | **PASS** |  |
| 251 | Obstacles | Mega kicker ramp parabolic jump (0.45–1.75s) | **PASS** | air=1.0 s |
| 252 | Obstacles | Mega kicker ramp zero snag crash | **PASS** |  |
| 253 | PedalSprint | High-speed pedaling spins crank (>= 2.0 rad) | **PASS** | d=5.95 rad |
| 254 | PedalSprint | Sprint speed exceeds normal pedal (+3 km/h) | **PASS** | spr=90.81 vs nrm=78.16 |
| 255 | PedalSprint | Standing SPRINT_PEDAL anim engaged | **PASS** |  |
| 256 | Stamina | Sprint drains stamina (< 85%) | **PASS** | stam=78.0% |
| 257 | Stamina | Coasting regenerates stamina (+6%) | **PASS** | regen=98.2% vs post=78.0% |
| 258 | Stamina | Exhaustion locks sprint at 0% | **PASS** |  |
| 259 | Stamina | HUD Sprint button activates sprint & drains | **PASS** |  |
| 260 | NPCRacing | 5 randomized AI rival bikers spawned | **PASS** | npc_count=5 |
| 261 | Combat | Punch/kick combat strike hits adjacent NPC | **PASS** |  |
| 262 | Stunts | Wheelie pitches nose up (> +10 deg) | **PASS** |  |
| 263 | Stunts | Stoppie pitches nose down (< -8 deg) | **PASS** |  |
| 264 | Stunts | Handbrake drift slides tail (> 6 deg) | **PASS** |  |
| 265 | Stunts | Mid-air spin accumulates yaw (> 45 deg) | **PASS** |  |
| 266 | FinishLine | Does NOT trigger finish before arch (-15m) | **PASS** |  |
| 267 | FinishLine | Triggers finish cleanly past arch (+2.5m) | **PASS** |  |
| 268 | Graphics2026 | Shader exists: bike_clearcoat_flake.gdshader | **PASS** |  |
| 269 | Graphics2026 | Shader exists: grass_instanced_wind.gdshader | **PASS** |  |
| 270 | Graphics2026 | Shader exists: wheel_spin_blur.gdshader | **PASS** |  |
| 271 | Graphics2026 | Shader exists: motion_blur_post.gdshader | **PASS** |  |
| 272 | OpenAssetsCC0 | Logged in ASSETS_LICENSES.md: boulder_01 | **PASS** |  |
| 273 | OpenAssetsCC0 | Logged in ASSETS_LICENSES.md: fern_02 | **PASS** |  |
| 274 | OpenAssetsCC0 | Logged in ASSETS_LICENSES.md: aerial_grass_rock | **PASS** |  |
| 275 | OpenAssetsCC0 | Logged in ASSETS_LICENSES.md: brown_mud_leaves_01 | **PASS** |  |
| 276 | OpenAssetsCC0 | Logged in ASSETS_LICENSES.md: snow_02 | **PASS** |  |
| 277 | MapsSweep | All 6 maps swept | **PASS** | count=6 |
| 278 | MapsSweep | MAP-ARG-01: spawned on Layer-1 road (no void) | **PASS** | gap=0.1875 m |
| 279 | MapsSweep | MAP-ARG-01: both wheels grounded at spawn | **PASS** | tire_gap=0.0021 m |
| 280 | MapsSweep | MAP-ARG-01: trees loaded (>= 500) | **PASS** | trees=1991.0 |
| 281 | MapsSweep | MAP-ARG-01: rocks loaded (>= 100) | **PASS** | rocks=155.0 |
| 282 | MapsSweep | MAP-ARG-01: shrubs loaded (>= 200) | **PASS** | shrubs=677.0 |
| 283 | MapsSweep | MAP-ARG-01: audience populated (>= 200) | **PASS** | aud=332.0 flags=38.0 tents=6.0 |
| 284 | MapsSweep | MAP-ARG-01: finish arena grounded (zero void) | **PASS** |  |
| 285 | MapsSweep | MAP-ARG-01: rocks resnapped onto terrain (> 0) | **PASS** | resnapped=155.0 |
| 286 | MapsSweep | MAP-ARG-01: tree trunk colliders (>= 500) | **PASS** | tree_cols=925.0 |
| 287 | MapsSweep | MAP-ARG-01: rock colliders == rocks | **PASS** | rock_cols=155.0 vs rocks=155.0 |
| 288 | MapsSweep | MAP-ARG-01: big obstacles grounded (>= 6) | **PASS** | obs=35.0/35.0 |
| 289 | MapsSweep | MAP-ARG-01: longer track (>= 5000m) | **PASS** | len=22187.0 m |
| 290 | MapsSweep | MAP-ARG-01: rich curves (>= 800 deg) | **PASS** | turns=9444.4 deg |
| 291 | MapsSweep | MAP-ARG-01: soft & hard guardrails populated | **PASS** | soft=1295.0 hard=1602.0 |
| 292 | RoadClearance | MAP-ARG-01: zero trees/rocks/flora intruding on road | **PASS** | intrusions=0.0 |
| 293 | MapsSweep | MAP-BGD-02: spawned on Layer-1 road (no void) | **PASS** | gap=0.2211 m |
| 294 | MapsSweep | MAP-BGD-02: both wheels grounded at spawn | **PASS** | tire_gap=0.0021 m |
| 295 | MapsSweep | MAP-BGD-02: trees loaded (>= 500) | **PASS** | trees=1691.0 |
| 296 | MapsSweep | MAP-BGD-02: rocks loaded (>= 100) | **PASS** | rocks=144.0 |
| 297 | MapsSweep | MAP-BGD-02: shrubs loaded (>= 200) | **PASS** | shrubs=679.0 |
| 298 | MapsSweep | MAP-BGD-02: audience populated (>= 200) | **PASS** | aud=265.0 flags=32.0 tents=6.0 |
| 299 | MapsSweep | MAP-BGD-02: finish arena grounded (zero void) | **PASS** |  |
| 300 | MapsSweep | MAP-BGD-02: rocks resnapped onto terrain (> 0) | **PASS** | resnapped=144.0 |
| 301 | MapsSweep | MAP-BGD-02: tree trunk colliders (>= 500) | **PASS** | tree_cols=828.0 |
| 302 | MapsSweep | MAP-BGD-02: rock colliders == rocks | **PASS** | rock_cols=144.0 vs rocks=144.0 |
| 303 | MapsSweep | MAP-BGD-02: big obstacles grounded (>= 6) | **PASS** | obs=33.0/33.0 |
| 304 | MapsSweep | MAP-BGD-02: longer track (>= 5000m) | **PASS** | len=20888.8 m |
| 305 | MapsSweep | MAP-BGD-02: rich curves (>= 800 deg) | **PASS** | turns=9671.9 deg |
| 306 | MapsSweep | MAP-BGD-02: soft & hard guardrails populated | **PASS** | soft=1364.0 hard=1390.0 |
| 307 | RoadClearance | MAP-BGD-02: zero trees/rocks/flora intruding on road | **PASS** | intrusions=0.0 |
| 308 | MapsSweep | MAP-BRA-03: spawned on Layer-1 road (no void) | **PASS** | gap=0.1853 m |
| 309 | MapsSweep | MAP-BRA-03: both wheels grounded at spawn | **PASS** | tire_gap=0.0026 m |
| 310 | MapsSweep | MAP-BRA-03: trees loaded (>= 500) | **PASS** | trees=1593.0 |
| 311 | MapsSweep | MAP-BRA-03: rocks loaded (>= 100) | **PASS** | rocks=165.0 |
| 312 | MapsSweep | MAP-BRA-03: shrubs loaded (>= 200) | **PASS** | shrubs=677.0 |
| 313 | MapsSweep | MAP-BRA-03: audience populated (>= 200) | **PASS** | aud=360.0 flags=46.0 tents=8.0 |
| 314 | MapsSweep | MAP-BRA-03: finish arena grounded (zero void) | **PASS** |  |
| 315 | MapsSweep | MAP-BRA-03: rocks resnapped onto terrain (> 0) | **PASS** | resnapped=165.0 |
| 316 | MapsSweep | MAP-BRA-03: tree trunk colliders (>= 500) | **PASS** | tree_cols=1024.0 |
| 317 | MapsSweep | MAP-BRA-03: rock colliders == rocks | **PASS** | rock_cols=165.0 vs rocks=165.0 |
| 318 | MapsSweep | MAP-BRA-03: big obstacles grounded (>= 6) | **PASS** | obs=36.0/36.0 |
| 319 | MapsSweep | MAP-BRA-03: longer track (>= 5000m) | **PASS** | len=22690.5 m |
| 320 | MapsSweep | MAP-BRA-03: rich curves (>= 800 deg) | **PASS** | turns=9209.0 deg |
| 321 | MapsSweep | MAP-BRA-03: soft & hard guardrails populated | **PASS** | soft=1361.0 hard=1600.0 |
| 322 | RoadClearance | MAP-BRA-03: zero trees/rocks/flora intruding on road | **PASS** | intrusions=0.0 |
| 323 | MapsSweep | MAP-IND-04: spawned on Layer-1 road (no void) | **PASS** | gap=0.321 m |
| 324 | MapsSweep | MAP-IND-04: both wheels grounded at spawn | **PASS** | tire_gap=0.0028 m |
| 325 | MapsSweep | MAP-IND-04: trees loaded (>= 500) | **PASS** | trees=2055.0 |
| 326 | MapsSweep | MAP-IND-04: rocks loaded (>= 100) | **PASS** | rocks=150.0 |
| 327 | MapsSweep | MAP-IND-04: shrubs loaded (>= 200) | **PASS** | shrubs=680.0 |
| 328 | MapsSweep | MAP-IND-04: audience populated (>= 200) | **PASS** | aud=250.0 flags=24.0 tents=4.0 |
| 329 | MapsSweep | MAP-IND-04: finish arena grounded (zero void) | **PASS** |  |
| 330 | MapsSweep | MAP-IND-04: rocks resnapped onto terrain (> 0) | **PASS** | resnapped=149.0 |
| 331 | MapsSweep | MAP-IND-04: tree trunk colliders (>= 500) | **PASS** | tree_cols=937.0 |
| 332 | MapsSweep | MAP-IND-04: rock colliders == rocks | **PASS** | rock_cols=150.0 vs rocks=150.0 |
| 333 | MapsSweep | MAP-IND-04: big obstacles grounded (>= 6) | **PASS** | obs=36.0/36.0 |
| 334 | MapsSweep | MAP-IND-04: longer track (>= 5000m) | **PASS** | len=23482.5 m |
| 335 | MapsSweep | MAP-IND-04: rich curves (>= 800 deg) | **PASS** | turns=10178.8 deg |
| 336 | MapsSweep | MAP-IND-04: soft & hard guardrails populated | **PASS** | soft=1578.0 hard=1546.0 |
| 337 | RoadClearance | MAP-IND-04: zero trees/rocks/flora intruding on road | **PASS** | intrusions=0.0 |
| 338 | MapsSweep | MAP-ITA-05: spawned on Layer-1 road (no void) | **PASS** | gap=0.1852 m |
| 339 | MapsSweep | MAP-ITA-05: both wheels grounded at spawn | **PASS** | tire_gap=0.0029 m |
| 340 | MapsSweep | MAP-ITA-05: trees loaded (>= 500) | **PASS** | trees=1919.0 |
| 341 | MapsSweep | MAP-ITA-05: rocks loaded (>= 100) | **PASS** | rocks=185.0 |
| 342 | MapsSweep | MAP-ITA-05: shrubs loaded (>= 200) | **PASS** | shrubs=679.0 |
| 343 | MapsSweep | MAP-ITA-05: audience populated (>= 200) | **PASS** | aud=342.0 flags=38.0 tents=6.0 |
| 344 | MapsSweep | MAP-ITA-05: finish arena grounded (zero void) | **PASS** |  |
| 345 | MapsSweep | MAP-ITA-05: rocks resnapped onto terrain (> 0) | **PASS** | resnapped=184.0 |
| 346 | MapsSweep | MAP-ITA-05: tree trunk colliders (>= 500) | **PASS** | tree_cols=880.0 |
| 347 | MapsSweep | MAP-ITA-05: rock colliders == rocks | **PASS** | rock_cols=185.0 vs rocks=185.0 |
| 348 | MapsSweep | MAP-ITA-05: big obstacles grounded (>= 6) | **PASS** | obs=35.0/35.0 |
| 349 | MapsSweep | MAP-ITA-05: longer track (>= 5000m) | **PASS** | len=21884.5 m |
| 350 | MapsSweep | MAP-ITA-05: rich curves (>= 800 deg) | **PASS** | turns=10076.3 deg |
| 351 | MapsSweep | MAP-ITA-05: soft & hard guardrails populated | **PASS** | soft=1173.0 hard=1718.0 |
| 352 | RoadClearance | MAP-ITA-05: zero trees/rocks/flora intruding on road | **PASS** | intrusions=0.0 |
| 353 | MapsSweep | MAP-ENG-06: spawned on Layer-1 road (no void) | **PASS** | gap=0.2021 m |
| 354 | MapsSweep | MAP-ENG-06: both wheels grounded at spawn | **PASS** | tire_gap=0.0019 m |
| 355 | MapsSweep | MAP-ENG-06: trees loaded (>= 500) | **PASS** | trees=1912.0 |
| 356 | MapsSweep | MAP-ENG-06: rocks loaded (>= 100) | **PASS** | rocks=174.0 |
| 357 | MapsSweep | MAP-ENG-06: shrubs loaded (>= 200) | **PASS** | shrubs=678.0 |
| 358 | MapsSweep | MAP-ENG-06: audience populated (>= 200) | **PASS** | aud=288.0 flags=34.0 tents=6.0 |
| 359 | MapsSweep | MAP-ENG-06: finish arena grounded (zero void) | **PASS** |  |
| 360 | MapsSweep | MAP-ENG-06: rocks resnapped onto terrain (> 0) | **PASS** | resnapped=174.0 |
| 361 | MapsSweep | MAP-ENG-06: tree trunk colliders (>= 500) | **PASS** | tree_cols=1044.0 |
| 362 | MapsSweep | MAP-ENG-06: rock colliders == rocks | **PASS** | rock_cols=174.0 vs rocks=174.0 |
| 363 | MapsSweep | MAP-ENG-06: big obstacles grounded (>= 6) | **PASS** | obs=34.0/34.0 |
| 364 | MapsSweep | MAP-ENG-06: longer track (>= 5000m) | **PASS** | len=21382.2 m |
| 365 | MapsSweep | MAP-ENG-06: rich curves (>= 800 deg) | **PASS** | turns=9408.6 deg |
| 366 | MapsSweep | MAP-ENG-06: soft & hard guardrails populated | **PASS** | soft=1283.0 hard=1480.0 |
| 367 | RoadClearance | MAP-ENG-06: zero trees/rocks/flora intruding on road | **PASS** | intrusions=0.0 |
| 368 | MapsSweep | Distinct track lengths across maps (>= 5) | **PASS** | lengths=[20890.0, 21380.0, 21880.0, 22190.0, 22690.0, 23480.0] |
| 369 | MapsSweep | Distinct default weather across maps (>= 3) | **PASS** | weathers=['alpine_snow', 'clear', 'overcast', 'valley_fog', 'wet_mud'] |
| 370 | MapsSweep | Organic varied audience counts per map (>= 4 distinct) | **PASS** | counts=[250.0, 265.0, 288.0, 332.0, 342.0, 360.0] |
| 371 | DominationPolish | Distinct per-map cinematic color grades (6/6) | **PASS** | grades=['Cold Himalayan Summit Cinema', 'Dolomite Warm Limestone & Storm', 'Moody Lake District Wet Slate', 'Patagonian Golden Alpine', 'Tropical Emerald & Laterite Film', 'Vibrant Sun-Drenched Freeride'] |
| 372 | DominationPolish | Distinct per-map White Balance Kelvin (>= 5) | **PASS** | wb_k=[5300.0, 5450.0, 5750.0, 5950.0, 6550.0, 6800.0] |
| 373 | Graphics2026 | ACES Filmic tonemapping enabled | **PASS** |  |
| 374 | Graphics2026 | Cool sky ambient bounce active | **PASS** |  |
| 375 | Graphics2026 | Height valley fog & 3D mist active | **PASS** |  |
| 376 | Graphics2026 | Volumetric cloud sky shader active | **PASS** |  |
| 377 | Graphics2026 | Glow HDR threshold (>= 1.05) | **PASS** | thr=1.52 |
| 378 | Graphics2026 | Sun shadows 4 parallel splits | **PASS** |  |
| 379 | Graphics2026 | Structure lights (>= 6) | **PASS** | lights=22 |
| 380 | Graphics2026 | Volumetric god-ray light beams (>= 3) | **PASS** | beams=10 |
| 381 | Graphics2026 | Multi-layer PBR terrain & road shaders | **PASS** |  |
| 382 | Graphics2026 | Towering trees max height (>= 18m) | **PASS** | max_h=38.9 m |
| 383 | Graphics2026 | Rider PBR materials upgraded (>= 6) | **PASS** | count=11 |
| 384 | Graphics2026 | Bike PBR materials upgraded (>= 8) | **PASS** | count=39 |
| 385 | Screenshots | All 8 screenshots recorded | **PASS** | count=8 |
| 386 | Screenshots | Valid PNG: 01_riding_side_ortho.png | **PASS** | 1186 KB |
| 387 | Screenshots | Valid PNG: 02_cockpit_grip_braking.png | **PASS** | 1165 KB |
| 388 | Screenshots | Valid PNG: 03_startline_straddle.png | **PASS** | 1203 KB |
| 389 | Screenshots | Valid PNG: 04_downhill_riding_mud_puddles.png | **PASS** | 784 KB |
| 390 | Screenshots | Valid PNG: 05_airborne_whip_jump.png | **PASS** | 1181 KB |
| 391 | Screenshots | Valid PNG: 06_offbike_walk_push.png | **PASS** | 1168 KB |
| 392 | Screenshots | Valid PNG: 07_crash_ragdoll_tumble.png | **PASS** | 1037 KB |
| 393 | Screenshots | Valid PNG: 08_podium_victory_snow.png | **PASS** | 456 KB |
| 394 | WorldShots | All 9 world/UI/contact shots recorded | **PASS** | count=9 |
| 395 | WorldShots | Valid PNG: map_01_ARG.png | **PASS** | 1132 KB |
| 396 | WorldShots | Valid PNG: map_02_BGD.png | **PASS** | 999 KB |
| 397 | WorldShots | Valid PNG: map_03_BRA.png | **PASS** | 1027 KB |
| 398 | WorldShots | Valid PNG: map_04_IND.png | **PASS** | 1143 KB |
| 399 | WorldShots | Valid PNG: map_05_ITA.png | **PASS** | 961 KB |
| 400 | WorldShots | Valid PNG: map_06_ENG.png | **PASS** | 899 KB |
| 401 | WorldShots | Valid PNG: 09_finish_arena_audience.png | **PASS** | 628 KB |
| 402 | WorldShots | Valid PNG: 10_contact_closeup_tires_boots.png | **PASS** | 1289 KB |
| 403 | WorldShots | Valid PNG: 11_weather_ui_switch.png | **PASS** | 698 KB |
| 404 | MidTrackShots | All 6 mid-track shots recorded | **PASS** | count=6 |
| 405 | MidTrackShots | Valid PNG: mid_01_ARG.png | **PASS** | 1154 KB |
| 406 | MidTrackShots | Valid PNG: mid_02_BGD.png | **PASS** | 1226 KB |
| 407 | MidTrackShots | Valid PNG: mid_03_BRA.png | **PASS** | 1454 KB |
| 408 | MidTrackShots | Valid PNG: mid_04_IND.png | **PASS** | 932 KB |
| 409 | MidTrackShots | Valid PNG: mid_05_ITA.png | **PASS** | 1129 KB |
| 410 | MidTrackShots | Valid PNG: mid_06_ENG.png | **PASS** | 1021 KB |
| 411 | Screenshots | INTERACTION_PHYSICS_SHOWCASE.png exists | **PASS** |  |
| 412 | WorldShots | WORLD_BIOMES_AUDIENCE_SHOWCASE.png exists | **PASS** |  |
| 413 | MidTrackShots | MIDTRACK_BIOMES_SHOWCASE.png exists | **PASS** |  |
| 414 | CodeQuality | No deprecated API in DownhillBikePhysics.gd | **PASS** |  |
