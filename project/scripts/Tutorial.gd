extends Node2D

enum TutorialState {MOVEMENT, ATTACK, FIREBALL, DODGE, BLOCK , PARRY, COMPLETE}
var tutorial_current_state = TutorialState

#UI (button prompts)
@onready var prompt_label: RichTextLabel = $UIManager/PromptLabel
@onready var shoot_point: Node2D = $shoot_point

### step 1. make a function in the script
func spawn_fireball(speed : float, damage : int, color : Color) -> void:
	### 1. Instantiate the class directly (no fireball scene required)
	var Tfireball = fireball.new()
	
	### 2. Set Spawn Position
	Tfireball.global_position = shoot_point.global_position if shoot_point else global_position
		
	### 3. Set Direction (Aiming at mouse in this example)
	Tfireball.direction = global_position.direction_to(get_global_mouse_position())
	
	### 4. Assign Shooter (Prevents instant self-destruction)
	Tfireball.shooter = self
	
	### --- OPTIONAL: Tweak stats via code ---
	### Since you aren't using an Inspector scene, you can override any of 
	### the fireball's @export variables right here before adding it to the tree:
	Tfireball.speed = speed
	Tfireball.damage = damage
	Tfireball.spell_color = color
	
	### 5. Spawn it into the world
	get_tree().current_scene.add_child(Tfireball)

#paths to each button sprite
const img_joystick = "[img=16x16]res://assets/kenney_input-prompts-pixel/Tiles/left joystick.png[/img]"
const img_attack = "[img=16x16]res://assets/kenney_input-prompts-pixel/Tiles/tile_0006.png[/img]"
const img_spell = "[img=16x16]res://assets/kenney_input-prompts-pixel/Tiles/tile_0007.png[/img]"
const img_dodge = "[img=16x16]res://assets/kenney_input-prompts-pixel/Tiles/tile_0005.png[/img]"
const img_block = "[img=16x16]res://assets/kenney_input-prompts-pixel/Tiles/tile_0553.png[/img]"
const img_parry = "[img=16x16]res://assets/kenney_input-prompts-pixel/Tiles/tile_0553.png[/img]"

#Scene references
@export var tutorial_fireball_scene : PackedScene
#Spawn positions (for the nodes just place them anywhere in the map,
@onready var dummy_spawn_1 = $DummySpawns/DummySpawn1
@onready var dummy_spawn_2 = $DummySpawns/DummySpawn2
@onready var fireball_spawns = $FireballSpawns.get_children() #all marker2d nodes under 1 parent nide


#state variables
var moved_up : bool = false
var moved_down : bool = false
var moved_left : bool = false
var moved_right : bool = false

@export var attack_count: int = 0
@export var fireball_count : int = 0

var current_dummy : Node2D = null

func _ready():
	$"UIManager/UI_Root/BossBar".hide()
	$Dummy.hide()
	#$Dummy.process_mode = PROCESS_MODE_DISABLED
	set_state(TutorialState.MOVEMENT)
	
func _process(_delta):
	handle_current_state_input()

func set_state(new_state: TutorialState) -> void:
	tutorial_current_state = new_state
	
	prompt_label.clear() # to clear text box before writing new prompt
	
	match tutorial_current_state:
		TutorialState.MOVEMENT:
			prompt_label.text = "Move around "+ img_joystick
		TutorialState.ATTACK:
			prompt_label.text = "Press  " + img_attack + " to attack"
			spawn_dummy(dummy_spawn_1.global_position)
		TutorialState.FIREBALL:
			prompt_label.text = "Press  " + img_spell + " to cast spell"
			spawn_dummy(dummy_spawn_2.global_position)
		TutorialState.DODGE:
			prompt_label.text = "Press  " + img_dodge + "to dodge"
			spawn_fireball_sequence("dodge")
		TutorialState.BLOCK:
			prompt_label.text = "Hold  " + img_block + " to block"
			spawn_fireball_sequence("block")
		TutorialState.PARRY:
			prompt_label.text = "Press  " + img_parry + " as soon as the attack lands to parry it"
			spawn_fireball_sequence("parry")
		TutorialState.COMPLETE:
			prompt_label.text = "[center]Tutorial Complete![/center]"
			await get_tree().create_timer(3).timeout
			get_tree().change_scene_to_file("res://scenes/Main.tscn")

func handle_current_state_input() ->void:
	if tutorial_current_state == TutorialState.MOVEMENT:
		if Input.get_action_strength("move_up")>0.1: moved_up = true
		if Input.get_action_strength("move_down")>0.1: moved_down = true
		if Input.get_action_strength("move_left")>0.1: moved_left = true
		if Input.get_action_strength("move_right")>0.1: moved_right = true
		
		if moved_up and moved_down and moved_left and moved_right:
			set_state(TutorialState.ATTACK)
			
