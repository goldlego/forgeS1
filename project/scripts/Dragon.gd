extends CharacterBody2D
class_name Boss

@export_category("Procedural Animation Parameters")
@export var segment_scene: PackedScene = preload("res://scenes/prefabs/dragon_body_segment.tscn")
@export var leg_scene: PackedScene = preload("uid://b1ej638amh4ic")
@export var front_legs_segment_index: int = 6
@export var back_legs_segment_index: int = 15
@export var show_front_legs: bool = true
@export var show_back_legs: bool = true
@export var front_leg_separation: float = 120
@export var back_leg_separation: float = 120
@export var front_leg_scale: Vector2 = Vector2(1.2, 1.4)
@export var back_leg_scale: Vector2 = Vector2(1.2, 1.4)
@export var per_segment_spawn_delay : float = 0.0
@export var max_segments : int = 30
@export var scale_curve : Curve
@export var max_angle_degrees : float = 15.0
@export var head_angle : float = 40
@export var space_between_segments: float = 55.0
@export var rotation_speed: float = 20.0
@export var leg_step_threshold: float = 70.0
@onready var head: Node2D = $CollisionShape2D
@onready var boss_bar: TextureProgressBar = $"../UIManager/UI_Root/BossBar"


@export_category("Phase 2 Parameters")
@export var qte_scene: PackedScene = preload("res://scenes/QTE/QTE.tscn")
@export var phase2_figure8_speed: float = 1.0 
@export var phase2_x_radius: float = 1400.0 
@export var phase2_y_radius: float = 850.0 
@export var qte_trigger_distance: float = 450
@export var phase2_climb_timeout: float = 3.0 
@export var figure8_anchor_update_frequency: int = 8   # how many times per full revolution the figure‑8 center snaps to the player (default 4 = every quarter revolution)

# Phase 3 specific
@export_category("Phase 3 Parameters")
@export var phase3_ascend_height: float = 1000.0   # how high the dragon flies up before crashing down

# Phase 2 State Tracking
enum Phase2SubState { CLIMBING, FIGURE_8, LANDED_MIMIC }
var current_phase2_substate: Phase2SubState = Phase2SubState.CLIMBING
var phase2_climb_target: Vector2
var phase2_time: float = 0.0
var phase2_climb_timer: float = 0.0

# Figure-8 anchor point (updated based on the configured frequency)
var figure8_anchor_point: Vector2 = Vector2.ZERO

# QTE Sequence State Machine (Robust _process approach)
enum QTESequenceState { NONE, ACTIVE, COOLDOWN }
var qte_sequence_state: QTESequenceState = QTESequenceState.NONE
var qte_cooldown_timer: float = 0.0
var target_time_scale: float = 1.0
var has_spawned_qte: bool = false
var current_qte_step: int = 0 

# Global QTE sequence repeat cooldown (real-time seconds)
var qte_global_cooldown_active: bool = false
var qte_global_cooldown_timer: float = 0.0

# Phase 3 State Tracking
enum Phase3SubState { ASCENDING, CRASHING, FINAL_QTE, DEFEATED }
var current_phase3_substate: Phase3SubState = Phase3SubState.ASCENDING
var phase3_ascend_target: Vector2
var phase3_crash_target: Vector2
var phase3_qte_step: int = 0

@export_category("AI Parameters")
@export var player : Player
@export var transition_time : float = 8.0
@export var orbit_radius : float = 700
@export var player_ignore_radius : float = 400.0
var current_position : Vector2

@export_category("Boss Parameters")
@export var max_health: int = 1000
var current_health: int
@export var boss_damage : int = 1 
@export var walk_speed : float = 100.0
@export var fly_speed : float = 700.0
@export var walk_sine_frequency: float = TAU
@export var walk_sine_amplitude: float = 50.0
@export var fly_leg_rotation_degrees: float = 145.0
@export var fly_duration: float = 4.0 
@export var speed_lerp_weight: float = 0.67
var speed : float = 150.0
var target_speed : float = 150.0

