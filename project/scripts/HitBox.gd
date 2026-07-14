extends Area2D
class_name Hitbox

var damage: int = 1
var owner_player: Player = null
var _already_hit: Array[Node] = []

func _ready() -> void:
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered) # Added connection for Area2D hurtboxes

func _on_body_entered(body: Node) -> void:
	if body in _already_hit:
		return
	if body.has_method("take_damage"):
		_already_hit.append(body)
		body.take_damage(damage, owner_player)

# Added function to handle hitting the boss's Area2D hurtboxes
func _on_area_entered(area: Area2D) -> void:
	if area in _already_hit:
		return
	if area.has_method("take_damage"):
		_already_hit.append(area)
		area.take_damage(damage, owner_player)

# Call this at the start of each swing/combo step so re-swinging can hit again
func reset_hits() -> void:
	_already_hit.clear()
