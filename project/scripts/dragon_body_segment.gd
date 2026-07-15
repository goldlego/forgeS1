extends StaticBody2D

@export var Scale : float = 1.0
@export var is_tail: bool = false
@onready var tail: Sprite2D = $Tail
@onready var body_segment: Sprite2D = $BodySegment

var boss_ref: Node2D = null 

func _ready() -> void:
	# Keep the physical wall on the Boss layer so the player bumps into it
	set_collision_layer_value(1, false)
	set_collision_layer_value(4, true)
	
	self.scale = Vector2(Scale,Scale)
	if is_tail:
		tail.show()
		body_segment.hide()
	else:
		tail.hide()
		body_segment.show()

# When the sword hits the new HurtBox (Area2D), the Player's HitBox.gd script 
# automatically checks area.get_parent().take_damage() and triggers this!
func take_damage(amount: int, source: Node = null) -> void:
	if boss_ref and boss_ref.has_method("take_damage"):
		boss_ref.take_damage(amount, source)
