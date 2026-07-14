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
@export var front_leg_scale: Vector2 = Vector2(1.0, 1.0)
@export var back_leg_scale: Vector2 = Vector2(1.0, 1.0)
@export var per_segment_spawn_delay : float = 0.0
@export var max_segments : int = 30
@export var scale_curve : Curve
@export var max_angle_degrees : float = 20.0
@export var head_angle : float = 40
@export var space_between_segments: float = 55.0
@export var rotation_speed: float = 20.0
@export var leg_step_threshold: float = 100.0
@onready var head: Node2D = $Head
@onready var boss_bar: TextureProgressBar = $"../UIManager/UI_Root/BossBar"

@export_category("AI Parameters")
@export var player : Node2D
@export var transition_time : float = 2.0
@export var orbit_radius : float = 750
@export var player_ignore_radius : float = 400.0
var current_position : Vector2

@export_category("Boss Parameters")
@export var max_health: int = 1000
var current_health: int
@export var boss_damage : int = 1 # Force boss damage strictly to 1 stage
@export var walk_speed : float = 150.0
@export var fly_speed : float = 700.0
@export var walk_sine_frequency: float = 5.0
@export var walk_sine_amplitude: float = 100.0
@export var fly_leg_rotation_degrees: float = 45.0
@export var fly_duration: float = 4.0 # How long (seconds) the boss stays in FLYING before returning to WALKING
@export var speed_lerp_weight: float = 1.0 # Controls how slowly the boss accelerates/decelerates
var speed : float = 150.0
var target_speed : float = 150.0

@export_category("Combat Parameters")
@export var fireball_scene: PackedScene
@export var fireball_cooldown: float = 4.0 # Time between the START of each burst
@export var fireball_burst_count: int = 3 # Number of fireballs fired per burst
@export var fireball_burst_interval: float = 1.0 / 3.0 # Time between shots within a burst
@export var stun_meter : float = 0.0 # FIX: Started at 0.0 instead of 1.0
@export var stun_threshold : float = 1.0
var fireball_timer: float = 0.0
var is_bursting: bool = false
var burst_timer: float = 0.0
var burst_shots_fired: int = 0

# --- Tracking ---
var segments : Array[Node2D] = []
var segment_scales : Array = []
var active_legs : Array[Dictionary] = []
var time_passed : float = 0.0
var fly_direction : int = 1
var accumulated_fly_angle : float = 0.0
var previous_angle_to_target : float = 0.0
var revolutions_completed : int = 0
var fly_timer : float = 0.0


# THE STATE MACHINE
enum State { Phase1, Phase2, Phase3, CINEMATIC }
var current_state: State = State.Phase1

enum Phase1SubState { WALKING, FLYING }
var current_phase1_substate: Phase1SubState = Phase1SubState.WALKING

var is_ignoring_player: bool = false

func _ready() -> void:
	# Make current_position a globally assigned point from the start
	current_position = global_position + Vector2(0, -orbit_radius)
	add_to_group("enemy")
	current_health = max_health
	segment_scales = generate_scales(scale_curve, max_segments)
	speed = walk_speed
	target_speed = walk_speed
	
	# Make sure the timer is actually started and connected!
	if has_node("TransitionTimer"):
		$TransitionTimer.wait_time = transition_time
		$TransitionTimer.timeout.connect(_on_transition_timer_timeout)
		$TransitionTimer.start()
		
	# Announce the fight has started
	EventBus.boss_phase_changed.emit(1)
	
	# Adds the host node (head in this case) to the segments array
	segments.append(self)
	
	# Connect every hurtbox under the boss's own body (head + any collider
	# nested at any depth, e.g. a CollisionShape2D wrapped in an Area2D)
	# to the shared damage function, so a hit anywhere on the boss counts.
	_connect_hurtboxes_recursive(self)
	
	# Initialize the boss health bar to match current stats
	_init_boss_bar()
			
	await spawn_body_gradually(segment_scales)

@warning_ignore("unused_parameter")
func _process(delta: float) -> void:
	var look_target = player
	if look_target:
		# If ignoring player, look at the globally assigned random point instead
		var target_focus_pos = current_position if is_ignoring_player else player.global_position
		
		# Make Head look at the target but clamp it by +-head_angle in degrees
		var target_angle = (target_focus_pos - head.global_position).angle()
		
		# Calculate the boss's true forward direction (using +PI/2 offset)
		var reference_angle = global_rotation + (PI / 2.0)
		
		# Get the shortest difference between where the body points and where the target is
		var angle_diff = angle_difference(reference_angle, target_angle)
		var max_rad = deg_to_rad(head_angle)
		
		# Clamp the difference and smoothly apply it as local rotation to turn ONLY the head
		var target_head_rotation = clamp(angle_diff, -max_rad, max_rad)
		head.rotation = lerp_angle(head.rotation, target_head_rotation, rotation_speed * delta)