@export_category("Combat Parameters")
@export var fireball_scene: PackedScene
@export var fireball_cooldown: float = 4.0 
@export var fireball_burst_count: int = 3 
@export var fireball_burst_interval: float = 1.0 / 3.0 
@export var stun_meter : float = 0.0 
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
	current_position = global_position + Vector2(0, -orbit_radius)
	add_to_group("enemy")
	current_health = max_health
	segment_scales = generate_scales(scale_curve, max_segments)
	speed = walk_speed
	target_speed = walk_speed
	
	if has_node("TransitionTimer"):
		$TransitionTimer.wait_time = transition_time
		if not $TransitionTimer.timeout.is_connected(_on_transition_timer_timeout):
			$TransitionTimer.timeout.connect(_on_transition_timer_timeout)
		$TransitionTimer.start()
		
	EventBus.boss_phase_changed.emit(1)
	segments.append(self)
	_connect_hurtboxes_recursive(self)
	_init_boss_bar()
			
	await spawn_body_gradually(segment_scales)

func _process(delta: float) -> void:
	# 1. ENFORCE TIME SCALE FRAME-BY-FRAME
	Engine.time_scale = target_time_scale
	
	if player:
		# Head Look Logic
		var target_focus_pos = current_position if is_ignoring_player else player.global_position
		var target_angle = (target_focus_pos - head.global_position).angle()
		var reference_angle = global_rotation + (PI / 2.0)
		var angle_diff = angle_difference(reference_angle, target_angle)
		var max_rad = deg_to_rad(head_angle)
		var target_head_rotation = clamp(angle_diff, -max_rad, max_rad)
		head.rotation = lerp_angle(head.rotation, target_head_rotation, rotation_speed * delta)
		
		# 2. PHASE 2 QTE SEQUENCE MANAGER
		if current_state == State.Phase2 and current_phase2_substate == Phase2SubState.FIGURE_8:
			var dist_to_player = global_position.distance_to(player.global_position)
			
			# TRIGGER 1st STEP (only if global cooldown is not active)
			if not qte_global_cooldown_active and dist_to_player <= qte_trigger_distance and not has_spawned_qte and qte_sequence_state == QTESequenceState.NONE:
				has_spawned_qte = true
				current_qte_step = 0
				_start_qte_step()
				
			# MANAGE COOLDOWN BETWEEN STEPS (distance gated, only while global cooldown inactive)
			elif qte_sequence_state == QTESequenceState.COOLDOWN and not qte_global_cooldown_active:
				qte_cooldown_timer -= delta
				if qte_cooldown_timer <= 0.0 and dist_to_player <= qte_trigger_distance:
					_start_qte_step()

		# 3. GLOBAL QTE SEQUENCE REPEAT COOLDOWN
		if qte_global_cooldown_active:
			qte_global_cooldown_timer -= delta
			if qte_global_cooldown_timer <= 0.0:
				qte_global_cooldown_active = false
				# Return to climb so QTE can be triggered again
				current_phase2_substate = Phase2SubState.CLIMBING
				phase2_climb_target = global_position + Vector2(0, -2000)
				phase2_climb_timer = 0.0
				has_spawned_qte = false
				qte_sequence_state = QTESequenceState.NONE

# Routes the exact node type based on current step
func _start_qte_step() -> void:
	qte_sequence_state = QTESequenceState.ACTIVE
	target_time_scale = 0.01 # Slow time instantly
	
	if current_qte_step == 0:
		_spawn_qte(0) # 1st PRESS_B
	elif current_qte_step == 1:
		_spawn_qte(0) # 2nd PRESS_B
	elif current_qte_step == 2:
		_spawn_qte(1) # PRESS_LB
	elif current_qte_step == 3:
		_spawn_qte(2) # MASH_X

# Instantiates the UI Node (used for both Phase 2 and Phase 3)
func _spawn_qte(qte_type: int) -> void:
	if not qte_scene: return
	
	var qte_instance = qte_scene.instantiate() as QTENode
	qte_instance.current_state = qte_type as QTENode.QTEState
	qte_instance.global_position = player.global_position + Vector2(0, -100)
	qte_instance.z_index = 4096 
	
	qte_instance.qte_completed.connect(_on_qte_completed)
	get_parent().call_deferred("add_child", qte_instance)

