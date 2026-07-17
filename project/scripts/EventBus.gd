extends Node

# CORE SYSTEMS (Player & UI)
# Sent by Player, listened to by CanvasLayer UI
signal player_health_changed(damage_stage: int)
signal player_mana_changed(current_mana: int)
signal speed_mode_toggled(is_active: bool)

# COMBAT & PHYSICS
# Sent by Hitboxes/Hurtboxes, listened to by Audio/VFX/Boss/Player
signal boss_took_damage(new_health: int)
signal player_parry_successful()
signal boss_stunned()

# AUDIO EVENTS
# Sent by gameplay scripts, listened to exclusively by AudioManager
signal player_attacked()         # Player began a sword swing (fires on EVERY swing press, including combos)
signal player_rolled()           # Player executed a dodge roll (start_dash called)
signal boss_fired_fireball()     # Dragon launched a fireball projectile
signal fireball_hit_player()     # A fireball dealt real damage to the player (not blocked/parried)
signal boss_died()               # Boss HP reached zero; triggers music fade-out
signal footstep()                # Player run footstep, frame-accurate from AnimatedSprite2D
signal sword_hit_landed()        # Sword made confirmed contact with the dragon
signal player_cast_spell()       # Player cast a regular spell
signal player_cast_special_spell() # Player cast a special spell
signal player_fireball_hit()     # A player's fireball hit an enemy

# BOSS PHASES
# Sent by Boss, listened to by Game Manager / Audio
signal boss_phase_changed(new_phase: int)
signal armor_shattered() # Triggers Phase 2

# QUICK TIME EVENTS (QTE)
# Sent by Game Manager/Boss, listened to by UI and Player
signal qte_started(qte_id: String) # e.g., "mash_x", "forge_strike"
signal qte_input_registered()
signal qte_resolved(success: bool)

# CINEMATIC FLOW & SPECTACLE
# Sent by AnimationPlayers, listened to by Main Scene
signal presentation_screen_shattered()
signal final_heart_extraction_started()
signal forge_anvil_struck(strike_count: int) # Triggers at 1, 2, and 3
signal credits_rolled()
