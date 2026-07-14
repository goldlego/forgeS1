extends CharacterBody2D
class_name Player

# --- Node References ---
@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var hit_box: Hitbox = $HitBox
@onready var camera_2d: Camera2D = $Camera2D

# --- Parry Feedback Tuning ---
@export_category("Parry Feedback")
@export var parry_hitstop_duration: float = 0.08
@export var parry_hitstop_scale: float = 0.05
@export var parry_shake_strength: float = 6.0
@export var parry_shake_duration: float = 0.2

@export_category("Block Feedback")
@export var block_shake_strength: float = 2.0
@export var block_shake_duration: float = 0.1

var _camera_base_offset: Vector2 = Vector2.ZERO
var _hitstop_id: int = 0
var _shake_id: int = 0

# --- Core Stats ---
@export var base_speed: float = 700.0
@export var dash_speed_multiplier: float = 1.5
@export var camera_smoothing : float = 5.0
@export var spellcast_delay : float = 0.275

# --- Systems ---
var max_mana: int = 8
var current_mana: int = 8

# Health Stages: 0 = Full, 1 = Minor Cracks, 2 = Major Cracks, 3 = Critical (Red)
var damage_stage: int = 0
var time_since_last_hit: float = 0.0
var auto_heal_delay: float = 3.33
var time_since_last_mana_regen: float = 0.0
@export var auto_mana_regen_delay: float = 2.0

# --- State Flags ---
var is_dashing: bool = false
var is_attacking: bool = false
var is_blocking: bool = false
var is_parrying: bool = false
var speed_mode_active: bool = false
var is_invincible: bool = false

# --- Animation & Combo Tracking ---
var current_direction: String = "_d" # Default facing down
var facing_vector: Vector2 = Vector2.DOWN # Tracks exact facing direction mathematically
var combo_step: int = 0
var wants_to_combo: bool = false

# Timers
var dash_timer: float = 0.0
var base_dodge_invincibility: float = 0.2
var dodge_invincibility_timer: float = 0.0

func _ready() -> void:
	camera_2d.position_smoothing_speed = camera_smoothing
	_camera_base_offset = camera_2d.offset

func _physics_process(delta: float) -> void:
	handle_auto_heal(delta)
	handle_auto_mana_regen(delta)
	
	# Lock movement if dashing
	if is_dashing:
		dash_timer -= delta
		
		# Decrement dodge i-frames separately from the overall dash animation
		if is_invincible:
			dodge_invincibility_timer -= delta
			if dodge_invincibility_timer <= 0.0:
				is_invincible = false
				
		if dash_timer <= 0.0:
			end_dash()
		else:
			# STRICLY SET the velocity every frame so wall collisions don't permanently slow down the dodge
			velocity = facing_vector.normalized() * (base_speed * dash_speed_multiplier)
			move_and_slide()
			update_animations()
		return
		
	if is_attacking:
		var lb_held = Input.is_action_pressed("modifier_lb")
		
		# --- DODGE & BLOCK CANCEL LOGIC ---
		if Input.is_action_just_pressed("modifier_lb"):
			start_parry()
			return # Exit attack logic immediately
			
		if Input.is_action_just_pressed("dash") and not lb_held:
			start_dash()
			return # Exit attack logic immediately
			
		# Apply heavy friction to stop the player from sliding while attacking
		velocity = velocity.move_toward(Vector2.ZERO, 1500 * delta)
		move_and_slide()
		handle_melee_combo()
		update_animations()
		
		# Allow input buffering for combos even while attacking
		if Input.is_action_just_pressed("attack_sword"):
			wants_to_combo = true
		return

	handle_movement()
	handle_actions()
	update_animations()
	move_and_slide()

# --- Movement & Direction ---
func handle_movement() -> void:
	var input_dir = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var current_speed = base_speed
	
	if speed_mode_active:
		current_speed *= 1.5
		
	if is_blocking:
		current_speed *= 0.0 # Walk slower or not at all while blocking
		
	velocity = input_dir * current_speed
	
	# Update facing direction if we are moving
	if input_dir != Vector2.ZERO:
		facing_vector = input_dir # Remember exact vector
		current_direction = get_direction_suffix(input_dir)
		# This automatically rotates the weapon's hitbox to match the movement vector
		hit_box.rotation = input_dir.angle() - PI/2

