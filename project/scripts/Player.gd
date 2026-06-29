extends CharacterBody2D

# --- Node References ---
# @onready var anim_player = $AnimationPlayer
# @onready var sprite = $Sprite2D

# --- Core Stats ---
@export var base_speed: float = 200.0
@export var dash_speed_multiplier: float = 3.5
@export var dash_duration: float = 0.2

# --- Systems ---
var max_mana: int = 8
var current_mana: int = 0

# Health Stages: 0 = Full, 1 = Minor Cracks, 2 = Major Cracks, 3 = Critical (Red)
var damage_stage: int = 0
var time_since_last_hit: float = 0.0
var auto_heal_delay: float = 3.0

# --- State Flags ---
var is_dashing: bool = false
var is_attacking: bool = false
var is_blocking: bool = false
var is_parrying: bool = false
var speed_mode_active: bool = false

# Timers
var dash_timer: float = 0.0
var parry_window: float = 0.0
var base_parry_duration: float = 0.2
var base_dodge_invincibility: float = 0.2

func _physics_process(delta: float) -> void:
	handle_auto_heal(delta)
	
	# Lock movement if dashing or doing a hard attack commitment
	if is_dashing:
		dash_timer -= delta
		if dash_timer <= 0.0:
			end_dash()
		move_and_slide()
		return
		
	if is_attacking:
		# Optionally apply friction here if you want them to stop while attacking
		velocity = velocity.move_toward(Vector2.ZERO, 800 * delta)
		move_and_slide()
		return

	handle_movement()
	handle_actions()
	move_and_slide()

# --- Movement ---
func handle_movement() -> void:
	var input_dir = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var current_speed = base_speed
	
	if speed_mode_active:
		current_speed *= 1.5
		
	if is_blocking:
		current_speed *= 0.3 # Walk slower while blocking
		
	velocity = input_dir * current_speed

# --- Action Handler ---
func handle_actions() -> void:
	var lb_held = Input.is_action_pressed("modifier_lb")
	
	# Block & Parry Logic
	if Input.is_action_just_pressed("modifier_lb"):
		start_parry()
	elif lb_held:
		is_blocking = true
	else:
		is_blocking = false
		is_parrying = false

	# Timed Parry Window expiration
	if is_parrying:
		parry_window -= get_physics_process_delta_time()
		if parry_window <= 0:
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
	is_dashing = true
	dash_timer = dash_duration
	
	# Push in current movement direction, or face direction
	if velocity == Vector2.ZERO:
		velocity = Vector2.RIGHT * (base_speed * dash_speed_multiplier) # Default forward if idle
	else:
		velocity = velocity.normalized() * (base_speed * dash_speed_multiplier)
	
	# Gain Mana on Dash
	add_mana(2)
	# TODO: Play dash animation / trigger invincibility frames

func end_dash() -> void:
	is_dashing = false
	velocity = Vector2.ZERO

func start_parry() -> void:
	is_blocking = true
	is_parrying = true
	# Dynamic Difficulty: Larger parry window if at critical health (Stage 3)
	parry_window = base_parry_duration * (1.5 if damage_stage == 3 else 1.0)
	
func successful_parry() -> void:
	add_mana(4)
	# TODO: Trigger boss stun / QTE event logic here
	print("Parry Successful!")

func sword_attack() -> void:
	is_attacking = true
	# TODO: Play sword animation, enable hitboxes
	# Use animation signals or timers to set is_attacking back to false
	await get_tree().create_timer(0.3).timeout 
	is_attacking = false

func spell_attack() -> void:
	if current_mana >= 4:
		current_mana -= 4
		is_attacking = true
		print("Casting Spell!")
		# TODO: Instantiate spell projectile
		await get_tree().create_timer(0.4).timeout
		is_attacking = false
	else:
		print("Not enough mana!")

func sword_special_attack() -> void:
	print("Sword Special!")
	
func spell_special_attack() -> void:
	print("Spell Special!")

func toggle_speed_mode() -> void:
	if not speed_mode_active and current_mana >= 4:
		current_mana -= 4
		speed_mode_active = true
		print("Speed Mode Activated!")
		# Optional: Add a timer to turn it off, or drain mana over time
	elif speed_mode_active:
		speed_mode_active = false
		print("Speed Mode Deactivated")

func interact() -> void:
	print("Interacting with environment")

# --- System Logic (Health & Mana) ---
func add_mana(amount: int) -> void:
	current_mana = clamp(current_mana + amount, 0, max_mana)
	# TODO: Emit signal to update UI Glass Pane

func take_damage() -> void:
	time_since_last_hit = 0.0 # Reset auto-heal timer
	
	# Check if we were parrying
	if is_parrying:
		successful_parry()
		return
	elif is_blocking:
		print("Damage blocked (reduced or zero damage)")
		return
		
	# Increase damage stage
	if damage_stage < 3:
		damage_stage += 1
		print("Player hurt! Damage stage: ", damage_stage)
		# TODO: Emit signal to update UI Glass Pane to show cracks/red tint

func handle_auto_heal(delta: float) -> void:
	if damage_stage > 0:
		time_since_last_hit += delta
		if time_since_last_hit >= auto_heal_delay:
			damage_stage = 0
			time_since_last_hit = 0.0
			print("Player Auto-Healed to Full!")
			# TODO: Emit signal to update UI Glass Pane to remove cracks