# Triggered via Signal when player succeeds any QTE
func _on_qte_completed() -> void:
	# Phase 3 QTE sequence (two MASH_X in a row)
	if current_state == State.Phase3:
		phase3_qte_step += 1
		if phase3_qte_step == 1:
			# First MASH_X completed, spawn second
			_spawn_qte(2) # MASH_X
		elif phase3_qte_step >= 2:
			# Both done, spawn massive explosion fireball
			if fireball_scene:
				var explosion = fireball_scene.instantiate()
				explosion.max_distance = 1.0
				explosion.core_radius = 1000.0
				explosion.core_scale_min = 100
				explosion.core_scale_max = 250
				explosion.explosion_amount = 1000
				explosion.explosion_lifetime = 1.0
				explosion.explosion_radius = 1000
				explosion.explosion_scale_min = 3
				explosion.explosion_scale_max = 5
				explosion.global_position = global_position
				explosion.z_index = 4096
				get_parent().call_deferred("add_child", explosion)
			current_phase3_substate = Phase3SubState.DEFEATED
			# Wait 1 second, then switch to credits
			EventBus.boss_died.emit()
			await get_tree().create_timer(3.0).timeout
			get_tree().change_scene_to_file("res://scenes/Credits.tscn")
		return

	# Phase 2 QTE sequence (original logic)
	current_qte_step += 1
	
	if current_qte_step == 1 or current_qte_step == 2:
		# After 1st and 2nd PRESS_B: Restore time scale to 1.0 and wait 0.7s
		qte_sequence_state = QTESequenceState.COOLDOWN
		target_time_scale = 1.0 
		qte_cooldown_timer = 0.7
		
	elif current_qte_step == 3:
		# After PRESS_LB: Do NOT restore time scale, trigger MASH_X instantly
		_start_qte_step()
		
	elif current_qte_step >= 4:
		# After MASH_X: Sequence Complete! Enter landed mimic state with global cooldown.
		qte_sequence_state = QTESequenceState.NONE
		target_time_scale = 1.0
		has_spawned_qte = false
		
		# Start global cooldown: transition_time + additional 1 second
		qte_global_cooldown_active = true
		qte_global_cooldown_timer = transition_time + 1.0
		current_phase2_substate = Phase2SubState.LANDED_MIMIC

func _physics_process(delta: float) -> void:
	time_passed += delta
	speed = lerp(speed, target_speed, speed_lerp_weight * delta)
	
	match current_state:
		State.Phase1:
			_physics_process_phase1(delta)
		State.Phase2:
			_physics_process_phase2(delta)
		State.Phase3:
			_physics_process_phase3(delta)
		State.CINEMATIC:
			pass
		_:
			velocity = Vector2.ZERO
			
	if velocity.length_squared() > 0:
		var target_heading = velocity.angle() - (PI / 2.0)
		global_rotation = lerp_angle(global_rotation, target_heading, rotation_speed * delta)
	
	move_and_slide()
	
	_update_body_segments(delta)
	_update_leg_ik(delta)

func _physics_process_phase1(delta: float) -> void:
	if not player:
		velocity = Vector2.ZERO
		return
		
	var dist_to_player = global_position.distance_to(player.global_position)
	var active_target_position : Vector2
	
	if dist_to_player < player_ignore_radius:
		if not is_ignoring_player:
			is_ignoring_player = true
			current_position = player.global_position + get_random_point_inside_circle(orbit_radius, orbit_radius * 0.5)
			previous_angle_to_target = (current_position - global_position).angle() 
		active_target_position = current_position
	else:
		if is_ignoring_player:
			is_ignoring_player = false
			previous_angle_to_target = (player.global_position - global_position).angle() 
		active_target_position = player.global_position

	match current_phase1_substate:
		Phase1SubState.FLYING:
			_phase1_flying(delta, active_target_position)
		Phase1SubState.WALKING:
			_phase1_walking(delta, active_target_position)


