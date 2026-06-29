extends CharacterBody2D
class_name Boss

# ==========================================
# THE STATE MACHINE
# ==========================================
enum State { ORBIT, CHARGE, CINEMATIC }
var current_state: State = State.ORBIT

# --- Stats ---
@export var max_health: int = 100
var current_health: int

@export var orbit_speed: float = 150.0
@export var charge_speed: float = 400.0
@export var orbit_radius: float = 250.0

# --- Tracking ---
var orbit_angle: float = 0.0
var player: Node2D = null
var shoot_timer: float = 2.5

func _ready() -> void:
	current_health = max_health
	
	# Plug-and-play trick: Find the player without needing strict node paths
	player = get_tree().get_first_node_in_group("player")
	
	# Announce the fight has started
	EventBus.boss_phase_changed.emit(1)

func _physics_process(delta: float) -> void:
	if not player:
		return # Do nothing if the player isn't in the scene yet

	# The Brain of the Boss
	match current_state:
		State.ORBIT:
			handle_orbit_state(delta)
		State.CHARGE:
			handle_charge_state(delta)
		State.CINEMATIC:
			handle_cinematic_state(delta)

	move_and_slide()

# ==========================================
# PHASE 1: ORBIT & SHOOT
# ==========================================
func handle_orbit_state(delta: float) -> void:
	# 1. Calculate orbiting movement using trigonometry
	orbit_angle += (orbit_speed * 0.01) * delta
	var target_pos = player.global_position + Vector2(cos(orbit_angle), sin(orbit_angle)) * orbit_radius
	
	# Move towards that point on the circle
	velocity = global_position.direction_to(target_pos) * orbit_speed
	
	# 2. Handle Shooting
	shoot_timer -= delta
	if shoot_timer <= 0:
		shoot_crystal()
		shoot_timer = 2.5 # Reset cooldown

func shoot_crystal() -> void:
	print("Boss fires a crystal projectile!")
	# TODO: Instantiate your Crystal Projectile scene here, point it at the player

# ==========================================
# PHASE 2: MELEE CHARGE
# ==========================================
func handle_charge_state(_delta: float) -> void:
	# Simple, aggressive homing missile logic
	velocity = global_position.direction_to(player.global_position) * charge_speed

# ==========================================
# PHASE 3: QTE FINISHER SETUP
# ==========================================
func handle_cinematic_state(_delta: float) -> void:
	velocity = Vector2.ZERO # Stop dead in its tracks

# ==========================================
# DAMAGE & TRANSITIONS (Plugged into Hurtbox)
# ==========================================
func _on_hurtbox_took_damage(amount: int) -> void:
	current_health -= amount
	EventBus.boss_took_damage.emit(current_health) # Updates the UI Bar!
	
	# Phase 2 Trigger (Half Health)
	if current_health <= (max_health / 2) and current_state == State.ORBIT:
		transition_to_phase_2()
		
	# Phase 3 Trigger (Zero Health)
	elif current_health <= 0 and current_state != State.CINEMATIC:
		transition_to_phase_3()

func transition_to_phase_2() -> void:
	current_state = State.CHARGE
	EventBus.boss_phase_changed.emit(2)
	EventBus.armor_shattered.emit()
	print("PHASE 2: ARMOR SHATTERED! CHARGING!")

func transition_to_phase_3() -> void:
	current_state = State.CINEMATIC
	EventBus.boss_phase_changed.emit(3)
	print("PHASE 3: DRAGON DOWN! READY FOR FINISHER!")
