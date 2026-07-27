extends CharacterBody2D
class_name Player

# --- Node References ---
@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var hit_box: Area2D = $HitBox # Assuming Hitbox extends Area2D
@onready var camera_2d: Camera2D = $Camera2D
@export var enemy : Boss = null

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
@export var attack_damage: int = 30
@export var spell_damage: int = 55
@export var base_speed: float = 700.0
@export var dash_speed_multiplier: float = 1.5
@export var camera_smoothing : float = 5.0
@export var spellcast_delay : float = 0.275

# --- Systems ---
var max_mana: int = 8
var current_mana: int = 8

var damage_stage: int = 0
var time_since_last_hit: float = 0.0
@export var auto_heal_delay: float = 3.33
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
var current_direction: String = "_d" 
var facing_vector: Vector2 = Vector2.DOWN 
var combo_step: int = 0
var wants_to_combo: bool = false

# Timers
var dash_timer: float = 0.0
var base_dodge_invincibility: float = 0.2
var dodge_invincibility_timer: float = 0.0

func _ready() -> void:
	camera_2d.position_smoothing_speed = camera_smoothing
	_camera_base_offset = camera_2d.offset
	
	# Fetch the enemy robustly (will find it even if the path changes slightly)
	enemy = get_tree().get_first_node_in_group("enemy")
	if enemy == null:
		enemy = get_node_or_null("../Dragon")
	
	if hit_box:
		# CONNECT BOTH! This ensures we catch the CharacterBody2D AND the Area2D segments/hitboxes
		hit_box.body_entered.connect(_on_hitbox_hit)
		hit_box.area_entered.connect(_on_hitbox_hit)
		
	# Audio: connect AnimatedSprite2D frame changes for frame-accurate footstep triggers
	sprite.frame_changed.connect(_on_sprite_frame_changed)

func _process(delta: float) -> void:
	if damage_stage == 3:
		Engine.time_scale = 0.667
	else:
		Engine.time_scale = 1.0
	if enemy != null:
		if enemy.current_state == enemy.State.Phase3:
			set_collision_mask_value(4, false)

func _physics_process(delta: float) -> void:
	handle_auto_heal(delta)
	handle_auto_mana_regen(delta)
	
	if is_dashing:
		dash_timer -= delta
		if is_invincible:
			dodge_invincibility_timer -= delta
			if dodge_invincibility_timer <= 0.0:
				is_invincible = false
				
		if dash_timer <= 0.0:
			end_dash()
		else:
			velocity = facing_vector.normalized() * (base_speed * dash_speed_multiplier)
			move_and_slide()
			update_animations()
		return
		
	if is_attacking:
		var lb_held = Input.is_action_pressed("modifier_lb")
		
		if Input.is_action_just_pressed("modifier_lb"):
			start_parry()
			return 
			
		if Input.is_action_just_pressed("dash") and not lb_held:
			start_dash()
			return 
			
		velocity = velocity.move_toward(Vector2.ZERO, 1500 * delta)
		move_and_slide()
		handle_melee_combo()
		update_animations()
		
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
		current_speed *= 0.0 
		
	velocity = input_dir * current_speed
	
	if input_dir != Vector2.ZERO:
		facing_vector = input_dir 
		current_direction = get_direction_suffix(input_dir)
		hit_box.rotation = input_dir.angle() - PI/2

func get_direction_suffix(dir: Vector2) -> String:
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
			sprite.frame = 0 
		
		var frame_count = 30
		if sprite.sprite_frames and sprite.sprite_frames.has_animation(anim_name):
			frame_count = sprite.sprite_frames.get_frame_count(anim_name)
			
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
	
	if Input.is_action_just_pressed("modifier_lb"):
		start_parry()
	elif lb_held:
		is_blocking = true
		var max_parry_frame = 21 if damage_stage == 3 else 14
		if sprite.animation.begins_with("block"):
			is_parrying = (sprite.frame <= max_parry_frame)
	else:
		is_blocking = false
		is_parrying = false

	if Input.is_action_just_pressed("attack_sword") and not lb_held:
		sword_attack()
	if Input.is_action_just_pressed("attack_spell"):
		if lb_held: spell_special_attack()
		else: spell_attack()
	if Input.is_action_just_pressed("dash") and not is_dashing:
		start_dash()
	if Input.is_action_just_pressed("interact"):
		interact()

