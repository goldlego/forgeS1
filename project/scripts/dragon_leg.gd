extends Sprite2D

@onready var dragon_leg: Node2D = $DragonLeg
var initial_position : Vector2 = Vector2.ZERO


func _ready() -> void:
	dragon_leg.flip_h = flip_h 
	dragon_leg.scale.y *= -1 if flip_v else 1
	initial_position = dragon_leg.position
	
