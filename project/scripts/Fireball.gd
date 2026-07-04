extends Area2D
class_name Fireball

@export var speed: float = 400.0
@export var damage: int = 20
@export var spell_color: Color = Color(1.0, 0.5, 0.0) # Orange by default
@export var direction: Vector2 = Vector2.RIGHT
@export var max_distance: float = 400.0

var shooter: Node2D = null
var distance_traveled: float = 0.0

var core_particles: CPUParticles2D
var trail_particles: CPUParticles2D
var explosion_particles: CPUParticles2D

var has_exploded: bool = false
var lifetime_timer: Timer

func _ready() -> void:
	# 1. Setup Collision Shape
	var collision = CollisionShape2D.new()
	var shape = CircleShape2D.new()
	shape.radius = 12.0
	collision.shape = shape
	add_child(collision)
	
	# Create a shared curve for natural fire tapering
	var taper_curve = Curve.new()
	taper_curve.add_point(Vector2(0.0, 1.0))
	taper_curve.add_point(Vector2(1.0, 0.0))
	
	# Create a perfect circle texture to avoid blocky square particles
	var circle_grad = Gradient.new()
	circle_grad.set_color(0, Color.WHITE)
	circle_grad.set_color(1, Color.TRANSPARENT)
	
	var circle_tex = GradientTexture2D.new()
	circle_tex.gradient = circle_grad
	circle_tex.fill = GradientTexture2D.FILL_RADIAL
	circle_tex.fill_from = Vector2(0.5, 0.5)
	circle_tex.fill_to = Vector2(1.0, 0.5)
	circle_tex.width = 16
	circle_tex.height = 16
	
	# Create specific gradients for different flame components to simulate realistic heat decay:
	var dark_color = spell_color.lerp(Color.BLACK, 0.5)
	var light_color = spell_color.lerp(Color.WHITE, 0.6)
	var yellow_color = Color(1.0, 0.9, 0.4) # Bright flame yellow
	
	# 1. Core Gradient (White/Yellow-hot head cooling to orange, fading completely before shrinking to tiny points)
	var core_gradient = Gradient.new()
	core_gradient.offsets = PackedFloat32Array([0.0, 0.2, 0.5, 0.7, 1.0])
	core_gradient.colors = PackedColorArray([
		Color.WHITE,
		yellow_color,
		spell_color,
		Color(spell_color.r, spell_color.g, spell_color.b, 0.0), # Fades out completely early
		Color(0, 0, 0, 0)
	])
	
	# 2. Trail Gradient (Starts directly as hot orange/red, fading to transparent quickly)
	var trail_gradient = Gradient.new()
	trail_gradient.offsets = PackedFloat32Array([0.0, 0.35, 0.65, 1.0])
	
	var trail_start = spell_color.lerp(yellow_color, 0.3)
	trail_start.a = 0.45
	var trail_mid = spell_color
	trail_mid.a = 0.2
	
	trail_gradient.colors = PackedColorArray([
		trail_start,
		trail_mid,
		Color(dark_color.r, dark_color.g, dark_color.b, 0.0), # Fades out completely early
		Color(0, 0, 0, 0)
	])
	
	# 4. Explosion Gradient (Flash of white/yellow, bursting to orange then cooling)
	var explosion_gradient = Gradient.new()
	explosion_gradient.offsets = PackedFloat32Array([0.0, 0.2, 0.6, 1.0])
	explosion_gradient.colors = PackedColorArray([
		Color.WHITE,
		yellow_color,
		spell_color,
		Color(dark_color.r, dark_color.g, dark_color.b, 0.0)
	])
	
	# 2. Setup Core Particles (Dense, glowing comet head/tail)
	core_particles = CPUParticles2D.new()
	core_particles.amount = 120
	core_particles.lifetime = 0.4
	core_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	core_particles.emission_sphere_radius = 8.0
	core_particles.direction = Vector2(-1, 0)
	core_particles.spread = 15.0
	core_particles.gravity = Vector2.ZERO
	core_particles.initial_velocity_min = 100.0
	core_particles.initial_velocity_max = 200.0
	core_particles.scale_amount_min = 1.2
	core_particles.scale_amount_max = 2.4
	core_particles.scale_amount_curve = taper_curve
	core_particles.color_ramp = core_gradient
	core_particles.texture = circle_tex
	core_particles.local_coords = false
	
	# 4. Setup Trail Particles (Wispy, dispersing flame tail)
	# Position is offset backwards to keep the leading white tip completely clean and bright!
	trail_particles = CPUParticles2D.new()
	trail_particles.position = Vector2(-16.0, 0.0)
	trail_particles.amount = 60
	trail_particles.lifetime = 0.6
	trail_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	trail_particles.emission_sphere_radius = 8.0 # Matches the core size for better blending
	trail_particles.direction = Vector2(-1, 0) # Blows backwards
	trail_particles.spread = 30.0 # Spreads out slightly
	trail_particles.gravity = Vector2(0, -60.0) # Upward draft (fire heat rising)
	trail_particles.initial_velocity_min = 20.0
	trail_particles.initial_velocity_max = 50.0
	trail_particles.scale_amount_min = 0.5 # Larger size so they blend together into a smoke plume
	trail_particles.scale_amount_max = 1.1
	trail_particles.color_ramp = trail_gradient
	trail_particles.texture = circle_tex
	trail_particles.local_coords = false # Vital for trail effect!
	
	# 5. Setup Explosion Particles (Hidden initially)
	explosion_particles = CPUParticles2D.new()
	explosion_particles.emitting = false
	explosion_particles.one_shot = true
	explosion_particles.amount = 80
	explosion_particles.lifetime = 0.5
	explosion_particles.explosiveness = 0.95
	explosion_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	explosion_particles.emission_sphere_radius = 4.0
	explosion_particles.spread = 180.0
	explosion_particles.gravity = Vector2.ZERO
	explosion_particles.initial_velocity_min = 120.0
	explosion_particles.initial_velocity_max = 280.0
	explosion_particles.damping_min = 100.0
	explosion_particles.damping_max = 200.0
	explosion_particles.scale_amount_min = 0.8
	explosion_particles.scale_amount_max = 2.2
	explosion_particles.scale_amount_curve = taper_curve
	explosion_particles.color_ramp = explosion_gradient
	explosion_particles.texture = circle_tex
	
	# Add children in explicit render order (bottom-most to top-most)
	add_child(trail_particles)     # Renders at the bottom (behind everything)
	add_child(core_particles)      # Renders in the middle (covering the trail's spawn area)
	add_child(explosion_particles) # Renders on top of everything during impact
	
	# Signals
	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)
	
	# Lifetime timer to clean up if it misses everything
	lifetime_timer = Timer.new()
	lifetime_timer.wait_time = 5.0
	lifetime_timer.one_shot = true
	lifetime_timer.timeout.connect(queue_free)
	add_child(lifetime_timer)
	lifetime_timer.start()

