# Downhill Racing 2027 — Character & Bike Interaction, Animations & Physics Audit

**Score: 375/375 PASS** (ALL PASS)

| # | Category | Test | Status | Detail |
|---|----------|------|--------|--------|
| 1 | Scripts | Exists: systems/racer/BikeRigDriver.gd | **PASS** | 10609 B |
| 2 | Scripts | Exists: systems/racer/TwoBoneIK.gd | **PASS** | 11731 B |
| 3 | Scripts | Exists: systems/racer/RiderAnimationController.gd | **PASS** | 52164 B |
| 4 | Scripts | Exists: systems/racer/RacerRigController.gd | **PASS** | 25030 B |
| 5 | Scripts | Exists: systems/racer/RacerCameraRig.gd | **PASS** | 13969 B |
| 6 | Scripts | Exists: systems/race/NPCRacer.gd | **PASS** | 18331 B |
| 7 | Scripts | Exists: systems/race/NPCRacerManager.gd | **PASS** | 6866 B |
| 8 | Scripts | Exists: systems/physics/DownhillBikePhysics.gd | **PASS** | 47675 B |
| 9 | Scripts | Exists: systems/physics/OffBikeCharacterController.gd | **PASS** | 5674 B |
| 10 | Scripts | Exists: systems/physics/CrashPhysicsController.gd | **PASS** | 11549 B |
| 11 | Scripts | Exists: systems/physics/WheelSurfaceVFX.gd | **PASS** | 8893 B |
| 12 | Scripts | Exists: systems/core/GraphicsQualityManager.gd | **PASS** | 13265 B |
| 13 | Scripts | Exists: systems/core/ControllerInputSetup.gd | **PASS** | 6697 B |
| 14 | Scripts | Exists: systems/core/ControllerHaptics.gd | **PASS** | 8258 B |
| 15 | Scripts | Exists: systems/audio/DownhillAudioEngine.gd | **PASS** | 11714 B |
| 16 | Scripts | Exists: systems/net/SupabaseMultiplayerClient.gd | **PASS** | 8868 B |
| 17 | Scripts | Exists: systems/net/MultiplayerManager.gd | **PASS** | 17054 B |
| 18 | Scripts | Exists: systems/world/TrackGeoUtil.gd | **PASS** | 3132 B |
| 19 | Scripts | Exists: systems/world/WorldContinuityBuilder.gd | **PASS** | 63540 B |
| 20 | Scripts | Exists: systems/world/RaceAudienceSystem.gd | **PASS** | 47053 B |
| 21 | Scripts | Exists: systems/world/MapLoader.gd | **PASS** | 90677 B |
| 22 | Scripts | Exists: scenes/RaceQuickMenuUI.gd | **PASS** | 66803 B |
| 23 | Scripts | Exists: scenes/MainMenuUI.gd | **PASS** | 75641 B |
| 24 | Scripts | Exists: scenes/RiderBikeInteractionTest.gd | **PASS** | 114248 B |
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
| 115 | Physics | Bunny-hop achieved airtime (>0.38 s) | **PASS** | 0.883 s |
| 116 | Physics | Off-bike walk displaced (>0.5 m) | **PASS** | 1.893 m |
| 117 | Physics | Off-bike jump lifted (>0.25 m) | **PASS** | 1.086 m |
| 118 | Ragdoll | Ragdoll displaced (>0.4 m) | **PASS** | 3.27 m |
| 119 | Ragdoll | Ragdoll zero NaNs | **PASS** | nan=0 |
| 120 | Ragdoll | Ragdoll pelvis world pos recorded | **PASS** | [-626.57, 696.85, 543.71] |
| 121 | Grounding | Static bike both wheels grounded (Y/Y) | **PASS** |  |
| 122 | Grounding | Zero wheel sink across all modes (<= 0.045m) | **PASS** | max=0.0308 m |
| 123 | Grounding | Zero wheel sink during crash tumble (<= 0.045m) | **PASS** | max=0.0184 m |
| 124 | RoadFlush | Road flush with terrain (<= 0.15m) | **PASS** | delta=0.1149 m |
| 125 | DrivePhysics | W-drive reaches >= 24 km/h | **PASS** | 54.6 km/h |
| 126 | DrivePhysics | W-drive zero unwanted jumps | **PASS** | jumps=0 |
| 127 | DrivePhysics | W-drive zero spurious crash | **PASS** |  |
| 128 | ChaseCam | Steering turns bike >= 15 deg | **PASS** | 30.0 deg |
| 129 | ChaseCam | Chase camera stays locked behind bike (>= 0.80) | **PASS** | dot=0.987 |
| 130 | OffBikeAnim | OFF_IDLE arms relaxed below shoulders | **PASS** |  |
| 131 | Ragdoll | 11-body IK human ragdoll active | **PASS** | count=11 |
| 132 | IK | Push-bike hand IK <= 0.12m | **PASS** | max=0.0 |
| 133 | StateMachine | Crash recovery -> visible OFF_GET_UP | **PASS** |  |
| 134 | StateMachine | Load pair during crash safe (no dangling skel) | **PASS** |  |
| 135 | Contact | Compressed-suspension tire gap <= 0.04m | **PASS** | gap=0.0045 m |
| 136 | Contact | Boot sole contact error <= 0.04m | **PASS** | err=0.0082 m |
| 137 | World | Camera far >= 9000m (no mountain clipping) | **PASS** | far=10000.0 m |
| 138 | Biomechanics | Left turn leans LEFT (roll > +6 deg) | **PASS** | roll=23.2 deg |
| 139 | Biomechanics | Left turn yaws LEFT (> +10 deg) | **PASS** | yaw=30.0 deg |
| 140 | Biomechanics | Right turn leans RIGHT (roll < -6 deg) | **PASS** | roll=-22.4 deg |
| 141 | Drivetrain | Pedaling spins crankset (> 1.5 rad) | **PASS** | d=7.47 rad |
| 142 | Drivetrain | Freewheel coasts cleanly (< 40% pedal rate) | **PASS** | coast=0.36 vs ped=7.47 |
| 143 | Braking | Front fork dives under braking (+15mm) | **PASS** | brk=0.1491 vs cst=0.0 |
| 144 | Collisions | Finish chevrons point FORWARD | **PASS** |  |
| 145 | Collisions | Podium blocks bike solidly | **PASS** |  |
| 146 | Collisions | Podium blocks off-bike rider solidly | **PASS** |  |
| 147 | Collisions | Boulder convex collider blocks/supports rider | **PASS** |  |
| 148 | ProofShots | Valid PNG: 13_corner_lean_left.png | **PASS** | 623 KB |
| 149 | ProofShots | Valid PNG: 14_offbike_walk_hands_feet.png | **PASS** | 855 KB |
| 150 | ProofShots | Valid PNG: 15_3d_trees_shrubs_rocks_fences.png | **PASS** | 599 KB |
| 151 | ProofShots | Valid PNG: 16_mega_obstacle_ramp.png | **PASS** | 793 KB |
| 152 | ProofShots | Valid PNG: 17_pedaling_and_sprint_stamina.png | **PASS** | 802 KB |
| 153 | ProofShots | Valid PNG: 18_pause_menu_aaa.png | **PASS** | 433 KB |
| 154 | ProofShots | Valid PNG: 19_guardrails_soft_hard.png | **PASS** | 774 KB |
| 155 | ProofShots | Valid PNG: 20_npc_race_start_countdown.png | **PASS** | 726 KB |
| 156 | ProofShots | Valid PNG: 21_stunts_combat_wheelie_stoppie.png | **PASS** | 825 KB |
| 157 | ProofShots | Valid PNG: 22_main_menu_home.png | **PASS** | 642 KB |
| 158 | ProofShots | Valid PNG: 23_select_track_worldmap.png | **PASS** | 266 KB |
| 159 | ProofShots | Valid PNG: 24_garage_bike_character.png | **PASS** | 460 KB |
| 160 | ProofShots | Valid PNG: 25_ultra_graphics_vfx_blur.png | **PASS** | 771 KB |
| 161 | ProofShots | Valid PNG: 26_multiplayer_lobby_menu.png | **PASS** | 369 KB |
| 162 | ProofShots | Valid PNG: 27_indepth_graphics_options.png | **PASS** | 342 KB |
| 163 | ProofShots | Valid PNG: 28_nfs_camera_ai_combat.png | **PASS** | 768 KB |
| 164 | AAAUpgrade | AI combat hits player + camera shake | **PASS** |  |
| 165 | AAAUpgrade | NFS Action Chase Camera tight framing (2.0–3.65m) | **PASS** |  |
| 166 | AAAUpgrade | Color Grading 1D LUT active on Environment | **PASS** |  |
| 167 | AAAUpgrade | Multiplayer Create Lobby ENet server live | **PASS** |  |
| 168 | AAAUpgrade | Xbox & PlayStation joypad bindings (>= 18 actions) | **PASS** |  |
| 169 | DominationPolish | Anisotropic filtering active (4x default) | **PASS** |  |
| 170 | DominationPolish | Anti-aliasing active (FXAA default) | **PASS** |  |
| 171 | DominationPolish | FPS counter hidden by default | **PASS** |  |
| 172 | DominationPolish | Sound engine loaded >= 20 WAV clips | **PASS** |  |
| 173 | DominationPolish | Controller haptics pulses fire on impacts | **PASS** |  |
| 174 | DominationPolish | Stylized logo, crest & keyart loaded | **PASS** |  |
| 175 | DominationPolish | COLOR GRADING LUT removed from MainMenuUI | **PASS** |  |
| 176 | DominationPolish | COLOR GRADING LUT removed from RaceQuickMenuUI | **PASS** |  |
| 177 | DominationPolish | Anisotropic sampler in road_wet_puddles.gdshader | **PASS** |  |
| 178 | DominationPolish | Anisotropic sampler in terrain_splat_v3.gdshader | **PASS** |  |
| 179 | DominationPolish | Anisotropic sampler in bike_clearcoat_flake.gdshader | **PASS** |  |
| 180 | DominationPolish | Anisotropic sampler in rider_fabric_pbr.gdshader | **PASS** |  |
| 181 | AudioAssets | WAV exists: bgm_menu_anthem.wav | **PASS** | 2575 KB |
| 182 | AudioAssets | WAV exists: bgm_race_adrenaline.wav | **PASS** | 2227 KB |
| 183 | AudioAssets | WAV exists: bgm_race_summit_dnb.wav | **PASS** | 1985 KB |
| 184 | AudioAssets | WAV exists: sfx_freewheel_hub_loop.wav | **PASS** | 82 KB |
| 185 | AudioAssets | WAV exists: sfx_tire_dirt_loop.wav | **PASS** | 196 KB |
| 186 | AudioAssets | WAV exists: sfx_combat_hit.wav | **PASS** | 25 KB |
| 187 | AudioAssets | WAV exists: sfx_landing_thud.wav | **PASS** | 38 KB |
| 188 | AudioAssets | WAV exists: sfx_finish_fanfare.wav | **PASS** | 142 KB |
| 189 | StylizedArt | Art PNG exists: logo_downhill_2027.png | **PASS** | 213 KB |
| 190 | StylizedArt | Art PNG exists: emblem_world_tour.png | **PASS** | 115 KB |
| 191 | StylizedArt | Art PNG exists: keyart_hero_banner.png | **PASS** | 1724 KB |
| 192 | PerfOptimization | Decimated photo-scanned GLB exists: boulder_01_opt.glb | **PASS** | 2208 KB |
| 193 | PerfOptimization | Decimated photo-scanned GLB exists: dead_tree_trunk_opt.glb | **PASS** | 1824 KB |
| 194 | TreeArtifactsFixed | Shattered fir_sapling_opt removed from MapLoader | **PASS** |  |
| 195 | TreeArtifactsFixed | Shattered fern_02_opt removed from MapLoader | **PASS** |  |
| 196 | TreeArtifactsFixed | Zero shattered saplings/ferns on disk | **PASS** |  |
| 197 | DisplaySettings | Resolution & Display Mode presets active | **PASS** |  |
| 198 | DisplaySettings | RESOLUTION control in MainMenuUI | **PASS** |  |
| 199 | DisplaySettings | RESOLUTION control in RaceQuickMenuUI | **PASS** |  |
| 200 | CloudMultiplayer | Supabase 24/7 Cloud Multiplayer configured | **PASS** |  |
| 201 | CloudMultiplayer | Zero service_role secret key in client | **PASS** |  |
| 202 | ReferenceUIUX | Reference palette #00E5FF & #DFFF00 in MainMenuUI | **PASS** |  |
| 203 | ReferenceUIUX | Reference palette #00E5FF & #DFFF00 in RaceQuickMenuUI | **PASS** |  |
| 204 | V101Polish | Bloom tamed (threshold >= 1.30, bloom <= 0.08) | **PASS** |  |
| 205 | V101Polish | Full multi-stage haptics suite verified | **PASS** |  |
| 206 | SnowRiderVisibility | Rider silhouette contrast on snow active | **PASS** |  |
| 207 | VRAMCompression | >= 90% 3D textures VRAM compressed (S3TC/BPTC) | **PASS** | 740/740 |
| 208 | WorldTour2026 | TrackGuardrailBuilder.gd exists | **PASS** |  |
| 209 | WorldTour2026 | GraphicsQualityManager.gd exists | **PASS** |  |
| 210 | WorldTour2026 | Launch_Ultra_RTX_ForwardPlus.bat exists | **PASS** |  |
| 211 | WorldTour2026 | ASSETS_LICENSES.md logs Poly Haven CC0 | **PASS** |  |
| 212 | Obstacles | Mega kicker ramp launched airtime (>= 0.42s) | **PASS** | air=1.45 s |
| 213 | Obstacles | Mega kicker ramp zero snag crash | **PASS** |  |
| 214 | PedalSprint | High-speed pedaling spins crank (>= 2.0 rad) | **PASS** | d=5.95 rad |
| 215 | PedalSprint | Sprint speed exceeds normal pedal (+3 km/h) | **PASS** | spr=90.81 vs nrm=78.16 |
| 216 | PedalSprint | Standing SPRINT_PEDAL anim engaged | **PASS** |  |
| 217 | Stamina | Sprint drains stamina (< 85%) | **PASS** | stam=78.0% |
| 218 | Stamina | Coasting regenerates stamina (+6%) | **PASS** | regen=98.2% vs post=78.0% |
| 219 | Stamina | Exhaustion locks sprint at 0% | **PASS** |  |
| 220 | Stamina | HUD Sprint button activates sprint & drains | **PASS** |  |
| 221 | NPCRacing | 5 randomized AI rival bikers spawned | **PASS** | npc_count=5 |
| 222 | Combat | Punch/kick combat strike hits adjacent NPC | **PASS** |  |
| 223 | Stunts | Wheelie pitches nose up (> +10 deg) | **PASS** |  |
| 224 | Stunts | Stoppie pitches nose down (< -8 deg) | **PASS** |  |
| 225 | Stunts | Handbrake drift slides tail (> 6 deg) | **PASS** |  |
| 226 | Stunts | Mid-air spin accumulates yaw (> 45 deg) | **PASS** |  |
| 227 | FinishLine | Does NOT trigger finish before arch (-15m) | **PASS** |  |
| 228 | FinishLine | Triggers finish cleanly past arch (+2.5m) | **PASS** |  |
| 229 | Graphics2026 | Shader exists: bike_clearcoat_flake.gdshader | **PASS** |  |
| 230 | Graphics2026 | Shader exists: grass_instanced_wind.gdshader | **PASS** |  |
| 231 | Graphics2026 | Shader exists: wheel_spin_blur.gdshader | **PASS** |  |
| 232 | Graphics2026 | Shader exists: motion_blur_post.gdshader | **PASS** |  |
| 233 | OpenAssetsCC0 | Logged in ASSETS_LICENSES.md: boulder_01 | **PASS** |  |
| 234 | OpenAssetsCC0 | Logged in ASSETS_LICENSES.md: fern_02 | **PASS** |  |
| 235 | OpenAssetsCC0 | Logged in ASSETS_LICENSES.md: aerial_grass_rock | **PASS** |  |
| 236 | OpenAssetsCC0 | Logged in ASSETS_LICENSES.md: brown_mud_leaves_01 | **PASS** |  |
| 237 | OpenAssetsCC0 | Logged in ASSETS_LICENSES.md: snow_02 | **PASS** |  |
| 238 | MapsSweep | All 6 maps swept | **PASS** | count=6 |
| 239 | MapsSweep | MAP-ARG-01: spawned on Layer-1 road (no void) | **PASS** | gap=0.1876 m |
| 240 | MapsSweep | MAP-ARG-01: both wheels grounded at spawn | **PASS** | tire_gap=0.0025 m |
| 241 | MapsSweep | MAP-ARG-01: trees loaded (>= 500) | **PASS** | trees=1993.0 |
| 242 | MapsSweep | MAP-ARG-01: rocks loaded (>= 100) | **PASS** | rocks=155.0 |
| 243 | MapsSweep | MAP-ARG-01: shrubs loaded (>= 200) | **PASS** | shrubs=666.0 |
| 244 | MapsSweep | MAP-ARG-01: audience populated (>= 200) | **PASS** | aud=332.0 flags=38.0 tents=6.0 |
| 245 | MapsSweep | MAP-ARG-01: finish arena grounded (zero void) | **PASS** |  |
| 246 | MapsSweep | MAP-ARG-01: rocks resnapped onto terrain (> 0) | **PASS** | resnapped=155.0 |
| 247 | MapsSweep | MAP-ARG-01: tree trunk colliders (>= 500) | **PASS** | tree_cols=930.0 |
| 248 | MapsSweep | MAP-ARG-01: rock colliders == rocks | **PASS** | rock_cols=155.0 vs rocks=155.0 |
| 249 | MapsSweep | MAP-ARG-01: big obstacles grounded (>= 6) | **PASS** | obs=17.0/17.0 |
| 250 | MapsSweep | MAP-ARG-01: longer track (>= 5000m) | **PASS** | len=6128.5 m |
| 251 | MapsSweep | MAP-ARG-01: rich curves (>= 800 deg) | **PASS** | turns=1128.5 deg |
| 252 | MapsSweep | MAP-ARG-01: soft & hard guardrails populated | **PASS** | soft=961.0 hard=602.0 |
| 253 | RoadClearance | MAP-ARG-01: zero trees/rocks/flora intruding on road | **PASS** | intrusions=0.0 |
| 254 | MapsSweep | MAP-BGD-02: spawned on Layer-1 road (no void) | **PASS** | gap=0.2046 m |
| 255 | MapsSweep | MAP-BGD-02: both wheels grounded at spawn | **PASS** | tire_gap=0.0021 m |
| 256 | MapsSweep | MAP-BGD-02: trees loaded (>= 500) | **PASS** | trees=2258.0 |
| 257 | MapsSweep | MAP-BGD-02: rocks loaded (>= 100) | **PASS** | rocks=145.0 |
| 258 | MapsSweep | MAP-BGD-02: shrubs loaded (>= 200) | **PASS** | shrubs=661.0 |
| 259 | MapsSweep | MAP-BGD-02: audience populated (>= 200) | **PASS** | aud=265.0 flags=32.0 tents=6.0 |
| 260 | MapsSweep | MAP-BGD-02: finish arena grounded (zero void) | **PASS** |  |
| 261 | MapsSweep | MAP-BGD-02: rocks resnapped onto terrain (> 0) | **PASS** | resnapped=145.0 |
| 262 | MapsSweep | MAP-BGD-02: tree trunk colliders (>= 500) | **PASS** | tree_cols=818.0 |
| 263 | MapsSweep | MAP-BGD-02: rock colliders == rocks | **PASS** | rock_cols=145.0 vs rocks=145.0 |
| 264 | MapsSweep | MAP-BGD-02: big obstacles grounded (>= 6) | **PASS** | obs=16.0/16.0 |
| 265 | MapsSweep | MAP-BGD-02: longer track (>= 5000m) | **PASS** | len=5271.6 m |
| 266 | MapsSweep | MAP-BGD-02: rich curves (>= 800 deg) | **PASS** | turns=1077.9 deg |
| 267 | MapsSweep | MAP-BGD-02: soft & hard guardrails populated | **PASS** | soft=1024.0 hard=327.0 |
| 268 | RoadClearance | MAP-BGD-02: zero trees/rocks/flora intruding on road | **PASS** | intrusions=0.0 |
| 269 | MapsSweep | MAP-BRA-03: spawned on Layer-1 road (no void) | **PASS** | gap=0.1852 m |
| 270 | MapsSweep | MAP-BRA-03: both wheels grounded at spawn | **PASS** | tire_gap=0.0027 m |
| 271 | MapsSweep | MAP-BRA-03: trees loaded (>= 500) | **PASS** | trees=2128.0 |
| 272 | MapsSweep | MAP-BRA-03: rocks loaded (>= 100) | **PASS** | rocks=164.0 |
| 273 | MapsSweep | MAP-BRA-03: shrubs loaded (>= 200) | **PASS** | shrubs=664.0 |
| 274 | MapsSweep | MAP-BRA-03: audience populated (>= 200) | **PASS** | aud=360.0 flags=46.0 tents=8.0 |
| 275 | MapsSweep | MAP-BRA-03: finish arena grounded (zero void) | **PASS** |  |
| 276 | MapsSweep | MAP-BRA-03: rocks resnapped onto terrain (> 0) | **PASS** | resnapped=164.0 |
| 277 | MapsSweep | MAP-BRA-03: tree trunk colliders (>= 500) | **PASS** | tree_cols=971.0 |
| 278 | MapsSweep | MAP-BRA-03: rock colliders == rocks | **PASS** | rock_cols=164.0 vs rocks=164.0 |
| 279 | MapsSweep | MAP-BRA-03: big obstacles grounded (>= 6) | **PASS** | obs=19.0/19.0 |
| 280 | MapsSweep | MAP-BRA-03: longer track (>= 5000m) | **PASS** | len=6519.1 m |
| 281 | MapsSweep | MAP-BRA-03: rich curves (>= 800 deg) | **PASS** | turns=839.1 deg |
| 282 | MapsSweep | MAP-BRA-03: soft & hard guardrails populated | **PASS** | soft=996.0 hard=636.0 |
| 283 | RoadClearance | MAP-BRA-03: zero trees/rocks/flora intruding on road | **PASS** | intrusions=0.0 |
| 284 | MapsSweep | MAP-IND-04: spawned on Layer-1 road (no void) | **PASS** | gap=0.296 m |
| 285 | MapsSweep | MAP-IND-04: both wheels grounded at spawn | **PASS** | tire_gap=0.0028 m |
| 286 | MapsSweep | MAP-IND-04: trees loaded (>= 500) | **PASS** | trees=2066.0 |
| 287 | MapsSweep | MAP-IND-04: rocks loaded (>= 100) | **PASS** | rocks=150.0 |
| 288 | MapsSweep | MAP-IND-04: shrubs loaded (>= 200) | **PASS** | shrubs=673.0 |
| 289 | MapsSweep | MAP-IND-04: audience populated (>= 200) | **PASS** | aud=250.0 flags=24.0 tents=4.0 |
| 290 | MapsSweep | MAP-IND-04: finish arena grounded (zero void) | **PASS** |  |
| 291 | MapsSweep | MAP-IND-04: rocks resnapped onto terrain (> 0) | **PASS** | resnapped=150.0 |
| 292 | MapsSweep | MAP-IND-04: tree trunk colliders (>= 500) | **PASS** | tree_cols=860.0 |
| 293 | MapsSweep | MAP-IND-04: rock colliders == rocks | **PASS** | rock_cols=150.0 vs rocks=150.0 |
| 294 | MapsSweep | MAP-IND-04: big obstacles grounded (>= 6) | **PASS** | obs=19.0/19.0 |
| 295 | MapsSweep | MAP-IND-04: longer track (>= 5000m) | **PASS** | len=7239.3 m |
| 296 | MapsSweep | MAP-IND-04: rich curves (>= 800 deg) | **PASS** | turns=851.6 deg |
| 297 | MapsSweep | MAP-IND-04: soft & hard guardrails populated | **PASS** | soft=1223.0 hard=549.0 |
| 298 | RoadClearance | MAP-IND-04: zero trees/rocks/flora intruding on road | **PASS** | intrusions=0.0 |
| 299 | MapsSweep | MAP-ITA-05: spawned on Layer-1 road (no void) | **PASS** | gap=0.1852 m |
| 300 | MapsSweep | MAP-ITA-05: both wheels grounded at spawn | **PASS** | tire_gap=0.0025 m |
| 301 | MapsSweep | MAP-ITA-05: trees loaded (>= 500) | **PASS** | trees=1929.0 |
| 302 | MapsSweep | MAP-ITA-05: rocks loaded (>= 100) | **PASS** | rocks=185.0 |
| 303 | MapsSweep | MAP-ITA-05: shrubs loaded (>= 200) | **PASS** | shrubs=670.0 |
| 304 | MapsSweep | MAP-ITA-05: audience populated (>= 200) | **PASS** | aud=342.0 flags=38.0 tents=6.0 |
| 305 | MapsSweep | MAP-ITA-05: finish arena grounded (zero void) | **PASS** |  |
| 306 | MapsSweep | MAP-ITA-05: rocks resnapped onto terrain (> 0) | **PASS** | resnapped=185.0 |
| 307 | MapsSweep | MAP-ITA-05: tree trunk colliders (>= 500) | **PASS** | tree_cols=818.0 |
| 308 | MapsSweep | MAP-ITA-05: rock colliders == rocks | **PASS** | rock_cols=185.0 vs rocks=185.0 |
| 309 | MapsSweep | MAP-ITA-05: big obstacles grounded (>= 6) | **PASS** | obs=17.0/17.0 |
| 310 | MapsSweep | MAP-ITA-05: longer track (>= 5000m) | **PASS** | len=5833.2 m |
| 311 | MapsSweep | MAP-ITA-05: rich curves (>= 800 deg) | **PASS** | turns=1232.0 deg |
| 312 | MapsSweep | MAP-ITA-05: soft & hard guardrails populated | **PASS** | soft=789.0 hard=729.0 |
| 313 | RoadClearance | MAP-ITA-05: zero trees/rocks/flora intruding on road | **PASS** | intrusions=0.0 |
| 314 | MapsSweep | MAP-ENG-06: spawned on Layer-1 road (no void) | **PASS** | gap=0.1895 m |
| 315 | MapsSweep | MAP-ENG-06: both wheels grounded at spawn | **PASS** | tire_gap=0.0024 m |
| 316 | MapsSweep | MAP-ENG-06: trees loaded (>= 500) | **PASS** | trees=1925.0 |
| 317 | MapsSweep | MAP-ENG-06: rocks loaded (>= 100) | **PASS** | rocks=174.0 |
| 318 | MapsSweep | MAP-ENG-06: shrubs loaded (>= 200) | **PASS** | shrubs=673.0 |
| 319 | MapsSweep | MAP-ENG-06: audience populated (>= 200) | **PASS** | aud=288.0 flags=34.0 tents=6.0 |
| 320 | MapsSweep | MAP-ENG-06: finish arena grounded (zero void) | **PASS** |  |
| 321 | MapsSweep | MAP-ENG-06: rocks resnapped onto terrain (> 0) | **PASS** | resnapped=174.0 |
| 322 | MapsSweep | MAP-ENG-06: tree trunk colliders (>= 500) | **PASS** | tree_cols=922.0 |
| 323 | MapsSweep | MAP-ENG-06: rock colliders == rocks | **PASS** | rock_cols=174.0 vs rocks=174.0 |
| 324 | MapsSweep | MAP-ENG-06: big obstacles grounded (>= 6) | **PASS** | obs=16.0/16.0 |
| 325 | MapsSweep | MAP-ENG-06: longer track (>= 5000m) | **PASS** | len=5519.7 m |
| 326 | MapsSweep | MAP-ENG-06: rich curves (>= 800 deg) | **PASS** | turns=980.3 deg |
| 327 | MapsSweep | MAP-ENG-06: soft & hard guardrails populated | **PASS** | soft=872.0 hard=576.0 |
| 328 | RoadClearance | MAP-ENG-06: zero trees/rocks/flora intruding on road | **PASS** | intrusions=0.0 |
| 329 | MapsSweep | Distinct track lengths across maps (>= 5) | **PASS** | lengths=[5270.0, 5520.0, 5830.0, 6130.0, 6520.0, 7240.0] |
| 330 | MapsSweep | Distinct default weather across maps (>= 3) | **PASS** | weathers=['alpine_snow', 'clear', 'overcast', 'valley_fog', 'wet_mud'] |
| 331 | MapsSweep | Organic varied audience counts per map (>= 4 distinct) | **PASS** | counts=[250.0, 265.0, 288.0, 332.0, 342.0, 360.0] |
| 332 | DominationPolish | Distinct per-map cinematic color grades (6/6) | **PASS** | grades=['Cold Himalayan Summit Cinema', 'Dolomite Warm Limestone & Storm', 'Moody Lake District Wet Slate', 'Patagonian Golden Alpine', 'Tropical Emerald & Laterite Film', 'Vibrant Sun-Drenched Freeride'] |
| 333 | DominationPolish | Distinct per-map White Balance Kelvin (>= 5) | **PASS** | wb_k=[5300.0, 5450.0, 5750.0, 5950.0, 6550.0, 6800.0] |
| 334 | Graphics2026 | ACES Filmic tonemapping enabled | **PASS** |  |
| 335 | Graphics2026 | Cool sky ambient bounce active | **PASS** |  |
| 336 | Graphics2026 | Height valley fog & 3D mist active | **PASS** |  |
| 337 | Graphics2026 | Volumetric cloud sky shader active | **PASS** |  |
| 338 | Graphics2026 | Glow HDR threshold (>= 1.05) | **PASS** | thr=1.52 |
| 339 | Graphics2026 | Sun shadows 4 parallel splits | **PASS** |  |
| 340 | Graphics2026 | Structure lights (>= 6) | **PASS** | lights=23 |
| 341 | Graphics2026 | Volumetric god-ray light beams (>= 3) | **PASS** | beams=9 |
| 342 | Graphics2026 | Multi-layer PBR terrain & road shaders | **PASS** |  |
| 343 | Graphics2026 | Towering trees max height (>= 18m) | **PASS** | max_h=38.9 m |
| 344 | Graphics2026 | Rider PBR materials upgraded (>= 6) | **PASS** | count=11 |
| 345 | Graphics2026 | Bike PBR materials upgraded (>= 8) | **PASS** | count=39 |
| 346 | Screenshots | All 8 screenshots recorded | **PASS** | count=8 |
| 347 | Screenshots | Valid PNG: 01_riding_side_ortho.png | **PASS** | 780 KB |
| 348 | Screenshots | Valid PNG: 02_cockpit_grip_braking.png | **PASS** | 741 KB |
| 349 | Screenshots | Valid PNG: 03_startline_straddle.png | **PASS** | 751 KB |
| 350 | Screenshots | Valid PNG: 04_downhill_riding_mud_puddles.png | **PASS** | 580 KB |
| 351 | Screenshots | Valid PNG: 05_airborne_whip_jump.png | **PASS** | 748 KB |
| 352 | Screenshots | Valid PNG: 06_offbike_walk_push.png | **PASS** | 728 KB |
| 353 | Screenshots | Valid PNG: 07_crash_ragdoll_tumble.png | **PASS** | 675 KB |
| 354 | Screenshots | Valid PNG: 08_podium_victory_snow.png | **PASS** | 440 KB |
| 355 | WorldShots | All 9 world/UI/contact shots recorded | **PASS** | count=9 |
| 356 | WorldShots | Valid PNG: map_01_ARG.png | **PASS** | 628 KB |
| 357 | WorldShots | Valid PNG: map_02_BGD.png | **PASS** | 786 KB |
| 358 | WorldShots | Valid PNG: map_03_BRA.png | **PASS** | 743 KB |
| 359 | WorldShots | Valid PNG: map_04_IND.png | **PASS** | 662 KB |
| 360 | WorldShots | Valid PNG: map_05_ITA.png | **PASS** | 647 KB |
| 361 | WorldShots | Valid PNG: map_06_ENG.png | **PASS** | 672 KB |
| 362 | WorldShots | Valid PNG: 09_finish_arena_audience.png | **PASS** | 447 KB |
| 363 | WorldShots | Valid PNG: 10_contact_closeup_tires_boots.png | **PASS** | 651 KB |
| 364 | WorldShots | Valid PNG: 11_weather_ui_switch.png | **PASS** | 310 KB |
| 365 | MidTrackShots | All 6 mid-track shots recorded | **PASS** | count=6 |
| 366 | MidTrackShots | Valid PNG: mid_01_ARG.png | **PASS** | 786 KB |
| 367 | MidTrackShots | Valid PNG: mid_02_BGD.png | **PASS** | 773 KB |
| 368 | MidTrackShots | Valid PNG: mid_03_BRA.png | **PASS** | 714 KB |
| 369 | MidTrackShots | Valid PNG: mid_04_IND.png | **PASS** | 521 KB |
| 370 | MidTrackShots | Valid PNG: mid_05_ITA.png | **PASS** | 760 KB |
| 371 | MidTrackShots | Valid PNG: mid_06_ENG.png | **PASS** | 651 KB |
| 372 | Screenshots | INTERACTION_PHYSICS_SHOWCASE.png exists | **PASS** |  |
| 373 | WorldShots | WORLD_BIOMES_AUDIENCE_SHOWCASE.png exists | **PASS** |  |
| 374 | MidTrackShots | MIDTRACK_BIOMES_SHOWCASE.png exists | **PASS** |  |
| 375 | CodeQuality | No deprecated API in DownhillBikePhysics.gd | **PASS** |  |
