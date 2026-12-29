# Downhill Racing 2027 — Character & Bike Interaction, Animations & Physics Audit

**Score: 492/494 PASS** (2 FAILED)

| # | Category | Test | Status | Detail |
|---|----------|------|--------|--------|
| 1 | Scripts | Exists: systems/racer/BikeRigDriver.gd | **PASS** | 11477 B |
| 2 | Scripts | Exists: systems/racer/TwoBoneIK.gd | **PASS** | 17625 B |
| 3 | Scripts | Exists: systems/racer/RiderAnimationController.gd | **PASS** | 58904 B |
| 4 | Scripts | Exists: systems/racer/RacerRigController.gd | **PASS** | 27140 B |
| 5 | Scripts | Exists: systems/racer/RacerCameraRig.gd | **PASS** | 15961 B |
| 6 | Scripts | Exists: systems/race/NPCRacer.gd | **PASS** | 28794 B |
| 7 | Scripts | Exists: systems/race/NPCRacerManager.gd | **PASS** | 9114 B |
| 8 | Scripts | Exists: systems/physics/DownhillBikePhysics.gd | **PASS** | 63473 B |
| 9 | Scripts | Exists: systems/physics/OffBikeCharacterController.gd | **PASS** | 6036 B |
| 10 | Scripts | Exists: systems/physics/CrashPhysicsController.gd | **PASS** | 11549 B |
| 11 | Scripts | Exists: systems/physics/WheelSurfaceVFX.gd | **PASS** | 8849 B |
| 12 | Scripts | Exists: systems/core/GraphicsQualityManager.gd | **PASS** | 20285 B |
| 13 | Scripts | Exists: systems/core/ControllerInputSetup.gd | **PASS** | 8785 B |
| 14 | Scripts | Exists: systems/core/ControllerHaptics.gd | **PASS** | 8258 B |
| 15 | Scripts | Exists: systems/audio/DownhillAudioEngine.gd | **PASS** | 27177 B |
| 16 | Scripts | Exists: systems/net/SupabaseMultiplayerClient.gd | **PASS** | 13443 B |
| 17 | Scripts | Exists: systems/net/MultiplayerManager.gd | **PASS** | 33662 B |
| 18 | Scripts | Exists: systems/world/TrackGeoUtil.gd | **PASS** | 3140 B |
| 19 | Scripts | Exists: systems/world/WorldContinuityBuilder.gd | **PASS** | 71157 B |
| 20 | Scripts | Exists: systems/world/RaceAudienceSystem.gd | **PASS** | 57263 B |
| 21 | Scripts | Exists: systems/world/MapLoader.gd | **PASS** | 198101 B |
| 22 | Scripts | Exists: scenes/RaceQuickMenuUI.gd | **PASS** | 84258 B |
| 23 | Scripts | Exists: scenes/MainMenuUI.gd | **PASS** | 96176 B |
| 24 | Scripts | Exists: scenes/RiderBikeInteractionTest.gd | **PASS** | 216616 B |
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
| 54 | InputMap | Action defined: trick_spin_left | **PASS** |  |
| 55 | InputMap | Action defined: trick_spin_right | **PASS** |  |
| 56 | InputMap | Action defined: stunt_special | **PASS** |  |
| 57 | InputMap | Action defined: attack_punch_l | **PASS** |  |
| 58 | InputMap | Action defined: attack_punch_r | **PASS** |  |
| 59 | InputMap | Action defined: attack_kick_l | **PASS** |  |
| 60 | InputMap | Action defined: attack_kick_r | **PASS** |  |
| 61 | Assets | 6 upgraded character dirs present | **PASS** | count=6 |
| 62 | Assets | 6 upgraded bike dirs present | **PASS** | count=6 |
| 63 | BikeSockets | Sockets manifest: BIKE-001_pessi_penlassino | **PASS** |  |
| 64 | BikeSockets | Sockets manifest: BIKE-002_shahi_padnan | **PASS** |  |
| 65 | BikeSockets | Sockets manifest: BIKE-003_tassi_junior | **PASS** |  |
| 66 | BikeSockets | Sockets manifest: BIKE-004_samira_samiri | **PASS** |  |
| 67 | BikeSockets | Sockets manifest: BIKE-005_anito_papareo | **PASS** |  |
| 68 | BikeSockets | Sockets manifest: BIKE-006_rijlo_puff | **PASS** |  |
| 69 | CharGLB | Character GLB present: CHAR-001_pessi_penlassino | **PASS** |  |
| 70 | CharGLB | Character GLB present: CHAR-002_shahi_padnan | **PASS** |  |
| 71 | CharGLB | Character GLB present: CHAR-003_tassi_junior | **PASS** |  |
| 72 | CharGLB | Character GLB present: CHAR-004_samira_samiri | **PASS** |  |
| 73 | CharGLB | Character GLB present: CHAR-005_anito_papareo | **PASS** |  |
| 74 | CharGLB | Character GLB present: CHAR-006_rijlo_puff | **PASS** |  |
| 75 | Telemetry | interaction_telemetry.json exists | **PASS** | renderer=gl_compatibility |
| 76 | Telemetry | Renderer ran on gl_compatibility | **PASS** | gl_compatibility |
| 77 | VehicleAnim | State exercised: START_STRADDLE | **PASS** |  |
| 78 | VehicleAnim | State exercised: MOUNT_BIKE | **PASS** |  |
| 79 | VehicleAnim | State exercised: DISMOUNT_BIKE | **PASS** |  |
| 80 | VehicleAnim | State exercised: ATTACK_COAST | **PASS** |  |
| 81 | VehicleAnim | State exercised: SEATED_CRUISE | **PASS** |  |
| 82 | VehicleAnim | State exercised: SPRINT_PEDAL | **PASS** |  |
| 83 | VehicleAnim | State exercised: CORNER_LEAN | **PASS** |  |
| 84 | VehicleAnim | State exercised: HARD_BRAKING | **PASS** |  |
| 85 | VehicleAnim | State exercised: MANUAL_WHEELIE | **PASS** |  |
| 86 | VehicleAnim | State exercised: BUNNY_HOP_PRELOAD | **PASS** |  |
| 87 | VehicleAnim | State exercised: AIRBORNE_NEUTRAL | **PASS** |  |
| 88 | VehicleAnim | State exercised: AIRBORNE_WHIP | **PASS** |  |
| 89 | VehicleAnim | State exercised: LANDING_ABSORB | **PASS** |  |
| 90 | VehicleAnim | State exercised: CRASH_RAGDOLL | **PASS** |  |
| 91 | VehicleAnim | State exercised: STOPPIE_ENDO | **PASS** |  |
| 92 | VehicleAnim | State exercised: HANDBRAKE_DRIFT | **PASS** |  |
| 93 | VehicleAnim | State exercised: AIRBORNE_SUPERMAN | **PASS** |  |
| 94 | VehicleAnim | State exercised: AIRBORNE_NO_HANDER | **PASS** |  |
| 95 | NonVehicleAnim | State exercised: OFF_IDLE | **PASS** |  |
| 96 | NonVehicleAnim | State exercised: OFF_WALK | **PASS** |  |
| 97 | NonVehicleAnim | State exercised: OFF_RUN | **PASS** |  |
| 98 | NonVehicleAnim | State exercised: OFF_PUSH_BIKE | **PASS** |  |
| 99 | NonVehicleAnim | State exercised: OFF_JUMP | **PASS** |  |
| 100 | NonVehicleAnim | State exercised: OFF_GET_UP | **PASS** |  |
| 101 | NonVehicleAnim | State exercised: OFF_VICTORY | **PASS** |  |
| 102 | NonVehicleAnim | State exercised: OFF_LOOK_BACK | **PASS** |  |
| 103 | IK | All 6 rider+bike pairs tested | **PASS** | count=6 |
| 104 | IK | Contact <= 0.08m: CHAR-001_pessi_penlassino | **PASS** | HL=0.0 HR=0.0 FL=0.0 FR=0.0 max=0.0 |
| 105 | IK | Contact <= 0.08m: CHAR-002_shahi_padnan | **PASS** | HL=0.0 HR=0.0 FL=0.0 FR=0.0 max=0.0 |
| 106 | IK | Contact <= 0.08m: CHAR-003_tassi_junior | **PASS** | HL=0.0 HR=0.0 FL=0.0 FR=0.0 max=0.0 |
| 107 | IK | Contact <= 0.08m: CHAR-004_samira_samiri | **PASS** | HL=0.0 HR=0.0 FL=0.0 FR=0.0 max=0.0 |
| 108 | IK | Contact <= 0.08m: CHAR-005_anito_papareo | **PASS** | HL=0.0 HR=0.0 FL=0.0 FR=0.0 max=0.0 |
| 109 | IK | Contact <= 0.08m: CHAR-006_rijlo_puff | **PASS** | HL=0.0 HR=0.0 FL=0.0 FR=0.0 max=0.0 |
| 110 | WeatherGrip | dry_traction > wet_mud_traction | **PASS** | 1.0 vs 0.7126 |
| 111 | WeatherGrip | wet_mud_traction > snow_traction | **PASS** | 0.7126 vs 0.5908 |
| 112 | WeatherGrip | dry_lateral > snow_lateral | **PASS** |  |
| 113 | Physics | Zero NaNs during live simulation | **PASS** | nan=0 |
| 114 | Physics | Bike achieved downhill speed (>15 km/h) | **PASS** | 69.19 km/h |
| 115 | Physics | Front suspension compressed (>0.01 m) | **PASS** | 0.0201 m |
| 116 | Physics | Rear suspension compressed (>0.01 m) | **PASS** | 0.0686 m |
| 117 | Physics | Bunny-hop achieved airtime (>0.38 s) | **PASS** | 0.717 s |
| 118 | Physics | Off-bike walk displaced (>0.5 m) | **PASS** | 1.893 m |
| 119 | Physics | Off-bike jump lifted (>0.25 m) | **PASS** | 1.086 m |
| 120 | Ragdoll | Ragdoll displaced (>0.4 m) | **PASS** | 3.28 m |
| 121 | Ragdoll | Ragdoll zero NaNs | **PASS** | nan=0 |
| 122 | Ragdoll | Ragdoll pelvis world pos recorded | **PASS** | [-626.57, 696.87, 543.7] |
| 123 | Grounding | Static bike both wheels grounded (Y/Y) | **PASS** |  |
| 124 | Grounding | Zero wheel sink across all modes (<= 0.045m) | **PASS** | max=0.038 m |
| 125 | Grounding | Zero wheel sink during crash tumble (<= 0.045m) | **PASS** | max=0.0111 m |
| 126 | RoadFlush | Road flush with terrain (<= 0.15m) | **PASS** | delta=0.1419 m |
| 127 | DrivePhysics | W-drive reaches >= 24 km/h | **PASS** | 69.19 km/h |
| 128 | DrivePhysics | W-drive zero unwanted jumps | **PASS** | jumps=0 |
| 129 | DrivePhysics | W-drive zero spurious crash | **PASS** |  |
| 130 | ChaseCam | Steering turns bike >= 15 deg | **PASS** | 35.0 deg |
| 131 | ChaseCam | Chase camera stays locked behind bike (>= 0.80) | **PASS** | dot=0.981 |
| 132 | OffBikeAnim | OFF_IDLE arms relaxed below shoulders | **PASS** |  |
| 133 | Ragdoll | 11-body IK human ragdoll active | **PASS** | count=11 |
| 134 | IK | Push-bike hand IK <= 0.12m | **PASS** | max=0.0 |
| 135 | StateMachine | Crash recovery -> visible OFF_GET_UP | **PASS** |  |
| 136 | StateMachine | Load pair during crash safe (no dangling skel) | **PASS** |  |
| 137 | Contact | Compressed-suspension tire gap <= 0.04m | **PASS** | gap=0.0042 m |
| 138 | Contact | Boot sole contact error <= 0.04m | **PASS** | err=0.0103 m |
| 139 | World | Camera far >= 9000m (no mountain clipping) | **PASS** | far=9500.0 m |
| 140 | Biomechanics | Left turn leans LEFT (roll >= +16 deg) | **PASS** | roll=29.7 deg |
| 141 | Biomechanics | Left turn yaws LEFT (> +10 deg) | **PASS** | yaw=35.0 deg |
| 142 | Biomechanics | Right turn leans RIGHT (roll <= -16 deg) | **PASS** | roll=-29.7 deg |
| 143 | Drivetrain | Pedaling spins crankset (> 1.5 rad) | **PASS** | d=7.47 rad |
| 144 | Drivetrain | Freewheel coasts cleanly (< 40% pedal rate) | **PASS** | coast=0.36 vs ped=7.47 |
| 145 | Braking | Front fork dives under braking (+15mm) | **PASS** | brk=0.1514 vs cst=0.0 |
| 146 | Collisions | Finish chevrons point FORWARD | **PASS** |  |
| 147 | Collisions | Podium blocks bike solidly | **PASS** |  |
| 148 | Collisions | Podium blocks off-bike rider solidly | **PASS** |  |
| 149 | Collisions | Boulder convex collider blocks/supports rider | **PASS** |  |
| 150 | ProofShots | Valid PNG: 13_corner_lean_left.png | **PASS** | 1104 KB |
| 151 | ProofShots | Valid PNG: 13b_corner_lean_right.png | **PASS** | 915 KB |
| 152 | ProofShots | Valid PNG: 14_offbike_walk_hands_feet.png | **PASS** | 1277 KB |
| 153 | ProofShots | Valid PNG: 15_3d_trees_shrubs_rocks_fences.png | **PASS** | 1163 KB |
| 154 | ProofShots | Valid PNG: 16_mega_obstacle_ramp.png | **PASS** | 1340 KB |
| 155 | ProofShots | Valid PNG: 17_pedaling_and_sprint_stamina.png | **PASS** | 1387 KB |
| 156 | ProofShots | Valid PNG: 18_pause_menu_aaa.png | **PASS** | 829 KB |
| 157 | ProofShots | Valid PNG: 19_guardrails_soft_hard.png | **PASS** | 1380 KB |
| 158 | ProofShots | Valid PNG: 20_npc_race_start_countdown.png | **PASS** | 1096 KB |
| 159 | ProofShots | Valid PNG: 21_stunts_combat_wheelie_stoppie.png | **PASS** | 1367 KB |
| 160 | ProofShots | Valid PNG: 22_main_menu_home.png | **PASS** | 893 KB |
| 161 | ProofShots | Valid PNG: 23_select_track_worldmap.png | **PASS** | 440 KB |
| 162 | ProofShots | Valid PNG: 24_garage_bike_character.png | **PASS** | 684 KB |
| 163 | ProofShots | Valid PNG: 25_ultra_graphics_vfx_blur.png | **PASS** | 1309 KB |
| 164 | ProofShots | Valid PNG: 26_multiplayer_lobby_menu.png | **PASS** | 628 KB |
| 165 | ProofShots | Valid PNG: 27_indepth_graphics_options.png | **PASS** | 558 KB |
| 166 | ProofShots | Valid PNG: 28_pro_camera_ai_combat.png | **PASS** | 1356 KB |
| 167 | AAAUpgrade | AI combat hits player + camera shake | **PASS** |  |
| 168 | Combat | Heavy kick triggers real NPC knockdown | **PASS** |  |
| 169 | NPCRacing | All 5 AI rivals have distinct rider traits | **PASS** |  |
| 170 | NPCRacing | AI pack paces competitively (no stragglers) | **PASS** |  |
| 171 | PerfOptimization | Zero positional shadow lights in track | **PASS** |  |
| 172 | AAAUpgrade | Tight zero-lag Pro Action Chase Camera (2.4–3.55m) | **PASS** | xz_lag=0.005 m |
| 173 | AAAUpgrade | Full bike rear tire unclipped inside chase frame | **PASS** |  |
| 174 | ReferenceUIUX | Zoomed auto-rotating clipped minimap active | **PASS** |  |
| 175 | AAAUpgrade | Color Grading 1D LUT active on Environment | **PASS** |  |
| 176 | AAAUpgrade | Multiplayer Create Lobby ENet server live | **PASS** |  |
| 177 | AAAUpgrade | Xbox & PlayStation joypad bindings (>= 18 actions) | **PASS** |  |
| 178 | DominationPolish | Anisotropic filtering active (4x default) | **PASS** |  |
| 179 | DominationPolish | Anti-aliasing active (FXAA default) | **PASS** |  |
| 180 | DominationPolish | FPS counter hidden by default | **PASS** |  |
| 181 | DominationPolish | Sound engine loaded >= 30 clips (4 MP3 BGM + 9 voices) | **PASS** |  |
| 182 | CustomAudio2026 | Custom audio suite live (BGM/SFX/Voices/Rain+Thunder) | **PASS** |  |
| 183 | DominationPolish | Controller haptics pulses fire on impacts | **PASS** |  |
| 184 | DominationPolish | Stylized logo, crest & keyart loaded | **PASS** |  |
| 185 | DominationPolish | COLOR GRADING LUT removed from MainMenuUI | **PASS** |  |
| 186 | DominationPolish | COLOR GRADING LUT removed from RaceQuickMenuUI | **PASS** |  |
| 187 | DominationPolish | Anisotropic sampler in road_wet_puddles.gdshader | **PASS** |  |
| 188 | DominationPolish | Anisotropic sampler in terrain_splat_v3.gdshader | **PASS** |  |
| 189 | DominationPolish | Anisotropic sampler in bike_clearcoat_flake.gdshader | **PASS** |  |
| 190 | DominationPolish | Anisotropic sampler in rider_fabric_pbr.gdshader | **PASS** |  |
| 191 | AudioAssets | BGM MP3 exists: bgm_track_01.mp3 | **PASS** | 4781 KB |
| 192 | AudioAssets | BGM MP3 exists: bgm_track_02.mp3 | **PASS** | 4680 KB |
| 193 | AudioAssets | BGM MP3 exists: bgm_track_03.mp3 | **PASS** | 4813 KB |
| 194 | AudioAssets | BGM MP3 exists: bgm_track_04.mp3 | **PASS** | 4594 KB |
| 195 | AudioAssets | WAV exists: sfx_punch_hit.wav | **PASS** | 97 KB |
| 196 | AudioAssets | WAV exists: sfx_kick_hit.wav | **PASS** | 105 KB |
| 197 | AudioAssets | WAV exists: sfx_bike_collision.wav | **PASS** | 158 KB |
| 198 | AudioAssets | WAV exists: sfx_bike_bump.wav | **PASS** | 83 KB |
| 199 | AudioAssets | WAV exists: sfx_bike_ride_loop.wav | **PASS** | 2308 KB |
| 200 | AudioAssets | WAV exists: sfx_rain_loop.wav | **PASS** | 1636 KB |
| 201 | AudioAssets | WAV exists: sfx_rain_thunder_loop.wav | **PASS** | 4754 KB |
| 202 | AudioAssets | WAV exists: sfx_bike_midair_launch.wav | **PASS** | 236 KB |
| 203 | AudioAssets | WAV exists: sfx_bike_midair_loop.wav | **PASS** | 144 KB |
| 204 | AudioAssets | WAV exists: sfx_thunder_crack.wav | **PASS** | 1076 KB |
| 205 | AudioAssets | WAV exists: sfx_voice_male_pass.wav | **PASS** | 304 KB |
| 206 | AudioAssets | WAV exists: sfx_voice_female_pass.wav | **PASS** | 294 KB |
| 207 | AudioAssets | WAV exists: sfx_voice_male_combat.wav | **PASS** | 270 KB |
| 208 | AudioAssets | WAV exists: sfx_voice_female_combat.wav | **PASS** | 189 KB |
| 209 | AudioAssets | WAV exists: sfx_voice_you_win.wav | **PASS** | 213 KB |
| 210 | AudioAssets | WAV exists: sfx_voice_cd_3.wav | **PASS** | 120 KB |
| 211 | AudioAssets | WAV exists: sfx_voice_cd_2.wav | **PASS** | 120 KB |
| 212 | AudioAssets | WAV exists: sfx_voice_cd_1.wav | **PASS** | 137 KB |
| 213 | AudioAssets | WAV exists: sfx_voice_cd_go.wav | **PASS** | 155 KB |
| 214 | AudioAssets | WAV exists: sfx_freewheel_hub_loop.wav | **PASS** | 82 KB |
| 215 | AudioAssets | WAV exists: sfx_tire_dirt_loop.wav | **PASS** | 196 KB |
| 216 | AudioAssets | WAV exists: sfx_landing_thud.wav | **PASS** | 38 KB |
| 217 | AudioAssets | WAV exists: sfx_finish_fanfare.wav | **PASS** | 142 KB |
| 218 | StylizedArt | Art PNG exists: logo_downhill_2027.png | **PASS** | 213 KB |
| 219 | StylizedArt | Art PNG exists: emblem_world_tour.png | **PASS** | 115 KB |
| 220 | StylizedArt | Art PNG exists: keyart_hero_banner.png | **PASS** | 1724 KB |
| 221 | PerfOptimization | Decimated photo-scanned GLB exists: boulder_01_opt.glb | **PASS** | 2208 KB |
| 222 | PerfOptimization | Decimated photo-scanned GLB exists: dead_tree_trunk_opt.glb | **PASS** | 1824 KB |
| 223 | TreeArtifactsFixed | Shattered fir_sapling_opt removed from MapLoader | **PASS** |  |
| 224 | TreeArtifactsFixed | Shattered fern_02_opt removed from MapLoader | **PASS** |  |
| 225 | TreeArtifactsFixed | Zero shattered saplings/ferns on disk | **PASS** |  |
| 226 | DisplaySettings | Resolution & Display Mode presets active | **PASS** |  |
| 227 | DisplaySettings | RESOLUTION control in MainMenuUI | **PASS** |  |
| 228 | DisplaySettings | RESOLUTION control in RaceQuickMenuUI | **PASS** |  |
| 229 | CloudMultiplayer | Supabase 24/7 Cloud Multiplayer configured | **PASS** |  |
| 230 | CloudMultiplayer | Room-code normalization & live settings sync verified | **PASS** |  |
| 231 | CloudMultiplayer | Cross-country seq-drop & velocity interp net opt verified | **PASS** |  |
| 232 | V103Final | 4x4 terrain frustum-culled chunks active (>= 8) | **PASS** |  |
| 233 | V103Final | AI NPCs using LOD2 rigs (5.5k+7.1k tris) | **PASS** |  |
| 234 | V103Final | In-race admin shortcuts & map/bike tabs locked by default | **PASS** |  |
| 235 | V103Final | Post-race multiplayer map voting tallies winner | **PASS** |  |
| 236 | V103Final | Finish overlay includes Exit to Main Menu & 6-map vote grid | **PASS** |  |
| 237 | CloudMultiplayer | Zero service_role secret key in client | **PASS** |  |
| 238 | ReferenceUIUX | Reference palette #00E5FF & #DFFF00 in MainMenuUI | **PASS** |  |
| 239 | ReferenceUIUX | Reference palette #00E5FF & #DFFF00 in RaceQuickMenuUI | **PASS** |  |
| 240 | V101Polish | Bloom tamed (threshold >= 1.30, bloom <= 0.08) | **PASS** |  |
| 241 | V101Polish | Full multi-stage haptics suite verified | **PASS** |  |
| 242 | CrossDeviceV102 | Cross-device auto-tier, DRS & CPU IK LOD active | **PASS** |  |
| 243 | CrossDeviceV102 | Shader detail_level LOD in terrain & road shaders | **PASS** |  |
| 244 | CrossDeviceV102 | Fast 2D sky fallback when cloud_steps == 0 | **PASS** |  |
| 245 | CrossDeviceV102 | Silent audio loop CPU pausing (stream_paused) | **PASS** |  |
| 246 | CrossDeviceV102 | Dynamic Res toggle in MainMenuUI & RaceQuickMenuUI | **PASS** |  |
| 247 | SnowRiderVisibility | Rider silhouette contrast on snow active | **PASS** |  |
| 248 | VRAMCompression | >= 90% 3D textures VRAM compressed (S3TC/BPTC) | **PASS** | 740/740 |
| 249 | WorldTour2026 | TrackGuardrailBuilder.gd exists | **PASS** |  |
| 250 | WorldTour2026 | GraphicsQualityManager.gd exists | **PASS** |  |
| 251 | FixedLightingV106 | RTX launcher & UI branding removed | **PASS** |  |
| 252 | FixedLightingV106 | ext_canyon_pbr.gdshader exists | **PASS** |  |
| 253 | WorldTour2026 | ASSETS_LICENSES.md logs Poly Haven CC0 | **PASS** |  |
| 254 | Obstacles | Mega kicker ramp parabolic jump (0.45–1.75s) | **PASS** | air=0.95 s |
| 255 | Obstacles | Mega kicker ramp zero snag crash | **PASS** |  |
| 256 | PedalSprint | High-speed pedaling spins crank (>= 2.0 rad) | **PASS** | d=5.95 rad |
| 257 | PedalSprint | Sprint speed exceeds normal pedal (+3 km/h) | **PASS** | spr=106.74 vs nrm=88.4 |
| 258 | PedalSprint | Standing SPRINT_PEDAL anim engaged | **PASS** |  |
| 259 | Stamina | Sprint drains stamina (< 85%) | **PASS** | stam=78.0% |
| 260 | Stamina | Coasting regenerates stamina (+6%) | **PASS** | regen=98.2% vs post=78.0% |
| 261 | Stamina | Exhaustion locks sprint at 0% | **PASS** |  |
| 262 | Stamina | HUD Sprint button activates sprint & drains | **PASS** |  |
| 263 | NPCRacing | 5 randomized AI rival bikers spawned | **PASS** | npc_count=5 |
| 264 | Combat | Punch/kick combat strike hits adjacent NPC | **PASS** |  |
| 265 | Combat | Oriented 3D combat hitbox misses wrong side & out-of-reach | **PASS** |  |
| 266 | Stunts | Wheelie pitches nose up (> +10 deg) | **PASS** |  |
| 267 | Stunts | Stoppie pitches nose down (< -8 deg) | **PASS** |  |
| 268 | Stunts | Handbrake drift slides tail (> 6 deg) | **PASS** |  |
| 269 | Stunts | Mid-air steer (A/D) triggers ZERO stunt spin | **PASS** |  |
| 270 | Stunts | Mid-air spin key (J/L/R-Stick) accumulates yaw (> 45 deg) | **PASS** |  |
| 271 | WaterPhysics | Shallow ford drag + deep-water recovery active | **PASS** |  |
| 272 | WaterPhysics | Flowing river strong drag active | **PASS** |  |
| 273 | WaterPhysics | Road pothole dip/mini-jump & splash active | **PASS** |  |
| 274 | Collisions | Track-edge tree & rock colliders populated (> 100) | **PASS** |  |
| 275 | CloudMultiplayer | Lobby supports 2-12 riders capacity | **PASS** |  |
| 276 | Collisions | All ramps have solid Skirt_Col wall colliders | **PASS** |  |
| 277 | WorldContinuity | Tent legs extended & grounded into slopes | **PASS** |  |
| 278 | Checkpoints | Strict inside-gate pass vs outside miss logic | **PASS** |  |
| 279 | StartPlatform | 12-box grid platform & R/Y/G traffic lights live | **PASS** |  |
| 280 | CloudMultiplayer | Multiplayer standings use registered player name | **PASS** |  |
| 281 | CustomAudio2026 | Crowd cheering & booing SFX loaded | **PASS** |  |
| 282 | CustomAudio2026 | Crowd chanting loop WAV full-length (> 400k frames) | **PASS** |  |
| 283 | BikePhysics2027 | All 6 bikes unique, balanced OVR 87 (sum 435) | **PASS** |  |
| 284 | BikePhysics2027 | Uncapped gravity & terrain-driven speed physics | **PASS** |  |
| 285 | WeatherTire2027 | Rain, Heavy Rain hydroplaning & Snow tire physics | **PASS** |  |
| 286 | VisualQuality2027 | Scenic waterfalls & summit altitude fog active | **PASS** |  |
| 287 | PerfOptimization | LoadingOverlayUI & shader preloader active | **PASS** |  |
| 288 | FinishLine | Does NOT trigger finish before arch (-15m) | **PASS** |  |
| 289 | FinishLine | Triggers finish cleanly past arch (+2.5m) | **PASS** |  |
| 290 | Graphics2026 | Shader exists: bike_clearcoat_flake.gdshader | **PASS** |  |
| 291 | Graphics2026 | Shader exists: grass_instanced_wind.gdshader | **PASS** |  |
| 292 | Graphics2026 | Shader exists: wheel_spin_blur.gdshader | **PASS** |  |
| 293 | Graphics2026 | Shader exists: motion_blur_post.gdshader | **PASS** |  |
| 294 | OpenAssetsCC0 | Logged in ASSETS_LICENSES.md: boulder_01 | **PASS** |  |
| 295 | OpenAssetsCC0 | Logged in ASSETS_LICENSES.md: fern_02 | **PASS** |  |
| 296 | OpenAssetsCC0 | Logged in ASSETS_LICENSES.md: aerial_grass_rock | **PASS** |  |
| 297 | OpenAssetsCC0 | Logged in ASSETS_LICENSES.md: brown_mud_leaves_01 | **PASS** |  |
| 298 | OpenAssetsCC0 | Logged in ASSETS_LICENSES.md: snow_02 | **PASS** |  |
| 299 | MapsSweep | All 6 maps swept | **PASS** | count=6 |
| 300 | MapsSweep | MAP-ARG-01: spawned on Layer-1 road (no void) | **PASS** | gap=0.1874 m |
| 301 | MapsSweep | MAP-ARG-01: both wheels grounded at spawn | **PASS** | tire_gap=0.0022 m |
| 302 | MapsSweep | MAP-ARG-01: trees loaded (>= 500) | **PASS** | trees=1984.0 |
| 303 | MapsSweep | MAP-ARG-01: rocks loaded (>= 100) | **PASS** | rocks=144.0 |
| 304 | MapsSweep | MAP-ARG-01: shrubs loaded (>= 200) | **PASS** | shrubs=646.0 |
| 305 | MapsSweep | MAP-ARG-01: audience populated (>= 200) | **PASS** | aud=430.0 flags=82.0 tents=6.0 |
| 306 | MapsSweep | MAP-ARG-01: finish arena grounded (zero void) | **PASS** |  |
| 307 | MapsSweep | MAP-ARG-01: rocks resnapped onto terrain (> 0) | **PASS** | resnapped=144.0 |
| 308 | MapsSweep | MAP-ARG-01: tree trunk colliders (>= 500) | **PASS** | tree_cols=1004.0 |
| 309 | MapsSweep | MAP-ARG-01: rock colliders == rocks | **PASS** | rock_cols=144.0 vs rocks=144.0 |
| 310 | MapsSweep | MAP-ARG-01: big obstacles grounded (>= 6) | **PASS** | obs=13.0/13.0 |
| 311 | MapsSweep | MAP-ARG-01: 3-min track length (5000–8000m) | **PASS** | len=6153.6 m |
| 312 | MapsSweep | MAP-ARG-01: rich curves (>= 800 deg) | **PASS** | turns=1128.5 deg |
| 313 | MapsSweep | MAP-ARG-01: soft & hard guardrails populated | **PASS** | soft=727.0 hard=444.0 |
| 314 | RoadClearance | MAP-ARG-01: zero trees/rocks/flora intruding on road | **PASS** | intrusions=0.0 |
| 315 | WorldV106 | MAP-ARG-01: horizon ceiling eliminated | **PASS** |  |
| 316 | WorldV106 | MAP-ARG-01: zero road underwater | **PASS** |  |
| 317 | WorldV106 | MAP-ARG-01: non-linear up/down downhill rhythm | **PASS** |  |
| 318 | WorldV106 | MAP-ARG-01: bridges >= 3 & galleries >= 2 & fords >= 2 | **PASS** | br=3.0 gal=2.0 ford=2.0 |
| 319 | Checkpoints | MAP-ARG-01: 12-15 checkpoints populated | **PASS** | cps=14.0 |
| 320 | Collisions | MAP-ARG-01: track-edge colliders populated (> 100) | **PASS** | edge_cols=1733.0 |
| 321 | HDProps | MAP-ARG-01: HD prop ecosystem populated (>= 350 props) | **PASS** | props=759.0 |
| 322 | HDProps | MAP-ARG-01: HD prop tiered hitboxes (>= 80 colliders) | **PASS** | cols=383.0 |
| 323 | MapsSweep | MAP-BGD-02: spawned on Layer-1 road (no void) | **PASS** | gap=0.2792 m |
| 324 | MapsSweep | MAP-BGD-02: both wheels grounded at spawn | **PASS** | tire_gap=0.0029 m |
| 325 | MapsSweep | MAP-BGD-02: trees loaded (>= 500) | **PASS** | trees=1687.0 |
| 326 | MapsSweep | MAP-BGD-02: rocks loaded (>= 100) | **PASS** | rocks=122.0 |
| 327 | MapsSweep | MAP-BGD-02: shrubs loaded (>= 200) | **PASS** | shrubs=564.0 |
| 328 | MapsSweep | MAP-BGD-02: audience populated (>= 200) | **PASS** | aud=349.0 flags=72.0 tents=6.0 |
| 329 | MapsSweep | MAP-BGD-02: finish arena grounded (zero void) | **PASS** |  |
| 330 | MapsSweep | MAP-BGD-02: rocks resnapped onto terrain (> 0) | **PASS** | resnapped=122.0 |
| 331 | MapsSweep | MAP-BGD-02: tree trunk colliders (>= 500) | **PASS** | tree_cols=792.0 |
| 332 | MapsSweep | MAP-BGD-02: rock colliders == rocks | **PASS** | rock_cols=122.0 vs rocks=122.0 |
| 333 | MapsSweep | MAP-BGD-02: big obstacles grounded (>= 6) | **PASS** | obs=12.0/12.0 |
| 334 | MapsSweep | MAP-BGD-02: 3-min track length (5000–8000m) | **PASS** | len=5320.5 m |
| 335 | MapsSweep | MAP-BGD-02: rich curves (>= 800 deg) | **PASS** | turns=1077.9 deg |
| 336 | MapsSweep | MAP-BGD-02: soft & hard guardrails populated | **PASS** | soft=743.0 hard=250.0 |
| 337 | RoadClearance | MAP-BGD-02: zero trees/rocks/flora intruding on road | **PASS** | intrusions=0.0 |
| 338 | WorldV106 | MAP-BGD-02: horizon ceiling eliminated | **PASS** |  |
| 339 | WorldV106 | MAP-BGD-02: zero road underwater | **PASS** |  |
| 340 | WorldV106 | MAP-BGD-02: non-linear up/down downhill rhythm | **PASS** |  |
| 341 | WorldV106 | MAP-BGD-02: bridges >= 3 & galleries >= 2 & fords >= 2 | **PASS** | br=3.0 gal=2.0 ford=2.0 |
| 342 | Checkpoints | MAP-BGD-02: 12-15 checkpoints populated | **PASS** | cps=12.0 |
| 343 | Collisions | MAP-BGD-02: track-edge colliders populated (> 100) | **PASS** | edge_cols=1770.0 |
| 344 | HDProps | MAP-BGD-02: HD prop ecosystem populated (>= 350 props) | **PASS** | props=706.0 |
| 345 | HDProps | MAP-BGD-02: HD prop tiered hitboxes (>= 80 colliders) | **PASS** | cols=345.0 |
| 346 | MapsSweep | MAP-BRA-03: spawned on Layer-1 road (no void) | **PASS** | gap=0.1852 m |
| 347 | MapsSweep | MAP-BRA-03: both wheels grounded at spawn | **PASS** | tire_gap=0.0026 m |
| 348 | MapsSweep | MAP-BRA-03: trees loaded (>= 500) | **PASS** | trees=1589.0 |
| 349 | MapsSweep | MAP-BRA-03: rocks loaded (>= 100) | **PASS** | rocks=151.0 |
| 350 | MapsSweep | MAP-BRA-03: shrubs loaded (>= 200) | **PASS** | shrubs=570.0 |
| 351 | MapsSweep | MAP-BRA-03: audience populated (>= 200) | **PASS** | aud=458.0 flags=90.0 tents=8.0 |
| 352 | MapsSweep | MAP-BRA-03: finish arena grounded (zero void) | **PASS** |  |
| 353 | MapsSweep | MAP-BRA-03: rocks resnapped onto terrain (> 0) | **PASS** | resnapped=151.0 |
| 354 | MapsSweep | MAP-BRA-03: tree trunk colliders (>= 500) | **PASS** | tree_cols=688.0 |
| 355 | MapsSweep | MAP-BRA-03: rock colliders == rocks | **PASS** | rock_cols=151.0 vs rocks=151.0 |
| 356 | MapsSweep | MAP-BRA-03: big obstacles grounded (>= 6) | **PASS** | obs=14.0/14.0 |
| 357 | MapsSweep | MAP-BRA-03: 3-min track length (5000–8000m) | **PASS** | len=6519.1 m |
| 358 | MapsSweep | MAP-BRA-03: rich curves (>= 800 deg) | **PASS** | turns=839.1 deg |
| 359 | MapsSweep | MAP-BRA-03: soft & hard guardrails populated | **PASS** | soft=739.0 hard=435.0 |
| 360 | RoadClearance | MAP-BRA-03: zero trees/rocks/flora intruding on road | **PASS** | intrusions=0.0 |
| 361 | WorldV106 | MAP-BRA-03: horizon ceiling eliminated | **PASS** |  |
| 362 | WorldV106 | MAP-BRA-03: zero road underwater | **PASS** |  |
| 363 | WorldV106 | MAP-BRA-03: non-linear up/down downhill rhythm | **PASS** |  |
| 364 | WorldV106 | MAP-BRA-03: bridges >= 3 & galleries >= 2 & fords >= 2 | **PASS** | br=3.0 gal=2.0 ford=2.0 |
| 365 | Checkpoints | MAP-BRA-03: 12-15 checkpoints populated | **PASS** | cps=14.0 |
| 366 | Collisions | MAP-BRA-03: track-edge colliders populated (> 100) | **PASS** | edge_cols=1783.0 |
| 367 | HDProps | MAP-BRA-03: HD prop ecosystem populated (>= 350 props) | **PASS** | props=790.0 |
| 368 | HDProps | MAP-BRA-03: HD prop tiered hitboxes (>= 80 colliders) | **PASS** | cols=401.0 |
| 369 | MapsSweep | MAP-IND-04: spawned on Layer-1 road (no void) | **PASS** | gap=0.3229 m |
| 370 | MapsSweep | MAP-IND-04: both wheels grounded at spawn | **PASS** | tire_gap=0.0029 m |
| 371 | MapsSweep | MAP-IND-04: trees loaded (>= 500) | **PASS** | trees=2055.0 |
| 372 | MapsSweep | MAP-IND-04: rocks loaded (>= 100) | **PASS** | rocks=125.0 |
| 373 | MapsSweep | MAP-IND-04: shrubs loaded (>= 200) | **PASS** | shrubs=593.0 |
| 374 | MapsSweep | MAP-IND-04: audience populated (>= 200) | **PASS** | aud=354.0 flags=70.0 tents=4.0 |
| 375 | MapsSweep | MAP-IND-04: finish arena grounded (zero void) | **PASS** |  |
| 376 | MapsSweep | MAP-IND-04: rocks resnapped onto terrain (> 0) | **PASS** | resnapped=125.0 |
| 377 | MapsSweep | MAP-IND-04: tree trunk colliders (>= 500) | **PASS** | tree_cols=880.0 |
| 378 | MapsSweep | MAP-IND-04: rock colliders == rocks | **PASS** | rock_cols=125.0 vs rocks=125.0 |
| 379 | MapsSweep | MAP-IND-04: big obstacles grounded (>= 6) | **PASS** | obs=15.0/15.0 |
| 380 | MapsSweep | MAP-IND-04: 3-min track length (5000–8000m) | **PASS** | len=7239.3 m |
| 381 | MapsSweep | MAP-IND-04: rich curves (>= 800 deg) | **PASS** | turns=851.6 deg |
| 382 | MapsSweep | MAP-IND-04: soft & hard guardrails populated | **PASS** | soft=956.0 hard=455.0 |
| 383 | RoadClearance | MAP-IND-04: zero trees/rocks/flora intruding on road | **PASS** | intrusions=0.0 |
| 384 | WorldV106 | MAP-IND-04: horizon ceiling eliminated | **PASS** |  |
| 385 | WorldV106 | MAP-IND-04: zero road underwater | **PASS** |  |
| 386 | WorldV106 | MAP-IND-04: non-linear up/down downhill rhythm | **PASS** |  |
| 387 | WorldV106 | MAP-IND-04: bridges >= 3 & galleries >= 2 & fords >= 2 | **PASS** | br=3.0 gal=2.0 ford=2.0 |
| 388 | Checkpoints | MAP-IND-04: 12-15 checkpoints populated | **PASS** | cps=15.0 |
| 389 | Collisions | MAP-IND-04: track-edge colliders populated (> 100) | **PASS** | edge_cols=1758.0 |
| 390 | HDProps | MAP-IND-04: HD prop ecosystem populated (>= 350 props) | **PASS** | props=752.0 |
| 391 | HDProps | MAP-IND-04: HD prop tiered hitboxes (>= 80 colliders) | **PASS** | cols=380.0 |
| 392 | MapsSweep | MAP-ITA-05: spawned on Layer-1 road (no void) | **PASS** | gap=0.1852 m |
| 393 | MapsSweep | MAP-ITA-05: both wheels grounded at spawn | **PASS** | tire_gap=0.0025 m |
| 394 | MapsSweep | MAP-ITA-05: trees loaded (>= 500) | **PASS** | trees=1919.0 |
| 395 | MapsSweep | MAP-ITA-05: rocks loaded (>= 100) | **PASS** | rocks=158.0 |
| 396 | MapsSweep | MAP-ITA-05: shrubs loaded (>= 200) | **PASS** | shrubs=582.0 |
| 397 | MapsSweep | MAP-ITA-05: audience populated (>= 200) | **PASS** | aud=432.0 flags=80.0 tents=6.0 |
| 398 | MapsSweep | MAP-ITA-05: finish arena grounded (zero void) | **PASS** |  |
| 399 | MapsSweep | MAP-ITA-05: rocks resnapped onto terrain (> 0) | **PASS** | resnapped=158.0 |
| 400 | MapsSweep | MAP-ITA-05: tree trunk colliders (>= 500) | **PASS** | tree_cols=902.0 |
| 401 | MapsSweep | MAP-ITA-05: rock colliders == rocks | **PASS** | rock_cols=158.0 vs rocks=158.0 |
| 402 | MapsSweep | MAP-ITA-05: big obstacles grounded (>= 6) | **PASS** | obs=13.0/13.0 |
| 403 | MapsSweep | MAP-ITA-05: 3-min track length (5000–8000m) | **PASS** | len=5833.2 m |
| 404 | MapsSweep | MAP-ITA-05: rich curves (>= 800 deg) | **PASS** | turns=1232.0 deg |
| 405 | MapsSweep | MAP-ITA-05: soft & hard guardrails populated | **PASS** | soft=561.0 hard=591.0 |
| 406 | RoadClearance | MAP-ITA-05: zero trees/rocks/flora intruding on road | **PASS** | intrusions=0.0 |
| 407 | WorldV106 | MAP-ITA-05: horizon ceiling eliminated | **PASS** |  |
| 408 | WorldV106 | MAP-ITA-05: zero road underwater | **PASS** |  |
| 409 | WorldV106 | MAP-ITA-05: non-linear up/down downhill rhythm | **PASS** |  |
| 410 | WorldV106 | MAP-ITA-05: bridges >= 3 & galleries >= 2 & fords >= 2 | **FAIL** | br=3.0 gal=1.0 ford=2.0 |
| 411 | Checkpoints | MAP-ITA-05: 12-15 checkpoints populated | **PASS** | cps=13.0 |
| 412 | Collisions | MAP-ITA-05: track-edge colliders populated (> 100) | **PASS** | edge_cols=1744.0 |
| 413 | HDProps | MAP-ITA-05: HD prop ecosystem populated (>= 350 props) | **PASS** | props=760.0 |
| 414 | HDProps | MAP-ITA-05: HD prop tiered hitboxes (>= 80 colliders) | **PASS** | cols=372.0 |
| 415 | MapsSweep | MAP-ENG-06: spawned on Layer-1 road (no void) | **PASS** | gap=0.2031 m |
| 416 | MapsSweep | MAP-ENG-06: both wheels grounded at spawn | **PASS** | tire_gap=0.0018 m |
| 417 | MapsSweep | MAP-ENG-06: trees loaded (>= 500) | **PASS** | trees=1916.0 |
| 418 | MapsSweep | MAP-ENG-06: rocks loaded (>= 100) | **PASS** | rocks=161.0 |
| 419 | MapsSweep | MAP-ENG-06: shrubs loaded (>= 200) | **PASS** | shrubs=568.0 |
| 420 | MapsSweep | MAP-ENG-06: audience populated (>= 200) | **PASS** | aud=372.0 flags=74.0 tents=6.0 |
| 421 | MapsSweep | MAP-ENG-06: finish arena grounded (zero void) | **PASS** |  |
| 422 | MapsSweep | MAP-ENG-06: rocks resnapped onto terrain (> 0) | **PASS** | resnapped=161.0 |
| 423 | MapsSweep | MAP-ENG-06: tree trunk colliders (>= 500) | **PASS** | tree_cols=944.0 |
| 424 | MapsSweep | MAP-ENG-06: rock colliders == rocks | **PASS** | rock_cols=161.0 vs rocks=161.0 |
| 425 | MapsSweep | MAP-ENG-06: big obstacles grounded (>= 6) | **PASS** | obs=10.0/10.0 |
| 426 | MapsSweep | MAP-ENG-06: 3-min track length (5000–8000m) | **PASS** | len=5519.7 m |
| 427 | MapsSweep | MAP-ENG-06: rich curves (>= 800 deg) | **PASS** | turns=980.3 deg |
| 428 | MapsSweep | MAP-ENG-06: soft & hard guardrails populated | **PASS** | soft=685.0 hard=394.0 |
| 429 | RoadClearance | MAP-ENG-06: zero trees/rocks/flora intruding on road | **PASS** | intrusions=0.0 |
| 430 | WorldV106 | MAP-ENG-06: horizon ceiling eliminated | **PASS** |  |
| 431 | WorldV106 | MAP-ENG-06: zero road underwater | **PASS** |  |
| 432 | WorldV106 | MAP-ENG-06: non-linear up/down downhill rhythm | **PASS** |  |
| 433 | WorldV106 | MAP-ENG-06: bridges >= 3 & galleries >= 2 & fords >= 2 | **PASS** | br=3.0 gal=2.0 ford=2.0 |
| 434 | Checkpoints | MAP-ENG-06: 12-15 checkpoints populated | **PASS** | cps=12.0 |
| 435 | Collisions | MAP-ENG-06: track-edge colliders populated (> 100) | **PASS** | edge_cols=1756.0 |
| 436 | HDProps | MAP-ENG-06: HD prop ecosystem populated (>= 350 props) | **PASS** | props=753.0 |
| 437 | HDProps | MAP-ENG-06: HD prop tiered hitboxes (>= 80 colliders) | **PASS** | cols=369.0 |
| 438 | MapsSweep | Distinct track lengths across maps (>= 5) | **PASS** | lengths=[5320.0, 5520.0, 5830.0, 6150.0, 6520.0, 7240.0] |
| 439 | MapsSweep | Distinct default weather across maps (>= 3) | **PASS** | weathers=['alpine_snow', 'clear', 'overcast', 'valley_fog', 'wet_mud'] |
| 440 | MapsSweep | Organic varied audience counts per map (>= 4 distinct) | **PASS** | counts=[349.0, 354.0, 372.0, 430.0, 432.0, 458.0] |
| 441 | DominationPolish | Distinct per-map cinematic color grades (6/6) | **PASS** | grades=['Cold Himalayan Summit Cinema', 'Dolomite Warm Limestone & Storm', 'Moody Lake District Wet Slate', 'Patagonian Golden Alpine', 'Tropical Emerald & Laterite Film', 'Vibrant Sun-Drenched Freeride'] |
| 442 | DominationPolish | Distinct per-map White Balance Kelvin (>= 5) | **PASS** | wb_k=[5300.0, 5450.0, 5750.0, 5950.0, 6550.0, 6800.0] |
| 443 | Graphics2026 | ACES Filmic tonemapping enabled | **PASS** |  |
| 444 | Graphics2026 | Cool sky ambient bounce active | **PASS** |  |
| 445 | Graphics2026 | Height valley fog & 3D mist active | **PASS** |  |
| 446 | Graphics2026 | Volumetric cloud sky shader active | **PASS** |  |
| 447 | Graphics2026 | Glow HDR threshold (>= 1.05) | **PASS** | thr=1.52 |
| 448 | Graphics2026 | Sun shadows 4 parallel splits | **PASS** |  |
| 449 | Graphics2026 | Structure lights (>= 6) | **PASS** | lights=16 |
| 450 | Graphics2026 | Volumetric god-ray light beams (>= 3) | **PASS** | beams=6 |
| 451 | Graphics2026 | Multi-layer PBR terrain & road shaders | **PASS** |  |
| 452 | Graphics2026 | Towering trees max height (>= 18m) | **PASS** | max_h=38.9 m |
| 453 | Graphics2026 | Rider PBR materials upgraded (>= 6) | **PASS** | count=11 |
| 454 | Graphics2026 | Bike PBR materials upgraded (>= 8) | **PASS** | count=39 |
| 455 | FullMapV107 | Zero missing road segments across all 6 maps | **PASS** | miss=0 |
| 456 | FullMapV107 | Zero terrain poking above road across all 6 maps | **PASS** | terr_hi=0 |
| 457 | FullMapV107 | Zero blocking walls/rocks/trees on road across all 6 maps | **PASS** | walls=0 |
| 458 | FullMapV107 | Zero flooded non-ford roads across all 6 maps | **PASS** | flood=0 |
| 459 | FullMapV107 | Zero tree visibility cull bugs (@ Low 0.85) | **PASS** | vis=0 |
| 460 | FullMapV107 | Zero floating props/houses/trees across all 6 maps | **PASS** | float=0 |
| 461 | FullMapV107 | Auto-drive completed full MAP-ARG-01 course | **PASS** | wp=953/960 |
| 462 | FullMapV107 | Top speed reaches 140–155 km/h | **FAIL** | max=164.5 km/h |
| 463 | FullMapV107 | Full race duration ~3 min (<= 210s) | **PASS** | time=183.9 s |
| 464 | FullMapV107 | Zero spurious OOB teleports during full race | **PASS** | oob=0 |
| 465 | Screenshots | All 8 screenshots recorded | **PASS** | count=8 |
| 466 | Screenshots | Valid PNG: 01_riding_side_ortho.png | **PASS** | 1144 KB |
| 467 | Screenshots | Valid PNG: 02_cockpit_grip_braking.png | **PASS** | 1173 KB |
| 468 | Screenshots | Valid PNG: 03_startline_straddle.png | **PASS** | 1281 KB |
| 469 | Screenshots | Valid PNG: 04_downhill_riding_mud_puddles.png | **PASS** | 948 KB |
| 470 | Screenshots | Valid PNG: 05_airborne_whip_jump.png | **PASS** | 1198 KB |
| 471 | Screenshots | Valid PNG: 06_offbike_walk_push.png | **PASS** | 1299 KB |
| 472 | Screenshots | Valid PNG: 07_crash_ragdoll_tumble.png | **PASS** | 1382 KB |
| 473 | Screenshots | Valid PNG: 08_podium_victory_snow.png | **PASS** | 669 KB |
| 474 | WorldShots | All 9 world/UI/contact shots recorded | **PASS** | count=9 |
| 475 | WorldShots | Valid PNG: map_01_ARG.png | **PASS** | 1072 KB |
| 476 | WorldShots | Valid PNG: map_02_BGD.png | **PASS** | 1193 KB |
| 477 | WorldShots | Valid PNG: map_03_BRA.png | **PASS** | 1233 KB |
| 478 | WorldShots | Valid PNG: map_04_IND.png | **PASS** | 1185 KB |
| 479 | WorldShots | Valid PNG: map_05_ITA.png | **PASS** | 1100 KB |
| 480 | WorldShots | Valid PNG: map_06_ENG.png | **PASS** | 1149 KB |
| 481 | WorldShots | Valid PNG: 09_finish_arena_audience.png | **PASS** | 761 KB |
| 482 | WorldShots | Valid PNG: 10_contact_closeup_tires_boots.png | **PASS** | 1101 KB |
| 483 | WorldShots | Valid PNG: 11_weather_ui_switch.png | **PASS** | 438 KB |
| 484 | MidTrackShots | All 6 mid-track shots recorded | **PASS** | count=6 |
| 485 | MidTrackShots | Valid PNG: mid_01_ARG.png | **PASS** | 1350 KB |
| 486 | MidTrackShots | Valid PNG: mid_02_BGD.png | **PASS** | 1293 KB |
| 487 | MidTrackShots | Valid PNG: mid_03_BRA.png | **PASS** | 1541 KB |
| 488 | MidTrackShots | Valid PNG: mid_04_IND.png | **PASS** | 880 KB |
| 489 | MidTrackShots | Valid PNG: mid_05_ITA.png | **PASS** | 1444 KB |
| 490 | MidTrackShots | Valid PNG: mid_06_ENG.png | **PASS** | 1306 KB |
| 491 | Screenshots | INTERACTION_PHYSICS_SHOWCASE.png exists | **PASS** |  |
| 492 | WorldShots | WORLD_BIOMES_AUDIENCE_SHOWCASE.png exists | **PASS** |  |
| 493 | MidTrackShots | MIDTRACK_BIOMES_SHOWCASE.png exists | **PASS** |  |
| 494 | CodeQuality | No deprecated API in DownhillBikePhysics.gd | **PASS** |  |
