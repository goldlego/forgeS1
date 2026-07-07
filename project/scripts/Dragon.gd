extends CharacterBody2D
class_name Boss

@export_category("Default Stats")
@export var segment_scene: PackedScene = preload("res://scenes/prefabs/dragon_body_segment.tscn")
@export var leg_scene: PackedScene = preload("uid://b1ej638amh4ic")
@export var per_segment_spawn_delay : float = 0.0
@export var speed: float = 900.0
@export var max_segments : int = 30
@export var scale_curve : Curve
@export var max_angle_degrees : float = 20.0
@export var head_angle : float = 40
@export var space_between_segments: float = 55.0
@export var rotation_speed: float = 20.0

@export var Target : Node2D

var segments : Array[Node2D] = []
var segment_scales : Array = []

# Reference vars
@onready var head: Node2D = $Head


# THE STATE MACHINE
enum State { ORBIT, CHARGE, CINEMATIC1, CINEMATIC2, CRYSTAL_BREATH }
var current_state: State = State.ORBIT

# --- Stats ---
@export var max_health: int = 1000
var current_health: int

# AI Variables
@export var orbit_speed: float = 250.0
@export var orbit_radius: float = 350.0
@export var charge_speed: float = 650.0

# --- Tracking ---
var orbit_angle: float = 0.0
var player: Node2D = null
var shoot_timer: float = 2.5

func _ready() -> void:
	current_health = max_health
	segment_scales = generate_scales(scale_curve, max_segments)
	
	# Plug-and-play trick: Find the player without needing strict node paths
	player = get_tree().get_first_node_in_group("player")
	if player == null:
		player = get_node_or_null("../Player") 
		
	# Announce the fight has started
	EventBus.boss_phase_changed.emit(1)
	
	# Adds the host node (head in this case) to the segments array
	segments.append(self)
	
	# Connect the main head hurtbox to the damage function
	if has_node("HitBox") and get_node("HitBox") is Area2D:
		if has_node("HurtBox"):
			get_node("HurtBox").took_damage.connect(_on_hurtbox_took_damage)
			
	await spawn_body_gradually(segment_scales)

func _process(delta: float) -> void:
	var look_target = player if player else Target
	if look_target:
		# Make Head look at the target but clamp it by +-head_angle in degrees
		var target_angle = (look_target.global_position - head.global_position).angle()
		
		# Calculate the boss's true forward direction (using +PI/2 offset)
		var reference_angle = global_rotation + (PI / 2.0)
		
		# Get the shortest difference between where the body points and where the target is
		var angle_diff = angle_difference(reference_angle, target_angle)
		var max_rad = deg_to_rad(head_angle)
		
		# Clamp the difference and apply it directly as local rotation
		head.rotation = clamp(angle_diff, -max_rad, max_rad)

func _physics_process(delta: float) -> void:
	# ==========================================
	# AI ROUTING LOGIC
	# ==========================================
	if player:
		# Route behavior based on the current stage
		match current_state:
			State.ORBIT:
				handle_orbit_state(delta)
			State.CHARGE:
				handle_charge_state(delta)
			State.CINEMATIC1, State.CINEMATIC2, State.CRYSTAL_BREATH:
				velocity = velocity.move_toward(Vector2.ZERO, 1500 * delta)
				
	move_and_slide()
	
	# ==========================================
	# PROCEDURAL ANIMATION MATH
	# ==========================================
	var max_angle_rad = deg_to_rad(max_angle_degrees) 

	for i in range(1, segments.size()):
		var leader = segments[i-1]
		var follower = segments[i]
		
		# Vector from follower to leader
		var to_leader = leader.global_position - follower.global_position
		var distance = to_leader.length()
		
		if distance > 0:
			# 1. Calculate the unconstrained angle
			var unconstrained_angle = to_leader.angle()
			
			# 2. Determine the reference angle from the leader
			var reference_angle: float
			if i == 1:
				# The first follower checks against the Head node's rotation.
				# We add PI/2 to get the true forward vector angle of the head.
				reference_angle = leader.global_rotation + (PI / 2.0)
			else:
				# Subsequent followers check against the previous segment's vector
				var grand_leader = segments[i-2]
				reference_angle = (grand_leader.global_position - leader.global_position).angle()
				
			# 3. Find the shortest angle difference between the reference and where it wants to look
			var angle_diff = angle_difference(reference_angle, unconstrained_angle)
			
			# 4. Clamp the difference to your max allowed angle
			var clamped_diff = clamp(angle_diff, -max_angle_rad, max_angle_rad)
			
			# 5. Calculate the final constrained angle
			var constrained_angle = reference_angle + clamped_diff
			
			# Set rotation (applying the -PI/2 offset for the sprite orientation)
			follower.global_rotation = constrained_angle - (PI / 2.0)
			
			# 6. Position the follower behind the leader based on the constrained angle
			var constrained_direction = Vector2.RIGHT.rotated(constrained_angle)
			follower.global_position = leader.global_position - (constrained_direction * space_between_segments)

