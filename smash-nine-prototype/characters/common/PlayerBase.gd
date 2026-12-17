extends CharacterBody2D

const AUDIO := preload("res://scripts/audio/AudioManager.gd")

signal hp_changed(player: Node)
## Every HP loss with its cause: source is "hit" (attacker is who hit) or "environment"
## (ring-out, collapse, sudden death; only ring-outs credit a recent attacker).
signal damaged(player: Node, amount: float, attacker: Node, source: String)
## Permanent elimination (design D1). The training dummy is the only combatant that comes back.
signal defeated(player: Node, attacker: Node)
signal respawned(player: Node)
## Break both ends of a hold before the next physics step, even when a whole
## collapse wave lands together in the same destination.
signal relocating(fighter: Node)
signal souls_changed(player: Node)
## A real ultimate cast (not a follow-up press): the HUD cut-in, flash and shake hang on it.
signal ultimate_cast(player: Node)
## A hit landed while this fighter's ultimate window is open (stronger hitstop, camera shake).
signal ultimate_hit(player: Node, hit_position: Vector2)
## Emitted once per crossed threshold in SOUL_THRESHOLDS; pick_number is 1-based.
signal soul_threshold_reached(player: Node, pick_number: int)

## Attack, realm and movement scales (scripts/GameScale.gd, routine 2026-10-08).
const GAME_SCALE := preload("res://scripts/GameScale.gd")
const HIT_CONTEXT := preload("res://scripts/HitContext.gd")
## Effect strips (scripts/Vfx.gd): melee hits draw the character's slash art (CODEX-ART-13).
const EFFECT_STRIPS := preload("res://scripts/Vfx.gd")

const GRAVITY := 1850.0 * GAME_SCALE.GRAVITY
const FLOOR_ACCEL := 5500.0 * GAME_SCALE.MOVE
const AIR_ACCEL := 4300.0 * GAME_SCALE.MOVE
const FRICTION := 5200.0 * GAME_SCALE.MOVE
const TIMER_EPSILON := 0.000001
const COYOTE_TIME := 0.1
const JUMP_BUFFER := 0.12
const JUMP_UP_ATTACK_GRACE := 0.07
const JUMP_UP_ATTACK_MAX_RISE := 24.0
const ATTACK_BUFFER := 0.11
const SKILL_BUFFER := 0.10
const SKILL_BUTTONS: Array[StringName] = [&"skill_1", &"skill_2", &"skill_3", &"ultimate"]
const JUMP_CUT_MULTIPLIER := 0.42
const FALL_GRAVITY_MULTIPLIER := 1.18
const MAX_FALL_SPEED := 980.0 * GAME_SCALE.JUMP_SPEED
const KNOCKBACK_SCALE := 1.05
## Decays scale with knockback speed (GameScale.KNOCKBACK): same duration, longer travel.
const KNOCKBACK_DECAY := 1150.0 * GAME_SCALE.KNOCKBACK
const KNOCKBACK_GROUND_DECAY := 1480.0 * GAME_SCALE.KNOCKBACK
const KNOCKBACK_AIR_DECAY := 980.0 * GAME_SCALE.KNOCKBACK
const STRONG_KNOCKBACK_DECAY_SCALE := 0.82
const LOW_HP_KNOCKBACK_BONUS := 0.75
const HITSTUN_MIN := 0.095
const HITSTUN_MAX := 0.34
const AIR_HITSTUN_BONUS := 0.035
const STRONG_HITSTUN_BONUS := 0.025
const GROUNDED_HIT_LIFT := -0.28
const ATTACK_GROUND_MOBILITY := 0.48
const ATTACK_AIR_MOBILITY := 0.72
const ATTACKER_HITSTOP := 0.045
const VICTIM_HITSTOP := 0.065
const AIR_ATTACK_LANDING_RECOVERY := 0.075
const SKILL_DASH_DECAY := 2100.0 * GAME_SCALE.DASH
const WORLD_LAYER := 1
const PLAYER_LAYER := 2
const MONSTER_LAYER := 4
const PLAYER_SOFT_RADIUS := 40.0
const PLAYER_SOFT_PUSH := 260.0
const DROP_TAP_WINDOW := 0.28
const DROP_THROUGH_TIME := 0.32
const DROP_THROUGH_SPEED := 240.0 * GAME_SCALE.JUMP_SPEED
const GUARD_PARRY_WINDOW := 0.1
const GUARD_HALF_ANGLE := deg_to_rad(70.0)
const GUARD_RECOVERY := 0.26
const GUARD_ROLL_DISTANCE := 125.0
const GUARD_ROLL_TIME := 0.26 * GAME_SCALE.DASH_TIME
const GUARD_SPOT_TIME := 0.24
const GUARD_DODGE_INVULN_START := 0.03
const GUARD_ROLL_INVULN_END := 0.16
const GUARD_SPOT_INVULN_END := 0.15
const GUARD_DODGE_COOLDOWN := 1.4
const GUARD_DECAY_TIME := 5.0
const GUARD_START_REDUCTION := 0.75
const GUARD_MIN_REDUCTION := 0.30
const GUARD_KNOCKBACK_REDUCTION_SCALE := 0.65
const GUARD_NONE := 0
const GUARD_BLOCK := 1
const GUARD_PARRY := 2
## Where the guard arc sits (user 2026-10-16: "방어 스프라이트 위치가 이상한 것도 수정"). Fighters
## are drawn 80-98 px tall since art v2, and the old (0, -32) put the 116-px crescent through the
## middle of the body and 26 px into the floor. The crescent bulges about 40 px ahead of its frame
## centre, so the frame goes GUARD_ART_FORWARD ahead of the body in the guard direction: the arc
## wraps the front of the fighter, its top clears the head and its lower tip ends on the floor.
const GUARD_ART_CENTRE := Vector2(0, -58)
const GUARD_ART_FORWARD := 24.0
## Attack trails (sprite audit with Codex, 2026-10-16, CODEX-QA-19 B1 and B3). The reach scale
## made a trail as thick as it is long, so a J trail stood twice as tall as the fighter and hid
## the pose: the thickness now takes ATTACK_ART_THICKNESS of it, while the length still reaches
## the end of the hit area. A move on the ground aimed at the floor shows its trail no steeper
## than GROUND_TRAIL_MAX_DROP degrees, so the bright part stays above the floor.
const ATTACK_ART_THICKNESS := 0.62
const GROUND_TRAIL_MAX_DROP := 15.0
const SOUL_THRESHOLDS: Array[int] = [25, 50, 75]
## Each soul pick also advances the character's own growth curve by this many former levels.
const GROWTH_STEPS_PER_PICK := 3
const SOULS_PER_DAMAGE := 0.2
const MIN_NORMAL_DAMAGE := 0.2
const SOULS_PER_KNOCKOUT := 12
const ULTIMATE_COOLDOWN := 30.0
## Soul cards that act through the fighter (D54, scripts/match/SoulCards.gd). The numbers the user
## approved are in reports/soul-cards-2026-11-24/; the others are the first values put in
## (reports/soul-cards-2026-11-26/ lists them).
## Air Dash: in the air the guard key dashes ahead (speed x time, about 120 px), once before landing.
const AIR_DASH_SPEED := 480.0 * GAME_SCALE.DASH
const AIR_DASH_TIME := 0.17 * GAME_SCALE.DASH_TIME
## Meteor Landing: a landing from at least this drop (px from the top of the airtime; a full jump is
## 200-235) hits both sides for about one basic hit and lifts.
const METEOR_DROP := 300.0
const METEOR_DAMAGE := 8.0
const METEOR_KNOCKBACK := 400.0
const METEOR_SIZE := Vector2(86, 52)
const RIPOSTE_STUN := 1.0
const SOUL_DRAIN_HEAL := 25.0
const LAST_FLAME_HP := 0.3
const LAST_FLAME_ATTACK := 1.25
const LAST_FLAME_SPEED := 1.1
const CHASER_SPEED := 1.3
const CHASER_TIME := 2.0
## A hit that sends its target flying: the knockback from which a hit already counts as strong (more
## hitstun, a slower fade: _get_hitstun, _get_knockback_decay). Chaser reads it.
const HARD_LAUNCH_KNOCKBACK := 480.0
## Super armor right after an ultimate starts (and after each follow-up press: Nova's slingshot
## stages, Luna's heart laser): hits still deal their damage but cause no knockback, hitstun or
## cancel (user 2026-10-10: "궁극기들은 난전 상황에서 평타만 맞아도 끊기는 경우가 많으니 궁극기
## 사용 직후에는 짧은 슈퍼아머가 필요하다").
const ULTIMATE_ARMOR_TIME := 0.6
const RESPAWN_PROTECTION := 1.0
const LAST_ATTACKER_MEMORY := 8.0
const RECOVERY_DELAY := 4.0
const DAMAGE_NORMAL := "normal"
const DAMAGE_FIXED := "fixed"
const ENEMY_AI_SCRIPT := preload("res://scripts/EnemyAI.gd")
const FIGHTER_NAMES := preload("res://scripts/ui/FighterNames.gd")
const SHEET_ART := preload("res://scripts/ArtSettings.gd")
const SHEET_FRAMES := preload("res://characters/common/CharacterAnimation.gd")
## The fps the user adopted per row in the motion viewer (2026-10-15); rows without one keep the
## table fps they were drawn for.
const MOTION_SPEEDS := preload("res://characters/common/MotionSpeeds.gd")
## Original sheets: 6 columns x 7 rows, one row per animation. The cell size comes from the
## sheet width: v1 (CODEX-ART-02/03) 64 px cells drawn at 2x with feet at y=48, v2
## (CODEX-ART-08, per-character proportions) 128 px cells drawn at 1x with feet at y=120.
const ORIGINAL_SHEET_ROWS := [["idle", 4, 7.0, true], ["walk", 6, 10.0, true], ["jump", 1, 1.0, false], ["fall", 1, 1.0, false], ["attack", 4, 14.0, false], ["shield", 6, 12.0, false], ["hurt", 1, 1.0, false]]
const SHEET_COLUMNS := 6
const SHEET_FEET_Y := {64: 48, 128: 120}
## On-screen size of one cell: both versions fill 128 px.
const SHEET_SCREEN_CELL := 128.0
## Optional ART-72 strips beside the main sheet; no strip means the existing row stays.
## `defeat` (6 x 192, user 2026-10-17) feeds _show_defeat; without it the fighter vanishes as before.
const OPTIONAL_MOTION_ROWS := [["jump", 3, 10.0, false], ["fall", 2, 8.0, true], ["hurt", 3, 12.0, false], ["land", 2, 12.0, false], ["victory", 6, 8.0, false], ["defeat", 6, 10.0, false]]
## Strips drawn in the 192-px move-sheet cell (D34) so a big pose keeps the idle head size.
const WIDE_MOTION_ROWS := ["victory", "defeat"]
## Air jumps a character can ever hold (base + Sky Step cards).
const MAX_AIR_JUMPS := 3
## The first hit on each fighter gets the long freeze. Rapid repeats use normal hitstop (D60).
const ULTIMATE_HITSTOP_SCALE := 2.2
const ULTIMATE_REPEAT_TIME := 0.3
const HIT_SPARK_ART := "res://assets/art/effects/hit_spark.png"
const CHARACTER_HIT_SPARK_ART := "res://assets/art/effects/hit/%s_hit.png"
const STATUS_ICON_ART := "res://assets/art/ui/status/%s.png"
const STATUS_ICON_Y := -121.0

var player_id := 0
var character_id := "frey"
var display_name := "Frey"
var role := "Bruiser"
var ultimate_name := "Ultimate"
## Seconds after a cast that count as the ultimate (data "ultimate_window"; Luna: her Brave form).
var ultimate_window := 2.0
var ultimate_window_timer := 0.0:
	set(value):
		# A delayed follow-up can reopen a closed window (Rio's flurry).
		if ultimate_window_timer > 0.0 and value <= 0.0:
			_clear_ultimate_hits()
		ultimate_window_timer = value
## Per caster, keyed by target instance ID. Neither fighter retains the other for hitstop.
var _ultimate_hit_times: Dictionary[int, float] = {}
var _ultimate_hit_clock := 0.0
var _rapid_hit_frame := -1
var ultimate_armor_timer := 0.0
## Set by a character when a follow-up press really starts a new stage of its ultimate (Nova's
## orbit or launch, Luna's heart laser); only those presses renew the armor, not mashing the key.
var ultimate_followup_started := false
## "male" or "female": which original sheet to draw for characters that have both (set before _ready).
var body_type := ""
var uses_original_sheet := false
var original_sheet_cell := 64
## Tests can point only the optional move atlas at a missing fixture without hiding the main sheet.
## Empty means the normal ArtSettings lookup.
var moves_sheet_path_override := ""
var body_color := Color.WHITE
var max_hp := 100.0
var hp := 100.0
var attack_power := 100.0
var defense := 0.0
var speed := 330.0
var jump_velocity := -720.0
var weight := 1.0
var base_max_hp := 100.0
var base_attack_power := 100.0
var base_defense := 0.0
var base_speed := 330.0
var base_weight := 1.0
var hp_growth := 0.0
var attack_growth := 0.0
var defense_growth := 0.0
var speed_growth := 0.0
const UPGRADE_DEFAULTS := {
	"attack_multiplier": 1.0,
	"speed_multiplier": 1.0,
	"weight_multiplier": 1.0,
	"ringout_damage_scale": 1.0,
	"bonus_max_hp": 0.0,
	"bonus_air_jumps": 0,
	"ultimate_cooldown_scale": 1.0,
	"monster_damage_multiplier": 1.0,
	"hunt_soul_multiplier": 1.0
}
var upgrade_modifiers := UPGRADE_DEFAULTS.duplicate()
## Soul card states (D54): Air Dash is ready again on the floor; Chaser's seconds left; whether Last
## Flame burns now.
var air_dash_ready := true
var chaser_timer := 0.0
var last_flame_on := false
var down_tap_timer := 0.0
var drop_through_timer := 0.0
var current_floor_platform: Node
var drop_through_platform: Node
var is_guarding := false
var guard_direction := Vector2.RIGHT
var guard_duration := 0.0
var guard_parry_timer := 0.0
var guard_recovery_timer := 0.0
var guard_recovery_waived := false
var guard_dodge_timer := 0.0
var guard_dodge_invuln_timer := 0.0
var guard_dodge_cooldown_timer := 0.0
var _guard_roll_dir := 0 # Zero for a spot dodge.
var _pre_dodge_color := Color.WHITE
var facing := 1
var is_human := false
var is_dummy := false
## A training dummy's walk, -1 to 1 (practice mode's walking dummy; a dummy's speed is 0 otherwise).
var dummy_move := 0.0
var is_defeated := false
var knockback_velocity := Vector2.ZERO
var skill_dash_velocity := Vector2.ZERO
var skill_dash_timer := 0.0
var current_knockback_decay := KNOCKBACK_DECAY
## Fixed HP lost per ring-out; the match director raises it each phase.
var ringout_damage := 20.0
var ringout_damage_scale := 1.0
## Set by the match each frame (MatchDirector rules); 1.0 and 0.0 outside a match.
var incoming_damage_scale := 1.0
var recovery_rate := 0.0
var ai_aggression := 1.0
## Floor grip set by realm hazards each frame (1 = normal, Niflheim ice is lower):
## scales ground friction, ground acceleration and how fast ground knockback fades.
var ground_traction := 1.0
var time_since_damage := 0.0
var _hp_last_tick := -1.0
var score := 0
var damage_dealt := 0.0
var souls := 0
var soul_fraction := 0.0
var soul_picks := 0
var upgrades: Array[String] = []
var respawn_count := 0
var last_attacker: Node
var last_attacker_timer := 0.0
var invulnerable_timer := 0.0
var last_hit_absorbed := false
## The last hit's damage before any absorption (Luna's star barrier takes it in her place).
var last_incoming_damage := 0.0
## Hidden in a bush (RealmHazards): faded, and bots only notice up close.
var concealed := false
var action_epoch := 0
## Unlike action_epoch, this changes only when the fighter is placed again.
## Delayed hits must not survive a trip out and back to the original realm.
var relocation_epoch := 0
var ultimate_cooldown_timer := 0.0
var realm_index := 0
var is_realm_active := true
## False while a move draws its own effect art: its hit areas skip the generic slash (the
## coloured rectangle hides either way when art is on).
var attack_art_enabled := true
var realm_origin := Vector2.ZERO
var realm_size := Vector2(1280, 720)
var ringout_y := 900.0
var blast_left := -INF
var blast_right := INF
var ai_controller := ENEMY_AI_SCRIPT.new()
var spawn_point := Vector2.ZERO
var spawn_points: Array[Vector2] = []
var move_input := 0.0
var coyote_timer := 0.0
var jump_buffer_timer := 0.0
var _jump_grace_timer := 0.0
var _jump_grace_origin_y := 0.0
var attack_buffer_timer := 0.0
var _buffered_attack := &"basic_attack"
var attack_lock_timer := 0.0
## What a watcher can see of the current swing, the way a player reads the wind-up pose (bots
## guard from it; Codex QA-14 round 2 / debate D3): swings started so far, time since this one
## started, and its wind-up (0 for moves that act at once).
var attack_serial := 0
var attack_elapsed := 0.0
var attack_startup := 0.0
## How often each move really started, by skill bar slot ("j", "k", "l", "u", "i"; "k2", "l2",
## "u2", "i2" for a follow-up press) plus what a character counts itself (Frey's "wings", seconds
## of Nova's "flight"). The soak and the probes read it to see what bots use: a kit move no bot
## starts is one the player never meets (2026-11-24, reports/quality-systems-2026-11-24/).
var move_counts: Dictionary = {}
var hitstun_timer := 0.0
## Presentation-only timer for explicit stun attacks and hazards. Ordinary brief hitstun does not
## show the stun status icon.
var status_stun_timer := 0.0
var hitstop_timer := 0.0
const SHAKE_DURATION := 0.09
var _visual_rng := RandomNumberGenerator.new()
var _shake_time := 0.0
var _shake_offset := Vector2.ZERO
var _sprite_rest := Vector2.ZERO
var _body_rest := Vector2.ZERO
var current_attack_started_airborne := false
## Only an aerial J gets shorter recovery. Skills can use the same attack helper.
var _air_basic_serial := -1
var was_on_floor_last_frame := false
var movement_freeze_timer := 0.0
var movement_freeze_position := Vector2.ZERO
var _grab_holder: Node
## Pinned by Xion's doppelganger (2026-11-18): held where it caught the fighter, unable to act;
## hits land in full but push nothing (apply_pin_hold).
var pin_hold_timer := 0.0
var pin_hold_position := Vector2.ZERO
var _pin_token: Node
var _yuki_bursts: Dictionary[int, int] = {}
var control_slow_timer := 0.0
var control_jump_slow_timer := 0.0
var action_locked_until_land := false
var base_air_jumps := 1
var max_air_jumps := 1
var air_jumps_left := 1
var sprite_action := &""
var sprite_action_timer := 0.0
var landing_motion_timer := 0.0
## Seconds since the fighter left the floor (0 on it). A character's own landing art needs as much
## air as the landing sound (AudioManager.MIN_LAND_AIR_SECONDS).
var air_time := 0.0
## The highest point (lowest y) since the fighter left the floor, INF before it has been airborne,
## and the height of the last landing's fall from it (the landing art's size follows it).
var air_top_y := INF
var landing_drop := 0.0
## The effect looping over the body for the animation it plays now (get_motion_overlays).
var motion_overlay: AnimatedSprite2D
var motion_overlay_effect := ""
var victory_motion := false
var hurt_motion_duration := 0.0
## Last frame of a pose (_play_sprite_pose) to hold until the action ends; -1 for none.
var sprite_pose_last := -1
## Readable move animation (user 2026-10-15: "스프라이트의 각 모션이 잘 보이지도 않고"; proposal
## reports/tempo-proposal-2026-10-15.md, option B). A move row reaches its strike frame when the
## hit comes out (the end of the start-up), shows it for at least POSE_MIN_FRAME, then plays the
## follow-through at no less than POSE_MIN_FRAME per drawing, even past the end of the attack lock;
## moving, jumping or guarding after the lock cuts the rest. The frames are set by this clock, not
## by the sprite's own playback, and the clock stops during hitstop, so a landed hit freezes on
## the strike. (Before: the whole row ran inside two thirds of the move, about 45 drawings a second
## for a 0.17 s attack.) The follow-through is also never faster than the row's own speed, the fps
## the user adopted for it in the motion viewer (MotionSpeeds, 2026-10-15); the hit timing stays.
const POSE_MIN_FRAME := 3.0 / 60.0
## Where the strike sits in a row of more than two drawings (6 frames: the third, index 2).
const POSE_STRIKE_SHARE := 0.4
var sprite_pose_first := 0
var sprite_pose_times := PackedFloat32Array()
var sprite_pose_elapsed := 0.0
var sprite_pose_lock := 0.0
var sprite_pose_on_floor := true
## Defeat motion (user 2026-10-17: "캐릭터들 패배 모션 추가"). A fighter knocked out on the ground
## plays its `defeat` row, holds the last drawing DEFEAT_HOLD, then fades out over DEFEAT_FADE. With
## no such row, in the air or off the map it vanishes at once, as before. Collisions are already
## off, so the body is only a picture while it falls.
const DEFEAT_HOLD := 0.6
const DEFEAT_FADE := 0.4
var defeat_tween: Tween
## The attack area the last _spawn_* call created (characters tag it with set_meta to know later
## which move hit whom: Frey's launchers, Luna's precise star echoes).
var last_attack: Node

