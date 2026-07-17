extends StaticBody2D

signal hit_by_attack
signal hit_by_spell

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D

var is_dead: bool = false


func _ready() -> void:
	animated_sprite.play("idle")
	set_collision_layer_value(1, false)
	set_collision_layer_value(4, true)

func reset_dummy() -> void:
	is_dead = false
	process_mode = PROCESS_MODE_INHERIT 
	if has_node("HurtBox"):
		$HurtBox.set_deferred("monitorable",true)
	animated_sprite.play("idle")

func die() ->void:
	if is_dead:return
	is_dead = true
	
	#turn off hurtbox so player cant hit dead dummy
	


func take_damage(amount: int, source : Node = null) ->void :
	#if dummy is dead, ignore hits
	if process_mode == PROCESS_MODE_DISABLED:
		return
	#Determine the type of attack based on source
	var type = "melee"
	if source and source is Fireball:
		type = "spell"
	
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