func get_direction_suffix(dir: Vector2) -> String:
	# Converts a Vector2 direction into an angle, then maps it to the 8-way strings
	var angle = rad_to_deg(dir.angle())
	
	if angle >= -22.5 and angle < 22.5: return "_r"
	if angle >= 22.5 and angle < 67.5: return "_dr"
	if angle >= 67.5 and angle < 112.5: return "_d"
	if angle >= 112.5 and angle < 157.5: return "_dl"
	if angle >= 157.5 or angle < -157.5: return "_l"
	if angle >= -157.5 and angle < -112.5: return "_ul"
	if angle >= -112.5 and angle < -67.5: return "_u"
	if angle >= -67.5 and angle < -22.5: return "_ur"
	
	return current_direction

# --- Animation Controller ---
func update_animations() -> void:
	if is_dashing:
		sprite.play("roll" + current_direction)
	elif is_attacking:
		if combo_step > 0:
			sprite.play("melee" + current_direction)
		else:
			sprite.play("spell" + current_direction)
	elif is_blocking:
		var anim_name = "block" + current_direction
		if sprite.animation != anim_name:
			sprite.play(anim_name)
			sprite.frame = 0 # Restart animation if we turn while blocking
		
		# FIX: Dynamically read frame count to support directional variants of different lengths
		var frame_count = 30
		if sprite.sprite_frames and sprite.sprite_frames.has_animation(anim_name):
			frame_count = sprite.sprite_frames.get_frame_count(anim_name)
			
		# Loop back to the middle of the animation once it finishes
		if sprite.frame >= frame_count - 1:
			sprite.frame = int(frame_count / 2)
	else:
		if velocity.length() > 0:
			sprite.play("run" + current_direction)
		else:
			sprite.play("idle" + current_direction)

# --- Action Handler ---
func handle_actions() -> void:
	var lb_held = Input.is_action_pressed("modifier_lb")
	
	# Block & Parry Logic
	if Input.is_action_just_pressed("modifier_lb"):
		start_parry()
	elif lb_held:
		is_blocking = true
		
		# Frame-based parry window (Stage 3 dynamic difficulty grants a larger parry window)
		var max_parry_frame = 21 if damage_stage == 3 else 14
		
		if sprite.animation.begins_with("block"):
			is_parrying = (sprite.frame <= max_parry_frame)
	else:
		is_blocking = false
		is_parrying = false

	# Attack - Sword (X)
	if Input.is_action_just_pressed("attack_sword"):
		if lb_held:
			sword_special_attack()
		else:
			sword_attack()

	# Attack - Spell (Y)
	if Input.is_action_just_pressed("attack_spell"):
		if lb_held:
			spell_special_attack()
		else:
			spell_attack()

	# Dash / Dodge (B)
	if Input.is_action_just_pressed("dash") and not is_dashing:
		if lb_held:
			toggle_speed_mode()
		else:
			start_dash()
			
	# Interact (A)
	if Input.is_action_just_pressed("interact"):
		interact()


# --- Specific Action Methods ---
func start_dash() -> void:
	# Instantly cancel any ongoing attack data
	is_attacking = false
	combo_step = 0
	wants_to_combo = false
	
	is_dashing = true
	is_invincible = true
	dodge_invincibility_timer = base_dodge_invincibility
	
	# --- NEW DODGE DIRECTION LOGIC ---
	# Read inputs RIGHT NOW, don't wait for physics to update
	var input_dir = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	
	if input_dir != Vector2.ZERO:
		# Player is holding a direction while dodging; override current direction
		facing_vector = input_dir
		current_direction = get_direction_suffix(input_dir)
		hit_box.rotation = input_dir.angle() - PI/2
	
	# Dash velocity is calculated cleanly off the facing vector
	velocity = facing_vector.normalized() * (base_speed * dash_speed_multiplier)
	
	var anim_name = "roll" + current_direction
	
	# Dynamically calculate dash duration based on the animation frames and FPS
	if sprite.sprite_frames and sprite.sprite_frames.has_animation(anim_name):
		var fps = sprite.sprite_frames.get_animation_speed(anim_name)
		var frame_count = sprite.sprite_frames.get_frame_count(anim_name)
		
		# Protect against division by zero
		if fps > 0.0:
			dash_timer = float(frame_count) / float(fps)
		else:
			dash_timer = 0.2
	else:
		dash_timer = 0.2
	
	# Force the roll animation to start from frame 0
	sprite.play(anim_name)
	sprite.frame = 0