@onready var body: ColorRect = $Body
@onready var character_sprite: AnimatedSprite2D = get_node_or_null("CharacterSprite") as AnimatedSprite2D
@onready var name_label: Label = $NameLabel
@onready var hp_bar: ColorRect = $HpBar/Fill
@onready var soul_bar: ColorRect = $SoulBar/Fill
@onready var attack_scene := preload("res://scripts/Attack.gd")
@onready var projectile_scene := preload("res://scripts/Projectile.gd")
var guard_visual: Line2D
var guard_sprite: AnimatedSprite2D
var _parry_flash: CanvasItem
var status_icon: Sprite2D
var status_icon_kind := ""
var status_icon_phase := 0.0
## Luna's star mark (passive "별의 마법", 2026-11-03 D45): a marked fighter takes
## STAR_MARK_DAMAGE_SCALE of every hit until the mark runs out or its Luna bursts it.
const STAR_MARK_DAMAGE_SCALE := 1.1
const STAR_MARK_ARTS := ["luna_star_mark", "luna_star_charge"]
var star_mark_timer := 0.0
var star_mark_source: Node
var star_mark_icon: Sprite2D
## Nova's gravity stacks (passive "중력 중첩", 2026-11-03 D47): each stacking hit raises the stage
## (at most 3) and restarts GRAVITY_STACK_TIME; the stage then drops one step per that time.
## Stages 1 and 2 slow the walk and lower the jumps; stage 3 roots the fighter where it stands for
## GRAVITY_ROOT_TIME (no walking, jumping, moving skills or knockback; attacks and guard still
## work), then the stacks clear. Nothing stacks while rooted.
const GRAVITY_STACK_TIME := 2.0
const GRAVITY_ROOT_TIME := 2.0
const GRAVITY_MOVE_SCALES := [1.0, 0.8, 0.5]
## Jump height kept at each stage; the jump speed scales by its square root.
const GRAVITY_JUMP_HEIGHTS := [1.0, 0.8, 0.6]
const GRAVITY_MARK_COLOR := Color(0.72, 0.42, 1.0, 0.95)
var gravity_stage := 0
var gravity_stage_timer := 0.0
var gravity_root_timer := 0.0
var gravity_root_position := Vector2.ZERO
var gravity_source: Node
## Kept above zero by a gravity field the fighter stands in: stage 1's slow without a stack.
var gravity_field_timer := 0.0
var gravity_marks: Node2D

func _ready() -> void:
	add_to_group("players")
	spawn_point = global_position
	ai_controller.reset(global_position)
	body.pivot_offset = body.size * 0.5
	_body_rest = body.position
	configure_character_sprite()
	if is_instance_valid(character_sprite):
		character_sprite.animation_changed.connect(_update_motion_overlay)
		character_sprite.frame_changed.connect(_on_character_frame_changed)
	_create_guard_visual()
	_create_status_icon()
	was_on_floor_last_frame = is_on_floor()
	_update_visuals()
	_update_character_sprite(true)

func setup(data: Dictionary, new_player_id: int, human := false) -> void:
	player_id = new_player_id
	is_human = human
	is_dummy = false
	_apply_character_data(data)
	hp = max_hp
	call_deferred("_update_visuals")

func setup_dummy(new_player_id: int) -> void:
	player_id = new_player_id
	is_human = false
	is_dummy = true
	character_id = "dummy"
	display_name = "Dummy"
	role = "Training Dummy"
	body_color = Color(0.7, 0.7, 0.72)
	max_hp = 999.0
	hp = max_hp
	attack_power = 100.0
	defense = 0.0
	speed = 0.0
	jump_velocity = -650.0 * GAME_SCALE.JUMP_SPEED
	weight = 1.25
	call_deferred("_update_visuals")

func _apply_character_data(data: Dictionary) -> void:
	character_id = data.id
	display_name = data.name
	role = data.role
	ultimate_name = str(data.get("ultimate_name", "Ultimate"))
	ultimate_window = float(data.get("ultimate_window", 2.0))
	body_color = data.color
	base_max_hp = float(data.max_hp)
	base_attack_power = float(data.get("attack", 100.0))
	base_defense = float(data.get("defense", 0.0))
	base_speed = float(data.speed) * GAME_SCALE.MOVE
	var growth: Dictionary = data.get("growth", {})
	hp_growth = float(growth.get("max_hp", 0.0))
	attack_growth = float(growth.get("attack", 0.0))
	defense_growth = float(growth.get("defense", 0.0))
	speed_growth = float(growth.get("speed", 0.0)) * GAME_SCALE.MOVE
	jump_velocity = data.jump * GAME_SCALE.JUMP_SPEED
	base_weight = data.weight
	base_air_jumps = int(data.get("air_jumps", 1))
	_apply_growth_stats(false)

## Base stats + the character's growth curve (advanced by soul picks) + card modifiers.
func _apply_growth_stats(restore_gained_hp: bool) -> void:
	var previous_max_hp := max_hp
	var growth_steps := float(soul_picks * GROWTH_STEPS_PER_PICK)
	max_hp = base_max_hp + hp_growth * growth_steps + float(upgrade_modifiers.bonus_max_hp)
	defense = base_defense + defense_growth * growth_steps
	_apply_attack_and_speed()
	weight = base_weight * float(upgrade_modifiers.weight_multiplier)
	ringout_damage_scale = float(upgrade_modifiers.ringout_damage_scale)
	max_air_jumps = mini(base_air_jumps + int(upgrade_modifiers.bonus_air_jumps), MAX_AIR_JUMPS)
	if restore_gained_hp and max_hp > previous_max_hp:
		hp = minf(hp + max_hp - previous_max_hp, max_hp)

## Attack and speed alone: Last Flame and Chaser switch them during a match, and nothing else may
## be rebuilt then (the story scales a rival's max HP after _apply_growth_stats).
func _apply_attack_and_speed() -> void:
	var growth_steps := float(soul_picks * GROWTH_STEPS_PER_PICK)
	attack_power = (base_attack_power + attack_growth * growth_steps) * float(upgrade_modifiers.attack_multiplier) * (LAST_FLAME_ATTACK if last_flame_on else 1.0)
	speed = (base_speed + speed_growth * growth_steps) * float(upgrade_modifiers.speed_multiplier) * (LAST_FLAME_SPEED if last_flame_on else 1.0) * (CHASER_SPEED if chaser_timer > 0.0 else 1.0)

## Applies one soul card: {"id": String, "effects": {modifier_name: value}}.
## *_multiplier and *_scale effects multiply; bonus_* effects add.
func apply_upgrade(card: Dictionary) -> void:
	AUDIO.sound(self, "card_pick", {"enabled": is_human})
	upgrades.append(str(card.id))
	# Counted for the soak (move_counts): which cards the fighters took.
	count_move("card_%s" % card.id)
	soul_picks += 1
	var effects: Dictionary = card.get("effects", {})
	for key in effects:
		if not upgrade_modifiers.has(key):
			push_warning("Unknown upgrade modifier: %s" % key)
			continue
		if str(key).ends_with("_multiplier") or str(key).ends_with("_scale"):
			upgrade_modifiers[key] = float(upgrade_modifiers[key]) * float(effects[key])
		else:
			upgrade_modifiers[key] = upgrade_modifiers[key] + effects[key]
	_apply_growth_stats(true)
	character_on_card(card)
	_update_visuals()
	_play_float_text("%s!" % tr(str(card.get("title", card.id))).to_upper(), Color(0.6, 0.9, 1.0))

## A 50 ms lock ends on the third 60 Hz tick, including when subtraction
## leaves a tiny positive remainder. Use the same boundary for its buffer.
func _tick_lock(remaining: float, delta: float) -> float:
	return 0.0 if remaining <= delta + TIMER_EPSILON else remaining - delta

func _physics_process(delta: float) -> void:
	if _shake_time > 0.0:
		_shake_time = maxf(0.0, _shake_time - delta)
		_apply_visual_shake()
	if is_defeated or not is_realm_active:
		return
	# The gap between hits includes the freeze itself, at the current game speed.
	if ultimate_window_timer > 0.0:
		_ultimate_hit_clock += delta
	if hitstop_timer > 0.0:
		hitstop_timer = maxf(hitstop_timer - delta, 0.0)
		return
	_update_status_icon(delta)
	landing_motion_timer = maxf(landing_motion_timer - delta, 0.0)
	attack_lock_timer = _tick_lock(attack_lock_timer, delta)
	if attack_lock_timer > 0.0:
		attack_elapsed += delta
	else:
		attack_elapsed = 0.0
		attack_startup = 0.0
		_air_basic_serial = -1
	_update_match_timers(delta)
	control_slow_timer = maxf(control_slow_timer - delta, 0.0)
	control_jump_slow_timer = maxf(control_jump_slow_timer - delta, 0.0)
	guard_recovery_timer = _tick_lock(guard_recovery_timer, delta)
	guard_dodge_cooldown_timer = _tick_lock(guard_dodge_cooldown_timer, delta)
	_update_guard_state(delta)
	down_tap_timer = maxf(down_tap_timer - delta, 0.0)
	_update_drop_through(delta)
	movement_freeze_timer = maxf(movement_freeze_timer - delta, 0.0)
	sprite_action_timer = maxf(sprite_action_timer - delta, 0.0)
	if sprite_pose_last >= 0 and sprite_action_timer > 0.0:
		_advance_sprite_pose(delta)
	if sprite_action_timer <= 0.0:
		sprite_action = &""
		_end_sprite_pose()
	character_physics_process(delta)
	hitstun_timer = _tick_lock(hitstun_timer, delta)
	var dodging := guard_dodge_timer > 0.0
	if dodging:
		_advance_guard_dodge(delta)
	elif hitstun_timer > 0.0:
		move_input = 0.0
	elif is_dummy:
		move_input = dummy_move
	elif is_human:
		_read_human_input(delta)
	else:
		_read_ai_input(delta)
	_try_buffered_attack(delta)
	if not dodging:
		_apply_movement(delta)
	if _jump_grace_timer > 0.0:
		_jump_grace_timer = 0.0 if is_on_floor() else _tick_lock(_jump_grace_timer, delta)
	_handle_landing_state()
	# Spend dash time after moving so a dash started between ticks gets its first step.
	if skill_dash_timer > 0.0:
		skill_dash_timer = _tick_lock(skill_dash_timer, delta)
		if skill_dash_timer <= 0.0:
			_end_skill_dash()
	_update_character_sprite()
	_update_motion_overlay()
	if global_position.y > ringout_y or global_position.x < blast_left or global_position.x > blast_right:
		_ringout()

func _update_match_timers(delta: float) -> void:
	if pin_hold_timer > 0.0:
		pin_hold_timer = maxf(pin_hold_timer - delta, 0.0)
		# Hits during the pin add no hitstun of their own; the pin keeps the fighter still.
		hitstun_timer = maxf(hitstun_timer, pin_hold_timer)
	ultimate_cooldown_timer = maxf(ultimate_cooldown_timer - delta, 0.0)
	ultimate_window_timer = maxf(ultimate_window_timer - delta, 0.0)
	ultimate_armor_timer = maxf(ultimate_armor_timer - delta, 0.0)
	last_attacker_timer = maxf(last_attacker_timer - delta, 0.0)
	if star_mark_timer > 0.0:
		star_mark_timer = maxf(star_mark_timer - delta, 0.0)
		_update_star_mark_icon()
	if gravity_stage > 0 or gravity_root_timer > 0.0 or gravity_field_timer > 0.0:
		_update_gravity_stacks(delta)
	if invulnerable_timer > 0.0:
		invulnerable_timer = maxf(invulnerable_timer - delta, 0.0)
		_update_protection_alpha()
	_update_card_states(delta)
	_update_recovery(delta)

## Out-of-combat regeneration while the match allows it (MatchDirector.RECOVERY_RATE).
func _update_recovery(delta: float) -> void:
	if hp < _hp_last_tick:
		time_since_damage = 0.0
	else:
		time_since_damage += delta
	if recovery_rate > 0.0 and time_since_damage >= RECOVERY_DELAY and hp < max_hp:
		var before := int(hp)
		hp = minf(hp + recovery_rate * delta, max_hp)
		if int(hp) != before:
			_update_visuals()
	_hp_last_tick = hp

## P1 still sees themselves faintly; everyone else almost disappears, name and bars too.
func set_concealed(value: bool) -> void:
	if concealed == value:
		return
	AUDIO.sound(self, "bush_rustle")
	concealed = value
	_update_protection_alpha()

func _visible_alpha() -> float:
	if not concealed:
		return 1.0
	return 0.55 if is_human else 0.18

func _update_protection_alpha() -> void:
	if guard_dodge_invuln_timer > 0.0:
		modulate.a = 0.55 if _guard_roll_dir != 0 else 0.45
	else:
		modulate.a = _visible_alpha() if int(invulnerable_timer * 12.0) % 2 == 0 else 0.45

func is_invulnerable() -> bool:
	return invulnerable_timer > 0.0 or guard_dodge_invuln_timer > 0.0

func grant_protection(duration := RESPAWN_PROTECTION) -> void:
	invulnerable_timer = maxf(invulnerable_timer, duration)

func _unhandled_input(event: InputEvent) -> void:
	if not is_human or is_defeated:
		return
	if event.is_action_released("guard"):
		_stop_guard(true)
		return
	if event.is_action_pressed("guard") and not event.is_echo():
		# In the air the guard key is free (a guard needs the floor): Air Dash takes it (D54).
		if is_on_floor():
			_try_start_guard()
		else:
			try_air_dash()
		return
	if is_guarding:
		# PadInput separates ordinary aiming from a deliberate stick flick.
		if not event.is_echo() and not event.has_meta(&"pad_input"):
			if event.is_action_pressed("move_left"):
				try_guard_dodge(-1)
			elif event.is_action_pressed("move_right"):
				try_guard_dodge(1)
			elif event.is_action_pressed("move_down"):
				try_guard_dodge(0)
		return
	for button in SKILL_BUTTONS:
		if event.is_action_pressed(button):
			_request_skill(button)
			return
	if hitstun_timer > 0.0 or guard_recovery_timer > 0.0:
		return
	if event.is_action_pressed("shift_action"):
		shift_action()
		return
	if event.is_action_pressed("move_down") and not event.is_echo() and guard_dodge_timer <= 0.0:
		_handle_down_tap()
	if event.is_action_pressed("basic_attack"):
		_buffered_attack = &"basic_attack"
		attack_buffer_timer = 0.0
		if _can_start_attack():
			basic_attack()
		else:
			attack_buffer_timer = ATTACK_BUFFER

## One pending button, newest press wins. A legal follow-up (e.g. Frey's
## second L) still cancels recovery immediately and consumes the press.
func _request_skill(button: StringName) -> void:
	attack_buffer_timer = 0.0
	if _can_start_attack():
		_press_attack(button)
	elif hitstun_timer > 0.0 or guard_recovery_timer > 0.0 or not _try_followup(button):
		_buffered_attack = button
		attack_buffer_timer = SKILL_BUFFER

func _press_attack(button: StringName) -> void:
	match button:
		&"basic_attack": basic_attack()
		&"skill_1": skill_one()
		&"skill_2": press_skill_two()
		&"skill_3": press_skill_three()
		&"ultimate": ultimate()

func _read_human_input(delta: float) -> void:
	if hitstun_timer > 0.0:
		move_input = 0.0
		return
	if not is_guarding and Input.is_action_pressed("guard"):
		_try_start_guard(false)
	if is_guarding:
		move_input = 0.0
		jump_buffer_timer = 0.0
		return
	if guard_recovery_timer > 0.0:
		move_input = 0.0
		jump_buffer_timer = 0.0
		return
	move_input = Input.get_axis("move_left", "move_right")
	# W/Up jump and aim up. PadInput sends jump for A, D-pad up and full stick tilt.
	if Input.is_action_just_pressed("jump"):
		jump_buffer_timer = JUMP_BUFFER
	else:
		jump_buffer_timer = maxf(jump_buffer_timer - delta, 0.0)
	if Input.is_action_just_released("jump") and velocity.y < 0.0:
		velocity.y *= JUMP_CUT_MULTIPLIER

func _read_ai_input(delta: float) -> void:
	ai_controller.update(self, delta)

func _try_start_guard(fresh_press := true) -> void:
	if not is_on_floor() or not _can_start_attack():
		return
	if movement_freeze_timer > 0.0 or skill_dash_timer > 0.0:
		return
	is_guarding = true
	guard_duration = 0.0
	guard_parry_timer = GUARD_PARRY_WINDOW if fresh_press else 0.0
	guard_recovery_waived = false
	velocity.x = 0.0
	jump_buffer_timer = 0.0
	attack_buffer_timer = 0.0
	_update_guard_direction_from_input()
	_update_guard_visual()

func _stop_guard(use_recovery: bool) -> void:
	if not is_guarding:
		return
	var recover := use_recovery and not guard_recovery_waived
	_reset_guard_state()
	if recover:
		guard_recovery_timer = GUARD_RECOVERY

func _reset_guard_state() -> void:
	is_guarding = false
	guard_duration = 0.0
	guard_parry_timer = 0.0
	guard_recovery_timer = 0.0
	guard_recovery_waived = false
	if is_instance_valid(guard_visual):
		guard_visual.scale = Vector2.ONE
	if is_instance_valid(_parry_flash):
		_parry_flash.hide()
		_parry_flash.queue_free()
		_parry_flash = null
	# A release can arrive during hitstop, before the next physics or sprite tick.
	_update_guard_visual()
	if is_instance_valid(character_sprite) and character_sprite.animation == _get_sprite_animation_name(&"shield"):
		_update_character_sprite()

