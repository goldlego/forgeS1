extends Node
## AudioManager — global audio singleton (autoload).
##
## Owns every AudioStreamPlayer used during gameplay.
## All gameplay scripts communicate through EventBus signals;
## nothing in this file calls gameplay logic directly.

# ── Resource paths ─────────────────────────────────────────────────────────────
const _PATH_BOSS_MUSIC    := "res://assets/audio/bgm/boss_music.ogg"
const _PATH_SWORD_SWING   := "res://assets/audio/sfx/sword-no-impact.ogg"   # Whoosh — every swing
const _PATH_SWORD_IMPACT  := "res://assets/audio/sfx/sword-impact.ogg"      # Clang  — on dragon contact
const _PATH_PARRY         := "res://assets/audio/sfx/parry_shield.ogg"      # Parry clang
const _PATH_DODGE         := "res://assets/audio/sfx/dodge_roll.ogg"
const _PATH_FOOTSTEP      := "res://assets/audio/sfx/footstep09.ogg"
const _PATH_FIREBALL_HIT  := "res://assets/audio/sfx/fireball_hit_player.ogg"
# NOTE: No fireball-launch .ogg exists yet. The boss_fired_fireball signal IS
# emitted from Dragon.gd — add a handler here once an asset is available.
const _PATH_PLAYER_SPELL_LAUNCH := "res://assets/audio/sfx/player_fireball_launch.ogg"
const _PATH_PLAYER_SPECIAL_LAUNCH := "res://assets/audio/sfx/player_special_fireball_launch.ogg"
const _PATH_PLAYER_SPELL_IMPACT := "res://assets/audio/sfx/player_fireball_impact.ogg"

# How long to let the no-impact swing sound play before cutting it.
# The raw file is longer than one swing; 1 second keeps it tight.
const _SWORD_SWING_MAX_DURATION := 1.0

# BGM volume relative to Master bus.
# 0.0 dB = 100% linear | -3.1 dB ≈ 70% | -6.0 dB ≈ 50%
# Lower this if BGM drowns out SFX; raise it for a more epic feel.
const _BGM_VOLUME_DB := -4.2

# Dodge-roll volume boost (+4 dB ≈ 1.6× louder than 0 dB baseline).
# Raise further if it still feels thin in the mix.
const _DODGE_VOLUME_DB := 10.0

# ── Audio players (one per distinct sound channel) ─────────────────────────────
var _bgm:              AudioStreamPlayer   # Looping boss music
var _sfx_sword_swing:  AudioStreamPlayer   # Whoosh — every swing press
var _sfx_sword_impact: AudioStreamPlayer   # Impact — confirmed dragon hit
var _sfx_parry:        AudioStreamPlayer   # Parry shield clang
var _sfx_dodge:        AudioStreamPlayer   # Dodge-roll whoosh
var _sfx_footstep:     AudioStreamPlayer   # Running footstep
var _sfx_fireball_hit: AudioStreamPlayer   # Fireball damage on player
var _sfx_player_spell_launch: AudioStreamPlayer
var _sfx_player_special_launch: AudioStreamPlayer
var _sfx_player_spell_impact: AudioStreamPlayer

# Timer that cuts the no-impact swing sound at 1 second
var _swing_cut_timer: Timer

# ── State ──────────────────────────────────────────────────────────────────────
var _boss_music_started: bool = false   # Guards against restarting BGM mid-fight

# ── Lifecycle ──────────────────────────────────────────────────────────────────
func _ready() -> void:
	_bgm              = _make_player(_PATH_BOSS_MUSIC,   true)
	_sfx_sword_swing  = _make_player(_PATH_SWORD_SWING)
	_sfx_sword_impact = _make_player(_PATH_SWORD_IMPACT)
	_sfx_parry        = _make_player(_PATH_PARRY)
	_sfx_dodge        = _make_player(_PATH_DODGE)
	_sfx_footstep     = _make_player(_PATH_FOOTSTEP)
	_sfx_fireball_hit = _make_player(_PATH_FIREBALL_HIT)
	_sfx_player_spell_launch = _make_player(_PATH_PLAYER_SPELL_LAUNCH)
	_sfx_player_special_launch = _make_player(_PATH_PLAYER_SPECIAL_LAUNCH)
	_sfx_player_spell_impact = _make_player(_PATH_PLAYER_SPELL_IMPACT)

	# One-shot timer that stops the swing sound after _SWORD_SWING_MAX_DURATION seconds
	_swing_cut_timer = Timer.new()
	_swing_cut_timer.one_shot = true
	_swing_cut_timer.wait_time = _SWORD_SWING_MAX_DURATION
	_swing_cut_timer.timeout.connect(_on_swing_cut_timer_timeout)
	add_child(_swing_cut_timer)

	# ── Subscribe to EventBus ───────────────────────────────────────────────────
	EventBus.boss_phase_changed.connect(_on_boss_phase_changed)
	EventBus.boss_died.connect(_on_boss_died)
	EventBus.player_attacked.connect(_on_player_attacked)
	EventBus.player_rolled.connect(_on_player_rolled)
	EventBus.footstep.connect(_on_footstep)
	EventBus.fireball_hit_player.connect(_on_fireball_hit_player)
	EventBus.sword_hit_landed.connect(_on_sword_hit_landed)
	EventBus.player_parry_successful.connect(_on_parry)
	EventBus.player_cast_spell.connect(_on_player_cast_spell)
	EventBus.player_cast_special_spell.connect(_on_player_cast_special_spell)
	EventBus.player_fireball_hit.connect(_on_player_fireball_hit)
	# boss_fired_fireball: signal emitted by Dragon; no asset yet, skipped here.