func _physics_process(delta: float) -> void:
	time_passed += delta
	
	# Smoothly interpolate the base speed towards the target speed
	speed = lerp(speed, target_speed, speed_lerp_weight * delta)
	
	# TOP-LEVEL STATE MACHINE ROUTING
	# Every state gets an explicit branch so future phases (2/3/CINEMATIC) have a
	# clear, isolated place to live instead of leaking into Phase1's conditionals.
	match current_state:
		State.Phase1:
			_physics_process_phase1(delta)
		State.Phase2:
			# TODO: Phase 2 behavior (post armor-shattered). Falls through to idle for now.
			velocity = Vector2.ZERO
		State.Phase3:
			# TODO: Phase 3 behavior.
			velocity = Vector2.ZERO
		State.CINEMATIC:
			# Cinematic/scripted sequences own velocity externally; don't touch it here.
			pass
		_:
			velocity = Vector2.ZERO
			
	# Make the boss body look towards where it is going
	if velocity.length_squared() > 0:
		var target_heading = velocity.angle() - (PI / 2.0)
		global_rotation = lerp_angle(global_rotation, target_heading, rotation_speed * delta)
	
	# This built-in CharacterBody2D function automatically moves using `velocity * delta`
	move_and_slide()
	
	# PROCEDURAL ANIMATION MATH (runs regardless of combat phase so the body/legs
	# never freeze or pop even while Phase2/Phase3/CINEMATIC logic is being built out)
	_update_body_segments(delta)
	_update_leg_ik(delta)


func _physics_process_phase1(delta: float) -> void:
	# All Phase1-specific AI routing (Walking / Flying / Orbiting) lives here,
	# fully scoped to State.Phase1 so it can never bleed into later phases.
	if not player:
		velocity = Vector2.ZERO
		return
		
	var dist_to_player = global_position.distance_to(player.global_position)
	var active_target_position : Vector2
	
	# Radius check to ignore the player if they get too close
	if dist_to_player < player_ignore_radius:
		if not is_ignoring_player:
			is_ignoring_player = true
			# Pick a globally assigned random position around the PLAYER'S current location
			current_position = player.global_position + get_random_point_inside_circle(orbit_radius, orbit_radius * 0.5)
			previous_angle_to_target = (current_position - global_position).angle() # Prevent fly angle spike
		active_target_position = current_position
	else:
		if is_ignoring_player:
			is_ignoring_player = false
			previous_angle_to_target = (player.global_position - global_position).angle() # Prevent fly angle spike
		active_target_position = player.global_position

	match current_phase1_substate:
		Phase1SubState.FLYING:
			_phase1_flying(delta, active_target_position)
		Phase1SubState.WALKING:
			_phase1_walking(delta, active_target_position)


func _phase1_flying(delta: float, active_target_position: Vector2) -> void:
	var to_target = active_target_position - global_position
	var current_dist = to_target.length()
	var dir_to_target = to_target.normalized()
	var current_angle = to_target.angle()
	
	# Track how much of the circle we've covered (avoids snapping issues at 360 deg)
	var delta_angle = abs(angle_difference(previous_angle_to_target, current_angle))
	accumulated_fly_angle += delta_angle
	previous_angle_to_target = current_angle
	
	# Check if we just completed a half revolution to randomly change direction
	var current_revs = int(accumulated_fly_angle / PI)
	if current_revs > revolutions_completed:
		revolutions_completed = current_revs
		# 50% chance to suddenly flip direction mid-flight!
		if randf() > 0.5:
			fly_direction *= -1
	
	# Count elapsed flight time instead of loops completed
	fly_timer += delta
	
	if fly_timer >= fly_duration:
		# Finished flying, transition smoothly back to walking and restart timer!
		current_phase1_substate = Phase1SubState.WALKING
		target_speed = walk_speed
		if has_node("TransitionTimer"):
			$TransitionTimer.start()
	else:
		# Calculate tangential path around the active target (orbiting)
		var tangent = dir_to_target.rotated(PI / 2.0 * fly_direction)
		
		# Calculate radial correction to keep boss exactly on the orbit_radius line
		var distance_error = current_dist - orbit_radius
		var radial_correction = dir_to_target * (distance_error * 3.0)
		
		# Combine vectors for orbital flight. It will naturally spiral in/out if it starts too far!
		velocity = (tangent * speed) + radial_correction


