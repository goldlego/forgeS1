extends StaticBody2D

signal hit_by_attack
signal hit_by_spell

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D

func _ready() -> void:
	animated_sprite.play("idle")

func reset_dummy() -> void:
	animated_sprite.play("idle")


func take_damage(type:String) ->void :
	#if dummy is dead, ignore hits
	if process_mode == PROCESS_MODE_DISABLED:
		return
	match type:
		"melee":
			hit_by_attack.emit()
			animated_sprite.play("hit")
			await animated_sprite.animation_finished
			if process_mode != PROCESS_MODE_DISABLED:
				animated_sprite.play("idle")
		"spell":
			hit_by_spell.emit()
			animated_sprite.play("hit")
			await animated_sprite.animation_finished
			if process_mode != PROCESS_MODE_DISABLED:
				animated_sprite.play("idle")