# ── Factory helper ─────────────────────────────────────────────────────────────
## Creates, configures, and adds an AudioStreamPlayer as a child of this node.
## Pass loop_mode = true for BGM; SFX are non-looping by default.
func _make_player(path: String, loop_mode: bool = false) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = "Master"

	if ResourceLoader.exists(path):
		var stream: AudioStream = load(path)
		if loop_mode and stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		player.stream = stream
	else:
		push_warning("AudioManager: resource not found → '%s'" % path)

	add_child(player)
	return player

# ── EventBus handlers ──────────────────────────────────────────────────────────

## Start boss music on phase 1. Subsequent phase signals never restart it.
func _on_boss_phase_changed(phase: int) -> void:
	if phase == 1 and not _boss_music_started:
		_boss_music_started = true
		_bgm.volume_db = _BGM_VOLUME_DB
		_bgm.play()

## Gracefully fade out the BGM when the boss is defeated.
func _on_boss_died() -> void:
	_fade_out_player(_bgm, 2.0)

## Sword-swing whoosh — plays on EVERY swing press (swing 1, 2, and 3).
## Restarts cleanly each time and is cut at _SWORD_SWING_MAX_DURATION seconds
## so the tail of the longer audio file does not bleed into the next action.
## If a confirmed hit arrives during the window, _on_sword_hit_landed cuts this
## and plays the impact sound instead.
func _on_player_attacked() -> void:
	_sfx_sword_swing.stop()
	_sfx_sword_swing.play()
	# (Re)start the cut timer so the sound stops after 1 second at most
	_swing_cut_timer.stop()
	_swing_cut_timer.start()

## Called when the cut timer expires — stop the whoosh cleanly.
func _on_swing_cut_timer_timeout() -> void:
	_sfx_sword_swing.stop()

## Sword impact — plays the instant the sword confirms contact with the dragon.
## Also cancels the no-impact sound so both don't overlap.
func _on_sword_hit_landed() -> void:
	# Cancel the no-impact whoosh and its cut timer — impact replaces it
	_swing_cut_timer.stop()
	_sfx_sword_swing.stop()
	# Play the impact SFX (stop first to allow rapid re-hits within a combo)
	_sfx_sword_impact.stop()
	_sfx_sword_impact.play()

## Parry clang — fires on a successful parry block.
func _on_parry() -> void:
	_sfx_parry.stop()
	_sfx_parry.play()

## Dodge-roll SFX.
func _on_player_rolled() -> void:
	_sfx_dodge.volume_db = _DODGE_VOLUME_DB
	_sfx_dodge.stop()
	_sfx_dodge.play()

## Footstep SFX — only start if the previous footstep has finished.
func _on_footstep() -> void:
	if not _sfx_footstep.playing:
		_sfx_footstep.play()

## Fireball-hit-player SFX — plays only when real damage lands on the player.
func _on_fireball_hit_player() -> void:
	_sfx_fireball_hit.stop()
	_sfx_fireball_hit.play()

func _on_player_cast_spell() -> void:
	_sfx_player_spell_launch.stop()
	_sfx_player_spell_launch.play()

func _on_player_cast_special_spell() -> void:
	_sfx_player_special_launch.stop()
	_sfx_player_special_launch.play()

func _on_player_fireball_hit() -> void:
	_sfx_player_spell_impact.stop()
	_sfx_player_spell_impact.play()
	
# ── Utilities ──────────────────────────────────────────────────────────────────

## Tween an AudioStreamPlayer to silence, then stop it and reset its volume_db.
func _fade_out_player(player: AudioStreamPlayer, duration: float) -> void:
	if not is_instance_valid(player) or not player.playing:
		return
	var tween := create_tween()
	tween.tween_property(player, "volume_db", -80.0, duration)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_callback(player.stop)
	tween.tween_callback(func() -> void: player.volume_db = 0.0)