func _phase1_walking(delta: float, active_target_position: Vector2) -> void:
	# Walk/Orbit around the active target
	var to_target = active_target_position - global_position
	var dir_to_target = to_target.normalized()
	var orbit_dir = dir_to_target.orthogonal() # Vector perfectly perpendicular to target
	
	# Stop-and-go motion: modify the speed along its direction of travel (orbit_dir)
	var speed_modifier = sin(time_passed * walk_sine_frequency) * walk_sine_amplitude
	
	# Clamp to 0 to prevent backward movement if amplitude is larger than base speed
	var current_walk_speed = max(0.0, speed + speed_modifier)
	
	velocity = orbit_dir * current_walk_speed
	
	# Conjure fireballs logic
	_conjure_fireballs(delta)


func _update_body_segments(delta: float) -> void:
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


func _update_leg_ik(delta: float) -> void:
	# PROCEDURAL LEG ANIMATION (Alternating IK)
	var fly_rot_rad = deg_to_rad(fly_leg_rotation_degrees)
	for leg_pair in active_legs:
		var left = leg_pair["left"]
		var right = leg_pair["right"]
		
		if current_state == State.Phase1 and current_phase1_substate == Phase1SubState.FLYING:
			# 1. Override IK for Flying Pose (Tuck legs in)
			left["is_stepping"] = false
			right["is_stepping"] = false
			
			# Lerp rotation to the flying pose
			left["foot"].rotation = lerp_angle(left["foot"].rotation, fly_rot_rad, 10.0 * delta)
			right["foot"].rotation = lerp_angle(right["foot"].rotation, -fly_rot_rad, 10.0 * delta)
			
			# Drag the feet smoothly back to their local origins
			left["foot"].position = left["foot"].position.lerp(left["initial_local_pos"], 10.0 * delta)
			right["foot"].position = right["foot"].position.lerp(right["initial_local_pos"], 10.0 * delta)
			
			# Keep planted pos synced so they don't snap wildly upon landing
			left["planted_pos"] = left["foot"].global_position
			right["planted_pos"] = right["foot"].global_position
		else:
			# 2. Return Rotation to Normal (0) for Walking
			left["foot"].rotation = lerp_angle(left["foot"].rotation, 0.0, 15.0 * delta)
			right["foot"].rotation = lerp_angle(right["foot"].rotation, 0.0, 15.0 * delta)
			
			# 3. Normal Walking IK Logic
			# Calculate the ideal global resting spots for both feet (updates every frame)
			var left_ideal = left["shoulder"].to_global(left["initial_local_pos"])
			var right_ideal = right["shoulder"].to_global(right["initial_local_pos"])
			
			# Initialize planted positions and step states if they don't exist yet
			if not left.has("planted_pos"):
				left["planted_pos"] = left_ideal
				left["start_pos"] = left_ideal
				left["step_progress"] = 0.0
			if not right.has("planted_pos"):
				right["planted_pos"] = right_ideal
				right["start_pos"] = right_ideal
				right["step_progress"] = 0.0
				
			# 4. Check distances from current planted spots to the ideal spots
			var left_dist = left["planted_pos"].distance_to(left_ideal)
			var right_dist = right["planted_pos"].distance_to(right_ideal)
			var step_speed = 8.0
			
			# Normal alternating step check
			if not left["is_stepping"] and not right["is_stepping"]:
				if left_dist > leg_step_threshold:
					left["is_stepping"] = true
					left["start_pos"] = left["foot"].global_position
					left["step_progress"] = 0.0
				elif right_dist > leg_step_threshold:
					right["is_stepping"] = true
					right["start_pos"] = right["foot"].global_position
					right["step_progress"] = 0.0
				
			# Failsafe: If the boss moves too fast and a leg falls extremely far behind, break the lock and force a step
			if left_dist > leg_step_threshold * 2.0 and not left["is_stepping"]:
				left["is_stepping"] = true
				left["start_pos"] = left["foot"].global_position
				left["step_progress"] = 0.0
			if right_dist > leg_step_threshold * 2.0 and not right["is_stepping"]:
				right["is_stepping"] = true
				right["start_pos"] = right["foot"].global_position
				right["step_progress"] = 0.0
				
			# 5. Execute Steps Predictively
			if left["is_stepping"]:
				left["step_progress"] += delta * step_speed
				if left["step_progress"] >= 1.0:
					left["step_progress"] = 1.0
					left["is_stepping"] = false
					left["planted_pos"] = left_ideal # Lock in the new planted position
					
				# Lerp between the start of the step and the CURRENT ideal spot, so it never falls behind
				left["foot"].global_position = left["start_pos"].lerp(left_ideal, left["step_progress"])
			else:
				# Stay firmly glued to the ground when not stepping
				left["foot"].global_position = left["planted_pos"]

			if right["is_stepping"]:
				right["step_progress"] += delta * step_speed
				if right["step_progress"] >= 1.0:
					right["step_progress"] = 1.0
					right["is_stepping"] = false
					right["planted_pos"] = right_ideal
					
				right["foot"].global_position = right["start_pos"].lerp(right_ideal, right["step_progress"])
			else:
				right["foot"].global_position = right["planted_pos"]


