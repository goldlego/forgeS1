extends CanvasLayer

# UI MANAGER
# Listens to the EventBus and updates the screen.

# --- Node References ---
@onready var corner_glass = $UI_Root/CornerGlass
@onready var mana_circle = $UI_Root/ManaCircle
@onready var boss_bar = $UI_Root/BossBar

# --- Plug-and-Play Textures ---
@export var tex_glass_intact: Texture2D
@export var tex_glass_minor: Texture2D
@export var tex_glass_major: Texture2D
@export var tex_glass_critical: Texture2D

func _ready() -> void:
	# 1. Tune into the EventBus radio station
	EventBus.player_health_changed.connect(_on_player_health_changed)
	EventBus.player_mana_changed.connect(_on_player_mana_changed)
	EventBus.boss_took_damage.connect(_on_boss_took_damage)
	
	# 2. Set initial UI states
	mana_circle.max_value = 8
	mana_circle.value = 8
	
	if tex_glass_intact:
		corner_glass.texture = tex_glass_intact

# SIGNAL HANDLERS

func _on_player_health_changed(damage_stage: int) -> void:
	match damage_stage:
		0:
			corner_glass.texture = tex_glass_intact
		1:
			corner_glass.texture = tex_glass_minor
		2:
			corner_glass.texture = tex_glass_major
		3:
			corner_glass.texture = tex_glass_critical

func _on_player_mana_changed(current_mana: int) -> void:
	mana_circle.value = current_mana

func _on_boss_took_damage(new_health: int) -> void:
	var tween = get_tree().create_tween()
	tween.tween_property(boss_bar, "value", new_health, 0.2).set_trans(Tween.TRANS_SINE)
