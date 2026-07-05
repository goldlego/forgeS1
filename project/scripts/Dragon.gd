extends CharacterBody2D
class_name Boss

@export_category("Default Stats")
@export var segment_scene: PackedScene = preload("res://scenes/prefabs/dragon_body_segment.tscn")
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

# old code comment here
@export var orbit_speed: float = 150.0
@export var orbit_radius: float = 250.0

@export var charge_speed: float = 400.0
# --- Tracking ---
var orbit_angle: float = 0.0
var player: Node2D = null
var shoot_timer: float = 2.5

func _ready() -> void:
	current_health = max_health
	segment_scales = generate_scales(scale_curve, max_segments)
	print(segment_scales.size)
	# Plug-and-play trick: Find the player without needing strict node paths
	player = get_tree().get_first_node_in_group("player")
	
	# Announce the fight has started
	EventBus.boss_phase_changed.emit(1)
	
	segments.append(self) # adds the host node(head in this case to be 
	
	await spawn_body_gradually(segment_scales)
	segments[max_segments-1].is_tail = true
	

func _process(delta: float) -> void:
	if Target:
		# Make Head look at the target but clamp it by +-head_angle in degrees
		var target_angle = (Target.global_position - head.global_position).angle()
		
		# Calculate the boss's true forward direction (using your +PI/2 offset)
		var reference_angle = global_rotation + (PI / 2.0)
		
		# Get the shortest difference between where the body points and where the target is
		var angle_diff = angle_difference(reference_angle, target_angle)
		var max_rad = deg_to_rad(head_angle)
		
		# Clamp the difference and apply it directly as local rotation
		head.rotation = clamp(angle_diff, -max_rad, max_rad)

func _physics_process(delta: float) -> void:
	
	move_and_slide()
	
	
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
				# Since you offset by -PI/2 in your original code, we add it back 
				# to get the true forward vector angle of the head.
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
			
			# Set rotation (applying your -PI/2 offset for your sprite orientation)
			follower.global_rotation = constrained_angle - (PI / 2.0)
			
			# 6. Position the follower behind the leader based on the constrained angle
			var constrained_direction = Vector2.RIGHT.rotated(constrained_angle)
			follower.global_position = leader.global_position - (constrained_direction * space_between_segments)

func spawn_body_gradually(scales: Array) -> void:
	if not segment_scene:
		push_error("attach the the dragon_body_segment.tscn file into segment scene")
		return
		
	for i in range(1, max_segments):
		# pause execution for sometime (0.15s here)
		await get_tree().create_timer(per_segment_spawn_delay).timeout
		
		var new_segment = segment_scene.instantiate() as Node2D
		new_segment.z_index = -i
		
		# spawn new segment where current tail end of the snake is 
		var current_tail = segments[segments.size()-1]
		new_segment.global_position = current_tail.global_position
		if i in range(1,scales.size() + 1):
			new_segment.Scale = scales[i-1]
		# if i == max_segments:
			# new_segment.is_tail = true
			
		# deploy it into the world
		get_parent().call_deferred("add_child", new_segment)
		segments.append(new_segment)
	
		
func generate_scales(curve: Curve, max_count: int) -> Array:
	var scales_array : Array = []
	if not curve:
		# Fallback
		for i in range(max_count): scales_array.append(1.0)
		return scales_array

	for i in range(max_count):
		# Maps the 30 loop iterations directly to the 0.0 - 30.0 domain
		var t = (float(i) / float(max_count - 1)) * curve.max_domain
		scales_array.append(curve.sample(t))
		
	return scales_array
	# move_and_slide()


# old code comment here
# PHASE 1: ORBIT & SHOOT
# func handle_orbit_state(delta: float) -> void:
	# # 1. Calculate orbiting movement using trigonometry
	# orbit_angle += (orbit_speed * 0.01) * delta
	# var target_pos = player.global_position + Vector2(cos(orbit_angle), sin(orbit_angle)) * orbit_radius
	# 
	# # Move towards that point on the circle
	# velocity = global_position.direction_to(target_pos) * orbit_speed
	# 
	# # 2. Handle Shooting
	# shoot_timer -= delta
	# if shoot_timer <= 0:
		# shoot_crystal()
		# shoot_timer = 2.5 # Reset cooldown

# func shoot_crystal() -> void:
	# print("Boss fires a crystal projectile!")
	# # TODO: Instantiate your Crystal Projectile scene here, point it at the player

# # PHASE 2: MELEE CHARGE
# func handle_charge_state(_delta: float) -> void:
	# # Simple, aggressive homing missile logic
	# velocity = global_position.direction_to(player.global_position) * charge_speed

# # PHASE 3: QTE FINISHER SETUP
# func handle_cinematic_state(_delta: float) -> void:
	# velocity = Vector2.ZERO # Stop dead in its tracks

# # DAMAGE & TRANSITIONS (Plugged into Hurtbox)
# func _on_hurtbox_took_damage(amount: int) -> void:
	# current_health -= amount
	# EventBus.boss_took_damage.emit(current_health) # Updates the UI Bar!
	# 
	# # Phase 2 Trigger (Half Health)
	# if current_health <= (max_health / 2) and current_state == State.ORBIT:
		# transition_to_phase_2()
		# 
	# # Phase 3 Trigger (Zero Health)
	# elif current_health <= 0 and current_state != State.CINEMATIC:
		# transition_to_phase_3()

# func transition_to_phase_2() -> void:
	# current_state = State.CHARGE
	# EventBus.boss_phase_changed.emit(2)
	# EventBus.armor_shattered.emit()
	# print("PHASE 2: ARMOR SHATTERED! CHARGING!")

# func transition_to_phase_3() -> void:
	# current_state = State.CINEMATIC
	# EventBus.boss_phase_changed.emit(3)
	# print("PHASE 3: DRAGON DOWN! READY FOR FINISHER!")