#instantiates dummy scene and binds its cacllback signals
func spawn_dummy(pos: Vector2) -> void:
	$Dummy.global_position = pos
	$Dummy/AnimatedSprite2D.play("idle")
	$Dummy.show()
	$Dummy.process_mode = PROCESS_MODE_INHERIT
	if $Dummy.hit_by_attack.is_connected(_on_dummy_hit_by_attack):
		$Dummy.hit_by_attack.disconnect(_on_dummy_hit_by_attack)
	if $Dummy.hit_by_spell.is_connected(_on_dummy_hit_by_spell):
		$Dummy.hit_by_spell.disconnect(_on_dummy_hit_by_spell)
	
	$Dummy.hit_by_attack.connect(_on_dummy_hit_by_attack)
	$Dummy.hit_by_spell.connect(_on_dummy_hit_by_spell)
	#old stuff
	#if current_dummy != null:
		#current_dummy.queue_free()
	#current_dummy = dummy_scene.instantiate()
	#current_dummy.global_position = pos
	#add_child(current_dummy)
	#
	##connecting standard signals from dummy script
	#
	#current_dummy.hit_by_attack.connect(_on_dummy_hit_by_attack)
	#current_dummy.hit_by_spell.connect(_on_dummy_hit_by_spell)

func _on_dummy_hit_by_attack() -> void:
	if tutorial_current_state == TutorialState.ATTACK:
		$Dummy/AnimatedSprite2D.play("hit")
		attack_count += 1
		if attack_count >= 3:
			##$Dummy.process_mode = PROCESS_MODE_DISABLED #so that the dummy doesnt get hit while dying
			$Dummy/AnimatedSprite2D.play("death")
			await $Dummy/AnimatedSprite2D.animation_finished
			$Dummy.hide()
			#$Dummy.process_mode = PROCESS_MODE_DISABLED
			set_state(TutorialState.FIREBALL)

func _on_dummy_hit_by_spell() -> void:
	if tutorial_current_state == TutorialState.FIREBALL:
		$Dummy/AnimatedSprite2D.play("hit")
		fireball_count += 1
		if fireball_count >=1 : #number of fireballs to progreess
			##$Dummy.process_mode = PROCESS_MODE_DISABLED #so that the dummy doesnt get hit while dying
			$Dummy/AnimatedSprite2D.play("death")
			await $Dummy/AnimatedSprite2D.animation_finished
			$Dummy.hide()
			#$Dummy.process_mode = PROCESS_MODE_DISABLED
			set_state(TutorialState.DODGE)

func spawn_fireball_sequence(defense_type: String) -> void:
	print("[", Time.get_ticks_msec(), "ms]breakpoint A Sequence started for phase: ", defense_type)
	#delay so the player can read the prompt
	await get_tree().create_timer(2).timeout
	print("[", Time.get_ticks_msec(), "ms]breakpoint B, 2 second timer finished ")
	if fireball_spawns.is_empty():
		print("[", Time.get_ticks_msec(), "ms]Error: no child nodes under FireballSpawns")
		return
	
	var random_spawn = fireball_spawns.pick_random() #picks random position from list
	print("[", Time.get_ticks_msec(), "ms]breakpoint C, Spawn Point selected : ", random_spawn.name)
	var fireball = tutorial_fireball_scene.instantiate()
	print("[", Time.get_ticks_msec(), "ms]breakpoint D, fireball instantiated in memory")
	
	fireball.collision_layer = 0 #nothing should be able to hit fireball
	fireball.collision_mask = 0
	fireball.set_collision_mask_value(2,true) #look only for layer 2
	
	add_child(fireball)
	print("[", Time.get_ticks_msec(), "ms]VISUAL CHECK -> Visible: ", fireball.visible, " | Scale: ", fireball.scale, " | Modulate Alpha: ", fireball.modulate.a)
	fireball.global_position = random_spawn.global_position
	#z index 4096 so it renders above everything else
	fireball.z_index = 4096
	print("[", Time.get_ticks_msec(), "ms]breakpoint E, fireball added to scene tree at position: ", fireball.global_position)
	
	#find player node in the scene dynamically
	var player_node = get_tree().get_first_node_in_group("player")
	print("[", Time.get_ticks_msec(), "ms]breakpoint F, looking for player, found? ", player_node !=null)
	var target_pos = global_position
	
	if player_node:
		target_pos = player_node.global_position
	else:
		push_warning("Player node not found")
	
	#direct towards player
	#var direction = (target_pos - random_spawn.global_position).normalized()
	#connect to handle success or failure
	fireball.defense_resolved.connect(_on_defense_resolved)
	print("[", Time.get_ticks_msec(), "ms]breakpoint G, signal connected successfully")
	
	
	fireball.launch(random_spawn.global_position,player_node,defense_type)
	print("[", Time.get_ticks_msec(), "ms]breakpoint H, launched successfully")
	
#evak rytubg fir defensive checks

func _on_defense_resolved(success: bool, type_tested: String) -> void:
	if success:
		match tutorial_current_state:
			TutorialState.DODGE:
				set_state(TutorialState.BLOCK)
			TutorialState.BLOCK:
				set_state(TutorialState.PARRY)
			TutorialState.PARRY:
				set_state(TutorialState.COMPLETE)
	
	else:
		spawn_fireball_sequence(type_tested)