func spawn_body_gradually(scales: Array) -> void:
	if not segment_scene:
		push_error("attach the the dragon_body_segment.tscn file into segment scene")
		return
		
	for i in range(1, max_segments):
		# pause execution for sometime
		await get_tree().create_timer(per_segment_spawn_delay).timeout
		
		var new_segment = segment_scene.instantiate() as Node2D
		new_segment.z_index = z_index - i
		
		# spawn new segment where current tail end of the snake is
		var current_tail = segments[segments.size()-1]
		new_segment.global_position = current_tail.global_position
		
		if i in range(1, scales.size() + 1):
			new_segment.Scale = scales[i-1]
			
		# Properly assign the tail flag BEFORE it is added to the scene tree.
		if i == max_segments - 1:
			new_segment.is_tail = true
			
		# Attach legs to the chosen segments
		if (i == front_legs_segment_index and show_front_legs) or (i == back_legs_segment_index and show_back_legs):
			var is_back = (i == back_legs_segment_index)
			var current_separation = back_leg_separation if is_back else front_leg_separation
			var current_scale = back_leg_scale if is_back else front_leg_scale
			_attach_legs(new_segment, is_back, current_separation, current_scale)
			
		# deploy it into the world
		get_parent().call_deferred("add_child", new_segment)
		segments.append(new_segment)
		
		# CONNECT SEGMENT HURTBOX(ES) TO BOSS HEALTH
		# Recurse rather than only checking a node literally named "HurtBox",
		# so any collider anywhere in the generated segment counts toward
		# the same shared boss health.
		await get_tree().process_frame
		_connect_hurtboxes_recursive(new_segment)

func _init_boss_bar() -> void:
	if not boss_bar:
		push_warning("BossBar node not found at '../UIManager/UI_Root/BossBar' - health UI will not update.")
		return
	
	boss_bar.min_value = 0
	boss_bar.max_value = max_health
	boss_bar.step = boss_damage # Damage always lands in whole boss_damage units (1 stage)
	boss_bar.value = current_health

func _connect_hurtboxes_recursive(root: Node) -> void:
	# Walks the given node's entire subtree (boss body, or a generated body
	# segment) and wires up every hurtbox it finds - regardless of name or
	# nesting depth - to _take_damage. This way any CollisionShape2D-driven
	# Area2D anywhere on the boss or its segments contributes to the SAME
	# shared boss health, instead of only a node explicitly named "HurtBox".
	for child in root.get_children():
		if child is Area2D and child.has_signal("took_damage"):
			if not child.took_damage.is_connected(_take_damage):
				child.took_damage.connect(_take_damage)
		# Keep descending regardless, in case hurtboxes are nested further down
		_connect_hurtboxes_recursive(child)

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

# FIX: Added public take_damage for direct hits (e.g. fireballs on the CharacterBody2D)
func take_damage(amount: int, source: Node = null) -> void:
	_take_damage(amount, source)