## Called on a fresh direction, never by polling held movement or on guard entry.
func try_guard_dodge(direction: int) -> void:
	if not is_human or is_defeated or not is_realm_active or not is_guarding or not is_on_floor():
		return
	if guard_dodge_cooldown_timer > 0.0 or hitstun_timer > 0.0 or attack_lock_timer > 0.0:
		return
	if direction != 0 and is_gravity_rooted():
		return
	_reset_guard_state()
	_guard_roll_dir = direction
	guard_dodge_timer = GUARD_ROLL_TIME if direction != 0 else GUARD_SPOT_TIME
	guard_dodge_cooldown_timer = GUARD_DODGE_COOLDOWN
	_begin_attack_lock(guard_dodge_timer)
	move_input = 0.0
	velocity = Vector2.ZERO
	knockback_velocity = Vector2.ZERO
	down_tap_timer = 0.0
	if direction != 0:
		facing = direction
		_play_sprite_action(&"tumble" if _has_motion_row(&"tumble") else &"walk", guard_dodge_timer)
	else:
		_play_sprite_action(&"land" if _has_motion_row(&"land") else &"idle", guard_dodge_timer)

func _advance_guard_dodge(delta: float) -> void:
	var rolling := _guard_roll_dir != 0
	if rolling and not is_gravity_rooted():
		# Sweep the body against walls. Probe the floor at the next foot position
		# so the last step on a thin platform cannot carry us over its edge.
		var step := _guard_roll_dir * GUARD_ROLL_DISTANCE * minf(delta, guard_dodge_timer) / GUARD_ROLL_TIME
		var feet := global_position + Vector2(step, 0)
		var ray := PhysicsRayQueryParameters2D.create(feet + Vector2.UP * 4, feet + Vector2.DOWN * 4, WORLD_LAYER)
		if not get_world_2d().direct_space_state.intersect_ray(ray).is_empty():
			move_and_collide(Vector2(step, 0))
	guard_dodge_timer = _tick_lock(guard_dodge_timer, delta)
	var elapsed := (GUARD_ROLL_TIME if rolling else GUARD_SPOT_TIME) - guard_dodge_timer
	var until := GUARD_ROLL_INVULN_END if rolling else GUARD_SPOT_INVULN_END
	_set_guard_dodge_invuln(_tick_lock(until, elapsed) if elapsed + TIMER_EPSILON >= GUARD_DODGE_INVULN_START else 0.0)
	if guard_dodge_timer <= 0.0 and rolling:
		facing = -_guard_roll_dir
		_guard_roll_dir = 0

## Only the dodge owns the cyan tint. Preserve story colors and let concealment
## and respawn protection take over alpha again when the window closes.
func _set_guard_dodge_invuln(remaining: float) -> void:
	var was_active := guard_dodge_invuln_timer > 0.0
	guard_dodge_invuln_timer = remaining
	if was_active == (remaining > 0.0):
		return
	if remaining > 0.0:
		_pre_dodge_color = modulate
		modulate *= Color(0.9, 1.2, 1.3)
	else:
		modulate = _pre_dodge_color
	_update_protection_alpha()

func _interrupt_guard_dodge() -> void:
	if guard_dodge_timer <= 0.0:
		return
	guard_dodge_timer = 0.0
	_set_guard_dodge_invuln(0.0)
	_guard_roll_dir = 0
	attack_lock_timer = 0.0
	sprite_action_timer = 0.0
	sprite_action = &""
	_update_character_sprite()

func _update_guard_state(delta: float) -> void:
	if not is_guarding:
		return
	if is_human and not Input.is_action_pressed("guard"):
		_stop_guard(true)
		return
	guard_duration += delta
	guard_parry_timer = _tick_lock(guard_parry_timer, delta)
	if is_human and hitstun_timer <= 0.0:
		_update_guard_direction_from_input()
	_update_guard_visual()

func _update_guard_direction_from_input() -> void:
	var direction := Vector2(
		Input.get_axis("move_left", "move_right"),
		Input.get_axis("move_up", "move_down")
	)
	# Bots guard toward the attacker they saw (EnemyAI.guard_aim; debate 2026-10-08, D2).
	if not is_human and ai_controller.guard_aim.length() > 0.2:
		direction = ai_controller.guard_aim
	if direction.length() < 0.2:
		direction = Vector2(facing, 0.0)
	guard_direction = direction.normalized()
	if absf(guard_direction.x) > 0.2:
		facing = 1 if guard_direction.x > 0.0 else -1

func _to_cardinal_direction(direction: Vector2) -> Vector2:
	if absf(direction.x) >= absf(direction.y):
		return Vector2(signf(direction.x) if absf(direction.x) > 0.01 else float(facing), 0.0)
	return Vector2(0.0, signf(direction.y))

func _create_guard_visual() -> void:
	guard_visual = Line2D.new()
	guard_visual.name = "GuardVisual"
	guard_visual.z_index = 5
	guard_visual.width = 6.0
	guard_visual.antialiased = true
	guard_visual.visible = false
	add_child(guard_visual)
	guard_sprite = EFFECT_STRIPS.spawn(self, "guard_bubble", GUARD_ART_CENTRE + Vector2.RIGHT * GUARD_ART_FORWARD, Vector2.ONE, false, 5, Color.WHITE, true)
	if guard_sprite != null:
		guard_sprite.pause()
		guard_sprite.frame = 0
		guard_sprite.visible = false

func _update_guard_visual() -> void:
	var has_art := is_instance_valid(guard_sprite)
	if has_art:
		guard_sprite.visible = is_guarding
	if is_instance_valid(guard_visual):
		guard_visual.visible = is_guarding and not has_art
	if not is_guarding or not is_instance_valid(guard_visual):
		return
	var reduction := _get_guard_reduction()
	if has_art:
		guard_sprite.position = GUARD_ART_CENTRE + guard_direction * GUARD_ART_FORWARD
		guard_sprite.modulate = Color(1, 1, 1, 0.48 + reduction * 0.52)
		guard_sprite.frame = 2 if guard_parry_timer > 0.0 else (1 if guard_visual.scale.x > 1.05 else 0)
		guard_sprite.rotation = guard_direction.angle()
		return
	guard_visual.default_color = Color(0.35, 0.88, 1.0, 0.28 + reduction * 0.62)
	guard_visual.width = 3.5 + reduction * 4.0
	var start_angle := guard_direction.angle() - GUARD_HALF_ANGLE
	# The plain arc (F2 prototype art) wraps the same centre as the art, clear of the body.
	var arc_points := PackedVector2Array()
	for index in 9:
		var angle := start_angle + 2.0 * GUARD_HALF_ANGLE * float(index) / 8.0
		arc_points.append(GUARD_ART_CENTRE + Vector2(cos(angle) * 52.0, sin(angle) * 56.0))
	guard_visual.points = arc_points

func _get_guard_reduction() -> float:
	var decay_ratio := clampf(guard_duration / GUARD_DECAY_TIME, 0.0, 1.0)
	return lerpf(GUARD_START_REDUCTION, GUARD_MIN_REDUCTION, decay_ratio)

func _handle_down_tap() -> void:
	if down_tap_timer > 0.0:
		down_tap_timer = 0.0
		_try_drop_through_platform()
	else:
		down_tap_timer = DROP_TAP_WINDOW

func _try_drop_through_platform() -> void:
	_drop_through(false)

## Down and jump together on a thin platform: through it instead of up. A gamepad's way (PadInput
## asks before it presses jump); tapping down twice stays. True when the fighter dropped.
func drop_through_by_jump() -> bool:
	return _drop_through(true)

func _drop_through(with_jump: bool) -> bool:
	if not is_on_floor() or is_defeated or hitstun_timer > 0.0 or guard_dodge_timer > 0.0:
		return false
	if movement_freeze_timer > 0.0 or skill_dash_timer > 0.0:
		return false
	# Down twice with jump held or just pressed is a jump, not a drop.
	if not with_jump and (jump_buffer_timer > 0.0 or Input.is_action_pressed("jump")):
		return false
	if not is_instance_valid(current_floor_platform):
		_update_current_floor_platform()
	if not _platform_allows_drop_through(current_floor_platform):
		return false
	drop_through_platform = current_floor_platform
	add_collision_exception_with(drop_through_platform)
	drop_through_timer = DROP_THROUGH_TIME
	current_floor_platform = null
	coyote_timer = 0.0
	jump_buffer_timer = 0.0
	global_position.y += 4.0
	velocity.y = maxf(velocity.y, DROP_THROUGH_SPEED)
	return true

func _platform_allows_drop_through(platform: Node) -> bool:
	return is_instance_valid(platform) \
		and platform.is_in_group("sub_platforms") \
		and bool(platform.get_meta("allows_drop_through", false))

func _update_drop_through(delta: float) -> void:
	if drop_through_timer <= 0.0:
		return
	drop_through_timer = maxf(drop_through_timer - delta, 0.0)
	if drop_through_timer <= 0.0:
		_clear_drop_through_exception()

func _clear_drop_through_exception() -> void:
	if is_instance_valid(drop_through_platform):
		remove_collision_exception_with(drop_through_platform)
	drop_through_platform = null
	drop_through_timer = 0.0

func _update_current_floor_platform() -> void:
	current_floor_platform = null
	if not is_on_floor():
		return
	for index in get_slide_collision_count():
		var collision := get_slide_collision(index)
		if collision.get_normal().dot(up_direction) < 0.7:
			continue
		var collider := collision.get_collider()
		if collider is Node and collider.is_in_group("platforms"):
			current_floor_platform = collider
			return

func _apply_movement(delta: float) -> void:
	# A doppelganger's pin, then a gravity root, hold the fighter over anything else that would
	# move it (a grab, a pull).
	if pin_hold_timer > 0.0 or movement_freeze_timer > 0.0 or gravity_root_timer > 0.0:
		if pin_hold_timer > 0.0:
			global_position = pin_hold_position
		else:
			global_position = gravity_root_position if gravity_root_timer > 0.0 else movement_freeze_position
		velocity = Vector2.ZERO
		knockback_velocity = Vector2.ZERO
		skill_dash_velocity = Vector2.ZERO
		return
	if skill_dash_timer > 0.0:
		# A fractional last tick covers only the distance left, even at lower game speeds.
		var dash_velocity := skill_dash_velocity * minf(skill_dash_timer / delta, 1.0)
		velocity = dash_velocity + knockback_velocity
		move_and_slide()
		velocity -= dash_velocity
		velocity -= knockback_velocity
		_apply_player_soft_collision(delta)
		knockback_velocity = knockback_velocity.move_toward(Vector2.ZERO, current_knockback_decay * delta)
		return
	var custom_gravity_applied := apply_character_gravity(delta)
	if is_on_floor():
		coyote_timer = COYOTE_TIME
		air_jumps_left = max_air_jumps
		air_dash_ready = true
	else:
		coyote_timer = maxf(coyote_timer - delta, 0.0)
		if not custom_gravity_applied:
			var gravity_scale := FALL_GRAVITY_MULTIPLIER if velocity.y > 0.0 else 1.0
			velocity.y = minf(velocity.y + GRAVITY * gravity_scale * delta, MAX_FALL_SPEED)

	var on_floor := is_on_floor()
	var accel := FLOOR_ACCEL * (0.4 + 0.6 * ground_traction) if on_floor else AIR_ACCEL
	var control_speed_scale: float = (0.55 if control_slow_timer > 0.0 else 1.0) * GRAVITY_MOVE_SCALES[mini(gravity_effect_stage(), 2)]
	var character_movement_multiplier := get_character_movement_multiplier()
	var mobility_scale := 1.0
	if attack_lock_timer > 0.0:
		mobility_scale = ATTACK_GROUND_MOBILITY if is_on_floor() else ATTACK_AIR_MOBILITY
	if not custom_gravity_applied:
		if absf(move_input) > 0.01:
			facing = 1 if move_input > 0.0 else -1
			velocity.x = move_toward(velocity.x, move_input * speed * control_speed_scale * mobility_scale * character_movement_multiplier, accel * mobility_scale * character_movement_multiplier * delta)
		else:
			velocity.x = move_toward(velocity.x, 0.0, FRICTION * (ground_traction if is_on_floor() else 1.0) * delta)

		if attack_lock_timer <= 0.0 and jump_buffer_timer > 0.0 and coyote_timer > 0.0:
			_jump_grace_origin_y = global_position.y
			_jump_grace_timer = JUMP_UP_ATTACK_GRACE
			velocity.y = jump_velocity * (0.78 if control_jump_slow_timer > 0.0 else 1.0) * gravity_jump_scale()
			_restart_jump_motion()
			_spawn_jump_effect(false)
			jump_buffer_timer = 0.0
			coyote_timer = 0.0
		elif attack_lock_timer <= 0.0 and jump_buffer_timer > 0.0 and air_jumps_left > 0 and not character_defers_air_jump():
			_perform_air_jump()

	var input_velocity := velocity
	velocity = input_velocity + knockback_velocity + skill_dash_velocity
	move_and_slide()
	_update_current_floor_platform()
	velocity -= knockback_velocity
	velocity -= skill_dash_velocity
	_apply_player_soft_collision(delta)
	knockback_velocity = knockback_velocity.move_toward(Vector2.ZERO, current_knockback_decay * delta)
	skill_dash_velocity = skill_dash_velocity.move_toward(Vector2.ZERO, SKILL_DASH_DECAY * delta)

func basic_attack() -> void:
	if not _can_start_attack():
		return
	var attack_dir := _get_attack_direction()
	var attack_type := _get_basic_attack_type(attack_dir)
	# W/Up also jumps. A near-simultaneous J belongs to the ground move, even
	# on a coyote jump where there may no longer be a floor to snap onto.
	var ground_up := is_human and not is_on_floor() and _jump_grace_timer > 0.0 \
		and Input.is_action_pressed("move_up") and global_position.y >= _jump_grace_origin_y - JUMP_UP_ATTACK_MAX_RISE
	if ground_up:
		global_position.y = _jump_grace_origin_y
		velocity.y = 0.0
		_jump_grace_timer = 0.0
		apply_floor_snap()
		attack_type = "up"
	var previous_serial := attack_serial
	perform_basic_attack(attack_type, attack_dir)
	AUDIO.basic(self, attack_type)
	if attack_lock_timer > 0.0:
		if ground_up:
			current_attack_started_airborne = false
		if current_attack_started_airborne and attack_serial != previous_serial:
			_air_basic_serial = attack_serial
		count_move("j")

func shift_action() -> void:
	if _can_start_attack() and can_use_shift_action():
		perform_shift_action()

func can_use_shift_action() -> bool:
	return false

func perform_shift_action() -> void:
	pass

func skill_one() -> void:
	if _try_followup(&"skill_1") or not _can_start_attack():
		return
	var mark := _move_mark()
	AUDIO.begin_action(self)
	perform_skill_one()
	AUDIO.end_action(self, "1")
	_count_if_started("k", mark)

func skill_two() -> void:
	if not _can_start_attack():
		return
	var mark := _move_mark()
	AUDIO.begin_action(self)
	perform_skill_two()
	AUDIO.end_action(self, "2")
	_count_if_started("l", mark)

## The third skill (U, 2026-11-03 D47): only characters that have one (has_skill_three).
func skill_three() -> void:
	if not has_skill_three() or not _can_start_attack():
		return
	var mark := _move_mark()
	AUDIO.begin_action(self)
	perform_skill_three()
	AUDIO.end_action(self, "3")
	_count_if_started("u", mark)

## L and U as buttons: the follow-up while one is open, else the skill. Players and bots press
## them the same way.
func press_skill_two() -> void:
	if not _try_followup(&"skill_2"):
		skill_two()

func press_skill_three() -> void:
	if not _try_followup(&"skill_3"):
		skill_three()

func _try_followup(button: StringName) -> bool:
	if guard_dodge_timer > 0.0:
		return false
	match button:
		&"skill_1":
			if not try_skill_one_followup():
				return false
			count_move("k2")
		&"skill_2":
			if not try_skill_two_followup():
				return false
			count_move("l2")
		&"skill_3":
			if not try_skill_three_followup():
				return false
			count_move("u2")
		&"ultimate":
			ultimate_followup_started = false
			if not try_ultimate_followup():
				return false
			if ultimate_followup_started:
				ultimate_armor_timer = ULTIMATE_ARMOR_TIME
				AUDIO.ultimate_started(self, true)
				count_move("i2")
		_:
			return false
	_air_basic_serial = -1
	return true

func ultimate() -> void:
	# Follow-up presses (Nova's slingshot stages, Luna's heart laser) are part of the same ultimate.
	if _try_followup(&"ultimate") or not _can_start_attack() or not is_ultimate_ready():
		return
	ultimate_cooldown_timer = ultimate_cooldown()
	_clear_ultimate_hits() # Practice can refill the cooldown before the window closes.
	ultimate_window_timer = ultimate_window
	ultimate_armor_timer = ULTIMATE_ARMOR_TIME
	AUDIO.ultimate_started(self)
	perform_ultimate()
	ultimate_cast.emit(self)
	count_move("i")

func count_move(key: String, amount := 1.0) -> void:
	move_counts[key] = float(move_counts.get(key, 0.0)) + amount

## A skill press starts a move when it locks the fighter or begins a swing (the sound of a skill
## is decided the same way, AudioManager.end_action).
func _move_mark() -> Array:
	return [attack_lock_timer, attack_serial]

func _count_if_started(key: String, mark: Array) -> void:
	if attack_lock_timer > float(mark[0]) or attack_serial > int(mark[1]):
		count_move(key)

func is_ultimate_ready() -> bool:
	return ultimate_cooldown_timer <= 0.0

## Skill one would start right now (bots ask for a recovery skill only then). Characters with
## their own limits add them (Rio: one blink per airtime).
func can_use_skill_one() -> bool:
	return _can_start_attack()

## [seconds left, full cooldown] for a skill bar slot ("j", "k", "l", "u", "i"); zero when the move
## has no cooldown. Characters with a skill cooldown add theirs (Rio's rune shield).
func skill_cooldown(slot: String) -> Vector2:
	if slot == "i":
		return Vector2(ultimate_cooldown_timer, ultimate_cooldown())
	return Vector2.ZERO

## A short count the skill bar shows in a slot's corner ("" for none): Xion's rounds on J.
func skill_counter(_slot: String) -> String:
	return ""

func perform_basic_attack(_attack_type: String, _direction: Vector2) -> void:
	pass

func perform_skill_one() -> void:
	pass

func perform_skill_two() -> void:
	pass

## True for a character with a third skill on U (the skill bar shows its slot).
func has_skill_three() -> bool:
	return false

func perform_skill_three() -> void:
	pass

func perform_ultimate() -> void:
	pass

func try_skill_two_followup() -> bool:
	return false

func try_skill_three_followup() -> bool:
	return false

func try_skill_one_followup() -> bool:
	return false

func try_ultimate_followup() -> bool:
	return false

func character_physics_process(_delta: float) -> void:
	pass

func character_landing_state() -> void:
	pass

## An air jump was just spent (`air_jumps_left` is already lowered). Presentation only.
func character_on_air_jump() -> void:
	pass

## True while the character decides what an air jump press becomes (Frey: a held press is her
## wing hover); she then calls `_perform_air_jump()` herself for a tap.
func character_defers_air_jump() -> bool:
	return false

