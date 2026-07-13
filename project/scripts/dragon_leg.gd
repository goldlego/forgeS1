extends Sprite2D

@onready var dragon_leg: Node2D = $DragonLeg

func _ready() -> void:
	# Just handle the visual flipping at spawn. 
	# The Boss controller now handles the procedural stepping natively in global space!
	dragon_leg.flip_h = flip_h 
	dragon_leg.scale.y *= -1 if flip_v else 1
