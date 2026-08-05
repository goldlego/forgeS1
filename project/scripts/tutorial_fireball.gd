extends Area2D
class_name fireball

signal defense_resolved(success: bool, type_tested: String)

@export_category("Fireball Settings")

@export_group("Combat Stats")
@export var start_delay: float = 0.0
@export var speed: float = 400.0
@export var damage: int = 20
@export var max_distance: float = 400.0
@export var direction: Vector2 = Vector2.RIGHT
@export var hitbox_radius: float = 18.0 

@export_group("Homing Mechanics")
@export var homing_enabled: bool = false
@export var homing_turn_speed: float = 5.0 

@export_group("Base Visuals")
@export var spell_color: Color = Color(1.0, 0.5, 0.0) 
@export var secondary_color: Color = Color(1.0, 0.9, 0.4) 
@export var particle_texture_size: int = 24 

@export_group("Core Particles")
@export var core_amount: int = 120
@export var core_lifetime: float = 0.4
@export var core_radius: float = 12.0 
@export var core_speed_min: float = 100.0
@export var core_speed_max: float = 200.0
@export var core_scale_min: float = 1.8 
@export var core_scale_max: float = 3.6 

@export_group("Trail Particles")
@export var trail_amount: int = 60
@export var trail_lifetime: float = 0.6
@export var trail_radius: float = 12.0 
@export var trail_offset: Vector2 = Vector2(-24.0, 0.0) 
@export var trail_gravity: Vector2 = Vector2(0, -60.0)
@export var trail_speed_min: float = 20.0
@export var trail_speed_max: float = 50.0
@export var trail_scale_min: float = 0.75 
@export var trail_scale_max: float = 1.65 

@export_group("Explosion Particles")
@export var explosion_amount: int = 80
@export var explosion_lifetime: float = 0.5
@export var explosion_radius: float = 6.0 
@export var explosion_speed_min: float = 120.0
@export var explosion_speed_max: float = 280.0
@export var explosion_scale_min: float = 1.2 
@export var explosion_scale_max: float = 3.3 

# --- Internal Variables ---
var shooter: Node2D = null
var target_node: Node2D = null 
var distance_traveled: float = 0.0
var current_delay: float = 0.0

var core_particles: CPUParticles2D
var trail_particles: CPUParticles2D
var explosion_particles: CPUParticles2D

var has_exploded: bool = false
var lifetime_timer: Timer

# --- Tutorial Variables ---
var is_tutorial_mode: bool = false
var expected_defense_type: String = "" # dodge, block, parry
var defense_checked: bool = false

