extends Node2D

# Grouping settings into a neat array of dictionaries or an array of exports
@export_category("Cover Settings")
@export var cover_delays: Array[float] = [0.0, 0.5, 1.0]
@export var cover_durations: Array[float] = [1.5, 2.0, 1.0]

@export_category("Audio")
@export var music_delay: float = 0.5

@onready var audio_stream_player_2d: AudioStreamPlayer2D = $AudioStreamPlayer2D
@onready var play_button: Button = $PlayButton # Cached for safety
@onready var quit_button: Button = $QuitButton # Added quit button reference

# Automatically fetch covers from a specific parent node or by group
@onready var covers: Array[Node] = [$StartCover, $StartCover2, $StartCover3]

func _ready() -> void:
	fade_covers(0.0) # Fade OUT to alpha 0
	play_delayed_music()
	
	# Connect the buttons explicitly via code
	if play_button:
		play_button.pressed.connect(_on_play_pressed)
	if quit_button:
		quit_button.pressed.connect(_on_quit_pressed)

func play_delayed_music() -> void:
	await get_tree().create_timer(music_delay).timeout
	if is_instance_valid(audio_stream_player_2d):
		audio_stream_player_2d.play()

# Unified function handles BOTH fading in and fading out
func fade_covers(target_alpha: float) -> Tween:
	var tween: Tween = create_tween().set_parallel(true)
	
	for i in range(covers.size()):
		var cover = covers[i] as ColorRect
		if not cover: continue
		
		# Pull values from our arrays, falling back to defaults if the index doesn't exist
		var delay: float = cover_delays[i] if i < cover_delays.size() else 0.0
		var duration: float = cover_durations[i] if i < cover_durations.size() else 1.0
		
		# If fading out, ensure they start fully visible
		if target_alpha == 0.0:
			cover.modulate.a = 1.0
			
		tween.tween_property(cover, "modulate:a", target_alpha, duration)\
			.set_delay(delay)\
			.set_trans(Tween.TRANS_LINEAR)\
			.set_ease(Tween.EASE_IN_OUT)
			
	return tween

func _on_play_pressed() -> void:
	if play_button:
		play_button.disabled = true
	
	# Run the unified function targeting alpha 1.0 (Fade IN)
	var rewind_tween = fade_covers(1.0)
	
	await rewind_tween.finished
	get_tree().change_scene_to_file("res://scenes/Maps/Tutorial Scene.tscn")

func _on_quit_pressed() -> void:
	get_tree().quit()
