extends Area2D

signal defense_resolved(success:bool , type_tested: String)

@export var fireball_speed = 400.0 #speed of fireball
var velocity_direction : Vector2 = Vector2.ZERO
var is_moving: bool = false
var expected_defense_type: String = ""

#manager handles feeding data to fireball( Tutorial.gd script calls it )
func launch(dir: Vector2, defense_type: String) ->void:
	velocity_direction = dir
	expected_defense_type = defense_type
	is_moving = true
	
func _process(delta: float) -> void:
	if is_moving:
		global_position += velocity_direction*fireball_speed*delta

#to send a  signal if fireball hits player
func _on_body_entered(body: Node2D) ->void:
	if body.is_in_group("Player"):
		var check_passed = false
		
		match expected_defense_type:
			"dodge":
				if "is_rolling" in body and body.is_rolling:
					check_passed = true
			"block":
				if "is_blocking" in body and body.is_blocking:
					check_passed = true
			"parry":
				if "is_parrying" in body and body.is_parrying:
					check_passed = true
			#send results to tracking loop
		defense_resolved.emit(check_passed, expected_defense_type)
		queue_free()

#connecting screen exit signal 
func _on_visible_on_screen_notifier_2d_screen_exited() -> void:
	#if testing for dodge and it leaves  the screen entirely without triggering body_entered signal
	if expected_defense_type == "dodge":
		defense_resolved.emit(true, "dodge")
	else:
		#if they suck and just fail the block/parry
		defense_resolved.emit(false,expected_defense_type)
	queue_free()
	