func _ready() -> void:
	# 1. Setup Collision Shape
	var collision = CollisionShape2D.new()
	var shape = CircleShape2D.new()
	shape.radius = hitbox_radius
	collision.shape = shape
	add_child(collision)
	
	# Create a shared curve for natural fire tapering
	var taper_curve = Curve.new()
	taper_curve.add_point(Vector2(0.0, 1.0))
	taper_curve.add_point(Vector2(1.0, 0.0))
	
	# Create a perfect circle texture to avoid blocky square particles
	var circle_grad = Gradient.new()
	circle_grad.set_color(0, Color.WHITE)
	circle_grad.set_color(1, Color.TRANSPARENT)
	
	var circle_tex = GradientTexture2D.new()
	circle_tex.gradient = circle_grad
	circle_tex.fill = GradientTexture2D.FILL_RADIAL
	circle_tex.fill_from = Vector2(0.5, 0.5)
	circle_tex.fill_to = Vector2(1.0, 0.5)
	circle_tex.width = particle_texture_size
	circle_tex.height = particle_texture_size
	
	# Create specific gradients for different flame components to simulate realistic heat decay:
	var dark_color = spell_color.lerp(Color.BLACK, 0.5)
	var light_color = spell_color.lerp(Color.WHITE, 0.6)
	var yellow_color = secondary_color
	
	# 1. Core Gradient
	var core_gradient = Gradient.new()
	core_gradient.offsets = PackedFloat32Array([0.0, 0.2, 0.5, 0.7, 1.0])
	core_gradient.colors = PackedColorArray([
		Color.WHITE,
		yellow_color,
		spell_color,
		Color(spell_color.r, spell_color.g, spell_color.b, 0.0),
		Color(0, 0, 0, 0)
	])
	
	# 2. Trail Gradient
	var trail_gradient = Gradient.new()
	trail_gradient.offsets = PackedFloat32Array([0.0, 0.35, 0.65, 1.0])
	
	var trail_start = spell_color.lerp(yellow_color, 0.3)
	trail_start.a = 0.45
	var trail_mid = spell_color
	trail_mid.a = 0.2
	
	trail_gradient.colors = PackedColorArray([
		trail_start,
		trail_mid,
		Color(dark_color.r, dark_color.g, dark_color.b, 0.0),
		Color(0, 0, 0, 0)
	])
	
	# 3. Explosion Gradient
	var explosion_gradient = Gradient.new()
	explosion_gradient.offsets = PackedFloat32Array([0.0, 0.2, 0.6, 1.0])
	explosion_gradient.colors = PackedColorArray([
		Color.WHITE,
		yellow_color,
		spell_color,
		Color(dark_color.r, dark_color.g, dark_color.b, 0.0)
	])
	
	# 4. Setup Core Particles
	core_particles = CPUParticles2D.new()
	core_particles.amount = core_amount
	core_particles.lifetime = core_lifetime
	core_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	core_particles.emission_sphere_radius = core_radius
	core_particles.direction = Vector2(-1, 0)
	core_particles.spread = 15.0
	core_particles.gravity = Vector2.ZERO
	core_particles.initial_velocity_min = core_speed_min
	core_particles.initial_velocity_max = core_speed_max
	core_particles.scale_amount_min = core_scale_min
	core_particles.scale_amount_max = core_scale_max
	core_particles.scale_amount_curve = taper_curve
	core_particles.color_ramp = core_gradient
	core_particles.texture = circle_tex
	core_particles.local_coords = false
	core_particles.z_index = 0 
	
	# 5. Setup Trail Particles
	trail_particles = CPUParticles2D.new()
	trail_particles.position = trail_offset
	trail_particles.amount = trail_amount
	trail_particles.lifetime = trail_lifetime
	trail_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	trail_particles.emission_sphere_radius = trail_radius
	trail_particles.direction = Vector2(-1, 0)
	trail_particles.spread = 30.0
	trail_particles.gravity = trail_gravity
	trail_particles.initial_velocity_min = trail_speed_min
	trail_particles.initial_velocity_max = trail_speed_max
	trail_particles.scale_amount_min = trail_scale_min
	trail_particles.scale_amount_max = trail_scale_max
	trail_particles.color_ramp = trail_gradient
	trail_particles.texture = circle_tex
	trail_particles.local_coords = false
	trail_particles.z_index = -1 
	
	# 6. Setup Explosion Particles
	explosion_particles = CPUParticles2D.new()
	explosion_particles.emitting = false
	explosion_particles.one_shot = true
	explosion_particles.amount = explosion_amount
	explosion_particles.lifetime = explosion_lifetime
	explosion_particles.explosiveness = 0.95
	explosion_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	explosion_particles.emission_sphere_radius = explosion_radius
	explosion_particles.spread = 180.0
	explosion_particles.gravity = Vector2.ZERO
	explosion_particles.initial_velocity_min = explosion_speed_min
	explosion_particles.initial_velocity_max = explosion_speed_max
	explosion_particles.damping_min = 100.0
	explosion_particles.damping_max = 200.0
	explosion_particles.scale_amount_min = explosion_scale_min
	explosion_particles.scale_amount_max = explosion_scale_max
	explosion_particles.scale_amount_curve = taper_curve
	explosion_particles.color_ramp = explosion_gradient
	explosion_particles.texture = circle_tex
	explosion_particles.z_index = 1 
	
	# Add children in explicit render order
	add_child(trail_particles)
	add_child(core_particles)
	add_child(explosion_particles)
	
	# --- NEW: SMART PROJECTILE COLLISION LAYERS ---
	# Turn off all default layers first
	for i in range(1, 6):
		set_collision_layer_value(i, false)
		set_collision_mask_value(i, false)
		
	# World is Layer 1 (so fireballs explode on walls)
	set_collision_mask_value(1, true)
	
	if shooter is Player:
		# I am a Player Fireball
		set_collision_layer_value(3, true) # I am Player Hitbox
		set_collision_mask_value(4, true)  # I ONLY look for Boss Body/Segments
	else:
		# I am a Boss Fireball
		set_collision_layer_value(5, true) # I am Boss Hitbox
		set_collision_mask_value(2, true)  # I ONLY look for the Player Body
		set_collision_mask_value(3, true)  # I look for the Player Sword (so it can be parried!)
	# ----------------------------------------------
	
	# Signals
	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)
	
	# Lifetime timer to clean up if it misses everything
	lifetime_timer = Timer.new()
	lifetime_timer.wait_time = 5.0 + start_delay
	lifetime_timer.one_shot = true
	lifetime_timer.timeout.connect(_on_lifetime_timeout) # Hooked up to custom timeout function
	add_child(lifetime_timer)
	lifetime_timer.start()

# --- Tutorial Specific Method ---