func end_dash() -> void:
	is_dashing = false
	is_invincible = false
	velocity = Vector2.ZERO

func start_parry() -> void:
	# Instantly cancel any ongoing attack data
	is_attacking = false
	combo_step = 0
	wants_to_combo = false
	
	is_blocking = true
	is_parrying = true
	
	sprite.play("block" + current_direction)
	sprite.frame = 0
	
func successful_parry() -> void:
	add_mana(4) # flat +4, no perfect-window requirement
	EventBus.player_parry_successful.emit()
	_do_hit_stop(parry_hitstop_duration, parry_hitstop_scale)
	_do_screen_shake(parry_shake_duration, parry_shake_strength)
	print("Parry Successful!")

func sword_attack() -> void:
	if not is_attacking:
		is_attacking = true
		combo_step = 1
		wants_to_combo = false
		hit_box.reset_hits()
		hit_box.owner_player = self
		sprite.play("melee" + current_direction)
		sprite.frame = 0

func handle_melee_combo() -> void:
	# Safety check: Only run this logic if we are doing a sword combo
	if not is_attacking or combo_step == 0:
		return
		
	var current_frame = sprite.frame
	var anim_name = "melee" + current_direction
	
	# Dynamically calculate combo breakpoints based on the actual animation length
	var total_frames = 45 # Default fallback
	if sprite.sprite_frames and sprite.sprite_frames.has_animation(anim_name):
		total_frames = sprite.sprite_frames.get_frame_count(anim_name)
		
	# Divide the animation evenly into 3 strikes
	var frames_per_strike = total_frames / 3
	
	var strike_1_end = frames_per_strike - 1
	var strike_2_end = (frames_per_strike * 2) - 1
	var strike_3_end = total_frames - 1
	
	# Combo Logic: Check if we reached the end of an animation segment
	if current_frame == strike_1_end and combo_step == 1:
		if wants_to_combo:
			combo_step = 2
			wants_to_combo = false
			hit_box.reset_hits()
		else:
			end_attack()
			
	elif current_frame == strike_2_end and combo_step == 2:
		if wants_to_combo:
			combo_step = 3
			wants_to_combo = false
			hit_box.reset_hits() # FIX: Added missing hitbox reset so the 3rd strike can connect
		else:
			end_attack()
			
	elif current_frame >= strike_3_end:
		end_attack()

func end_attack() -> void:
	is_attacking = false
	combo_step = 0
	wants_to_combo = false

func spell_attack() -> void:
	if current_mana >= 4:
		current_mana -= 4
		EventBus.player_mana_changed.emit(current_mana)
		
		is_attacking = true
		combo_step = 0 # 0 indicates it is a spell, not a melee combo
		sprite.play("spell" + current_direction)
		sprite.frame = 0
		
		# ---- SPAWN FIREBALL ----
		var fireball = Fireball.new()
		fireball.shooter = self
		
		# Offset the spawn position in front of the player based on facing direction
		var spawn_dir = facing_vector.normalized() if facing_vector != Vector2.ZERO else Vector2.DOWN
		fireball.direction = spawn_dir
		fireball.global_position = global_position + spawn_dir * 30.0
		fireball.start_delay = spellcast_delay
		fireball.spell_color = Color(1.0, 0.4, 0.0) # Fiery orange
		get_tree().current_scene.add_child(fireball)
		# ------------------------
		
		# Wait for the specific spell animation to finish
		await sprite.animation_finished
		
		# If we dodge-cancelled out of this spell, we don't want this delayed await to break our new state
		if is_attacking and combo_step == 0:
			end_attack()
	else:
		print("Not enough mana!")