# --- Specific Action Methods ---
func start_dash() -> void:
	is_attacking = false
	combo_step = 0
	wants_to_combo = false
	
	is_dashing = true
	EventBus.player_rolled.emit()  # Audio: dodge-roll SFX
	is_invincible = true
	dodge_invincibility_timer = base_dodge_invincibility
	
	var input_dir = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if input_dir != Vector2.ZERO:
		facing_vector = input_dir
		current_direction = get_direction_suffix(input_dir)
		hit_box.rotation = input_dir.angle() - PI/2
	
	velocity = facing_vector.normalized() * (base_speed * dash_speed_multiplier)
	set_collision_mask_value(4, false)

	var anim_name = "roll" + current_direction
	if sprite.sprite_frames and sprite.sprite_frames.has_animation(anim_name):
		var fps = sprite.sprite_frames.get_animation_speed(anim_name)
		var frame_count = sprite.sprite_frames.get_frame_count(anim_name)
		dash_timer = (float(frame_count) / float(fps)) if fps > 0.0 else 0.2
	else:
		dash_timer = 0.2
	
	sprite.play(anim_name)
	sprite.frame = 0

func end_dash() -> void:
	is_dashing = false
	is_invincible = false
	velocity = Vector2.ZERO
	set_collision_mask_value(4, true)

func start_parry() -> void:
	is_attacking = false
	combo_step = 0
	wants_to_combo = false
	is_blocking = true
	is_parrying = true
	sprite.play("block" + current_direction)
	sprite.frame = 0
	
func successful_parry() -> void:
	add_mana(4) 
	EventBus.player_parry_successful.emit()
	_do_hit_stop(parry_hitstop_duration, parry_hitstop_scale)
	_do_screen_shake(parry_shake_duration, parry_shake_strength)

func sword_attack() -> void:
	if not is_attacking:
		is_attacking = true
		combo_step = 1
		wants_to_combo = false
		EventBus.player_attacked.emit()  # Audio: sword swing SFX
		
		# Safely pass variables to the HitBox
		hit_box.set("owner_player", self)
		hit_box.set("damage", attack_damage)
		
		# Safety Check: Did you attach HitBox.gd to the HitBox node?
		if hit_box.has_method("reset_hits"): 
			hit_box.reset_hits()
		else:
			push_error("CRITICAL: The HitBox node doesn't have reset_hits()! Make sure HitBox.gd is attached to it in the editor!")
			
		sprite.play("melee" + current_direction)
		sprite.frame = 0

func handle_melee_combo() -> void:
	if not is_attacking or combo_step == 0: return
		
	var current_frame = sprite.frame
	var anim_name = "melee" + current_direction
	
	var total_frames = 45 
	if sprite.sprite_frames and sprite.sprite_frames.has_animation(anim_name):
		total_frames = sprite.sprite_frames.get_frame_count(anim_name)
		
	var frames_per_strike = total_frames / 3
	var strike_1_end = frames_per_strike - 1
	var strike_2_end = (frames_per_strike * 2) - 1
	var strike_3_end = total_frames - 1
	
	if current_frame == strike_1_end and combo_step == 1:
		if wants_to_combo:
			combo_step = 2
			wants_to_combo = false
			EventBus.player_attacked.emit()  # Audio: swing 2 no-impact SFX
			if hit_box.has_method("reset_hits"): hit_box.reset_hits()
		else: end_attack()
	elif current_frame == strike_2_end and combo_step == 2:
		if wants_to_combo:
			combo_step = 3
			wants_to_combo = false
			EventBus.player_attacked.emit()  # Audio: swing 3 no-impact SFX
			if hit_box.has_method("reset_hits"): hit_box.reset_hits() 
		else: end_attack()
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
		EventBus.player_cast_spell.emit()
		
		# ---- SPAWN FIREBALL ----
		var fireball = Fireball.new()
		fireball.shooter = self
		fireball.damage = spell_damage
		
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
 
	
func spell_special_attack() -> void:
	if current_mana >= 8: # Requires the entire 8-point mana bar
		current_mana -= 8
		EventBus.player_mana_changed.emit(current_mana)
		
		is_attacking = true
		combo_step = 0
		sprite.play("spell" + current_direction)
		sprite.frame = 0
		EventBus.player_cast_special_spell.emit()
		
		# ---- SPAWN 3 FIREBALLS (SUPER SPELL) ----
		var spawn_dir = facing_vector.normalized() if facing_vector != Vector2.ZERO else Vector2.DOWN
		# Spread angles in radians: Left, Center, Right
		var spread_angles = [-0.3, 0.0, 0.3]
		
		for angle in spread_angles:
			var fireball = Fireball.new()
			fireball.shooter = self
			fireball.start_delay = spellcast_delay
			fireball.damage = spell_damage
			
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