func launch(start_pos: Vector2, target: Node2D, defense_type: String) -> void:
	is_tutorial_mode = true
	global_position = start_pos
	target_node = target
	expected_defense_type = defense_type
	
	if is_instance_valid(target_node):
		direction = (target_node.global_position - global_position).normalized()
	else:
		direction = Vector2.LEFT # default fallback
# --------------------------------

func _physics_process(delta: float) -> void:
	if has_exploded:
		return
		
	# Homing Logic
	if homing_enabled and is_instance_valid(target_node):
		var desired_direction = (target_node.global_position - global_position).normalized()
		var current_angle = direction.angle()
		var target_angle = desired_direction.angle()
		var new_angle = lerp_angle(current_angle, target_angle, homing_turn_speed * delta)
		direction = Vector2.RIGHT.rotated(new_angle).normalized()
		
	# Point the fireball node in the direction of travel
	rotation = direction.angle()
	
	# Process Start Delay
	if current_delay < start_delay:
		current_delay += delta
		return
	
	# Move the fireball
	var move_step = speed * delta
	global_position += direction.normalized() * move_step
	distance_traveled += move_step
	
	if distance_traveled >= max_distance:
		if is_tutorial_mode and not defense_checked:
			_handle_miss_or_dodge()
		explode()

func _on_area_entered(area: Area2D) -> void:
	if has_exploded: return
	if area is Fireball: return 
	if shooter != null and (area == shooter or area.get_parent() == shooter): return
	if is_tutorial_mode:
		if area.is_in_group("player") or area.name.to_lower() == "player":
			_check_defense_success(area)
		else:
			# Catch-all: If it hits anything else, the fireball missed the player
			_handle_miss_or_dodge()
            
	_damage_target(area)
	explode()

func _on_body_entered(body: Node2D) -> void:
	if has_exploded: return
	if body is Fireball: return 
	if shooter != null and (body == shooter or body.get_parent() == shooter): return
	
	if is_tutorial_mode:
		if body.is_in_group("player") or body.name.to_lower() == "player":
			_check_defense_success(body)
		else:
			# Catch-all: If it hits a TileMap, StaticBody, etc., it missed the player
			_handle_miss_or_dodge()
            
	_damage_target(body)
	explode()

# --- Tutorial Evaluation Functions ---
func _check_defense_success(player_node: Node) -> void:
	if defense_checked:
		return
	defense_checked = true
	
	# Access state variables from player script safely
	var is_blocking = player_node.get("is_blocking") == true
	var is_parrying = player_node.get("is_parrying") == true
	
	var success = false
	
	if expected_defense_type == "dodge":
		success = false # Dodges should miss entirely. Getting hit = fail.
	elif expected_defense_type == "block":
		success = is_blocking and not is_parrying
	elif expected_defense_type == "parry":
		success = is_parrying
		
	defense_resolved.emit(success, expected_defense_type)

func _handle_miss_or_dodge() -> void:
	if defense_checked:
		return
	defense_checked = true
	
	if expected_defense_type == "dodge":
		defense_resolved.emit(true, "dodge")
	else:
		# If they let a block/parry fireball hit the wall or time out, they fail
		defense_resolved.emit(false, expected_defense_type)

func _on_lifetime_timeout() -> void:
	if is_tutorial_mode and not defense_checked and not has_exploded:
		_handle_miss_or_dodge()
	queue_free()
# ------------------------------------

func _damage_target(target: Node) -> void:
	var true_target = target
	
	# 1. If we hit a sub-hurtbox (Area2D), check if its parent takes damage (the segment)
	if not true_target.has_method("take_damage") and true_target.get_parent() != null and true_target.get_parent().has_method("take_damage"):
		true_target = true_target.get_parent()
		
	# 2. If we hit a segment, route the damage up to the Boss
	if true_target.get("boss_ref") != null:
		true_target = true_target.get("boss_ref")
		
	# 3. Safely deal the damage! 
	# (We pass 'self' so the Player's take_damage function knows it was a Fireball and can parry it)
	if true_target.has_method("take_damage"):
		true_target.take_damage(damage, self)

func explode() -> void:
	if has_exploded: return
	has_exploded = true
	
	# Stop ongoing emission
	core_particles.emitting = false
	trail_particles.emitting = false
	
	# Trigger explosion
	explosion_particles.emitting = true
	
	# Wait for explosion to finish before freeing
	var cleanup_timer = Timer.new()
	cleanup_timer.wait_time = explosion_particles.lifetime
	cleanup_timer.one_shot = true
	cleanup_timer.timeout.connect(queue_free)
	add_child(cleanup_timer)
	cleanup_timer.start()
