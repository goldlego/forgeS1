extends Node2D

@export var Scale : float = 1.0
@export var is_tail: bool = false
@onready var tail: Sprite2D = $Tail
@onready var body_segment: Sprite2D = $BodySegment

func _ready() -> void:
	self.scale = Vector2(Scale,Scale)
	if is_tail:
		tail.show()
		body_segment.hide()
	else:
		tail.hide()
		body_segment.show()