func _physics_process_phase2(delta: float) -> void:
	if not player:
		velocity = Vector2.ZERO
		return

	match current_phase2_substate:
		Phase2SubState.CLIMBING:
			phase2_climb_timer += delta
			var to_climb_target = phase2_climb_target - global_position
			target_speed = fly_speed * 1.5 
			
			if to_climb_target.length_squared() > 100.0 and phase2_climb_timer < phase2_climb_timeout:
				velocity = to_climb_target.normalized() * speed
			else:
				current_phase2_substate = Phase2SubState.FIGURE_8
				has_spawned_qte = false # Reset the QTE blocker safely here!
				qte_sequence_state = QTESequenceState.NONE
				phase2_time = 0.0 
				# Initialize the figure-8 anchor to the player's current position
				figure8_anchor_point = player.global_position
				
		Phase2SubState.FIGURE_8:
			var prev_time = phase2_time
			phase2_time += delta * phase2_figure8_speed
			
			# Determine the angular step between anchor updates
			var update_step = PI / max(1, figure8_anchor_update_frequency)  # avoid division by zero
			# Update anchor point when phase2_time crosses a multiple of update_step
			if int(prev_time / update_step) != int(phase2_time / update_step):
				figure8_anchor_point = player.global_position
			
			var target_x = figure8_anchor_point.x + (sin(phase2_time) * phase2_x_radius)
			var target_y = figure8_anchor_point.y + (sin(2.0 * phase2_time) * phase2_y_radius)
			var target_pos = Vector2(target_x, target_y)
			
			var to_target = target_pos - global_position
			target_speed = fly_speed * 1.2
			
			if to_target.length_squared() > 100.0:
				velocity = to_target.normalized() * speed
			else:
				velocity = to_target / max(delta, 0.0001)
				
		Phase2SubState.LANDED_MIMIC:
			_phase2_mimic_landed(delta)

func _phase2_mimic_landed(delta: float) -> void:
	# Mirrors Phase 1 walking behavior (landed) while staying in Phase 2
	if not player: return
	
	var to_target = player.global_position - global_position
	var dir_to_target = to_target.normalized()
	var orbit_dir = dir_to_target.orthogonal()
	
	var speed_modifier = sin(time_passed * walk_sine_frequency) * walk_sine_amplitude
	var current_walk_speed = max(0.0, walk_speed + speed_modifier)
	
	velocity = orbit_dir * current_walk_speed
	target_speed = walk_speed
	
	_conjure_fireballs(delta)

func _physics_process_phase3(delta: float) -> void:
	if not player: return
	
	match current_phase3_substate:
		Phase3SubState.ASCENDING:
			var to_target = phase3_ascend_target - global_position
			target_speed = fly_speed * 1.5
			#set_collision_mask_value(1, false)
			#set_collision_mask_value(2, false)
			#set_collision_mask_value(3, false)
			#set_collision_mask_value(4, false)
			#set_collision_mask_value(5, false)
			if to_target.length_squared() > 100.0:
				velocity = to_target.normalized() * speed
			else:
				global_position = phase3_ascend_target
				velocity = Vector2.ZERO
				# Now start crashing down
				current_phase3_substate = Phase3SubState.CRASHING
		Phase3SubState.CRASHING:
			var to_target = phase3_crash_target - global_position
			target_speed = fly_speed * 2.0  # crash quickly
			if to_target.length_squared() > 100.0:
				velocity = to_target.normalized() * speed
			else:
				# Snap to crash position and start the final QTE sequence
				global_position = phase3_crash_target
				velocity = Vector2.ZERO
				current_phase3_substate = Phase3SubState.FINAL_QTE
				phase3_qte_step = 0
				_spawn_qte(2)  # MASH_X
		Phase3SubState.FINAL_QTE:
			velocity = Vector2.ZERO
		Phase3SubState.DEFEATED:
			velocity = Vector2.ZERO

func _phase1_flying(delta: float, active_target_position: Vector2) -> void:
	var to_target = active_target_position - global_position
	var current_dist = to_target.length()
	var dir_to_target = to_target.normalized()
	var current_angle = to_target.angle()
	
	var delta_angle = abs(angle_difference(previous_angle_to_target, current_angle))
	accumulated_fly_angle += delta_angle
	previous_angle_to_target = current_angle
	
	var current_revs = int(accumulated_fly_angle / PI)
	if current_revs > revolutions_completed:
		revolutions_completed = current_revs
		if randf() > 0.5:
			fly_direction *= -1
	
	fly_timer += delta
	
	if fly_timer >= fly_duration:
		current_phase1_substate = Phase1SubState.WALKING
		target_speed = walk_speed
		if has_node("TransitionTimer"):
			$TransitionTimer.start()
	else:
		var tangent = dir_to_target.rotated(PI / 2.0 * fly_direction)
		var distance_error = current_dist - orbit_radius
		var radial_correction = dir_to_target * (distance_error * 3.0)
		velocity = (tangent * speed) + radial_correction


