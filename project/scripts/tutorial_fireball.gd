extends Area2D
class_name TutorialFireball

signal defense_resolved(success:bool , type_tested: String)

@export var speed = 400.0 #speed of fireball
@export var damage: int = 1
@export var fireball_despawn : float = 3.0

var direction : Vector2 = Vector2.ZERO
var expected_defense_type: String = "" # dodge, block,parry
var target_player: CharacterBody2D = null
var defense_checked: bool = false
var has_exploded: bool = false

#manager handles feeding data to fireball( Tutorial.gd script calls it )
func _ready() ->void:
	#connect collision signals
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)
	
#if player dodges fireball and it flies off, then count it as a successful dodge
#count it as successful dodge after 3 seconds
	get_tree().create_timer(fireball_despawn).timeout.connect(_on_lifetime_timeout)

func launch(start_pos: Vector2, target: CharacterBody2D, defense_type: String) -> void:
	global_position = start_pos
	target_player = target
	expected_defense_type = defense_type
	
	if target_player:
		direction = (target_player.global_position - global_position).normalized()
	else:
		direction = Vector2.LEFT #default fallback direction

func _physics_process(delta:float)->void:
	if has_exploded:
		return
	if direction!= Vector2.ZERO:
		global_position += direction*speed*delta
		rotation = direction.angle()
	
func _on_body_entered(body: Node2D) -> void:
	print("Tutorial Fireball Crashed into : ", body.name) #check to see where its crashing
	_process_collision(body)

func _on_area_entered(area : Node2D) -> void:
	_process_collision(area)

func _process_collision(node: Node2D) -> void:
	
	print("Tutorial Fireball Crashed into : ", node.name) #check to see where its crashing
	if has_exploded:
		return
	
	#if it hits the player, check if they blocked/parried
	if node.is_in_group("player") or node.name.to_lower() == "player":
		_check_defense_success(node)
		_explode()
	#if it hits something solid (wall) then treat it as a miss
	elif node.is_in_group("environment") or node.name.to_lower().contains("wall"):
		_handle_miss_or_dodge()
		_explode()

func _check_defense_success(player_node: Node) ->void:
	if defense_checked:
		return
	defense_checked = true
	
	#access state variables from player script
	var is_blocking = player_node.get("is_blocking") == true
	var is_parrying = player_node.get("is_parrying") == true
	
	var success = false
	
	if expected_defense_type == "dodge":
		#if fireball hits the player, they fail to dodge
		success = false
		if player_node.has_method("take_damage"):
			player_node.take_damage(damage)
	
	elif expected_defense_type == "block":
		success = is_blocking and not is_parrying
		if not success and player_node.has_method("take_damage"):
			player_node.take_damage(damage)
	
	elif expected_defense_type == "parry":
		success = is_parrying
		if not success and player_node.has_method("take_damage"):
			player_node.take_damage(damage)
	
	defense_resolved.emit(success, expected_defense_type)
	
func _handle_miss_or_dodge() -> void:
	if defense_checked:
		return
	defense_checked = true
	
	#if fireball hits wall/obstacle, and player is expected to dodge, they succeed
	if expected_defense_type == "dodge":
		defense_resolved.emit(true, "dodge")
	else:
		#if they let a block/parry fireball hit the wall, they fail
		defense_resolved.emit(false,expected_defense_type)

func _on_lifetime_timeout() -> void:
	if not defense_checked and not has_exploded:
		_handle_miss_or_dodge()
		_explode()

func _explode() -> void:
	if has_exploded:
		return
	has_exploded = true
	direction = Vector2.ZERO
	
	#put particle effects here later idk if we have it rn
	queue_free()
	
>>>>>>> messing-with-player-fortutorial-15-july