# FIX: Added default null to source to prevent runtime crash
func _take_damage(amount: int, source: Node = null) -> void:
	current_health -= amount
	EventBus.boss_took_damage.emit(current_health)
	stun_meter += amount
	if stun_meter >= stun_threshold:
		EventBus.boss_stunned.emit()
		stun_meter = 0.0 # FIX: Reset stun meter so they don't get stun-locked
	
	# Trigger Phase 2 (Armor Shattered) when health reaches 50%
	if current_state == State.Phase1 and current_health <= (max_health / 2):
		current_state = State.Phase2
		EventBus.armor_shattered.emit()
		EventBus.boss_phase_changed.emit(2)

func _attach_legs(segment: Node2D, is_back_leg: bool, separation: float, leg_scale: Vector2) -> void:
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
	
	# Back legs are flipped vertically
	if is_back_leg:
		left_leg.flip_v = true
		right_leg.flip_v = true
		left_leg.position = Vector2(-separation, 0)
		right_leg.position = Vector2(separation, 0)
		right_leg.flip_h = true
	else:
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
		
	# REGISTER LEGS FOR PROCEDURAL ANIMATION
	var left_foot = left_leg.get_child(0)
	var right_foot = right_leg.get_child(0)
	
	# Store them as a paired dictionary with independent state trackers
	active_legs.append({
		"left": {
			"shoulder": left_leg,
			"foot": left_foot,
			"initial_local_pos": left_foot.position,
			"is_stepping": false
		},
		"right": {
			"shoulder": right_leg,
			"foot": right_foot,
			"initial_local_pos": right_foot.position,
			"is_stepping": false
		}
	})

func _on_transition_timer_timeout() -> void:
	if current_state == State.Phase1 and current_phase1_substate == Phase1SubState.WALKING:
		# Switch to flying, pick a random direction, and reset loop trackers
		current_phase1_substate = Phase1SubState.FLYING
		target_speed = fly_speed
		fly_direction = 1 if randf() > 0.5 else -1
		accumulated_fly_angle = 0.0
		revolutions_completed = 0
		fly_timer = 0.0
		if player:
			var target_focus_pos = current_position if is_ignoring_player else player.global_position
			previous_angle_to_target = (target_focus_pos - global_position).angle()

func _conjure_fireballs(delta: float) -> void:
	if not fireball_scene or not player:
		return
	
	if is_bursting:
		# Mid-burst: wait out the inter-shot interval, then fire the next shot.
		burst_timer += delta
		if burst_timer >= fireball_burst_interval:
			burst_timer = 0.0
			_fire_single_fireball()
			burst_shots_fired += 1
			
			if burst_shots_fired >= fireball_burst_count:
				# Burst complete, start counting back down to the next burst.
				is_bursting = false
				burst_shots_fired = 0
				fireball_timer = 0.0
	else:
		# Waiting between bursts.
		fireball_timer += delta
		if fireball_timer >= fireball_cooldown:
			# Kick off a new burst: fire the first shot immediately, then queue the rest.
			is_bursting = true
			burst_timer = 0.0
			burst_shots_fired = 0
			_fire_single_fireball()
			burst_shots_fired += 1

func _fire_single_fireball() -> void:
	# Instantiate and configure the fireball
	var fireball = fireball_scene.instantiate()
	fireball.global_position = head.global_position
	
	# Override the fireball's base damage to ensure it only deals 1 stage of damage
	fireball.damage = boss_damage
	
	# Shoot at the target, whether that's the player or the random global position!
	var target_focus_pos = current_position if is_ignoring_player else player.global_position
	fireball.direction = (target_focus_pos - head.global_position).normalized()
	
	fireball.shooter = self
	fireball.target_node = player
	
	# Ensure it renders at the very top of the scene hierarchy
	fireball.z_index = 4096
	fireball.z_as_relative = false
	
	# Add to parent to make it independent from the boss's moving body
	get_parent().call_deferred("add_child", fireball)

func get_random_point_inside_circle(radius: float, inner_radius: float = 0.0) -> Vector2:
	# Optional safeguard: ensure inner radius isn't larger than the outer radius
	if inner_radius >= radius:
		push_warning("Inner radius is larger than or equal to outer radius.")
		return Vector2.from_angle(randf() * TAU) * inner_radius
		
	var random_angle: float = randf() * TAU
	
	# Square the radii to ensure uniform distribution across the area of the ring
	var min_r_squared: float = inner_radius * inner_radius
	var max_r_squared: float = radius * radius
	
	# Pick a random squared value, then square root it to get the final radius
	var random_radius: float = sqrt(randf_range(min_r_squared, max_r_squared))
	
	return Vector2.from_angle(random_angle) * random_radius