## A row the character plays off the floor instead of jump/fall (Nova's flight in her field), or
## empty for the usual frames.
func character_air_motion() -> StringName:
	return &""

## This fighter's damage scale on a hit against `target`: Hunter's (a soul card) against monsters,
## and a character's own on top (Rio's backstab, D50). Fighters and monsters ask it when they take
## the hit.
func damage_scale_against(target: Node) -> float:
	if is_instance_valid(target) and target.is_in_group("realm_monsters"):
		return float(upgrade_modifiers.monster_damage_multiplier)
	return 1.0

## Motion effects (pixelfx, user 2026-11-04), presentation only. {animation: effect}: the effect
## (scripts/Vfx.gd name) loops over the body while that sprite animation plays, its anchor on the
## feet, mirrored with the facing (Luna's idle stars).
func get_motion_overlays() -> Dictionary:
	return {}

## [animation, frame, effect, foot x, drawings] entries: when that drawing comes up while the fighter
## runs on the floor, the effect plays once at the foot (x from the feet for a fighter facing right,
## mirrored) and stays where the foot landed, over as many drawings of the row as `drawings`, so it
## keeps pace with the motion (Frey's step dust: one step, user 2026-11-04).
func get_motion_frame_effects() -> Array:
	return []

## The character's own landing art (scripts/Vfx.gd name) for a fall of `drop` px, shown on every
## landing from a jump or fall and in place of the grey dust (Luna's stardust, big or small); empty:
## the dust after an action only.
func character_landing_effect(_drop: float) -> String:
	return ""

## True when that landing art is drawn facing right and turned the fighter's way (Frey's, pick cup
## 2026-11-19); Luna's stardust keeps its one way.
func character_landing_effect_turns() -> bool:
	return false

## The character's own take-off art (scripts/Vfx.gd name) for a jump from the floor or, `air`, in the air;
## empty for none (pick cup 2026-11-19, D49: Frey's and normal Luna's).
func character_jump_effect(_air: bool) -> String:
	return ""

## The take-off art at the feet where the jump began, turned the fighter's way and as faint as a hidden
## fighter (like the landing art); it stays where it was left.
func _spawn_jump_effect(air: bool) -> void:
	var effect := character_jump_effect(air)
	if effect != "":
		EFFECT_STRIPS.spawn(get_parent(), effect, global_position, Vector2(facing, 1.0), false, 4, Color(1, 1, 1, _visible_alpha()))

func _perform_air_jump() -> void:
	_jump_grace_timer = 0.0
	velocity.y = jump_velocity * 0.86 * (0.78 if control_jump_slow_timer > 0.0 else 1.0) * gravity_jump_scale()
	_restart_jump_motion()
	_spawn_jump_effect(true)
	air_jumps_left -= 1
	jump_buffer_timer = 0.0
	character_on_air_jump()

func character_on_hit() -> void:
	pass

## A full reset also restores the character's resources.
func character_on_respawn() -> void:
	character_cleanup()

## End active moves and remove their objects without refilling resources.
func character_cleanup() -> void:
	_reset_input_windows()

func character_on_tagged_attack_landed(_hit_tag: String) -> void:
	pass

## A character defence that takes a hit without knockback or hitstun (Rio's rune shield):
## return the damage multiplier while it is up, or -1 when hits land normally.
func character_hit_absorption() -> float:
	return -1.0

func character_on_hit_absorbed(_attacker: Node, _knockback: float, _direction: Vector2) -> void:
	pass

func configure_character_sprite() -> void:
	pass

## Character scripts override this with rows [name, frame count, fps, loop]. An empty table keeps
## the seven-row main sheet as the only atlas.
func get_move_sheet_rows() -> Array:
	return []

## The main sheet's seven rows in this order; a character redrawn with 6-frame rows (D33) overrides
## the frame counts and fps.
func get_sheet_rows() -> Array:
	return ORIGINAL_SHEET_ROWS

## Cuts the character's original sheet (ArtSettings, body_type variant first) into the
## shared animations. Returns false when there is none (the placeholder body shows).
func _configure_original_sheet(id: String) -> bool:
	var sheet := SHEET_ART.original_character_sheet(id, body_type)
	if sheet == null:
		return false
	original_sheet_cell = int(sheet.get_width() / SHEET_COLUMNS)
	var frames := SHEET_FRAMES.create_frames()
	_add_sheet_animations(frames, id, sheet)
	_configure_move_sheet(frames, id, get_move_sheet_rows())
	character_sprite.sprite_frames = frames
	character_sprite.play(StringName("%s_idle" % id))
	uses_original_sheet = true
	return true

func _configure_move_sheet(frames: SpriteFrames, id: String, rows: Array) -> bool:
	if rows.is_empty():
		return false
	var sheet: Texture2D
	if moves_sheet_path_override != "":
		if ResourceLoader.exists(moves_sheet_path_override):
			sheet = load(moves_sheet_path_override) as Texture2D
	else:
		sheet = SHEET_ART.original_character_moves_sheet(id, body_type)
	return _add_move_sheet_animations(frames, id, sheet, rows)

## Adds move-specific rows from a second atlas. The row table belongs to the character, while the
## common loader enforces the six-column contract. Its cell may be larger than the main one when the
## main sheet is drawn 1:1 (D34: 192 px, so big poses keep the idle head size). Frames are drawn
## centred at the main sheet's pixel scale, so a larger cell keeps its feet line as far below its
## centre as the main cell does (y=152 in 192 = y=120 in 128) and the feet stay put.
func _add_move_sheet_animations(frames: SpriteFrames, prefix: String, sheet: Texture2D, rows: Array) -> bool:
	if sheet == null or sheet.get_width() % SHEET_COLUMNS != 0:
		return false
	var cell := int(sheet.get_width() / SHEET_COLUMNS)
	if cell != original_sheet_cell and (cell < original_sheet_cell or original_sheet_cell != int(SHEET_SCREEN_CELL)):
		return false
	if sheet.get_height() < cell * _sheet_row_span(rows):
		return false
	# A row longer than six frames continues on the next sheet row (Luna's 12-frame transform).
	var start_row := 0
	for spec in rows:
		SHEET_FRAMES.add_grid(frames, StringName("%s_%s" % [prefix, spec[0]]), sheet, Vector2i(cell, cell), SHEET_COLUMNS, start_row * SHEET_COLUMNS, int(spec[1]), _row_fps(prefix, spec), bool(spec[3]))
		start_row += ceili(float(spec[1]) / SHEET_COLUMNS)
	return true

## A row's playback speed: the user's adopted one (MotionSpeeds) or the table's.
func _row_fps(prefix: String, spec: Array) -> float:
	return MOTION_SPEEDS.fps(prefix, body_type, String(spec[0]), float(spec[2]))

## Sheet rows a row table fills: one per entry, two for a 7-12 frame entry.
func _sheet_row_span(rows: Array) -> int:
	var span := 0
	for spec in rows:
		span += ceili(float(spec[1]) / SHEET_COLUMNS)
	return span

## Adds <prefix>_idle ... <prefix>_hurt from a sheet with the same cell size as the main
## one (a second sheet such as Brave Luna's). Returns false when the cell size differs.
## `rows` defaults to get_sheet_rows(); a row longer than six frames (an 8-frame walk) continues on
## the next sheet row, and the rows after it start below it.
func _add_sheet_animations(frames: SpriteFrames, prefix: String, sheet: Texture2D, rows: Array = []) -> bool:
	var cell := int(sheet.get_width() / SHEET_COLUMNS)
	if cell != original_sheet_cell:
		return false
	if rows.is_empty():
		rows = get_sheet_rows()
	var start_row := 0
	for spec in rows:
		SHEET_FRAMES.add_grid(frames, StringName("%s_%s" % [prefix, spec[0]]), sheet, Vector2i(cell, cell), SHEET_COLUMNS, start_row * SHEET_COLUMNS, int(spec[1]), _row_fps(prefix, spec), bool(spec[3]))
		start_row += ceili(float(spec[1]) / SHEET_COLUMNS)
	_add_optional_motion_rows(frames, prefix)
	return true

## Adopted strips: <prefix>[_<body>]_<row>.png, one horizontal row of square cells.
## In particular luna_brave_* stays in the luna folder. No candidate art is read here.
func _add_optional_motion_rows(frames: SpriteFrames, prefix: String) -> void:
	for spec in OPTIONAL_MOTION_ROWS:
		var stems: Array[String] = [prefix]
		if body_type != "":
			stems.push_front("%s_%s" % [prefix, body_type])
		for stem in stems:
			var path := "res://assets/art/%s/%s_%s.png" % [prefix.get_slice("_", 0), stem, spec[0]]
			if ResourceLoader.exists(path):
				if _add_optional_motion_strip(frames, prefix, load(path) as Texture2D, spec):
					break

func _add_optional_motion_strip(frames: SpriteFrames, prefix: String, strip: Texture2D, spec: Array) -> bool:
	if strip == null:
		return false
	var cell := strip.get_height()
	var expected_cell := 192 if spec[0] in WIDE_MOTION_ROWS else 128
	if cell != expected_cell or strip.get_width() != cell * int(spec[1]) or original_sheet_cell != 128:
		return false
	var row := StringName("%s_%s" % [prefix, spec[0]])
	if frames.has_animation(row):
		frames.remove_animation(row)
	SHEET_FRAMES.add_strip(frames, row, strip, Vector2i(cell, cell), 0, int(spec[1]), _row_fps(prefix, spec), bool(spec[3]))
	return true

## Draw settings for the original sheet: feet on the collision origin at either version.
func _original_sheet_style() -> Dictionary:
	var cell := float(original_sheet_cell)
	var draw_scale := SHEET_SCREEN_CELL / cell
	var feet := float(SHEET_FEET_Y.get(original_sheet_cell, cell * 0.75))
	return {
		"position": Vector2(0, -(feet - cell * 0.5) * draw_scale),
		"scale": Vector2(draw_scale, draw_scale),
		"filter": CanvasItem.TEXTURE_FILTER_NEAREST
	}

func get_character_sprite_style() -> Dictionary:
	return {
		"position": Vector2(0, -32),
		"scale": Vector2(2.0, 2.0),
		"filter": CanvasItem.TEXTURE_FILTER_NEAREST
	}

func get_character_movement_multiplier() -> float:
	return 1.0

func apply_character_gravity(_delta: float) -> bool:
	return false

func _can_start_attack() -> bool:
	return attack_lock_timer <= 0.0 \
		and hitstun_timer <= 0.0 \
		and guard_recovery_timer <= 0.0 \
		and guard_dodge_timer <= 0.0 \
		and not is_guarding \
		and not action_locked_until_land

func _try_buffered_attack(delta: float) -> void:
	if attack_buffer_timer <= 0.0 or not is_human:
		return
	if attack_buffer_timer + TIMER_EPSILON >= delta and _can_start_attack():
		attack_buffer_timer = 0.0
		_press_attack(_buffered_attack)
	else:
		attack_buffer_timer = _tick_lock(attack_buffer_timer, delta)

func _get_attack_direction() -> Vector2:
	var x := Input.get_axis("move_left", "move_right") if is_human else float(facing)
	var y := Input.get_axis("move_up", "move_down") if is_human else 0.0
	# Bots aim like a held stick: up and down attacks at targets above and below (2026-10-08).
	if not is_human and ai_controller.aim_direction.length() > 0.2:
		x = ai_controller.aim_direction.x
		y = ai_controller.aim_direction.y
	var direction := Vector2(x, y)
	if direction.length() < 0.2:
		direction = Vector2(facing, 0)
	if absf(direction.x) > 0.05:
		facing = 1 if direction.x > 0.0 else -1
	return direction.normalized()

func _get_basic_attack_type(direction: Vector2) -> String:
	if not is_on_floor():
		if direction.y < -0.45:
			return "air_up"
		if direction.y > 0.45:
			return "air_down"
		return "air_side"
	if direction.y < -0.45:
		return "up"
	if direction.y > 0.45:
		return "down"
	if absf(direction.x) > 0.45:
		return "side"
	return "neutral"

func _dir_offset(direction: Vector2, distance: float) -> Vector2:
	return Vector2(direction.x * distance, -16 + direction.y * distance)

func _dir_size(direction: Vector2, base_size: Vector2) -> Vector2:
	if absf(direction.y) > absf(direction.x):
		return Vector2(base_size.y, base_size.x)
	return base_size

## Both ordinary attacks and custom casts supersede a pending wind-up.
## Changing the recovery of the same move keeps its serial.
func _begin_attack_lock(duration: float, startup := 0.0) -> void:
	attack_lock_timer = duration
	attack_serial += 1
	attack_elapsed = 0.0
	attack_startup = startup
	current_attack_started_airborne = not is_on_floor()

## pose: frames of the attack row this move plays (first, last), or (-1, -1) for the whole row.
## Pass active time (e.g. a dash or a channel) separately from recovery.
func _start_attack(startup: float, recovery: float, action: Callable, pose := Vector2i(-1, -1),
		move_row := &"", move_pose := Vector2i(-1, -1), active_time := 0.0, scale_startup := true) -> void:
	if scale_startup:
		startup = GAME_SCALE.tempo(startup)
	recovery = GAME_SCALE.tempo(recovery)
	var duration := startup + active_time + recovery
	_begin_attack_lock(duration, startup)
	if move_row != &"":
		_play_move_sprite_pose(move_row, pose.x, pose.y, duration, move_pose.x, move_pose.y, startup)
	elif pose.x >= 0:
		_play_sprite_pose(&"attack", pose.x, pose.y, duration, startup)
	else:
		_play_sprite_action(&"attack", duration)
	var attack_facing := facing
	_play_attack_windup()
	if not await _wait_action(startup) or hitstun_timer > 0.0:
		return
	# A follow-up can be pressed during hitstop. Its physics timer keeps running
	# while the pose and lock are frozen. Catch both up to the strike, never
	# extending a recovery already shortened by landing.
	if attack_elapsed < startup:
		attack_elapsed = startup
		attack_lock_timer = minf(attack_lock_timer, active_time + recovery)
	if sprite_pose_last >= 0 and sprite_pose_elapsed < startup:
		_advance_sprite_pose(startup - sprite_pose_elapsed)
	facing = attack_facing
	action.call()

## Start-up wait for any attack or skill. Returns false when the action was cancelled
## meanwhile (portal, collapse relocation, respawn, defeat, match end), so an old
## swing never fires at the new position (CODEX-ANALYST-01).
func _wait_action(seconds: float) -> bool:
	var epoch := action_epoch
	var serial := attack_serial
	# Counted in physics ticks like hitstun and the attack lock: an idle-frame timer fired late at a
	# low frame rate (web), so start-ups ran long and Luna's echo blooms missed.
	await get_tree().create_timer(seconds, true, true).timeout
	return epoch == action_epoch and serial == attack_serial and not is_defeated

func cancel_pending_actions() -> void:
	action_epoch += 1
	_air_basic_serial = -1
	attack_buffer_timer = 0.0
	_stop_guard(false)
	_reset_input_windows()

func _reset_input_windows() -> void:
	_interrupt_guard_dodge()
	guard_dodge_cooldown_timer = 0.0
	_jump_grace_timer = 0.0
	_jump_grace_origin_y = 0.0

func _play_attack_windup() -> void:
	var tween := create_tween()
	tween.tween_property(body, "scale", Vector2(1.08, 0.94), 0.045)
	tween.tween_property(body, "scale", Vector2.ONE, 0.08)

func _handle_landing_state() -> void:
	character_landing_state()
	if is_guarding and not is_on_floor():
		_stop_guard(true)
	var landed := is_on_floor() and not was_on_floor_last_frame
	AUDIO.landing(self, landed)
	if landed:
		landing_drop = maxf(global_position.y - air_top_y, 0.0) if air_top_y < INF else 0.0
		if landing_drop >= METEOR_DROP and hitstun_timer <= 0.0 and has_card("meteor_landing"):
			_meteor_shockwave()
	# A character's own landing art comes with the landing sound and stands in for the dust below.
	var own_landing_art := landed and character_landing_effect(landing_drop) != "" and air_time + 0.000001 >= AUDIO.MIN_LAND_AIR_SECONDS
	if own_landing_art:
		_spawn_landing_puff()
	if landed and _has_motion_row(&"land") and sprite_action_timer <= 0.0 and attack_lock_timer <= 0.0 and not is_guarding and absf(move_input) <= 0.01 and absf(velocity.x) <= 20.0:
		landing_motion_timer = 2.0 / 12.0
		character_sprite.play(_get_sprite_animation_name(&"land"))
		character_sprite.set_frame_and_progress(0, 0.0)
	if landed and action_locked_until_land:
		action_locked_until_land = false
		attack_lock_timer = 0.0
		if not own_landing_art:
			_spawn_landing_puff()
	if landed and _air_basic_serial == attack_serial and current_attack_started_airborne and attack_lock_timer > AIR_ATTACK_LANDING_RECOVERY:
		attack_lock_timer = AIR_ATTACK_LANDING_RECOVERY
		current_attack_started_airborne = false
		if not own_landing_art:
			_spawn_landing_puff()
	if is_on_floor() and attack_lock_timer <= 0.0:
		current_attack_started_airborne = false
	if landed and is_human and Input.is_action_pressed("guard"):
		_try_start_guard(false)
	air_time = 0.0 if is_on_floor() else air_time + get_physics_process_delta_time()
	air_top_y = global_position.y if is_on_floor() else minf(air_top_y, global_position.y)
	was_on_floor_last_frame = is_on_floor()

func _spawn_landing_puff() -> void:
	# Dust puffs (CODEX-ART-20) or the character's own landing art, as faint as a hidden fighter;
	# the flat bar only without the art.
	var effect := character_landing_effect(landing_drop)
	if effect == "" or not EFFECT_STRIPS.available(effect):
		effect = "landing_dust"
	var turn := Vector2(facing, 1.0) if effect != "landing_dust" and character_landing_effect_turns() else Vector2.ONE
	if EFFECT_STRIPS.spawn(get_parent(), effect, global_position, turn, false, 4, Color(1, 1, 1, _visible_alpha())) != null:
		return
	var puff := ColorRect.new()
	puff.size = Vector2(44, 8)
	puff.position = global_position + Vector2(-22, -5)
	puff.color = Color(1.0, 0.82, 0.46, 0.34)
	get_parent().add_child(puff)
	var tween := puff.create_tween()
	tween.tween_property(puff, "scale", Vector2(1.45, 0.65), 0.08)
	tween.parallel().tween_property(puff, "modulate:a", 0.0, 0.08)
	tween.tween_callback(puff.queue_free)

func _freeze_movement(duration: float) -> void:
	_grab_holder = null
	movement_freeze_timer = duration
	movement_freeze_position = global_position

func _end_skill_dash() -> void:
	skill_dash_velocity = Vector2.ZERO
	body.rotation = 0.0
	body.scale = Vector2.ONE
	body.color = body_color

func _get_late_horizontal_direction() -> int:
	if is_human:
		var horizontal := Input.get_axis("move_left", "move_right")
		if absf(horizontal) > 0.2:
			return signi(int(horizontal))
	return facing

func _get_late_skill_direction() -> Vector2:
	if is_human:
		var direction := Vector2(
			Input.get_axis("move_left", "move_right"),
			Input.get_axis("move_up", "move_down")
		)
		if direction.length() > 0.2:
			return direction.normalized()
	elif ai_controller.aim_direction.length() > 0.2:
		return ai_controller.aim_direction.normalized()
	return Vector2(facing, 0)