func _phase1_walking(delta: float, active_target_position: Vector2) -> void:
	var to_target = active_target_position - global_position
	var dir_to_target = to_target.normalized()
	var orbit_dir = dir_to_target.orthogonal() 
	
	var speed_modifier = sin(time_passed * walk_sine_frequency) * walk_sine_amplitude
	var current_walk_speed = max(0.0, speed + speed_modifier)
	
	velocity = orbit_dir * current_walk_speed
	_conjure_fireballs(delta)


func _update_body_segments(delta: float) -> void:
	var max_angle_rad = deg_to_rad(max_angle_degrees)

	for i in range(1, segments.size()):
		var leader = segments[i-1]
		var follower = segments[i]
		var to_leader = leader.global_position - follower.global_position
		var distance = to_leader.length()
		
		if distance > 0:
			var unconstrained_angle = to_leader.angle()
			var reference_angle: float
			if i == 1:
				reference_angle = leader.global_rotation + (PI / 2.0)
			else:
				var grand_leader = segments[i-2]
				reference_angle = (grand_leader.global_position - leader.global_position).angle()
				
			var angle_diff = angle_difference(reference_angle, unconstrained_angle)
			var clamped_diff = clamp(angle_diff, -max_angle_rad, max_angle_rad)
			var constrained_angle = reference_angle + clamped_diff
			
			follower.global_rotation = constrained_angle - (PI / 2.0)
			var constrained_direction = Vector2.RIGHT.rotated(constrained_angle)
			follower.global_position = leader.global_position - (constrained_direction * space_between_segments)