func interact() -> void:
	print("Interacting with environment")

# --- System Logic (Health & Mana) ---
func add_mana(amount: int) -> void:
	current_mana = clamp(current_mana + amount, 0, max_mana)
	EventBus.player_mana_changed.emit(current_mana)

func take_damage(amount: int = 1, source: Node = null) -> void:
	if is_invincible:
		add_mana(2)
		return
		
	elif is_parrying:
		# SAFE CHECK: Make sure source exists first, then check if it's a Fireball
		if source and source is Fireball:
			successful_parry()
			if source.has_method("queue_free"): 
				source.queue_free()
			return
		else:
			successful_parry()
			return
			
	if is_blocking:
		_do_screen_shake(block_shake_duration, block_shake_strength)
		return
		
	time_since_last_hit = 0.0
	if damage_stage < 3:
		damage_stage += 1
		EventBus.player_health_changed.emit(damage_stage)
		
	# Audio: notify only when a fireball actually dealt damage (not blocked/parried)
	if source and source is Fireball:
		EventBus.fireball_hit_player.emit()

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
		if not is_inside_tree():
			return
		await get_tree().process_frame
		if not is_instance_valid(self) or not is_inside_tree():
			return
	if my_id == _hitstop_id and is_inside_tree():
		Engine.time_scale = 1.0

func _do_screen_shake(duration: float, strength: float) -> void:
	_shake_id += 1
	var my_id = _shake_id
	var start_usec := Time.get_ticks_usec()
	while (Time.get_ticks_usec() - start_usec) < duration * 1_000_000.0:
		if not is_inside_tree():
			return
		camera_2d.offset = _camera_base_offset + Vector2(randf_range(-strength, strength), randf_range(-strength, strength))
		await get_tree().process_frame
		if not is_instance_valid(self) or not is_inside_tree():
			return
	if my_id == _shake_id and is_inside_tree():
		camera_2d.offset = _camera_base_offset

# --- UPDATED: Dealing Damage to the Boss ---
# --- UPDATED: Hitbox Signal Receiver ---
func _on_hitbox_hit(node: Node) -> void:
	# We ONLY handle Parrying here now.
	# HitBox.gd is smart enough to handle all the damage dealing!
	if is_parrying and node.has_method("queue_free") and "Fireball" in node.name:
		successful_parry()
		node.queue_free()
		return

# --- Audio Support ---
## Called every time AnimatedSprite2D advances a frame.
## Emits EventBus.footstep on the first frame and the mid-cycle frame of any
## "run_*" animation so AudioManager can play a footstep sound in sync.
func _on_sprite_frame_changed() -> void:
	# Only care about run animations
	if not sprite.animation.begins_with("run"):
		return
	# Suppress footsteps during combat states
	if is_attacking or is_dashing or is_blocking:
		return

	var frame_count: int = 2
	if sprite.sprite_frames and sprite.sprite_frames.has_animation(sprite.animation):
		frame_count = sprite.sprite_frames.get_frame_count(sprite.animation)

	# Fire on frame 0 (left foot) and the mid-cycle frame (right foot)
	var mid_frame: int = max(1, frame_count / 2)
	if sprite.frame == 0 or sprite.frame == mid_frame:
		EventBus.footstep.emit()