func _spawn_attack(size: Vector2, offset: Vector2, damage: float, knockback: float, direction: Vector2, color: Color, lifetime: float, damage_type := DAMAGE_NORMAL) -> void:
	var attack := Area2D.new()
	attack.set_script(attack_scene)
	attack.collision_layer = 0
	attack.collision_mask = PLAYER_LAYER | MONSTER_LAYER
	var shape := CollisionShape2D.new()
	var visual := ColorRect.new()
	visual.name = "Visual"
	shape.name = "CollisionShape2D"
	attack.add_child(shape)
	attack.add_child(visual)
	get_parent().add_child(attack)
	last_attack = attack
	attack.global_position = global_position
	attack.configure(self, size * GAME_SCALE.COMBAT, GAME_SCALE.attack_point(offset), damage, knockback, direction, color, lifetime, damage_type)
	_draw_attack_art(attack, size * GAME_SCALE.COMBAT, [GAME_SCALE.attack_point(offset)] as Array[Vector2], direction)

func _spawn_sweeping_attack(size: Vector2, points: Array[Vector2], damage: float, knockback: float, direction: Vector2, color: Color, lifetime: float, damage_type := DAMAGE_NORMAL) -> void:
	var attack := Area2D.new()
	attack.set_script(attack_scene)
	attack.collision_layer = 0
	attack.collision_mask = PLAYER_LAYER | MONSTER_LAYER
	var shape := CollisionShape2D.new()
	var visual := ColorRect.new()
	visual.name = "Visual"
	shape.name = "CollisionShape2D"
	attack.add_child(shape)
	attack.add_child(visual)
	get_parent().add_child(attack)
	last_attack = attack
	attack.global_position = global_position
	attack.configure_sweep(self, size * GAME_SCALE.COMBAT, GAME_SCALE.attack_points(points), damage, knockback, direction, color, lifetime, damage_type)
	_draw_attack_art(attack, size * GAME_SCALE.COMBAT, GAME_SCALE.attack_points(points), direction)

func _spawn_sweeping_stun_attack(size: Vector2, points: Array[Vector2], damage: float, knockback: float, direction: Vector2, color: Color, lifetime: float, stun_duration: float, damage_type := DAMAGE_NORMAL) -> void:
	var attack := Area2D.new()
	attack.set_script(attack_scene)
	attack.collision_layer = 0
	attack.collision_mask = PLAYER_LAYER | MONSTER_LAYER
	var shape := CollisionShape2D.new()
	var visual := ColorRect.new()
	visual.name = "Visual"
	shape.name = "CollisionShape2D"
	attack.add_child(shape)
	attack.add_child(visual)
	get_parent().add_child(attack)
	last_attack = attack
	attack.global_position = global_position
	attack.configure_sweep_stun(self, size * GAME_SCALE.COMBAT, GAME_SCALE.attack_points(points), damage, knockback, direction, color, lifetime, stun_duration, damage_type)
	_draw_attack_art(attack, size * GAME_SCALE.COMBAT, GAME_SCALE.attack_points(points), direction)

func _spawn_sweeping_launch_attack(size: Vector2, points: Array[Vector2], damage: float, knockback: float, direction: Vector2, color: Color, lifetime: float, launch_velocity: Vector2, hitstun_duration: float, hit_tag := "", damage_type := DAMAGE_NORMAL) -> void:
	var attack := Area2D.new()
	attack.set_script(attack_scene)
	attack.collision_layer = 0
	attack.collision_mask = PLAYER_LAYER | MONSTER_LAYER
	var shape := CollisionShape2D.new()
	var visual := ColorRect.new()
	visual.name = "Visual"
	shape.name = "CollisionShape2D"
	attack.add_child(shape)
	attack.add_child(visual)
	get_parent().add_child(attack)
	last_attack = attack
	attack.global_position = global_position
	attack.configure_sweep_launch(self, size * GAME_SCALE.COMBAT, GAME_SCALE.attack_points(points), damage, knockback, direction, color, lifetime, launch_velocity, hitstun_duration, hit_tag, damage_type)
	_draw_attack_art(attack, size * GAME_SCALE.COMBAT, GAME_SCALE.attack_points(points), direction)

## The character's slash strip over a melee hit: anchored at the body centre, turned toward
## the attack, as long as the hit area reaches. Nothing in the plain style or without art.
func _draw_attack_art(attack: Node, hit_size: Vector2, points: Array[Vector2], direction: Vector2) -> void:
	var effect := attack_effect_name()
	if effect == "" or not EFFECT_STRIPS.SPECS.has(effect) or not EFFECT_STRIPS.available(effect):
		return
	attack.art_drawn = true
	attack.get_node("Visual").visible = false
	if not attack_art_enabled:
		# The move draws its own effect art: only the rectangle goes.
		return
	var aim := direction.normalized() if direction.length() > 0.01 else Vector2(facing, 0.0)
	var reach := 0.0
	for point in points:
		reach = maxf(reach, (point - GAME_SCALE.BODY_CENTRE).dot(aim) + maxf(hit_size.x, hit_size.y) * 0.5)
	var art_scale := clampf(reach / EFFECT_STRIPS.frame_width(effect), 0.5, 3.0)
	var sprite := EFFECT_STRIPS.spawn(get_parent(), effect, global_position + GAME_SCALE.BODY_CENTRE, Vector2.ONE * art_scale, false, 5)
	if sprite == null:
		return
	sprite.scale.y *= ATTACK_ART_THICKNESS
	# On the ground a trail aimed at the floor is shown along it (the hit area keeps its aim).
	var shown := aim
	var max_drop := deg_to_rad(GROUND_TRAIL_MAX_DROP)
	if is_on_floor() and aim.y > sin(max_drop):
		var side := signf(aim.x) if absf(aim.x) > 0.01 else float(facing)
		shown = Vector2(cos(max_drop) * side, sin(max_drop))
	sprite.rotation = shown.angle()
	sprite.flip_v = shown.x < 0.0

## Effect strip for this fighter's melee hits (scripts/Vfx.gd name), "" for none.
func attack_effect_name() -> String:
	return "%s_slash" % character_id

## A skill's own effect strip at a point, turned toward aim (art drawn facing right).
func _draw_skill_art(effect: String, at: Vector2, aim: Vector2, art_scale: float, local := false) -> AnimatedSprite2D:
	var sprite := EFFECT_STRIPS.spawn(self if local else get_parent(), effect, at, Vector2.ONE * art_scale, false, 5, Color.WHITE, local)
	if sprite != null and aim.length() > 0.01:
		sprite.rotation = aim.angle()
		sprite.flip_v = aim.x < 0.0
	return sprite

func _spawn_projectile(size: Vector2, damage: float, knockback: float, direction: Vector2, color: Color, projectile_speed: float, lifetime: float, damage_type := DAMAGE_NORMAL) -> Node:
	var projectile := Area2D.new()
	projectile.set_script(projectile_scene)
	projectile.collision_layer = 0
	projectile.collision_mask = PLAYER_LAYER | MONSTER_LAYER
	var shape := CollisionShape2D.new()
	var visual := ColorRect.new()
	visual.name = "Visual"
	shape.name = "CollisionShape2D"
	projectile.add_child(shape)
	projectile.add_child(visual)
	get_parent().add_child(projectile)
	# Twice the size and speed: the same flight time covers twice the range (GameScale.COMBAT).
	projectile.global_position = global_position + direction.normalized() * 44.0 * GAME_SCALE.COMBAT * 0.75 + Vector2(0, -12)
	projectile.art_scale_multiplier = GAME_SCALE.COMBAT
	projectile.configure(self, size * GAME_SCALE.COMBAT, damage, knockback, direction, color, projectile_speed * GAME_SCALE.COMBAT, lifetime, damage_type)
	return projectile

func apply_hit(attacker: Node, damage: float, base_knockback: float, direction: Vector2, damage_type := DAMAGE_NORMAL) -> bool:
	return apply_incoming_hit(attacker, damage, base_knockback, direction, damage_type, Vector2.ZERO)

## Both ordinary hits and forced launches can be absorbed. Luna's barrier
## takes the incoming amount, but only damage reaching HP earns attribution.
func _apply_hit_damage(attacker: Node, damage: float, damage_type: String, guard_reduction: float, absorption: float) -> float:
	last_incoming_damage = _calculate_incoming_damage(attacker, damage, damage_type) * (1.0 - guard_reduction)
	var final_damage := last_incoming_damage * (absorption if absorption >= 0.0 else 1.0)
	hp = maxf(hp - final_damage, 0.0)
	if final_damage > 0.0:
		_remember_attacker(attacker)
		_credit_damage(attacker, final_damage)
	damaged.emit(self, final_damage, attacker if is_instance_valid(attacker) else null, "hit")
	return final_damage

func apply_incoming_hit(attacker: Node, damage: float, base_knockback: float, direction: Vector2, damage_type: String, travel: Vector2, stun_duration := 0.0) -> bool:
	last_hit_absorbed = false
	if is_defeated or is_invulnerable():
		return false
	var guard_result := _get_guard_result(attacker, direction, travel)
	if guard_result == GUARD_PARRY:
		_perform_parry(attacker)
		return false
	if is_guarding and guard_result == GUARD_NONE:
		_stop_guard(true)
	var absorption := _incoming_absorption() if guard_result == GUARD_NONE else -1.0
	var guard_reduction := _get_guard_reduction() if guard_result == GUARD_BLOCK else 0.0
	var final_damage := _apply_hit_damage(attacker, damage, damage_type, guard_reduction, absorption)
	var hitstop_scale := _hitstop_scale_from(attacker)
	if _finish_absorbed_hit(absorption, attacker, base_knockback, direction, final_damage):
		return true
	_interrupt_guard_dodge()
	var danger := 1.0 + (1.0 - hp / max_hp) * LOW_HP_KNOCKBACK_BONUS
	var final_knockback := base_knockback * danger * KNOCKBACK_SCALE / weight
	final_knockback *= 1.0 - guard_reduction * GUARD_KNOCKBACK_REDUCTION_SCALE
	if final_knockback >= HARD_LAUNCH_KNOCKBACK and guard_result != GUARD_BLOCK:
		_report_hard_launch(attacker)
	AUDIO.hit(self, final_damage, final_knockback, guard_result == GUARD_BLOCK, false)
	var was_grounded := is_on_floor()
	var hit_direction := _get_hit_direction(direction, was_grounded)
	if guard_result == GUARD_BLOCK and was_grounded:
		hit_direction.y = 0.0
		if hit_direction.length() > 0.01:
			hit_direction = hit_direction.normalized()
		velocity.y = 0.0
		knockback_velocity.y = 0.0
	knockback_velocity += hit_direction * final_knockback * GAME_SCALE.KNOCKBACK
	current_knockback_decay = _get_knockback_decay(final_knockback, was_grounded)
	var stun := _get_hitstun(final_knockback, was_grounded)
	hitstun_timer = maxf(hitstun_timer, stun * 0.45 if guard_result == GUARD_BLOCK else stun)
	if guard_result == GUARD_BLOCK:
		guard_recovery_waived = false
		_play_guard_block_effect()
	else:
		_play_launch_hit_sprite(final_knockback, hitstun_timer)
	hitstop_timer = VICTIM_HITSTOP * hitstop_scale
	attack_buffer_timer = 0.0
	jump_buffer_timer = 0.0
	movement_freeze_timer = 0.0
	skill_dash_timer = 0.0
	action_locked_until_land = false
	_end_skill_dash()
	character_on_hit()
	_play_hit_feedback(final_damage, hit_direction, final_knockback)
	_spawn_hit_effect(global_position + Vector2(0, -34), final_damage, final_knockback, attacker)
	if stun_duration > 0.0:
		_apply_extra_stun(stun_duration * 0.3 if guard_result == GUARD_BLOCK else stun_duration)
	hp_changed.emit(self)
	_update_visuals()
	if hp <= 0.0:
		_defeat(_get_valid_last_attacker())
	return true

## Count each landed hit once, including an absorbed hit (which keeps its own victim freeze).
func _hitstop_scale_from(attacker: Node) -> float:
	if not is_instance_valid(attacker) or not attacker.has_method("_register_ultimate_hit"):
		return 1.0
	return attacker._register_ultimate_hit(get_instance_id())

func _clear_ultimate_hits() -> void:
	_ultimate_hit_times.clear()
	_ultimate_hit_clock = 0.0
	_rapid_hit_frame = -1

func _register_ultimate_hit(target_id: int) -> float:
	if ultimate_window_timer <= 0.0:
		return 1.0
	var gap: float = _ultimate_hit_clock - _ultimate_hit_times.get(target_id, -INF)
	_ultimate_hit_times[target_id] = _ultimate_hit_clock
	# Include exactly 0.3 s despite rounding when adding physics deltas.
	var rapid := gap <= ULTIMATE_REPEAT_TIME + 0.000001
	# on_attack_landed follows the hit synchronously and has no target parameter.
	_rapid_hit_frame = Engine.get_physics_frames() if rapid else -1
	return 1.0 if rapid else ULTIMATE_HITSTOP_SCALE

## The share of a hit that lands without knockback, hitstun or cancel, or -1 for a normal hit:
## the character's own absorption (Rio's rune shield), else the ultimate's super armor (full
## damage).
func _incoming_absorption() -> float:
	# Pinned (Xion's doppelganger): every hit lands in full and pushes nothing.
	if pin_hold_timer > 0.0:
		return 1.0
	var own := character_hit_absorption()
	if own >= 0.0:
		return own
	return 1.0 if ultimate_armor_timer > 0.0 else -1.0

func _finish_absorbed_hit(absorption: float, attacker: Node, knockback: float, direction: Vector2, final_damage: float) -> bool:
	last_hit_absorbed = absorption >= 0.0
	if not last_hit_absorbed:
		return false
	AUDIO.hit(self, final_damage, 0.0, false, true)
	if pin_hold_timer > 0.0:
		pass
	elif character_hit_absorption() >= 0.0:
		character_on_hit_absorbed(attacker, knockback, direction)
	else:
		_play_armor_flash()
	hitstop_timer = VICTIM_HITSTOP * 0.5
	_spawn_hit_effect(global_position + Vector2(0, -34), final_damage, 0.0, attacker)
	hp_changed.emit(self)
	_update_visuals()
	if hp <= 0.0:
		_defeat(_get_valid_last_attacker())
	return true

## A hit taken in the ultimate's super armor: a short gold flash on the fighter.
func _play_armor_flash() -> void:
	if not is_instance_valid(character_sprite):
		return
	character_sprite.self_modulate = Color(1.7, 1.45, 0.75)
	var tween := character_sprite.create_tween()
	tween.tween_property(character_sprite, "self_modulate", Color.WHITE, 0.14)

func apply_forced_launch_hit(attacker: Node, damage: float, launch_velocity: Vector2, hitstun_duration: float, effect_knockback: float, direction: Vector2, damage_type := DAMAGE_NORMAL) -> bool:
	last_hit_absorbed = false
	if is_defeated or is_invulnerable():
		return false
	var guard_result := _get_guard_result(attacker, direction)
	if guard_result == GUARD_PARRY:
		_perform_parry(attacker)
		return false
	if is_guarding and guard_result == GUARD_NONE:
		_stop_guard(true)
	var absorption := _incoming_absorption() if guard_result == GUARD_NONE else -1.0
	var guard_reduction := _get_guard_reduction() if guard_result == GUARD_BLOCK else 0.0
	var final_damage := _apply_hit_damage(attacker, damage, damage_type, guard_reduction, absorption)
	var hitstop_scale := _hitstop_scale_from(attacker)
	if _finish_absorbed_hit(absorption, attacker, launch_velocity.length(), direction, final_damage):
		return true
	_interrupt_guard_dodge()
	var hit_direction := direction.normalized()
	if hit_direction == Vector2.ZERO:
		hit_direction = launch_velocity.normalized()
	var launch_scale := 1.0 - guard_reduction * GUARD_KNOCKBACK_REDUCTION_SCALE
	var applied_launch := launch_velocity * launch_scale
	if applied_launch.length() / weight >= HARD_LAUNCH_KNOCKBACK and guard_result != GUARD_BLOCK:
		_report_hard_launch(attacker)
	AUDIO.hit(self, final_damage, applied_launch.length(), guard_result == GUARD_BLOCK, false, true)
	if guard_result == GUARD_BLOCK:
		applied_launch.y = 0.0
		velocity.y = 0.0
		knockback_velocity.y = 0.0
	knockback_velocity += applied_launch / weight * GAME_SCALE.KNOCKBACK
	current_knockback_decay = KNOCKBACK_GROUND_DECAY if guard_result == GUARD_BLOCK else KNOCKBACK_AIR_DECAY
	var stun := clampf(hitstun_duration, HITSTUN_MIN, HITSTUN_MAX)
	hitstun_timer = maxf(hitstun_timer, stun * 0.45 if guard_result == GUARD_BLOCK else stun)
	if guard_result == GUARD_BLOCK:
		guard_recovery_waived = false
		_play_guard_block_effect()
	else:
		_play_launch_hit_sprite(launch_velocity.length(), hitstun_timer)
	hitstop_timer = VICTIM_HITSTOP * hitstop_scale
	attack_buffer_timer = 0.0
	jump_buffer_timer = 0.0
	movement_freeze_timer = 0.0
	# A launch ends a running skill dash like any other hit (Frey's dive kept plunging after it).
	skill_dash_timer = 0.0
	action_locked_until_land = false
	_end_skill_dash()
	character_on_hit()
	_play_hit_feedback(final_damage, hit_direction, effect_knockback)
	_spawn_hit_effect(global_position + Vector2(0, -34), final_damage, effect_knockback, attacker)
	hp_changed.emit(self)
	_update_visuals()
	if hp <= 0.0:
		_defeat(_get_valid_last_attacker())
	return true

func apply_stun_hit(attacker: Node, damage: float, base_knockback: float, direction: Vector2, stun_duration: float, damage_type := DAMAGE_NORMAL) -> bool:
	return apply_incoming_hit(attacker, damage, base_knockback, direction, damage_type, Vector2.ZERO, stun_duration)

func _apply_extra_stun(final_stun: float) -> void:
	hitstun_timer = maxf(hitstun_timer, final_stun)
	if sprite_action == &"hurt" and _has_motion_row(&"hurt", true):
		sprite_action_timer = hitstun_timer
		hurt_motion_duration = hitstun_timer
	_play_stun_effect(final_stun)

func apply_control_pull(center: Vector2, strength: float, delta: float, slow_duration: float, slow_jump := false) -> void:
	if is_defeated or is_invulnerable():
		return
	var pull_direction := (center - global_position).normalized()
	knockback_velocity += pull_direction * strength * GAME_SCALE.KNOCKBACK * delta
	current_knockback_decay = KNOCKBACK_AIR_DECAY
	control_slow_timer = maxf(control_slow_timer, slow_duration)
	if slow_jump:
		control_jump_slow_timer = maxf(control_jump_slow_timer, slow_duration)

## A slowing hit (Frey's sword wave): the same move-speed slow as a ward, for `duration`.
func apply_slow(duration: float) -> void:
	if is_defeated or is_invulnerable():
		return
	control_slow_timer = maxf(control_slow_timer, duration)

## Dragged toward `center` at `speed` px/s (Frey's descent light). A guarding fighter holds its
## ground. Returns whether it was pulled.
func apply_grab_pull(center: Vector2, speed: float) -> bool:
	if is_defeated or is_invulnerable() or is_guarding:
		return false
	var offset := center - global_position
	if offset.length() < 24.0:
		knockback_velocity = Vector2.ZERO
		return true
	knockback_velocity = offset.normalized() * minf(speed, offset.length() * 12.0)
	current_knockback_decay = KNOCKBACK_AIR_DECAY
	return true

