class_name QTENode
extends Control

signal qte_completed # <-- ADDED SIGNAL

# Define the three QTE states
enum QTEState { PRESS_B, PRESS_LB, MASH_X }

# Exporting allows you to choose the state in the Inspector for each instance
@export var current_state: QTEState = QTEState.MASH_X

@onready var anim_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var progress_bar = $QTE_ProgressBar

# Timer variable to track the half-second decrements
var time_passed: float = 0.0

func _ready() -> void:
	# Setup the node based on its current state
	match current_state:
		QTEState.PRESS_B:
			anim_sprite.play("press_b")
			progress_bar.hide()
		QTEState.PRESS_LB:
			anim_sprite.play("press_lb")
			progress_bar.hide()
		QTEState.MASH_X:
			anim_sprite.play("mash_x")
			progress_bar.show()
			progress_bar.value = 0 # Reset progress bar at the start of a mash event


func _process(delta: float) -> void:
	# Only handle the timer and decrement if we are in the mashing state
	if current_state == QTEState.MASH_X:
		# Calculate unscaled delta so the drain rate ignores the 0.1 time_scale
		var unscaled_delta = delta
		if Engine.time_scale > 0.0:
			unscaled_delta = delta / Engine.time_scale
			
		time_passed += unscaled_delta
		
		# Every 0.5 seconds, decrement the progress bar by 1
		if time_passed >= 0.5:
			progress_bar.value -= 1
			time_passed = 0.0


func _input(event: InputEvent) -> void:
	match current_state:
		QTEState.PRESS_B:
			if event.is_action_pressed("dash"): 
				qte_completed.emit() # Signal the boss
				queue_free()
				
		QTEState.PRESS_LB:
			if event.is_action_pressed("modifier_lb"): 
				qte_completed.emit() # Signal the boss
				queue_free()
				
		QTEState.MASH_X:
			if event.is_action_pressed("attack_sword"): 
				progress_bar.value += 1
				
				# Check if we've reached or exceeded the max value
				if progress_bar.value >= progress_bar.max_value:
					qte_completed.emit() # Signal the boss
					queue_free()
