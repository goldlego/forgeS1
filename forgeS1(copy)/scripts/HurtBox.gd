extends Area2D
class_name Hurtbox # This makes it recognizable across your whole project!

# Custom signal widened to include the source of the damage
signal took_damage(amount: int, source: Node)

# The Hitbox will call this function when they collide
func take_damage(amount: int, source: Node = null) -> void:
	took_damage.emit(amount, source)