## Held in a grab (Brave Luna's K) at `at` for `duration`: the guard drops, the move in progress
## stops and the fighter cannot act. Returns whether it was held.
func apply_grab_hold(holder: Node, at: Vector2, duration: float) -> bool:
	if is_defeated or is_invulnerable() or pin_hold_timer > 0.0 or not _is_local_target(holder):
		return false
	if is_guarding:
		_stop_guard(false)
	_remember_attacker(holder)
	cancel_pending_actions()
	attack_lock_timer = 0.0
	skill_dash_timer = 0.0
	action_locked_until_land = false
	_end_skill_dash()
	velocity = Vector2.ZERO
	knockback_velocity = Vector2.ZERO
	hitstun_timer = maxf(hitstun_timer, duration)
	_grab_holder = holder
	movement_freeze_timer = maxf(movement_freeze_timer, duration)
	movement_freeze_position = at
	character_on_hit()
	return true

func is_grabbed_by(holder: Node) -> bool:
	return movement_freeze_timer > 0.0 and _grab_holder == holder and _is_local_target(holder)

func move_grab_hold(holder: Node, at: Vector2) -> bool:
	if not is_grabbed_by(holder):
		return false
	movement_freeze_position = at
	movement_freeze_timer = maxf(movement_freeze_timer, 0.05)
	hitstun_timer = maxf(hitstun_timer, 0.1)
	return true

func release_grab_hold(holder: Node) -> void:
	if _grab_holder != holder:
		return
	_grab_holder = null
	if movement_freeze_timer > 0.0:
		movement_freeze_timer = 0.0
		hitstun_timer = 0.0

## Pinned by Xion's doppelganger (2026-11-18, user's kit) for `duration`: held where it stands (in
## the air too), unable to act; every hit meanwhile lands in full and pushes nothing (so no
## ring-out). `holder` is credited as the attacker. Returns whether it was pinned.
func apply_pin_hold(holder: Node, duration: float, token: Node = null) -> bool:
	if is_defeated or is_invulnerable() or pin_hold_timer > 0.0 or not _is_local_target(holder):
		return false
	if is_guarding:
		_stop_guard(false)
	_remember_attacker(holder)
	cancel_pending_actions()
	attack_lock_timer = 0.0
	skill_dash_timer = 0.0
	action_locked_until_land = false
	_end_skill_dash()
	velocity = Vector2.ZERO
	knockback_velocity = Vector2.ZERO
	movement_freeze_timer = 0.0
	_grab_holder = null
	_pin_token = token
	pin_hold_timer = duration
	pin_hold_position = global_position
	hitstun_timer = maxf(hitstun_timer, duration)
	_play_stun_effect(duration)
	character_on_hit()
	return true

## The pin ends early (the doppelganger is spent): the fighter can act again at once.
func release_pin_hold(token: Node = null) -> void:
	if not is_pinned_by(token):
		return
	_pin_token = null
	pin_hold_timer = 0.0
	hitstun_timer = 0.0
	status_stun_timer = 0.0

func is_pinned_by(token: Node) -> bool:
	return is_pinned() and _pin_token == token

func is_pinned() -> bool:
	return pin_hold_timer > 0.0

## Luna's star mark: `duration` seconds of STAR_MARK_DAMAGE_SCALE damage, which `source` can burst.
func apply_star_mark(source: Node, duration: float) -> void:
	if is_defeated:
		return
	star_mark_source = source
	star_mark_timer = maxf(star_mark_timer, duration)
	_update_star_mark_icon()

func clear_star_mark() -> void:
	star_mark_timer = 0.0
	star_mark_source = null
	_update_star_mark_icon()

## The mark's star over the head (beside the stun or armour icon when one shows); it blinks in
## its last 2 s.
func _update_star_mark_icon() -> void:
	if star_mark_timer <= 0.0:
		if is_instance_valid(star_mark_icon):
			star_mark_icon.visible = false
		return
	if not is_instance_valid(star_mark_icon):
		star_mark_icon = Sprite2D.new()
		star_mark_icon.name = "StarMark"
		star_mark_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		star_mark_icon.z_index = 7
		for art in STAR_MARK_ARTS:
			star_mark_icon.texture = SHEET_ART.original_texture(STATUS_ICON_ART % art)
			if star_mark_icon.texture != null:
				break
		add_child(star_mark_icon)
	var beside := is_instance_valid(status_icon) and status_icon.visible
	star_mark_icon.position = Vector2(22.0 if beside else 0.0, STATUS_ICON_Y - 2.0)
	star_mark_icon.visible = star_mark_timer > 2.0 or int(star_mark_timer * 8.0) % 2 == 0

## One gravity stack from `source` (Nova): the stage rises, and at 3 the fighter is rooted.
func add_gravity_stack(source: Node) -> void:
	if is_defeated or is_invulnerable() or gravity_root_timer > 0.0:
		return
	gravity_source = source
	gravity_stage = mini(gravity_stage + 1, 3)
	gravity_stage_timer = GRAVITY_STACK_TIME
	if gravity_stage >= 3:
		gravity_root_timer = GRAVITY_ROOT_TIME
		gravity_root_position = global_position
		velocity = Vector2.ZERO
		knockback_velocity = Vector2.ZERO
		skill_dash_timer = 0.0
		_end_skill_dash()
	_update_gravity_marks()

## Standing in a gravity field (Nova's L): stage 1's slow and jump for `duration`, no stack.
func apply_gravity_field(duration: float) -> void:
	if is_defeated:
		return
	gravity_field_timer = maxf(gravity_field_timer, duration)
	_update_gravity_marks()

func is_gravity_rooted() -> bool:
	return gravity_root_timer > 0.0

## The stage the walk and jump follow: the stacks, or 1 inside a field.
func gravity_effect_stage() -> int:
	return maxi(gravity_stage, 1 if gravity_field_timer > 0.0 else 0)

func gravity_jump_scale() -> float:
	return sqrt(float(GRAVITY_JUMP_HEIGHTS[mini(gravity_effect_stage(), 2)]))

func clear_gravity_stacks() -> void:
	gravity_stage = 0
	gravity_stage_timer = 0.0
	gravity_root_timer = 0.0
	gravity_field_timer = 0.0
	gravity_source = null
	_update_gravity_marks()

func _update_gravity_stacks(delta: float) -> void:
	gravity_field_timer = maxf(gravity_field_timer - delta, 0.0)
	if gravity_root_timer > 0.0:
		gravity_root_timer = maxf(gravity_root_timer - delta, 0.0)
		if gravity_root_timer <= 0.0:
			gravity_stage = 0
			gravity_stage_timer = 0.0
	elif gravity_stage > 0:
		gravity_stage_timer -= delta
		if gravity_stage_timer <= 0.0:
			gravity_stage -= 1
			gravity_stage_timer = GRAVITY_STACK_TIME if gravity_stage > 0 else 0.0
	_update_gravity_marks()

## The stage's mark over the head (CODEX-VFX-05 b: a gravity well filling up; dim inside a field
## without a stack) and the chain ring at the feet while rooted (b). Three code pips and a code
## ring stand in without the art.
func _update_gravity_marks() -> void:
	var stage := gravity_effect_stage()
	var rooted := gravity_root_timer > 0.0
	if stage <= 0 and not rooted:
		if is_instance_valid(gravity_marks):
			gravity_marks.visible = false
		return
	if not is_instance_valid(gravity_marks):
		_create_gravity_marks()
	gravity_marks.visible = true
	var icon := gravity_marks.get_node("StageIcon") as Sprite2D
	icon.texture = SHEET_ART.original_texture(STATUS_ICON_ART % ("nova_gravity_%d" % clampi(stage, 1, 3)))
	icon.visible = icon.texture != null
	icon.modulate.a = 1.0 if gravity_stage > 0 else 0.5
	var pips := gravity_marks.get_node("Pips") as Node2D
	pips.visible = not icon.visible
	for index in 3:
		var pip := pips.get_child(index) as Polygon2D
		if index < gravity_stage:
			pip.color = GRAVITY_MARK_COLOR
		else:
			pip.color = Color(GRAVITY_MARK_COLOR, 0.5 if index == 0 and gravity_field_timer > 0.0 else 0.18)
	var ring_art := gravity_marks.get_node_or_null("Vfx_nova_gravity_root") as AnimatedSprite2D
	if rooted and ring_art == null:
		ring_art = EFFECT_STRIPS.spawn(gravity_marks, "nova_gravity_root", Vector2.ZERO, Vector2.ONE, true, 0, Color.WHITE, true)
	if ring_art != null:
		ring_art.visible = rooted
	var root_ring := gravity_marks.get_node("RootRing") as Line2D
	root_ring.visible = rooted and ring_art == null
	if root_ring.visible:
		root_ring.modulate.a = 0.6 + 0.4 * sin(gravity_root_timer * 12.0)

func _create_gravity_marks() -> void:
	gravity_marks = Node2D.new()
	gravity_marks.name = "GravityMarks"
	gravity_marks.z_index = 7
	add_child(gravity_marks)
	# Above the status icon row (stun, armour, slow, star mark).
	var icon := Sprite2D.new()
	icon.name = "StageIcon"
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.position = Vector2(0, STATUS_ICON_Y - 26.0)
	gravity_marks.add_child(icon)
	var pips := Node2D.new()
	pips.name = "Pips"
	gravity_marks.add_child(pips)
	for index in 3:
		var pip := Polygon2D.new()
		var points := PackedVector2Array()
		for step in 10:
			points.append(Vector2.RIGHT.rotated(TAU * float(step) / 10.0) * 4.5)
		pip.polygon = points
		pip.position = Vector2((index - 1) * 12.0, STATUS_ICON_Y - 26.0)
		pips.add_child(pip)
	var ring := Line2D.new()
	ring.name = "RootRing"
	var ring_points := PackedVector2Array()
	for step in 20:
		var angle := TAU * float(step) / 20.0
		ring_points.append(Vector2(cos(angle) * 30.0, sin(angle) * 8.0 - 3.0))
	ring.points = ring_points
	ring.closed = true
	ring.width = 3.0
	ring.default_color = GRAVITY_MARK_COLOR
	gravity_marks.add_child(ring)

func apply_yuki_seal_burst(attacker: Node, activation_id: int, damage: float, knockback: float, direction: Vector2) -> bool:
	if not HIT_CONTEXT.accept_yuki_burst(_yuki_bursts, attacker, activation_id):
		return false
	return apply_hit(attacker, damage, knockback, direction)

func _play_stun_effect(stun_duration: float) -> void:
	status_stun_timer = maxf(status_stun_timer, stun_duration)
	_update_status_icon(0.0)

func _get_guard_result(attacker: Node, attack_direction: Vector2, travel := Vector2.ZERO) -> int:
	if not is_guarding or not is_on_floor():
		return GUARD_NONE
	var source_direction := -travel
	if travel.is_zero_approx():
		if is_instance_valid(attacker) and attacker is Node2D:
			source_direction = attacker.global_position - global_position
		if source_direction.length() < 4.0:
			source_direction = -attack_direction
	if source_direction.length() < 0.01:
		return GUARD_NONE
	if guard_direction.dot(source_direction.normalized()) < cos(GUARD_HALF_ANGLE) - 0.000001:
		return GUARD_NONE
	return GUARD_PARRY if guard_parry_timer > 0.0 else GUARD_BLOCK

func _perform_parry(attacker: Node) -> void:
	AUDIO.sound(self, "parry")
	guard_parry_timer = 0.0
	guard_recovery_timer = 0.0
	guard_recovery_waived = true
	attack_lock_timer = 0.0
	hitstun_timer = 0.0
	attack_buffer_timer = 0.0
	jump_buffer_timer = 0.0
	if is_instance_valid(attacker) and attacker.has_method("receive_parry_recoil"):
		attacker.receive_parry_recoil(self)
	# Riposte: a parried swing, not a parried shot (HitContext).
	if has_card("riposte") and HIT_CONTEXT.melee > 0:
		_riposte(attacker)
	_play_parry_effect()

func receive_parry_recoil(_defender: Node) -> void:
	hitstop_timer = maxf(hitstop_timer, 0.085)

func _play_guard_block_effect() -> void:
	if not is_instance_valid(guard_visual):
		return
	guard_visual.default_color = Color(0.72, 0.94, 1.0, 0.95)
	guard_visual.scale = Vector2(1.35, 1.35)
	var tween := guard_visual.create_tween()
	tween.tween_property(guard_visual, "scale", Vector2.ONE, 0.1)

func _play_parry_effect() -> void:
	# The parry ring and glint (CODEX-ART-20); the yellow square only without the art.
	_parry_flash = EFFECT_STRIPS.spawn(get_parent(), "parry_flash", global_position + Vector2(0, -32), Vector2.ONE, false, 5)
	if _parry_flash == null:
		var flash := ColorRect.new()
		_parry_flash = flash
		flash.size = Vector2(92, 92)
		flash.position = global_position - Vector2(46, 78)
		flash.pivot_offset = flash.size * 0.5
		flash.color = Color(1.0, 0.96, 0.48, 0.92)
		get_parent().add_child(flash)
		var tween := flash.create_tween()
		tween.tween_property(flash, "scale", Vector2(1.75, 1.75), 0.1)
		tween.parallel().tween_property(flash, "modulate:a", 0.0, 0.13)
		tween.tween_callback(flash.queue_free)
	body.color = Color.WHITE
	var body_tween := body.create_tween()
	body_tween.tween_property(body, "color", Color(1.0, 1.0, 0.65), 0.045)
	body_tween.tween_property(body, "color", body_color, 0.1)

func _calculate_incoming_damage(attacker: Node, base_damage: float, damage_type: String) -> float:
	if damage_type == DAMAGE_FIXED:
		return maxf(base_damage, 0.0)
	var attacker_power := 100.0
	if is_instance_valid(attacker):
		var power_value = attacker.get("attack_power")
		if power_value != null:
			attacker_power = float(power_value)
	var mark_scale := STAR_MARK_DAMAGE_SCALE if star_mark_timer > 0.0 else 1.0
	var attacker_scale := 1.0
	if is_instance_valid(attacker) and attacker.has_method("damage_scale_against"):
		attacker_scale = float(attacker.damage_scale_against(self))
	var computed := base_damage * attacker_power / (100.0 + maxf(defense, 0.0)) * incoming_damage_scale * mark_scale * attacker_scale
	return maxf(computed, MIN_NORMAL_DAMAGE)

func _get_hit_direction(direction: Vector2, was_grounded: bool) -> Vector2:
	var hit_direction := direction.normalized()
	if hit_direction == Vector2.ZERO:
		hit_direction = Vector2(facing, GROUNDED_HIT_LIFT).normalized()
	if was_grounded and hit_direction.y > GROUNDED_HIT_LIFT:
		hit_direction.y = GROUNDED_HIT_LIFT
	return hit_direction.normalized()

func _get_knockback_decay(final_knockback: float, was_grounded: bool) -> float:
	var decay := KNOCKBACK_GROUND_DECAY * (0.5 + 0.5 * ground_traction) if was_grounded else KNOCKBACK_AIR_DECAY
	if final_knockback >= HARD_LAUNCH_KNOCKBACK:
		decay *= STRONG_KNOCKBACK_DECAY_SCALE
	return decay

func _get_hitstun(final_knockback: float, was_grounded: bool) -> float:
	var stun := final_knockback / 1750.0
	if not was_grounded:
		stun += AIR_HITSTUN_BONUS
	if final_knockback >= HARD_LAUNCH_KNOCKBACK:
		stun += STRONG_HITSTUN_BONUS
	return clampf(stun, HITSTUN_MIN, HITSTUN_MAX)

## Ring-out: fixed HP loss set by the match phase, then back to this realm's spawn
## with brief protection. Credit goes to whoever hit last within LAST_ATTACKER_MEMORY.
func _ringout() -> void:
	if is_defeated:
		return
	respawn_count += 1
	var attacker := _get_valid_last_attacker()
	# Pay only the HP actually lost. _defeat handles the separate KO bonus once.
	var loss := minf(hp, ringout_damage * ringout_damage_scale)
	_credit_damage(attacker, loss)
	apply_environment_damage(loss, attacker)
	if not is_defeated:
		_respawn()
		grant_protection()

## Fixed damage that ignores guard, knockback and protection (ring-outs, collapse, sudden death).
func apply_environment_damage(amount: float, attacker: Node = null) -> void:
	if is_defeated or amount <= 0.0:
		return
	AUDIO.sound(self, "hurt")
	hp = maxf(hp - amount, 0.0)
	damaged.emit(self, amount, attacker if is_instance_valid(attacker) else null, "environment")
	_play_float_text("-%d" % int(round(amount)), Color(1.0, 0.45, 0.35))
	hp_changed.emit(self)
	_update_visuals()
	if hp <= 0.0:
		_defeat(attacker)

func _remember_attacker(attacker: Node) -> void:
	if is_instance_valid(attacker) and attacker != self:
		last_attacker = attacker
		last_attacker_timer = LAST_ATTACKER_MEMORY

func _get_valid_last_attacker() -> Node:
	if is_instance_valid(last_attacker) and last_attacker_timer > 0.0 and last_attacker != self and last_attacker.get("is_dummy") != true:
		return last_attacker
	last_attacker = null
	return null

func _credit_damage(attacker: Node, amount: float) -> void:
	if not is_dummy and is_instance_valid(attacker) and attacker != self and attacker.has_method("record_damage_dealt"):
		attacker.record_damage_dealt(amount)

func _defeat(attacker: Node) -> void:
	AUDIO.sound(self, "ko")
	cancel_pending_actions()
	_clear_drop_through_exception()
	ultimate_window_timer = 0.0
	ultimate_armor_timer = 0.0
	_reset_guard_state()
	_end_skill_dash()
	clear_star_mark()
	clear_gravity_stacks()
	character_cleanup()
	var grounded := is_on_floor()
	is_defeated = true
	_show_defeat(grounded)
	collision_layer = 0
	collision_mask = 0
	if not is_dummy and is_instance_valid(attacker) and attacker != self and attacker.has_method("record_knockout"):
		attacker.record_knockout()
	defeated.emit(self, attacker)
	if is_dummy:
		var timer := get_tree().create_timer(3.0)
		timer.timeout.connect(_respawn_after_defeat)

## Plays the defeat row where the fighter fell, or hides it at once (see DEFEAT_HOLD).
func _show_defeat(grounded: bool) -> void:
	var row := _get_sprite_animation_name(&"defeat") if _uses_character_sprite() else &""
	if not grounded or row == &"" or not character_sprite.sprite_frames.has_animation(row):
		visible = false
		return
	_end_sprite_pose()
	sprite_action = &""
	sprite_action_timer = 0.0
	character_sprite.speed_scale = 1.0
	character_sprite.play(row)
	var frames := character_sprite.sprite_frames
	var motion := float(frames.get_frame_count(row)) / maxf(frames.get_animation_speed(row), 1.0)
	defeat_tween = create_tween()
	defeat_tween.tween_interval(motion + DEFEAT_HOLD)
	defeat_tween.tween_property(self, "modulate:a", 0.0, DEFEAT_FADE)
	defeat_tween.tween_callback(_hide_after_defeat)

func _hide_after_defeat() -> void:
	if is_defeated:
		visible = false
	modulate.a = 1.0

## A fallen fighter stands again at full HP (a training dummy after 3 s; practice mode, anyone).
func revive() -> void:
	_respawn_after_defeat()

