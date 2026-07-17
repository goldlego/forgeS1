extends Area2D
class_name Hitbox

var damage: int = 1
var owner_player: Node = null 
var _already_hit: Array[Node] = []

func _ready() -> void:
	monitoring = true
	monitorable = false
	
	# --- HARDCODE OVERRIDES ---
	set_collision_layer_value(3, true) 
	set_collision_mask_value(4, true)  
	set_collision_mask_value(5, true)  
	# --------------------------
	
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)

func _on_body_entered(body: Node) -> void:
	#_try_hit(body)
	#ignore player themselves
	if body.is_in_group("player"):
		return
	#if body is anything else damageable, hit it
	if body.has_method("take_damage"):
		#passed 'self' so that hit object knows who hit it
		body.take_damage(damage, self)

func _on_area_entered(area: Area2D) -> void:
	# Check if the Area itself takes damage, OR if its parent takes damage (the Segments)
	if area.has_method("take_damage"):
		_try_hit(area)
	elif area.get_parent() != null and area.get_parent().has_method("take_damage"):
		_try_hit(area.get_parent())

# --- THE FIX: Smart Target Resolution ---
func _try_hit(node: Node) -> void:
	# 1. Ignore if the player isn't actively swinging
	if owner_player == null or not owner_player.is_attacking:
		return
		
	# 2. Figure out who the TRUE target is
	var true_target = node
	
	# If this node belongs to a boss (like a segment), the boss is the true target!
	if node.get("boss_ref") != null:
		true_target = node.get("boss_ref")
		
	# 3. Check if we ALREADY hit this true target during this specific swing
	if true_target in _already_hit:
		return
		
	# 4. If it's a new target, register the hit and deal damage!
	if node.has_method("take_damage"):
		_already_hit.append(true_target)
		node.take_damage(damage, owner_player)
		EventBus.sword_hit_landed.emit()  # Audio: impact SFX on confirmed dragon contact



# Call this at the start of each swing/combo step
func reset_hits() -> void:
	_already_hit.clear()
	
	# Sweep for anything we are ALREADY overlapping when the swing starts!
	for body in get_overlapping_bodies():
		_on_body_entered(body)
	for area in get_overlapping_areas():
		_on_area_entered(area)
