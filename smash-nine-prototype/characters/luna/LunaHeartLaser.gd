extends Area2D

const HIT_CONTEXT := preload("res://scripts/HitContext.gd")

const HIT_INTERVAL := 0.22
const VFX := preload("res://scripts/Vfx.gd")
const GAME_SCALE := preload("res://scripts/GameScale.gd")

var source: Node
var direction := Vector2.RIGHT
var duration := 1.0
var elapsed := 0.0
var damage_per_tick := 3.4
var knockback_per_tick := 95.0
var beam_length := 560.0
var beam_height := 112.0
var target_cooldowns: Dictionary = {}
## Brave Luna's star beam (I, 2026-11-03 D45): ticks this often, keeps whoever it holds in hitstun
## between ticks, and ends with one strong blast through the whole beam.
var hit_interval := HIT_INTERVAL
var hold_hitstun := 0.0
var final_damage := 0.0
var final_knockback := 0.0
## Original beam art: a tiled strip whose frame advances, plus the heart head at the far end.
var beam_art: TextureRect
var beam_frames: Array[Texture2D] = []

@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var outer_visual: Polygon2D = $OuterVisual
@onready var core_visual: Polygon2D = $CoreVisual
@onready var outline: Line2D = $Outline

func _ready() -> void:
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)

func configure(new_source: Node, cast_direction: Vector2, beam_duration: float) -> void:
	source = new_source
	# The beam is an attack area: twice as long and tall (GameScale.COMBAT).
	beam_length *= GAME_SCALE.COMBAT
	beam_height *= GAME_SCALE.COMBAT
	direction = cast_direction.normalized()
	if direction == Vector2.ZERO:
		direction = Vector2.RIGHT
	duration = maxf(beam_duration, 0.05)
	rotation = direction.angle()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(beam_length, beam_height)
	collision_shape.shape = shape
	outer_visual.polygon = _make_beam_polygon(beam_length, beam_height)
	outer_visual.color = Color(1.0, 0.32, 0.78, 0.72)
	core_visual.polygon = _make_beam_polygon(beam_length, beam_height * 0.42)
	core_visual.color = Color(1.0, 0.94, 0.52, 0.94)
	outline.points = PackedVector2Array([
		Vector2(-beam_length * 0.5, -beam_height * 0.5),
		Vector2(beam_length * 0.5, -beam_height * 0.5),
		Vector2(beam_length * 0.5, beam_height * 0.5),
		Vector2(-beam_length * 0.5, beam_height * 0.5)
	])
	outline.closed = true
	outline.width = 5.0
	outline.default_color = Color(0.52, 0.94, 1.0, 0.86)
	outline.antialiased = true
	beam_frames = VFX.frame_textures("luna_ult_laser")
	if not beam_frames.is_empty():
		# Tiles keep their proportions: scaled to the beam's height, repeated along its length.
		var frame_height := float(beam_frames[0].get_height())
		var art_scale := beam_height / frame_height
		beam_art = TextureRect.new()
		beam_art.texture = beam_frames[0]
		beam_art.stretch_mode = TextureRect.STRETCH_TILE
		beam_art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		beam_art.size = Vector2(beam_length / art_scale, frame_height)
		beam_art.scale = Vector2(art_scale, art_scale)
		beam_art.position = Vector2(-beam_length * 0.5, -frame_height * 0.5 * art_scale)
		beam_art.material = CanvasItemMaterial.new()
		beam_art.material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		beam_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(beam_art)
		VFX.spawn(self, "luna_ult_laser_head", Vector2(beam_length * 0.5, 0), Vector2.ONE * 1.3 * GAME_SCALE.COMBAT, true, 1, Color.WHITE, true)
		outer_visual.visible = false
		outline.visible = false
		core_visual.color.a = 0.35
	scale = Vector2(1.0, 0.14)
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector2.ONE, minf(0.1, duration * 0.35))
	_update_position()

func _physics_process(delta: float) -> void:
	if not is_instance_valid(source):
		queue_free()
		return
	elapsed += delta
	_update_position()
	_update_target_cooldowns(delta)
	if beam_art != null:
		beam_art.texture = beam_frames[int(elapsed * VFX.fps("luna_ult_laser")) % beam_frames.size()]
	var pulse := 0.9 + sin(elapsed * 34.0) * 0.1
	outer_visual.modulate.a = 0.7 + pulse * 0.22
	core_visual.scale.y = pulse
	for body in _ordered_targets():
		_try_hit_body(body)
	if elapsed >= duration:
		_final_blast()
		queue_free()

## The order of physics overlaps can change with the number of visual nodes.
## The final contact sets the caster's hitstop (D60), so process simultaneous
## hits in scene order, independent of the number of cosmetic nodes.
func _ordered_targets() -> Array[Node2D]:
	var targets := get_overlapping_bodies()
	if targets.size() > 1:
		targets.sort_custom(func(a: Node2D, b: Node2D) -> bool: return b.is_greater_than(a))
	return targets

func _update_position() -> void:
	global_position = source.global_position + Vector2(0, -38) + direction * (beam_length * 0.5 + 28.0)

func _update_target_cooldowns(delta: float) -> void:
	for target_id in target_cooldowns.keys():
		var remaining: float = target_cooldowns[target_id] - delta
		if remaining <= 0.0:
			target_cooldowns.erase(target_id)
		else:
			target_cooldowns[target_id] = remaining

func _on_body_entered(body: Node) -> void:
	_try_hit_body(body)

func _try_hit_body(body: Node) -> void:
	if body == source or not body.has_method("apply_hit"):
		return
	var target_id := body.get_instance_id()
	if target_cooldowns.has(target_id):
		return
	var landed: Variant = HIT_CONTEXT.projectile_hit(body, source, damage_per_tick, knockback_per_tick, direction)
	if landed == false:
		target_cooldowns[target_id] = hit_interval * 0.55
		return
	target_cooldowns[target_id] = hit_interval
	if is_instance_valid(source) and source.has_method("count_move") and body.is_in_group("players"):
		source.count_move("beam_ticks")
	if hold_hitstun > 0.0 and body.get("hitstun_timer") != null and body.get("last_hit_absorbed") != true:
		body.set("hitstun_timer", maxf(float(body.get("hitstun_timer")), hold_hitstun))
	if is_instance_valid(source) and source.has_method("on_attack_landed"):
		source.on_attack_landed(global_position + direction * beam_length * 0.35, damage_per_tick, knockback_per_tick)

func _final_blast() -> void:
	if final_damage <= 0.0 or not is_instance_valid(source):
		return
	for body in _ordered_targets():
		if body == source or not body.has_method("apply_hit"):
			continue
		var landed: Variant = HIT_CONTEXT.projectile_hit(body, source, final_damage, final_knockback, direction, "normal", Vector2(direction.x, -0.35))
		if landed != false and source.has_method("on_attack_landed"):
			source.on_attack_landed((body as Node2D).global_position + Vector2(0, -34), final_damage, final_knockback)
	VFX.spawn(get_parent(), "luna_comet_burst", global_position + direction * beam_length * 0.5, Vector2.ONE * 1.2 * GAME_SCALE.COMBAT, false, 6)

func _make_beam_polygon(length: float, height: float) -> PackedVector2Array:
	var half_length := length * 0.5
	var half_height := height * 0.5
	return PackedVector2Array([
		Vector2(-half_length, -half_height * 0.7),
		Vector2(half_length - 24.0, -half_height),
		Vector2(half_length, 0.0),
		Vector2(half_length - 24.0, half_height),
		Vector2(-half_length, half_height * 0.7)
	])
