extends TextureRect

# 4 total frames means our max damage stage is 3 (0, 1, 2, 3)
@export var max_damage_stage: int = 3

# Toggle this in the inspector to test the animation automatically at 1 FPS
@export var test: bool = false

# Using a "setter" so that every time 'damage_stage' changes, it updates the visual automatically
@export var damage_stage: int = 0:
	set(new_value):
		damage_stage = clampi(new_value, 0, max_damage_stage)
		update_frame()

# The width of a single glass frame from your sprite sheet. 
# Set to 512 to match your 512x512 AtlasTexture setup!
const FRAME_WIDTH: int = 512 

# Timer strictly used for testing
var test_timer: float = 0.0

func _ready() -> void:
	# Start unbroken
	damage_stage = 0
	
	if test:
		# If testing, allow _process to run and ignore the EventBus
		pass 
	else:
		# If NOT testing, turn off _process to save performance, and connect to the real game logic
		set_process(false) 
		EventBus.player_health_changed.connect(_on_player_health_changed)

func _process(delta: float) -> void:
	# Because of set_process(false) in _ready, this function will 
	# completely stop running during actual gameplay if test == false!
	test_timer += delta
	if test_timer >= 1.0:
		test_timer -= 1.0
		
		# Step forward by 1 frame at a time
		if damage_stage < max_damage_stage:
			damage_stage += 1
		else:
			damage_stage = 0

# Listens to: signal player_health_changed(damage_stage: int) 
func _on_player_health_changed(current_damage_stage: int) -> void:
	# Updating this variable automatically triggers update_frame() via the setter
	damage_stage = current_damage_stage

func update_frame() -> void:
	# Damage maps 1:1 with the frame, so no complex math is needed
	var target_frame: int = damage_stage
	
	# Grab our AtlasTexture
	if texture is AtlasTexture:
		var atlas: AtlasTexture = texture as AtlasTexture
		
		# Create a new region rectangle based on the current one
		var new_region: Rect2 = atlas.region
		
		# Shift the X position of our "window" looking at the sprite sheet
		new_region.position.x = target_frame * FRAME_WIDTH
		
		# Apply the newly positioned region back to the texture
		atlas.region = new_region