func spawn_body_gradually(scales: Array) -> void:
	if not segment_scene:
		push_error("attach the the dragon_body_segment.tscn file into segment scene")
		return
		
	for i in range(1, max_segments):
		# pause execution for sometime 
		await get_tree().create_timer(per_segment_spawn_delay).timeout
		
		var new_segment = segment_scene.instantiate() as Node2D
		new_segment.z_index =z_index -i
		
		# spawn new segment where current tail end of the snake is 
		var current_tail = segments[segments.size()-1]
		new_segment.global_position = current_tail.global_position
		
		if i in range(1, scales.size() + 1):
			new_segment.Scale = scales[i-1]
			
		# Properly assign the tail flag BEFORE it is added to the scene tree.
		# i goes up to max_segments - 1 (the final segment in the loop).
		if i == max_segments - 1:
			new_segment.is_tail = true
			
		# deploy it into the world
		get_parent().call_deferred("add_child", new_segment)
		segments.append(new_segment)
		
		# CONNECT SEGMENT HURTBOX TO BOSS HEALTH
		await get_tree().process_frame 
		if new_segment.has_node("HurtBox"):
			var hurtbox = new_segment.get_node("HurtBox")
			if hurtbox.has_signal("took_damage"):
				hurtbox.took_damage.connect(_on_hurtbox_took_damage)

func generate_scales(curve: Curve, max_count: int) -> Array:
	var scales_array : Array = []
	if not curve:
		# Fallback
		for i in range(max_count): scales_array.append(1.0)
		return scales_array

	for i in range(max_count):
		# Maps the loop iterations directly to the domain
		var t = (float(i) / float(max_count - 1)) * curve.max_domain
		scales_array.append(curve.sample(t))
		
	return scales_array

# ==========================================
# AI BEHAVIOR METHODS
# ==========================================

func handle_orbit_state(delta: float) -> void:
	# 1. Circle the player
	orbit_angle += (orbit_speed * 0.01) * delta
	var target_pos = player.global_position + Vector2(cos(orbit_angle), sin(orbit_angle)) * orbit_radius
	
	# Smoothly steer towards the orbit path
	var dir = global_position.direction_to(target_pos)
	velocity = velocity.move_toward(dir * speed, 1200 * delta)
	
	# 2. Shoot crystals periodically
	shoot_timer -= delta
	if shoot_timer <= 0:
		shoot_crystal()
		shoot_timer = 2.5 

func shoot_crystal() -> void:
	# Quick and dirty: Reuse your Fireball class for the boss projectile!
	var crystal = Fireball.new()
	crystal.shooter = self
	crystal.direction = head.global_position.direction_to(player.global_position)
	crystal.global_position = head.global_position + (crystal.direction * 60.0)
	crystal.spell_color = Color(0.8, 0.1, 0.8) 
	crystal.damage = 1 
	get_tree().current_scene.add_child(crystal)

func handle_charge_state(delta: float) -> void:
	# Aggressive homing behavior for Phase 2
	var dir = global_position.direction_to(player.global_position)
	velocity = velocity.move_toward(dir * charge_speed, 1800 * delta)


# ==========================================
# DAMAGE & PHASE TRANSITIONS
# ==========================================

func _on_hurtbox_took_damage(amount: int) -> void:
	# Don't take damage during cinematic transitions
	if current_state == State.CINEMATIC1 or current_state == State.CINEMATIC2:
		return
		
	current_health -= amount
	EventBus.boss_took_damage.emit(current_health) 
	
	# Phase 2 Trigger (Half Health) - Armor Shatters
	if current_health <= (max_health / 2) and current_state == State.ORBIT:
		transition_to_phase_2()
		
	# Phase 3 Trigger (Zero Health) - QTE Finisher
	elif current_health <= 0 and current_state != State.CINEMATIC1:
		current_health = 1 # Keep alive at 1 HP for the QTE
		transition_to_phase_3()

func transition_to_phase_2() -> void:
	current_state = State.CHARGE
	EventBus.boss_phase_changed.emit(2)
	EventBus.armor_shattered.emit()
	print("PHASE 2: ARMOR SHATTERED! CHARGING!")

func transition_to_phase_3() -> void:
	current_state = State.CINEMATIC1
	EventBus.boss_phase_changed.emit(3)
	EventBus.boss_stunned.emit()
	print("PHASE 3: DRAGON STUNNED! READY FOR QTE FINISHER!")
