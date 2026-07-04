extends CharacterBody2D
class_name Boss

#anything related to segments
@export var segment_scene : PackedScene
@export var spawn_delay : float = 0.15
@export var head_speed: float = 300.0
@export var max_segments : int = 10
@export var segment_scales : Array = [10.0,10.0,10.0,10.0,10.0,10.0,10.0,10.0,10.0,10.0]
#this for spacing between each segment
@export var max_angle : float = PI/6
@export var space: float = 50.0
@export var rotation_speed: float = 10.0
var segments : Array[Node2D] = []

# THE STATE MACHINE
enum State { ORBIT, CHARGE, CINEMATIC }
var current_state: State = State.ORBIT

# --- Stats ---
@export var max_health: int = 1000
var current_health: int

#old code comment here
#@export var orbit_speed: float = 150.0
#@export var charge_speed: float = 400.0
#@export var orbit_radius: float = 250.0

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
	
	segments.append(self) #adds the host node(head in this case to be 
	
	await spawn_body_gradually()
	segments[max_segments-1].is_tail = true

func _physics_process(delta: float) -> void:
	#old code comment here
	#if not player:
		#return # Do nothing if the player isn't in the scene yet
#
	## The Brain of the Boss
	#match current_state:
		#State.ORBIT:
			#handle_orbit_state(delta)
		#State.CHARGE:
			#handle_charge_state(delta)
		#State.CINEMATIC:
			#handle_cinematic_state(delta)
	
	#moving head with input
	var input_dir=Input.get_vector("ui_left","ui_right","ui_up","ui_down")
	velocity = input_dir * head_speed
	move_and_slide()
	#update head angle
	if input_dir.length()>0:
		var target_angle = input_dir.angle() - PI/2
		global_rotation = lerp_angle(global_rotation,target_angle,rotation_speed*delta)
	#for the rest of the segments
	var rel_follower_position : Vector2
	for i in range(1,segments.size()):
		var leader = segments[i-1]
		var current = segments[i]
		#var follower = segments[i+1]
		#vector from leader to current
		var to_leader = leader.global_position - current.global_position
		var distance = to_leader.length()
		
		if i<segments.size()-1:
			var follower = segments[i+1]
			var a : Vector3 = (Vector3(follower.position.x,follower.position.y,0) - Vector3(current.position.x,current.position.y,0)).normalized()
			var b : Vector3 = (Vector3(leader.position.x,leader.position.y,0) - Vector3(current.position.x,current.position.y,0)).normalized()
			var c : Vector3 = b.cross(a)
			var theta : float = 0
			
			if c.z < 0:
				theta = -asin(c.length())
			else:
				theta = asin(c.length())
			
			 
			if distance > 0:
				#set rotation of scene node
				var target_segment_angle = to_leader.angle()-PI/2
				current.global_rotation = target_segment_angle
				
				var comp_angle : float = theta*(abs(theta) - max_angle)/abs(theta)
				#follower.global_position = follower.global_position + ((follower.global_position - current.global_position).rotated(comp_angle))

				
				#position scene node behind leader
				var direction = to_leader.normalized()
				current.global_position = (leader.global_position - direction*space) + rel_follower_position
				#print(rel_follower_position)
				rel_follower_position = follower.global_position + ((follower.global_position - current.global_position).rotated(comp_angle))
				print(rel_follower_position)
		else:
			if distance > 0:
				#set rotation of scene node
				var target_segment_angle = to_leader.angle()-PI/2
				
				current.global_rotation = target_segment_angle
				
					
				#position scene node behind leader
				var direction = to_leader.normalized()
				current.global_position = leader.global_position - direction*space

#
func spawn_body_gradually() ->void:
	if not segment_scene:
		push_error("attach the the dragon_body_segment.tscn file into segment scene")
		return
	for i in range(1,max_segments):
		#pause execution for sometime (0.15s here)
		await get_tree().create_timer(spawn_delay).timeout
		
		var new_segment = segment_scene.instantiate() as Node2D
		new_segment.z_index = -i
		
		
		
		#spawn new segment where current tail end of the snake is 
		var current_tail = segments[segments.size()-1]
		new_segment.global_position = current_tail.global_position
		
		#if i == max_segments:
			#new_segment.is_tail = true
			
		
		#deploy it into the world
		get_parent().call_deferred("add_child",new_segment)
		segments.append(new_segment)
#
	#move_and_slide()
#old code comment here
# PHASE 1: ORBIT & SHOOT
#func handle_orbit_state(delta: float) -> void:
	## 1. Calculate orbiting movement using trigonometry
	#orbit_angle += (orbit_speed * 0.01) * delta
	#var target_pos = player.global_position + Vector2(cos(orbit_angle), sin(orbit_angle)) * orbit_radius
	#
	## Move towards that point on the circle
	#velocity = global_position.direction_to(target_pos) * orbit_speed
	#
	## 2. Handle Shooting
	#shoot_timer -= delta
	#if shoot_timer <= 0:
		#shoot_crystal()
		#shoot_timer = 2.5 # Reset cooldown
#
#func shoot_crystal() -> void:
	#print("Boss fires a crystal projectile!")
	## TODO: Instantiate your Crystal Projectile scene here, point it at the player
#
## PHASE 2: MELEE CHARGE
#func handle_charge_state(_delta: float) -> void:
	## Simple, aggressive homing missile logic
	#velocity = global_position.direction_to(player.global_position) * charge_speed
#
## PHASE 3: QTE FINISHER SETUP
#func handle_cinematic_state(_delta: float) -> void:
	#velocity = Vector2.ZERO # Stop dead in its tracks
#
## DAMAGE & TRANSITIONS (Plugged into Hurtbox)
#func _on_hurtbox_took_damage(amount: int) -> void:
	#current_health -= amount
	#EventBus.boss_took_damage.emit(current_health) # Updates the UI Bar!
	#
	## Phase 2 Trigger (Half Health)
	#if current_health <= (max_health / 2) and current_state == State.ORBIT:
		#transition_to_phase_2()
		#
	## Phase 3 Trigger (Zero Health)
	#elif current_health <= 0 and current_state != State.CINEMATIC:
		#transition_to_phase_3()
#
#func transition_to_phase_2() -> void:
	#current_state = State.CHARGE
	#EventBus.boss_phase_changed.emit(2)
	#EventBus.armor_shattered.emit()
	#print("PHASE 2: ARMOR SHATTERED! CHARGING!")
#
#func transition_to_phase_3() -> void:
	#current_state = State.CINEMATIC
	#EventBus.boss_phase_changed.emit(3)
	#print("PHASE 3: DRAGON DOWN! READY FOR FINISHER!")