func _physics_process(delta: float) -> void:
	if has_exploded:
		return
		
	# Point the fireball node in the direction of travel
	rotation = direction.angle()
	
	# Move the fireball
	var move_step = speed * delta
	global_position += direction.normalized() * move_step
	distance_traveled += move_step
	
	if distance_traveled >= max_distance:
		explode()

func _on_area_entered(area: Area2D) -> void:
	if has_exploded: return
	if shooter != null and (area == shooter or area.owner == shooter or area.get_parent() == shooter): return
	
	_damage_target(area)
	explode()

func _on_body_entered(body: Node2D) -> void:
	if has_exploded: return
	if shooter != null and (body == shooter or body.owner == shooter or body.get_parent() == shooter): return
	
	_damage_target(body)
	explode()

func _damage_target(target: Node) -> void:
	if target.has_method("take_damage"):
		var method_list = target.get_method_list()
		var takes_args = false
		for method in method_list:
			if method.name == "take_damage" and method.args.size() > 0:
				takes_args = true
				break
		if takes_args:
			target.take_damage(damage)
		else:
			target.take_damage()

func explode() -> void:
	has_exploded = true
	
	# Stop ongoing emission
	core_particles.emitting = false
	trail_particles.emitting = false
	
	# Trigger explosion
	explosion_particles.emitting = true
	
	# Wait for explosion to finish before freeing
	var cleanup_timer = Timer.new()
	cleanup_timer.wait_time = explosion_particles.lifetime
	cleanup_timer.one_shot = true
	cleanup_timer.timeout.connect(queue_free)
	add_child(cleanup_timer)
	cleanup_timer.start()
