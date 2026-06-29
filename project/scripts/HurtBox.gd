extends Area2D
class_name Hurtbox # This makes it recognizable across your whole project!

# Custom signal for the parent node to listen to
signal took_damage(amount: int)

# The Hitbox will call this function when they collide
func take_damage(amount: int) -> void:
	took_damage.emit(amount)
