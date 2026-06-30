extends TextureRect

@export var max_value: float = 8.0
@export var step: float = 1.0

# Toggle this in the inspector to test the animation automatically!
@export var test: bool = false

# Using a "setter" so that every time 'value' changes, it updates the visual automatically
@export var value: float = 0.0:
	set(new_value):
		value = clamp(new_value, 0.0, max_value)
		update_frame()

# The width of a single frame from your sprite sheet
const FRAME_WIDTH: int = 256

# Timer strictly used for testing
var test_timer: float = 0.0

func _ready() -> void:
	value = 0
	
	if test:
		# If testing, allow _process to run and ignore the EventBus
		pass 
	else:
		# If NOT testing, turn off _process to save performance, and connect to the real game logic
		set_process(false) 
		EventBus.player_mana_changed.connect(_on_player_mana_changed)

func _process(delta: float) -> void:
	# Because of set_process(false) in _ready, this function will 
	# completely stop running during actual gameplay if test == false!
	test_timer += delta
	if test_timer >= 1.0:
		test_timer -= 1.0
		
		if value < max_value:
			value += step
		else:
			value = 0

func _on_player_mana_changed(current_mana: int) -> void:
	value = current_mana

func update_frame() -> void:
	var target_frame: int = int(ceil(value / 2.0))
	
	# Grab our AtlasTexture
	if texture is AtlasTexture:
		var atlas: AtlasTexture = texture as AtlasTexture
		
		# Create a new region rectangle based on the current one
		var new_region: Rect2 = atlas.region
		
		# Shift the X position of our "window" looking at the sprite sheet
		new_region.position.x = target_frame * FRAME_WIDTH
		
		# Apply the newly positioned region back to the texture
		atlas.region = new_region
