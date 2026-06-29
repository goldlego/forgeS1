extends Area2D
class_name Hitbox

@export var damage: int = 1

func _ready() -> void:
	# Godot's built-in signal that fires when another Area2D touches this one
	area_entered.connect(_on_area_entered)

func _on_area_entered(area: Area2D) -> void:
	# Check if the thing we hit is actually a Hurtbox
	if area is Hurtbox:
		area.take_damage(damage)
