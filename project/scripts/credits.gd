extends Node2D

@onready var label: Label = $Control/Label
@onready var player: Player = $Player

## Each entry is one screen of credits text. Use "\n" to break into multiple
## lines (e.g. a role title followed by one or more names).
@export var credit_texts: Array[String] = [
	"Directed By \nAdithya Oscar Khan\nGame Director",
	"Made Possible by\nAnish Koduganti | F.O.R.G.E President\nDr. Shinu MR | F.O.R.G.E Club Mentor\n",
	"Systems Design and programming:\nAdithya Oscar Khan\nAryan Bijai\nAtharv Babu\nAneesh Sagar Reddy\nAnish Koduganti\n Praneeth Singh\nKrishna Pathri",
	"Arts & World Building:\nVishal Manikanta\nCharita B\nSaket Bakshi",
]

## How long (in seconds) each entry above stays fully visible.
## Index i here corresponds to index i in credit_texts.
## If this array is shorter than credit_texts, the last value is reused.
@export var display_durations: Array[float] = [1.5, 1.5, 3, 3]

## Fade in/out duration between entries.
@export var fade_duration: float = 0.6

## Delay before the very first entry appears.
@export var start_delay: float = 1.0

## If true, the sequence loops back to the first entry after the last one.
## (Leave this false if you want the game to quit after the credits.)
@export var loop: bool = false

## How long to wait, after the last entry has fully faded out, before
## the game quits.
@export var quit_delay: float = 5.0

## Emitted after the very last entry has fully faded out (only if loop == false).
signal credits_finished

var _current_index: int = 0


func _ready() -> void:
	_setup_label()
	label.modulate.a = 0.0
	credits_finished.connect(_on_credits_finished)
	_start_sequence()


func _setup_label() -> void:
	# Center anchored: the label's anchor point sits at the exact center of
	# its parent Control, and grows symmetrically if its size changes.
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.grow_vertical = Control.GROW_DIRECTION_BOTH

	# Center aligned: the text itself is centered within the label's box.
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD


func _start_sequence() -> void:
	if start_delay > 0.0:
		await get_tree().create_timer(start_delay).timeout
		player.hide()
	_show_credit_at(0)


func _show_credit_at(index: int) -> void:
	if credit_texts.is_empty():
		return

	if index >= credit_texts.size():
		if loop:
			_show_credit_at(0)
		else:
			credits_finished.emit()
		return

	_current_index = index
	label.text = credit_texts[index]

	var duration: float = display_durations[index] if index < display_durations.size() else display_durations[-1]

	var tween := create_tween()
	tween.tween_property(label, "modulate:a", 1.0, fade_duration)
	tween.tween_interval(duration)
	tween.tween_property(label, "modulate:a", 0.0, fade_duration)
	tween.finished.connect(_on_credit_finished.bind(index))


func _on_credit_finished(index: int) -> void:
	_show_credit_at(index + 1)


func _on_credits_finished() -> void:
	# Last text has fully faded out. Wait quit_delay seconds, then close the game.
	await get_tree().create_timer(quit_delay).timeout
	get_tree().quit()


func _process(delta: float) -> void:
	pass