func _update_leg_ik(delta: float) -> void:
	var fly_rot_rad = deg_to_rad(fly_leg_rotation_degrees)
	
	# The dragon is "flying" unless it is in the LANDED_MIMIC sub-state (Phase 2) or FINAL_QTE/DEFEATED in Phase 3
	var is_flying = (current_state == State.Phase1 and current_phase1_substate == Phase1SubState.FLYING) or \
					(current_state == State.Phase2 and current_phase2_substate != Phase2SubState.LANDED_MIMIC) or \
					(current_state == State.Phase3 and (current_phase3_substate == Phase3SubState.ASCENDING or current_phase3_substate == Phase3SubState.CRASHING))
	
	for leg_pair in active_legs:
		var left = leg_pair["left"]
		var right = leg_pair["right"]
		
		if is_flying:
			set_collision_mask_value(1, false)
			set_collision_mask_value(2, false)
			set_collision_mask_value(3, false)
			set_collision_mask_value(4, false)
			set_collision_mask_value(5, false)
			left["is_stepping"] = false
			right["is_stepping"] = false
			
			left["foot"].rotation = lerp_angle(left["foot"].rotation, fly_rot_rad, 10.0 * delta)
			right["foot"].rotation = lerp_angle(right["foot"].rotation, -fly_rot_rad, 10.0 * delta)
			
			left["foot"].position = left["foot"].position.lerp(left["initial_local_pos"], 10.0 * delta)
			right["foot"].position = right["foot"].position.lerp(right["initial_local_pos"], 10.0 * delta)
			
			left["planted_pos"] = left["foot"].global_position
			right["planted_pos"] = right["foot"].global_position
		else:
			left["foot"].rotation = lerp_angle(left["foot"].rotation, 0.0, 15.0 * delta)
			right["foot"].rotation = lerp_angle(right["foot"].rotation, 0.0, 15.0 * delta)
			
			var left_ideal = left["shoulder"].to_global(left["initial_local_pos"])
			var right_ideal = right["shoulder"].to_global(right["initial_local_pos"])
			
			if not left.has("planted_pos"):
				left["planted_pos"] = left_ideal
				left["start_pos"] = left_ideal
				left["step_progress"] = 0.0
			if not right.has("planted_pos"):
				right["planted_pos"] = right_ideal
				right["start_pos"] = right_ideal
				right["step_progress"] = 0.0
				
			var left_dist = left["planted_pos"].distance_to(left_ideal)
			var right_dist = right["planted_pos"].distance_to(right_ideal)
			var step_speed = 8.0
			
			if not left["is_stepping"] and not right["is_stepping"]:
				if left_dist > leg_step_threshold:
					left["is_stepping"] = true
					left["start_pos"] = left["foot"].global_position
					left["step_progress"] = 0.0
				elif right_dist > leg_step_threshold:
					right["is_stepping"] = true
					right["start_pos"] = right["foot"].global_position
					right["step_progress"] = 0.0
				
			if left_dist > leg_step_threshold * 2.0 and not left["is_stepping"]:
				left["is_stepping"] = true
				left["start_pos"] = left["foot"].global_position
				left["step_progress"] = 0.0
			if right_dist > leg_step_threshold * 2.0 and not right["is_stepping"]:
				right["is_stepping"] = true
				right["start_pos"] = right["foot"].global_position
				right["step_progress"] = 0.0
				
			if left["is_stepping"]:
				left["step_progress"] += delta * step_speed
				if left["step_progress"] >= 1.0:
					left["step_progress"] = 1.0
					left["is_stepping"] = false
					left["planted_pos"] = left_ideal 
					
				left["foot"].global_position = left["start_pos"].lerp(left_ideal, left["step_progress"])
			else:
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
		await get_tree().create_timer(per_segment_spawn_delay).timeout
		
		var new_segment = segment_scene.instantiate() as Node2D
		new_segment.z_index = z_index - i
		
		var current_tail = segments[segments.size()-1]
		new_segment.global_position = current_tail.global_position
		
		new_segment.boss_ref = self 
		
		if i in range(1, scales.size() + 1):
			new_segment.Scale = scales[i-1]
			
		if i == max_segments - 1:
			new_segment.is_tail = true
			
		if (i == front_legs_segment_index and show_front_legs) or (i == back_legs_segment_index and show_back_legs):
			var is_back = (i == back_legs_segment_index)
			var current_separation = back_leg_separation if is_back else front_leg_separation
			var current_scale = back_leg_scale if is_back else front_leg_scale
			_attach_legs(new_segment, is_back, current_separation, current_scale)
			
		get_parent().call_deferred("add_child", new_segment)
		segments.append(new_segment)
		
		await get_tree().process_frame
		_connect_hurtboxes_recursive(new_segment)

func _init_boss_bar() -> void:
	if not boss_bar:
		push_warning("BossBar node not found at '../UIManager/UI_Root/BossBar' - health UI will not update.")
		return
	
	boss_bar.min_value = 0
	boss_bar.max_value = max_health
	boss_bar.step = boss_damage 
	boss_bar.value = current_health

func _connect_hurtboxes_recursive(root: Node) -> void:
	for child in root.get_children():
		if child is Area2D and child.has_signal("took_damage"):
			if not child.took_damage.is_connected(_take_damage):
				child.took_damage.connect(_take_damage)
		_connect_hurtboxes_recursive(child)

func generate_scales(curve: Curve, max_count: int) -> Array:
	var scales_array : Array = []
	if not curve:
		for i in range(max_count): scales_array.append(1.0)
		return scales_array

	for i in range(max_count):
		var t = (float(i) / float(max_count - 1)) * curve.max_domain
		scales_array.append(curve.sample(t))
		
	return scales_array

func take_damage(amount: int, source: Node = null) -> void:
	_take_damage(amount, source)

