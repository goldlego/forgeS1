extends Node2D

@export var Scale : float = 1.0

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	self.scale = Vector2(Scale,Scale)
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