func sword_special_attack() -> void:
	print("Sword Special!")
	
func spell_special_attack() -> void:
	if current_mana >= 8: # Requires the entire 8-point mana bar
		current_mana -= 8
		EventBus.player_mana_changed.emit(current_mana)
		
		is_attacking = true
		combo_step = 0
		sprite.play("spell" + current_direction)
		sprite.frame = 0
		
		# ---- SPAWN 3 FIREBALLS (SUPER SPELL) ----
		var spawn_dir = facing_vector.normalized() if facing_vector != Vector2.ZERO else Vector2.DOWN
		# Spread angles in radians: Left, Center, Right
		var spread_angles = [-0.3, 0.0, 0.3]
		
		for angle in spread_angles:
			var fireball = Fireball.new()
			fireball.shooter = self
			
			# Rotate the direction vector for the spread
			var dir = spawn_dir.rotated(angle)
			fireball.direction = dir
			fireball.global_position = global_position + dir * 30.0
			
			# Make the super spell look distinct (e.g., Blue or Purple fire)
			fireball.spell_color = Color(0.2, 0.5, 1.0)
			get_tree().current_scene.add_child(fireball)
		# -----------------------------------------
		
		await sprite.animation_finished
		if is_attacking and combo_step == 0:
			end_attack()
	else:
		print("Not enough mana for special spell!")

func toggle_speed_mode() -> void:
	if not speed_mode_active and current_mana >= 4:
		current_mana -= 4
		EventBus.player_mana_changed.emit(current_mana)
		speed_mode_active = true
		EventBus.speed_mode_toggled.emit(true)
		print("Speed Mode Activated!")
	elif speed_mode_active:
		speed_mode_active = false
		EventBus.speed_mode_toggled.emit(false)
		print("Speed Mode Deactivated")

func interact() -> void:
	print("Interacting with environment")

# --- System Logic (Health & Mana) ---
func add_mana(amount: int) -> void:
	current_mana = clamp(current_mana + amount, 0, max_mana)
	EventBus.player_mana_changed.emit(current_mana)

func take_damage(amount: int = 1, source: Node = null) -> void:
	if is_invincible:
		add_mana(2)
		print("Attack dodged!")
		return
	elif is_parrying:
		successful_parry()
		return
	elif is_blocking:
		_do_screen_shake(block_shake_duration, block_shake_strength)
		print("Damage blocked")
		return
		
	# FIX: Only reset the auto-heal timer if we actually took damage (didn't block or parry)
	time_since_last_hit = 0.0
	
	if damage_stage < 3:
		damage_stage += 1
		EventBus.player_health_changed.emit(damage_stage)

func handle_auto_heal(delta: float) -> void:
	if damage_stage > 0:
		time_since_last_hit += delta
		if time_since_last_hit >= auto_heal_delay:
			damage_stage = 0
			time_since_last_hit = 0.0
			EventBus.player_health_changed.emit(damage_stage)

func handle_auto_mana_regen(delta: float) -> void:
	if current_mana < max_mana:
		time_since_last_mana_regen += delta
		if time_since_last_mana_regen >= auto_mana_regen_delay:
			add_mana(1)
			time_since_last_mana_regen = 0.0

# --- Feedback Effects ---
func _do_hit_stop(duration: float, scale: float) -> void:
	_hitstop_id += 1
	var my_id = _hitstop_id
	Engine.time_scale = scale
	
	var start_usec := Time.get_ticks_usec()
	while (Time.get_ticks_usec() - start_usec) < duration * 1_000_000.0:
		await get_tree().process_frame
	
	if my_id == _hitstop_id:
		Engine.time_scale = 1.0

func _do_screen_shake(duration: float, strength: float) -> void:
	_shake_id += 1
	var my_id = _shake_id
	
	var start_usec := Time.get_ticks_usec()
	while (Time.get_ticks_usec() - start_usec) < duration * 1_000_000.0:
		camera_2d.offset = _camera_base_offset + Vector2(
			randf_range(-strength, strength),
			randf_range(-strength, strength)
		)
		await get_tree().process_frame
	
	if my_id == _shake_id:
		camera_2d.offset = _camera_base_offset