func _take_damage(amount: int, source: Node = null) -> void:
	current_health -= amount
	EventBus.boss_took_damage.emit(current_health)
	stun_meter += amount
	if stun_meter >= stun_threshold:
		EventBus.boss_stunned.emit()
		stun_meter = 0.0 
	
	# Phase 3 trigger: when health reaches 0 or below
	if current_health <= 0 and current_state != State.Phase3:
		current_state = State.Phase3
		current_phase3_substate = Phase3SubState.ASCENDING
		# Ascend target: current position + upward offset
		phase3_ascend_target = global_position + Vector2(0, -phase3_ascend_height)
		# Crash target: in front of player
		phase3_crash_target = player.global_position + Vector2(0, -350)
		# Freeze player
		player.base_speed = 0
		player.velocity = Vector2.ZERO
		# Reset all QTE variables
		qte_global_cooldown_active = false
		has_spawned_qte = false
		current_qte_step = 0
		qte_sequence_state = QTESequenceState.NONE
		target_time_scale = 1.0
		EventBus.boss_phase_changed.emit(3)
		return
	
	# Phase 2 trigger (original)
	if current_state == State.Phase1 and current_health <= (max_health / 2):
		current_state = State.Phase2
		current_phase2_substate = Phase2SubState.CLIMBING
		phase2_climb_target = global_position + Vector2(0, -2000)
		phase2_climb_timer = 0.0 
		
		# Reset global cooldown so QTE can start fresh
		qte_global_cooldown_active = false
		qte_global_cooldown_timer = 0.0
		has_spawned_qte = false 
		qte_sequence_state = QTESequenceState.NONE
		target_time_scale = 1.0
		
		EventBus.armor_shattered.emit()
		EventBus.boss_phase_changed.emit(2)

func _attach_legs(segment: Node2D, is_back_leg: bool, separation: float, leg_scale: Vector2) -> void:
	if not leg_scene:
		push_warning("Leg scene is missing!")
		return
		
	var left_leg = leg_scene.instantiate() as Sprite2D
	var right_leg = leg_scene.instantiate() as Sprite2D
	
	left_leg.scale = leg_scale
	right_leg.scale = leg_scale
	
	left_leg.z_index = 201
	right_leg.z_index = 201
	
	left_leg.position = Vector2(separation, 0)
	right_leg.position = Vector2(-separation, 0)
	
	if is_back_leg:
		left_leg.flip_v = true
		right_leg.flip_v = true
		left_leg.position = Vector2(-separation, 0)
		right_leg.position = Vector2(separation, 0)
		right_leg.flip_h = true
	else:
		left_leg.flip_h = true
	
	if segment.has_node("body_segment"):
		var body_node = segment.get_node("body_segment")
		body_node.add_child(left_leg)
		body_node.add_child(right_leg)
	else:
		segment.add_child(left_leg)
		segment.add_child(right_leg)
		
	var left_foot = left_leg.get_child(0)
	var right_foot = right_leg.get_child(0)
	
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
		burst_timer += delta
		if burst_timer >= fireball_burst_interval:
			burst_timer = 0.0
			_fire_single_fireball()
			burst_shots_fired += 1
			
			if burst_shots_fired >= fireball_burst_count:
				is_bursting = false
				burst_shots_fired = 0
				fireball_timer = 0.0
	else:
		fireball_timer += delta
		if fireball_timer >= fireball_cooldown:
			is_bursting = true
			burst_timer = 0.0
			burst_shots_fired = 0
			_fire_single_fireball()
			burst_shots_fired += 1

func _fire_single_fireball() -> void:
	var fireball = fireball_scene.instantiate()
	fireball.global_position = head.global_position
	
	fireball.damage = boss_damage
	
	var target_focus_pos = current_position if is_ignoring_player else player.global_position
	fireball.direction = (target_focus_pos - head.global_position).normalized()
	
	fireball.shooter = self
	fireball.target_node = player
	
	fireball.z_index = 4096
	fireball.z_as_relative = false
	
	get_parent().call_deferred("add_child", fireball)

func get_random_point_inside_circle(radius: float, inner_radius: float = 0.0) -> Vector2:
	if inner_radius >= radius:
		push_warning("Inner radius is larger than or equal to outer radius.")
		return Vector2.from_angle(randf() * TAU) * inner_radius
		
	var random_angle: float = randf() * TAU
	var min_r_squared: float = inner_radius * inner_radius
	var max_r_squared: float = radius * radius
	
	var random_radius: float = sqrt(randf_range(min_r_squared, max_r_squared))
	
	return Vector2.from_angle(random_angle) * random_radius
