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
