extends CharacterBody2D
class_name Boss

@export_category("Procedural Animation Parameters")
@export var segment_scene: PackedScene = preload("res://scenes/prefabs/dragon_body_segment.tscn")
@export var leg_scene: PackedScene = preload("uid://b1ej638amh4ic")
@export var front_legs_segment_index: int = 4
@export var back_legs_segment_index: int = 15
@export var show_front_legs: bool = true
@export var show_back_legs: bool = true
@export var front_leg_separation: float = 45.0
@export var back_leg_separation: float = 40.0
@export var front_leg_outward_angle_degrees: float = 15.0
@export var back_leg_outward_angle_degrees: float = 15.0
@export var front_leg_scale: Vector2 = Vector2(1.0, 1.0)
@export var back_leg_scale: Vector2 = Vector2(1.0, 1.0)
@export var per_segment_spawn_delay : float = 0.0
@export var max_segments : int = 30
@export var scale_curve : Curve
@export var max_angle_degrees : float = 20.0
@export var head_angle : float = 40
@export var space_between_segments: float = 55.0
@export var rotation_speed: float = 20.0
@onready var head: Node2D = $Head

@export_category("AI Parameters")
@export var player : Node2D
@export var orbit_theta: Array[float] 
@export var orbit_radius: float = 500
@export var orbit_speed: float = 250.0
@export var transition_time : float = 2.0


@export_category("Boss Parameters")
@export var max_health: int = 1000
var current_health: int
@export var boss_damage : int

# --- Tracking ---
var segments : Array[Node2D] = []
var segment_scales : Array = []


# THE STATE MACHINE
enum State { Phase1, Phase2, Phase3, CINEMATIC }
var current_state: State = State.Phase1

var current_theta : float 

func _ready() -> void:
	add_to_group("enemy")
	current_health = max_health
	segment_scales = generate_scales(scale_curve, max_segments)
	$"TransitionTimer".wait_time = transition_time
	
		
	# Announce the fight has started
	EventBus.boss_phase_changed.emit(1)
	
	# Adds the host node (head in this case) to the segments array
	segments.append(self)
	
	# Connect the main head hurtbox to the damage function
	if has_node("HitBox") and get_node("HitBox") is Area2D:
		if has_node("HurtBox"):
			get_node("HurtBox").took_damage.connect(_take_damage)
			
	await spawn_body_gradually(segment_scales)

@warning_ignore("unused_parameter")
func _process(delta: float) -> void:
	var look_target = player
	if look_target:
		# Make Head look at the target but clamp it by +-head_angle in degrees
		var target_angle = (look_target.global_position - head.global_position).angle()
		
		# Calculate the boss's true forward direction (using +PI/2 offset)
		var reference_angle = global_rotation + (PI / 2.0)
		
		# Get the shortest difference between where the body points and where the target is
		var angle_diff = angle_difference(reference_angle, target_angle)
		var max_rad = deg_to_rad(head_angle)
		
		# Clamp the difference and smoothly apply it as local rotation to turn ONLY the head
		var target_head_rotation = clamp(angle_diff, -max_rad, max_rad)
		head.rotation = lerp_angle(head.rotation, target_head_rotation, rotation_speed * delta)

@warning_ignore("unused_parameter")
func _physics_process(delta: float) -> void:
	# AI ROUTING LOGIC
	if player and current_state == State.Phase1:
		var to_player = player.global_position - global_position
		var distance = to_player.length()
		
		if distance > 0:
			var direction = to_player / distance
			# Tangent vector for circular motion (rotated 90 degrees to player direction)
			var tangent = direction.rotated(PI / 2.0)
			
			# Correct trajectory inwards or outwards to maintain the exact orbit_radius
			var radius_correction = direction * (distance - orbit_radius) * 2.0
			
			# Set velocity: circular movement speed + radial correction
			velocity = (tangent * orbit_speed) + radius_correction
			
	# Make the boss body look towards where it is going
	if velocity.length_squared() > 0:
		var target_heading = velocity.angle() - (PI / 2.0)
		global_rotation = lerp_angle(global_rotation, target_heading, rotation_speed * delta)
	
	move_and_slide()
	
	# PROCEDURAL ANIMATION MATH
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
			
		# Attach legs to the chosen segments
		if (i == front_legs_segment_index and show_front_legs) or (i == back_legs_segment_index and show_back_legs):
			var is_back = (i == back_legs_segment_index)
			var current_separation = back_leg_separation if is_back else front_leg_separation
			var current_angle = back_leg_outward_angle_degrees if is_back else front_leg_outward_angle_degrees
			var current_scale = back_leg_scale if is_back else front_leg_scale
			_attach_legs(new_segment, is_back, current_separation, current_angle, current_scale)
			
		# deploy it into the world
		get_parent().call_deferred("add_child", new_segment)
		segments.append(new_segment)
		
		# CONNECT SEGMENT HURTBOX TO BOSS HEALTH
		await get_tree().process_frame 
		if new_segment.has_node("HurtBox"):
			var hurtbox = new_segment.get_node("HurtBox")
			if hurtbox.has_signal("took_damage"):
				hurtbox.took_damage.connect(_take_damage)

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


func _take_damage(damage: int) -> void:
	current_health -= damage
	


func _on_transition_timer_timeout() -> void:
	current_theta = orbit_theta.pick_random()
	$TransitionTimer.start()
	pass # Replace with function body.

func _attach_legs(segment: Node2D, is_back_leg: bool, separation: float, outward_angle: float, leg_scale: Vector2) -> void:
	if not leg_scene:
		push_warning("Leg scene is missing!")
		return
		
	# Instantiate left and right legs (cast to Sprite2D to access flip properties)
	var left_leg = leg_scene.instantiate() as Sprite2D
	var right_leg = leg_scene.instantiate() as Sprite2D
	
	# Apply scale
	left_leg.scale = leg_scale
	right_leg.scale = leg_scale
	
	# Draw the legs on z_index 201
	left_leg.z_index = 201
	right_leg.z_index = 201
	
	# Position them on the local X axis (left and right sides of the segment)
	
	left_leg.position = Vector2(separation, 0)
	right_leg.position = Vector2(-separation, 0)
	
	
	# Rotate them outwards
	
	
	# Back legs are flipped vertically
	if is_back_leg:
		left_leg.flip_v = true
		right_leg.flip_v = true
		left_leg.position = Vector2(-separation, 0)
		right_leg.position = Vector2(separation, 0)
		right_leg.flip_h = true
	else:
		left_leg.get_child(0).rotation_degrees = -outward_angle
		right_leg.get_child(0).rotation_degrees = outward_angle
		left_leg.flip_h = true
	
	# If there is a specific node named "body_segment" inside the scene, attach it there:
	if segment.has_node("body_segment"):
		var body_node = segment.get_node("body_segment")
		body_node.add_child(left_leg)
		body_node.add_child(right_leg)
	else:
		# Otherwise, add as children to the root of the instantiated segment scene
		segment.add_child(left_leg)
		segment.add_child(right_leg)