func _respawn_after_defeat() -> void:
	# A dummy's own 3 s timer may come after something else stood it up (practice mode's R).
	if not is_defeated:
		return
	if defeat_tween != null and defeat_tween.is_valid():
		defeat_tween.kill()
	modulate.a = 1.0
	hp = max_hp
	is_defeated = false
	_apply_realm_active_state()
	_respawn()

func _respawn() -> void:
	AUDIO.sound(self, "respawn")
	_begin_relocation()
	character_on_respawn()
	if not spawn_points.is_empty():
		global_position = spawn_points.pick_random()
	else:
		global_position = spawn_point
	velocity = Vector2.ZERO
	knockback_velocity = Vector2.ZERO
	skill_dash_velocity = Vector2.ZERO
	skill_dash_timer = 0.0
	body.rotation = 0.0
	movement_freeze_timer = 0.0
	pin_hold_timer = 0.0
	# The swing or hit in progress at the ring-out is over (as in reset_for_map): its lock kept a
	# respawned fighter from jumping or attacking, up to 1.45 s after Frey's air ultimate.
	attack_lock_timer = 0.0
	hitstun_timer = 0.0
	hitstop_timer = 0.0
	action_locked_until_land = false
	current_knockback_decay = KNOCKBACK_DECAY
	air_jumps_left = max_air_jumps
	air_dash_ready = true
	ai_controller.reset(global_position)
	_update_visuals()
	respawned.emit(self)

## Human Q and both bot paths share this gate. Collapse is compulsory.
func can_use_portal() -> bool:
	return not is_defeated and is_realm_active and hitstun_timer <= 0.0 \
		and movement_freeze_timer <= 0.0 and pin_hold_timer <= 0.0 and not is_gravity_rooted()

## A held monster may have been freed since the last tick. Keep the argument
## untyped until the validity check. Some hittable objects have no realm field.
func _is_local_target(target: Variant) -> bool:
	if not is_instance_valid(target) or target.is_queued_for_deletion() or target.get("is_defeated") == true:
		return false
	var realm: Variant = target.get("realm_index")
	return realm == null or realm == realm_index

func _watch_relocation(target: Node, callback: Callable) -> void:
	if target.has_signal("relocating") and not target.is_connected("relocating", callback):
		target.connect("relocating", callback, CONNECT_ONE_SHOT)

func set_spawn_points(points: Array[Vector2]) -> void:
	spawn_points = points.duplicate()

## Geometry of the realm this combatant fights in; RealmLayout.assign_combatant fills it.
func set_realm(new_realm_index: int, points: Array[Vector2], bounds: Rect2, new_ringout_y: float, side_blast_lines := Vector2(-INF, INF)) -> void:
	realm_index = new_realm_index
	realm_origin = bounds.position
	realm_size = bounds.size
	ringout_y = new_ringout_y
	blast_left = side_blast_lines.x
	blast_right = side_blast_lines.y
	set_spawn_points(points)

func set_realm_active(active: bool) -> void:
	is_realm_active = active
	_apply_realm_active_state()

func _apply_realm_active_state() -> void:
	if is_defeated:
		visible = false
		collision_layer = 0
		collision_mask = 0
		set_physics_process(false)
		return
	visible = true
	collision_layer = PLAYER_LAYER
	collision_mask = WORLD_LAYER
	set_physics_process(true)

func _begin_relocation() -> void:
	_shake_time = 0.0
	_apply_visual_shake()
	relocation_epoch += 1
	relocating.emit(self)
	_grab_holder = null
	_pin_token = null
	if chaser_timer > 0.0:
		chaser_timer = 0.0
		_apply_attack_and_speed()
	# The ultimate window ends too, so later normal hits do not get the ultimate hitstop
	# (Codex QA-12).
	cancel_pending_actions()
	_clear_drop_through_exception()
	ultimate_window_timer = 0.0
	ultimate_armor_timer = 0.0
	_reset_guard_state()
	clear_star_mark()
	clear_gravity_stacks()
	air_top_y = INF

## Portals and collapse cancel combat at the old position. Only a full map
## reset (including practice R) restores the fighter's spent resources.
func transit_to_map(position: Vector2, points: Array[Vector2]) -> void:
	_place_on_map(position, points, true)

func reset_for_map(position: Vector2, points: Array[Vector2]) -> void:
	_place_on_map(position, points, false)

func _place_on_map(position: Vector2, points: Array[Vector2], transit: bool) -> void:
	_begin_relocation()
	if transit:
		character_cleanup()
		_clear_realm_attacks()
	else:
		character_on_respawn()
		air_jumps_left = max_air_jumps
		air_dash_ready = true
	attack_buffer_timer = 0.0
	jump_buffer_timer = 0.0
	status_stun_timer = 0.0
	control_slow_timer = 0.0
	control_jump_slow_timer = 0.0
	set_spawn_points(points)
	spawn_point = position
	global_position = position
	velocity = Vector2.ZERO
	knockback_velocity = Vector2.ZERO
	skill_dash_velocity = Vector2.ZERO
	skill_dash_timer = 0.0
	attack_lock_timer = 0.0
	hitstun_timer = 0.0
	hitstop_timer = 0.0
	movement_freeze_timer = 0.0
	pin_hold_timer = 0.0
	current_knockback_decay = KNOCKBACK_DECAY
	body.rotation = 0.0
	action_locked_until_land = false
	ai_controller.reset(global_position)
	_update_visuals()

## Hitboxes and shots (source) and Yuki's placed seals/ward (owner_node)
## live beside the fighter. Disable them now: queue_free alone can leave a hit
## live for more physics steps before the end of the frame.
func _clear_realm_attacks() -> void:
	for node in get_parent().get_children():
		if node is Node2D and (node.get("source") == self or node.get("owner_node") == self):
			node.process_mode = Node.PROCESS_MODE_DISABLED
			node.visible = false
			node.queue_free()

# --- Practice mode: cooldowns filled and cards given back at a key ---

## The ultimate and every skill ready at once; nothing else changes.
func refill_cooldowns() -> void:
	ultimate_cooldown_timer = 0.0
	guard_dodge_cooldown_timer = 0.0
	character_refill()
	_update_visuals()

## A character's own cooldowns and rounds, for refill_cooldowns.
func character_refill() -> void:
	pass

## Every soul card given back, with the growth the picks brought. The caller resets the fighter
## afterwards (max HP changed; a character's kit may have leaned on a card).
func clear_upgrades() -> void:
	upgrades.clear()
	soul_picks = 0
	upgrade_modifiers = UPGRADE_DEFAULTS.duplicate()
	last_flame_on = false
	chaser_timer = 0.0
	_apply_growth_stats(false)
	hp = minf(hp, max_hp)
	hp_changed.emit(self)
	_update_visuals()

# --- Soul cards that act through the fighter (D54) ---

func has_card(card_id: String) -> bool:
	return upgrades.has(card_id)

## A character's own step when it takes a card (Xion loads the rounds her magazine gained).
func character_on_card(_card: Dictionary) -> void:
	pass

## Overcharge shortens it.
func ultimate_cooldown() -> float:
	return ULTIMATE_COOLDOWN * float(upgrade_modifiers.ultimate_cooldown_scale)

## Souls for a monster or a crystal worth `amount` (Hunter: half as many again).
func hunt_souls(amount: int) -> int:
	return roundi(amount * float(upgrade_modifiers.hunt_soul_multiplier))

func add_hunt_souls(amount: int) -> void:
	add_souls(hunt_souls(amount))

func heal(amount: float) -> void:
	if is_defeated or amount <= 0.0 or hp >= max_hp:
		return
	var before := hp
	hp = minf(hp + amount, max_hp)
	_play_float_text("+%d" % roundi(hp - before), Color(0.55, 1.0, 0.6))
	hp_changed.emit(self)
	_update_visuals()

func can_air_dash() -> bool:
	return air_dash_ready and has_card("air_dash") and not is_on_floor() and not is_defeated \
		and hitstun_timer <= 0.0 and attack_lock_timer <= 0.0 and not action_locked_until_land \
		and skill_dash_timer <= 0.0 and movement_freeze_timer <= 0.0 and pin_hold_timer <= 0.0 \
		and not is_gravity_rooted()

## Air Dash: a short dash the way the fighter faces, once before landing. The fall starts over
## when it ends. A person presses the guard key in the air; a bot calls this on its way back to
## the stage (EnemyAI._recover_intent).
func try_air_dash() -> bool:
	if not can_air_dash():
		return false
	air_dash_ready = false
	var from := global_position
	velocity = Vector2.ZERO
	skill_dash_velocity = Vector2(facing, 0.0) * AIR_DASH_SPEED
	skill_dash_timer = AIR_DASH_TIME
	_begin_attack_lock(maxf(attack_lock_timer, AIR_DASH_TIME))
	count_move("air_dash")
	AUDIO.sound(self, "dash")
	# Until the card has art of its own: the air-jump puff where the dash began and a line along its
	# way that thins out (the hit streak tried first is 80 x 12 px for 0.08 s: not seen).
	_spawn_jump_effect(true)
	var trail := Line2D.new()
	trail.width = 9.0
	trail.default_color = Color(0.85, 0.95, 1.0, 0.6 * _visible_alpha())
	trail.z_index = 2
	trail.add_point(from + GAME_SCALE.BODY_CENTRE)
	trail.add_point(from + GAME_SCALE.BODY_CENTRE + Vector2(facing * AIR_DASH_SPEED * AIR_DASH_TIME, 0.0))
	get_parent().add_child(trail)
	var fade := trail.create_tween()
	fade.tween_property(trail, "width", 1.0, 0.24)
	fade.parallel().tween_property(trail, "modulate:a", 0.0, 0.24)
	fade.tween_callback(trail.queue_free)
	return true

## Meteor Landing: a hit on each side of the feet that lifts whoever stands there.
func _meteor_shockwave() -> void:
	count_move("meteor")
	attack_art_enabled = false
	for side: float in [-1.0, 1.0]:
		_spawn_attack(METEOR_SIZE, Vector2(METEOR_SIZE.x * 0.5 * side, -37.0), METEOR_DAMAGE, METEOR_KNOCKBACK, Vector2(0.4 * side, -1.0), Color(1.0, 0.75, 0.35, 0.6), 0.1)
	attack_art_enabled = true
	# Until the card has art of its own: the landing dust, large.
	EFFECT_STRIPS.spawn(get_parent(), "landing_dust", global_position, Vector2(2.6, 1.9), false, 4, Color(1.0, 0.85, 0.6, _visible_alpha()))

## Riposte: the foe whose swing was parried is stunned.
func _riposte(attacker: Node) -> void:
	if not is_instance_valid(attacker) or attacker == self:
		return
	count_move("riposte")
	if attacker.has_method("apply_parry_stun"):
		attacker.apply_parry_stun(self, RIPOSTE_STUN)
	elif attacker.has_method("apply_stun_hit") and attacker is Node2D:
		# A monster: its own stun, with a hit that takes nothing.
		attacker.apply_stun_hit(self, 0.0, 0.0, Vector2(signf(attacker.global_position.x - global_position.x), 0.0), RIPOSTE_STUN, DAMAGE_FIXED)

## Stunned by a parry (Riposte): no damage and no push; the move in progress stops. Not through an
## ultimate's super armor, a pin or protection. Returns whether it took.
func apply_parry_stun(source: Node, duration: float) -> bool:
	if is_defeated or is_invulnerable() or ultimate_armor_timer > 0.0 or pin_hold_timer > 0.0:
		return false
	if is_guarding:
		_stop_guard(false)
	_remember_attacker(source)
	cancel_pending_actions()
	attack_lock_timer = 0.0
	skill_dash_timer = 0.0
	action_locked_until_land = false
	_end_skill_dash()
	hitstun_timer = maxf(hitstun_timer, duration)
	_play_stun_effect(duration)
	character_on_hit()
	return true

## One of this fighter's hits sent a foe flying (HARD_LAUNCH_KNOCKBACK): Chaser's speed starts over.
func on_hard_launch(_victim: Node) -> void:
	if is_defeated or not has_card("chaser"):
		return
	count_move("chaser")
	if chaser_timer <= 0.0:
		_play_float_text("%s!" % tr("Chaser").to_upper(), Color(0.6, 1.0, 0.8))
	chaser_timer = CHASER_TIME
	_apply_attack_and_speed()

func _report_hard_launch(attacker: Node) -> void:
	if is_instance_valid(attacker) and attacker != self and attacker.has_method("on_hard_launch"):
		attacker.on_hard_launch(self)

## The cards whose effect comes and goes (Last Flame with HP, Chaser with its timer): attack and
## speed are rebuilt when one switches.
func _update_card_states(delta: float) -> void:
	var chasing := chaser_timer > 0.0
	chaser_timer = maxf(chaser_timer - delta, 0.0)
	var flame := hp <= max_hp * LAST_FLAME_HP and has_card("last_flame")
	if flame == last_flame_on and chasing == (chaser_timer > 0.0):
		return
	if flame and not last_flame_on:
		count_move("last_flame")
		_play_float_text("%s!" % tr("Last Flame").to_upper(), Color(1.0, 0.6, 0.3))
	last_flame_on = flame
	_apply_attack_and_speed()

# --- Score and souls (design D4) ---

func record_knockout() -> void:
	score += 1
	add_souls(SOULS_PER_KNOCKOUT)
	if has_card("soul_drain"):
		count_move("soul_drain")
		heal(SOUL_DRAIN_HEAL)

func record_damage_dealt(amount: float) -> void:
	damage_dealt += amount
	soul_fraction += amount * SOULS_PER_DAMAGE
	var whole := floori(soul_fraction)
	if whole > 0:
		soul_fraction -= whole
		add_souls(whole)

func add_souls(amount: int) -> void:
	if amount <= 0 or is_dummy or is_defeated:
		return
	var before := souls
	souls += amount
	AUDIO.sound(self, "soul_pickup", {"enabled": is_human})
	souls_changed.emit(self)
	for index in SOUL_THRESHOLDS.size():
		if before < SOUL_THRESHOLDS[index] and souls >= SOUL_THRESHOLDS[index]:
			soul_threshold_reached.emit(self, index + 1)
	_update_visuals()

func get_next_soul_threshold() -> int:
	for threshold in SOUL_THRESHOLDS:
		if souls < threshold:
			return threshold
	return 0

func _play_float_text(text: String, color: Color) -> void:
	var label := Label.new()
	label.text = tr(text)
	label.position = global_position + Vector2(-80, -132)
	label.size = Vector2(160, 30)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 18)
	label.modulate = color
	get_parent().add_child(label)
	var tween := label.create_tween()
	tween.tween_property(label, "position", label.position + Vector2(0, -40), 0.75)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.75)
	tween.tween_callback(label.queue_free)

func _match_fighters() -> Array[Node]:
	var parent := get_parent()
	if parent != null and parent.has_method("_get_all_combatants"):
		return parent._get_all_combatants()
	return get_tree().get_nodes_in_group(&"players")

func _apply_player_soft_collision(delta: float) -> void:
	if is_dummy or is_defeated:
		return
	for other in _match_fighters():
		if other == self or not is_instance_valid(other) or other.is_defeated:
			continue
		if other.realm_index != realm_index or not other.is_realm_active:
			continue
		var offset: Vector2 = global_position - other.global_position
		var horizontal_distance := absf(offset.x)
		var vertical_distance := absf(offset.y)
		if horizontal_distance >= PLAYER_SOFT_RADIUS or vertical_distance >= 58.0:
			continue
		var side := signf(offset.x)
		if is_zero_approx(side):
			side = 1.0 if player_id > other.player_id else -1.0
		var push_strength := (PLAYER_SOFT_RADIUS - horizontal_distance) / PLAYER_SOFT_RADIUS
		global_position.x += side * push_strength * PLAYER_SOFT_PUSH * delta

func on_attack_landed(hit_position: Vector2, damage: float, base_knockback: float) -> void:
	hitstop_timer = ATTACKER_HITSTOP
	if ultimate_window_timer > 0.0:
		if _rapid_hit_frame != Engine.get_physics_frames():
			hitstop_timer *= ULTIMATE_HITSTOP_SCALE
		_rapid_hit_frame = -1
		ultimate_hit.emit(self, hit_position)
	_spawn_hit_effect(hit_position, damage, base_knockback)
	_spawn_hit_slash(hit_position, base_knockback)
	var shake := clampf(base_knockback / 8500.0, 0.018, 0.055)
	_shake_offset = Vector2(_visual_rng.randf_range(-shake, shake), _visual_rng.randf_range(-shake, shake)) * 100.0
	_shake_time = SHAKE_DURATION
	_apply_visual_shake()

## Recompute from the authored anchors even if another hit or a form change interrupts the shake.
func _apply_visual_shake() -> void:
	if _shake_time <= 0.0:
		_shake_offset = Vector2.ZERO
	var offset := _shake_offset * (_shake_time / SHAKE_DURATION)
	if is_instance_valid(character_sprite):
		character_sprite.position = _sprite_rest + offset
	if is_instance_valid(body):
		body.position = _body_rest + offset

func on_tagged_attack_landed(hit_tag: String) -> void:
	character_on_tagged_attack_landed(hit_tag)

## Every landed hit of this fighter's attack areas, with the body hit and the attack (its meta
## says which move it was).
func on_attack_hit_body(body: Node, attack: Node) -> void:
	_cancel_chain_recovery(attack)
	_spawn_hit_afterglow(body, attack)
	character_on_attack_hit_body(body, attack)

func character_on_attack_hit_body(_body: Node, _attack: Node) -> void:
	pass

## The afterglow this fighter's melee hits leave on the struck body (scripts/Vfx.gd name; pixelfx, D49) for
## an attack of `knockback` (its base value); empty for none. Frey's: a gold ring and steel sparks.
func character_hit_afterglow(_knockback: float) -> String:
	return ""

## Once per landed melee hit, fighter or monster (on_attack_hit_body runs once for each body an attack hits;
## the two hit sparks of a fighter hit come from apply_hit and on_attack_landed, so neither is used): at the
## struck body's centre, where its hit spark plays, turned the attacker's way.
func _spawn_hit_afterglow(body: Node, attack: Node) -> void:
	var target := body as Node2D
	var knockback: Variant = attack.get("knockback")
	var effect := character_hit_afterglow(float(knockback) if knockback != null else 0.0)
	if effect == "" or target == null:
		return
	EFFECT_STRIPS.spawn(get_parent(), effect, hit_afterglow_point(target), Vector2(facing, 1.0), false, 5)

## Where a hit spark plays on a struck body, so an afterglow sits there too: a fighter's centre, a
## monster's drawing (Luna's star afterglow uses it as well).
func hit_afterglow_point(target: Node2D) -> Vector2:
	var art: Variant = target.get("art_sprite")
	if not target.is_in_group("players") and art is Node2D and is_instance_valid(art):
		return (art as Node2D).global_position
	return target.global_position + Vector2(0, -34)

## A chain hit that lands cuts its own recovery to the meta "chain_cancel" seconds, so the next
## hit of the chain arrives inside the target's hitstun (2026-10-10: Frey's and Brave Luna's
## chains left the target 7-12 frames free between hits). A miss keeps the full recovery.
func _cancel_chain_recovery(attack: Node) -> void:
	if attack.has_meta("chain_cancel"):
		attack_lock_timer = minf(attack_lock_timer, float(attack.get_meta("chain_cancel")))

func _play_hit_feedback(damage: float, direction: Vector2, final_knockback: float) -> void:
	body.color = Color(1.0, 1.0, 1.0)
	var impact_scale := clampf(final_knockback / 700.0, 0.0, 1.0)
	if absf(direction.x) >= absf(direction.y):
		body.scale = Vector2(0.84 - impact_scale * 0.06, 1.14 + impact_scale * 0.08)
	else:
		body.scale = Vector2(1.16 + impact_scale * 0.08, 0.84 - impact_scale * 0.04)
	var tween := create_tween()
	tween.tween_property(body, "color", body_color, 0.09)
	tween.parallel().tween_property(body, "scale", Vector2.ONE, 0.12)
	var number := Label.new()
	number.text = "-%d" % int(round(damage))
	number.add_theme_font_size_override("font_size", int(clampf(16.0 + damage * 0.35, 18.0, 28.0)))
	number.position = global_position + Vector2(-14, -92)
	number.modulate = Color(1.0, 0.78, 0.34)
	get_parent().add_child(number)
	var number_tween := number.create_tween()
	number_tween.tween_property(number, "position", number.position + Vector2(direction.x * 18.0, -42), 0.42)
	number_tween.parallel().tween_property(number, "modulate:a", 0.0, 0.42)
	number_tween.tween_callback(number.queue_free)

func _spawn_hit_effect(hit_position: Vector2, damage: float, base_knockback: float, attacker: Node = null) -> void:
	var spark_size := clampf(18.0 + damage * 1.35 + base_knockback * 0.035, 24.0, 56.0) * GAME_SCALE.COMBAT
	var source: Node = attacker if is_instance_valid(attacker) else self
	var source_id := str(source.get("character_id")) if source.get("character_id") != null else character_id
	# Brave Luna is a state of the Luna node, not a registry character id. Her existing attack
	# effect name is the visual-only source of truth for choosing the Brave spark.
	if source.has_method("attack_effect_name") and str(source.attack_effect_name()).begins_with("luna_brave"):
		source_id = "luna_brave"
	var spark_path := CHARACTER_HIT_SPARK_ART % source_id
	var frames := EFFECT_STRIPS.hit_spark_frames(spark_path)
	if frames == null:
		spark_path = HIT_SPARK_ART
		frames = EFFECT_STRIPS.hit_spark_frames(spark_path)
	if frames != null:
		# Original 4-frame burst (48 px cells), sized like the old spark.
		var burst := AnimatedSprite2D.new()
		burst.name = "HitSpark_%s" % source_id
		burst.set_meta("hit_spark_path", spark_path)
		var cell := frames.get_frame_texture(&"burst", 0).get_height()
		burst.sprite_frames = frames
		burst.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		# The burst fills about twice spark_size whatever the file's cell size.
		burst.scale = Vector2.ONE * (spark_size * 2.0 / cell)
		burst.position = hit_position
		burst.z_index = 4
		get_parent().add_child(burst)
		burst.animation_finished.connect(burst.queue_free)
		burst.play(&"burst")
		return
	var spark := ColorRect.new()
	spark.size = Vector2(spark_size, spark_size)
	spark.position = hit_position - spark.size * 0.5
	spark.color = Color(1.0, 0.88, 0.32, clampf(0.68 + base_knockback / 1600.0, 0.72, 0.92))
	get_parent().add_child(spark)
	var tween := spark.create_tween()
	tween.tween_property(spark, "scale", Vector2(1.65, 1.65), 0.09)
	tween.parallel().tween_property(spark, "modulate:a", 0.0, 0.09)
	tween.tween_callback(spark.queue_free)

## A local helper above the nameplate. ART-25 icons are already 24 px, so they stay at 1x while
## the 128 px fighter art uses its own scale. The lowest bob position ends one pixel above the
## NameLabel at y=-105.
func _create_status_icon() -> void:
	status_icon = Sprite2D.new()
	status_icon.name = "StatusIcon"
	status_icon.position = Vector2(0, STATUS_ICON_Y)
	status_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	status_icon.z_index = 7
	status_icon.visible = false
	add_child(status_icon)

func _update_status_icon(delta: float) -> void:
	if not is_instance_valid(status_icon):
		return
	status_stun_timer = maxf(status_stun_timer - delta, 0.0)
	status_icon_phase = fmod(status_icon_phase + delta * 5.0, TAU)
	var kind := ""
	if status_stun_timer > 0.0 and hitstun_timer > 0.0:
		kind = "stun"
	elif ultimate_armor_timer > 0.0:
		kind = "super_armor"
	elif control_slow_timer > 0.0:
		# The gold hourglass (CODEX-VFX-03 a): Frey's wave or a ward slows the walk.
		kind = "slow"
	if kind == "":
		if status_icon_kind != "":
			status_icon.visible = false
			status_icon_kind = ""
		return
	status_icon.position = Vector2(0, STATUS_ICON_Y + sin(status_icon_phase) * 2.0)
	if kind != status_icon_kind:
		status_icon.texture = SHEET_ART.original_texture(STATUS_ICON_ART % kind)
		status_icon_kind = kind
	status_icon.visible = status_icon.texture != null

func _spawn_hit_slash(hit_position: Vector2, base_knockback: float) -> void:
	var slash_length := clampf(base_knockback * 0.18, 46.0, 92.0) * GAME_SCALE.COMBAT
	# A tapered streak (CODEX-ART-20, 160 px long) stretched to the length; the bar only without it.
	var streak := EFFECT_STRIPS.spawn(get_parent(), "hit_streak", hit_position, Vector2(slash_length / 160.0, 1.0), false, 4)
	if streak != null:
		streak.rotation = _visual_rng.randf_range(-0.45, 0.45)
		return
	var slash := ColorRect.new()
	slash.size = Vector2(slash_length, 6.0 * GAME_SCALE.COMBAT)
	slash.position = hit_position - slash.size * 0.5
	slash.rotation = _visual_rng.randf_range(-0.45, 0.45)
	slash.color = Color(1.0, 1.0, 0.82, 0.86)
	get_parent().add_child(slash)
	var tween := slash.create_tween()
	tween.tween_property(slash, "scale", Vector2(1.25, 0.7), 0.07)
	tween.parallel().tween_property(slash, "modulate:a", 0.0, 0.07)
	tween.tween_callback(slash.queue_free)

func set_character(data: Dictionary) -> void:
	character_cleanup()
	_apply_character_data(data)
	hp = max_hp
	_update_visuals()

func _find_human_player() -> Node:
	for p in _match_fighters():
		if is_instance_valid(p) and p != self and p.is_human and p.realm_index == realm_index and p.is_realm_active:
			return p
	return null

func _update_visuals() -> void:
	if not is_node_ready():
		return
	body.color = body_color
	var use_sprite := _uses_character_sprite()
	body.visible = not use_sprite
	if is_instance_valid(character_sprite):
		character_sprite.visible = use_sprite
		_apply_character_sprite_style()
	# The translated name and, when another fighter shares it, its number ("P1 프레이", "노바 2").
	name_label.text = ("P1 " if is_human else "") + FIGHTER_NAMES.shown(self)
	name_label.modulate = Color(1.0, 0.86, 0.35) if is_human else Color(1.0, 1.0, 1.0, 0.85)
	hp_bar.scale.x = clampf(hp / max_hp, 0.0, 1.0)
	var last_threshold: int = SOUL_THRESHOLDS[SOUL_THRESHOLDS.size() - 1]
	soul_bar.scale.x = clampf(float(souls) / float(last_threshold), 0.0, 1.0)
	_update_character_sprite(true)

func _uses_character_sprite() -> bool:
	return is_instance_valid(character_sprite) \
		and character_sprite.sprite_frames != null \
		and character_sprite.sprite_frames.has_animation(_get_sprite_animation_name(&"idle"))

func _get_sprite_animation_name(base_name: StringName) -> StringName:
	return StringName("%s_%s" % [character_id, base_name])

func _apply_character_sprite_style() -> void:
	if not is_instance_valid(character_sprite):
		return
	var style: Dictionary = _original_sheet_style() if uses_original_sheet else get_character_sprite_style()
	_sprite_rest = style.get("position", Vector2(0, -32))
	_apply_visual_shake()
	character_sprite.scale = style.get("scale", Vector2(2.0, 2.0))
	character_sprite.texture_filter = style.get("filter", CanvasItem.TEXTURE_FILTER_NEAREST)

func _play_sprite_action(animation_name: StringName, duration: float) -> void:
	if not _uses_character_sprite():
		return
	_end_sprite_pose()
	victory_motion = false
	landing_motion_timer = 0.0
	sprite_action = animation_name
	sprite_action_timer = maxf(duration, 0.01)
	character_sprite.play(_get_sprite_animation_name(animation_name))
	if animation_name == &"hurt" and _has_motion_row(&"hurt", true):
		hurt_motion_duration = maxf(duration, 0.01)
		character_sprite.sprite_frames.set_animation_loop(character_sprite.animation, false)
		character_sprite.set_frame_and_progress(0, 0.0)
		_set_hurt_motion_speed()
		# The hit's hitstop is assigned after this call. Start when the physics update
		# resumes, so the drawings span hitstun rather than running through hitstop.
		character_sprite.pause()

## Strong launches use the optional four-frame move-sheet tumble. Characters without that row
## keep the hurt frame exactly as before; this changes presentation only, never hitstun or motion.
func _play_launch_hit_sprite(launch_strength: float, duration: float) -> void:
	var tumble := _get_sprite_animation_name(&"tumble")
	if launch_strength >= 480.0 and _uses_character_sprite() and character_sprite.sprite_frames.has_animation(tumble):
		AUDIO.sound(self, "tumble")
		_play_sprite_action(&"tumble", duration)
	else:
		_play_sprite_action(&"hurt", duration)

## Plays frames first..last of an action row across the duration and holds the last one, so
## moves that share one sheet row read differently: a quick cut, a wide finisher, a held thrust
## (2026-10-10: every Frey and Luna move played the same 4-frame attack row from frame 0).
func _play_sprite_pose(animation_name: StringName, first: int, last: int, duration: float, startup := -1.0) -> void:
	if not _uses_character_sprite():
		return
	_play_sprite_action(animation_name, duration)
	var anim := character_sprite.animation
	var count := character_sprite.sprite_frames.get_frame_count(anim)
	var start := clampi(first, 0, count - 1)
	var stop := clampi(last, start, count - 1)
	character_sprite.frame = start
	character_sprite.pause()
	sprite_pose_last = stop
	sprite_pose_first = start
	sprite_pose_elapsed = 0.0
	sprite_pose_lock = duration
	sprite_pose_on_floor = is_on_floor()
	var drawing_time := _row_frame_time(anim)
	sprite_pose_times = _sprite_pose_timeline(stop - start, duration, startup, drawing_time)
	# The follow-through may outlast the lock (cut short by moving, jumping or guarding).
	sprite_action_timer = maxf(duration, sprite_pose_times[sprite_pose_times.size() - 1] + maxf(POSE_MIN_FRAME, drawing_time))

## One drawing of a row at its own speed (the user's adopted fps, MotionSpeeds), in seconds.
func _row_frame_time(animation_name: StringName) -> float:
	var fps := character_sprite.sprite_frames.get_animation_speed(animation_name)
	return 1.0 / fps if fps > 0.0 else 0.0

## Start time of each drawing from the first: the drawings up to the strike spread over the
## start-up (the strike lands with the hit), then the follow-through at POSE_MIN_FRAME or slower,
## and no faster than the row's own speed (drawing_time, one frame of its fps).
## A two-drawing pose switches to its second drawing when the hit comes out and holds it.
func _sprite_pose_timeline(steps: int, duration: float, startup: float, drawing_time := 0.0) -> PackedFloat32Array:
	var times := PackedFloat32Array([0.0])
	if steps <= 0:
		return times
	var lead := startup if startup > 0.0 else duration * 0.33
	var strike := steps if steps <= 1 else clampi(roundi(float(steps) * POSE_STRIKE_SHARE), 1, steps)
	for index in range(1, strike + 1):
		times.append(lead * float(index) / float(strike))
	var follow := steps - strike
	if follow > 0:
		var each := maxf(maxf(duration - lead, 0.0) / float(follow + 1), maxf(POSE_MIN_FRAME, drawing_time))
		for index in range(1, follow + 1):
			times.append(lead + each * float(index))
	return times

func _advance_sprite_pose(delta: float) -> void:
	if not is_instance_valid(character_sprite):
		return
	sprite_pose_elapsed += delta
	var index := 0
	# A small tolerance so a drawing timed on a frame boundary is not a frame late.
	while index + 1 < sprite_pose_times.size() and sprite_pose_elapsed + 0.0005 >= sprite_pose_times[index + 1]:
		index += 1
	if character_sprite.animation == _get_sprite_animation_name(sprite_action):
		character_sprite.frame = sprite_pose_first + index
	# Past the attack lock the follow-through yields to whatever the fighter does next.
	if sprite_pose_elapsed >= sprite_pose_lock and attack_lock_timer <= 0.0 			and (is_guarding or absf(move_input) > 0.1 or is_on_floor() != sprite_pose_on_floor):
		sprite_action_timer = 0.0

## Plays a move-only row across the action duration. If that optional row is absent, the exact
## attack-row slice used before move sheets existed is preserved.
func _play_move_sprite_pose(move_row: StringName, fallback_first: int, fallback_last: int, duration: float, move_first := -1, move_last := -1, startup := -1.0) -> void:
	if not _uses_character_sprite():
		return
	var move_animation := _get_sprite_animation_name(move_row)
	if character_sprite.sprite_frames.has_animation(move_animation):
		var count := character_sprite.sprite_frames.get_frame_count(move_animation)
		var first := move_first if move_first >= 0 else 0
		var last := move_last if move_last >= 0 else count - 1
		_play_sprite_pose(move_row, first, last, duration, startup)
	elif fallback_first >= 0:
		_play_sprite_pose(&"attack", fallback_first, fallback_last, duration, startup)
	else:
		_play_sprite_action(&"attack", duration)

func _end_sprite_pose() -> void:
	if sprite_pose_last < 0:
		return
	sprite_pose_last = -1
	if is_instance_valid(character_sprite):
		character_sprite.speed_scale = 1.0

func _update_character_sprite(force := false) -> void:
	if not _uses_character_sprite():
		return
	character_sprite.flip_h = facing < 0
	if not is_on_floor() or is_guarding or absf(move_input) > 0.01 or absf(velocity.x) > 20.0 or sprite_action_timer > 0.0:
		landing_motion_timer = 0.0
	var target := &"idle"
	if victory_motion:
		target = &"victory"
	elif sprite_action_timer > 0.0 and sprite_action != &"":
		target = sprite_action
	elif is_guarding:
		target = &"shield"
	elif not is_on_floor():
		var air_motion := character_air_motion()
		if air_motion != &"":
			target = air_motion
		else:
			target = &"jump" if velocity.y < 0.0 else &"fall"
	elif absf(velocity.x) > 20.0 or absf(move_input) > 0.1:
		target = &"walk"
	elif landing_motion_timer > 0.0:
		target = &"land"
	var target_animation := _get_sprite_animation_name(target)
	if sprite_pose_last >= 0 and character_sprite.animation == target_animation:
		return
	# Bar/style refreshes must not restart a completed optional one-shot. The old
	# single-drawing rows and D38 attack rows retain their existing force path.
	var same_motion := target in [&"jump", &"fall", &"hurt", &"land", &"victory"] and _has_motion_row(target, true) and character_sprite.animation == target_animation
	if (force and not same_motion) or character_sprite.animation != target_animation:
		character_sprite.play(target_animation)
		if target in [&"jump", &"fall"] and _has_motion_row(target, true):
			character_sprite.sprite_frames.set_animation_loop(target_animation, target == &"fall")
			character_sprite.set_frame_and_progress(0, 0.0)
	# The idle loop keeps the real-time speed the user chose (D37) when the game runs slower.
	character_sprite.speed_scale = 1.0 / maxf(Engine.time_scale, 0.1) if target == &"idle" else 1.0
	if target == &"hurt" and _has_motion_row(&"hurt", true):
		_set_hurt_motion_speed()
		if hitstop_timer > 0.0:
			character_sprite.pause()
		elif not character_sprite.is_playing() and character_sprite.frame < character_sprite.sprite_frames.get_frame_count(target_animation) - 1:
			character_sprite.play(target_animation)

## Starts, turns or ends the effect looping over the body for the animation it plays now.
func _update_motion_overlay() -> void:
	var effect := ""
	if is_instance_valid(character_sprite) and character_sprite.visible:
		effect = str(get_motion_overlays().get(character_sprite.animation, ""))
	if effect != "" and not EFFECT_STRIPS.available(effect):
		effect = ""
	if effect != motion_overlay_effect and is_instance_valid(motion_overlay):
		motion_overlay.queue_free()
		motion_overlay = null
	motion_overlay_effect = effect
	if effect == "":
		return
	if not is_instance_valid(motion_overlay):
		motion_overlay = EFFECT_STRIPS.spawn(self, effect, Vector2.ZERO, Vector2.ONE, true, 4, Color.WHITE, true)
		if motion_overlay == null:
			motion_overlay_effect = ""
			return
	motion_overlay.scale.x = absf(motion_overlay.scale.x) * float(facing)
	motion_overlay.speed_scale = character_sprite.speed_scale

## A drawing listed in get_motion_frame_effects came up: its effect plays at the foot while the
## fighter runs on the floor (not hidden in a bush, where dust would give it away).
func _on_character_frame_changed() -> void:
	if not is_on_floor() or absf(velocity.x) <= 20.0 or concealed:
		return
	for entry in get_motion_frame_effects():
		if character_sprite.animation == entry[0] and character_sprite.frame == int(entry[1]):
			var effect := str(entry[2])
			var sprite := EFFECT_STRIPS.spawn(get_parent(), effect, global_position + Vector2(float(entry[3]) * facing, 0.0), Vector2(facing, 1.0), false, 4)
			var row_time := float(entry[4]) * _row_frame_time(character_sprite.animation) / maxf(character_sprite.speed_scale, 0.01)
			if sprite != null and row_time > 0.0:
				sprite.speed_scale = float(EFFECT_STRIPS.SPECS[effect][0]) / EFFECT_STRIPS.fps(effect) / row_time

func _set_hurt_motion_speed() -> void:
	var frames := character_sprite.sprite_frames
	var row := character_sprite.animation
	character_sprite.speed_scale = frames.get_frame_count(row) / (maxf(hurt_motion_duration, 0.01) * frames.get_animation_speed(row))

func _has_motion_row(row: StringName, multiple := false) -> bool:
	if not _uses_character_sprite():
		return false
	var animation := _get_sprite_animation_name(row)
	var frames := character_sprite.sprite_frames
	return frames.has_animation(animation) and frames.get_frame_count(animation) > (1 if multiple else 0)

func _restart_jump_motion() -> void:
	AUDIO.sound(self, "jump")
	if _has_motion_row(&"jump", true) and sprite_action_timer <= 0.0 and not is_guarding:
		character_sprite.play(_get_sprite_animation_name(&"jump"))
		character_sprite.set_frame_and_progress(0, 0.0)

## Presentation only: callers own match freeze and input. Missing art keeps idle.
func play_victory() -> void:
	victory_motion = _has_motion_row(&"victory")
	if not _uses_character_sprite():
		return
	var row := _get_sprite_animation_name(&"victory" if victory_motion else &"idle")
	if victory_motion:
		character_sprite.sprite_frames.set_animation_loop(row, false)
	character_sprite.speed_scale = 1.0
	character_sprite.play(row)
	character_sprite.set_frame_and_progress(0, 0.0)
