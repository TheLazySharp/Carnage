extends Node

@warning_ignore("unused_signal")
signal enemy_chasing(enemy : Enemy)

@warning_ignore("unused_signal")
signal enemy_is_dead(enemy : Enemy)

@warning_ignore("unused_signal")
signal enemy_exiting_chase(enemy : Enemy)

@warning_ignore("unused_signal")
signal tuto_arrow_dir(look_at_pos : Vector2)

@warning_ignore("unused_signal")
signal boost_gauge_is_full

@warning_ignore("unused_signal")
signal game_paused(game_on_pause: bool)

@warning_ignore("unused_signal")
signal piston_picked_up

@warning_ignore("unused_signal")
signal dollar_picked_up

@warning_ignore("unused_signal")
signal player_located(horde: Array)

@warning_ignore("unused_signal")
signal game_is_over(game_over: bool)

@warning_ignore("unused_signal")
signal day_ended

@warning_ignore("unused_signal")
signal selected_district(district : DistrictsData)

@warning_ignore("unused_signal")
signal selected_weapon(weapon : WeaponData, is_ammo : bool)

@warning_ignore("unused_signal")
signal instantiate_new_chunk(pos : Vector2)

@warning_ignore("unused_signal")
signal day_time_end(timer_stopped: bool)

@warning_ignore("unused_signal")
signal start_autopilot_transition

@warning_ignore("unused_signal")
signal end_autopilot_transition

@warning_ignore("unused_signal")
signal stats_updated

@warning_ignore("unused_signal")
signal upgrades_ok

@warning_ignore("unused_signal")
signal update_fortune

@warning_ignore("unused_signal")
signal wall_collision

@warning_ignore("unused_signal")
signal car_level_up_upgrade()

@warning_ignore("unused_signal")
signal enemy_stats_init(which : Enemy)


@warning_ignore("unused_signal")
signal next_day

@warning_ignore("unused_signal")
signal half_time

@warning_ignore("unused_signal")
signal start_timer

@warning_ignore("unused_signal")
signal weapon_stats_initiated(weapon : WeaponData)

@warning_ignore("unused_signal")
signal sandbox_mode

@warning_ignore("unused_signal")
signal district_survivor(survivor : SurvivorData)

@warning_ignore("unused_signal")
signal focused_entered(button : Button)

@warning_ignore("unused_signal")
signal car_blood_changed(current_life : int)

@warning_ignore("unused_signal")
signal screen_shake_requested(intensity : float, duration : float)

@warning_ignore("unused_signal")
signal autopilot_zoom_completed

@warning_ignore("unused_signal")
signal nitro_changed(current_nitro : int)

@warning_ignore("unused_signal")
signal blood_consummed(blood_q : int)

@warning_ignore("unused_signal")
signal survivor_blood_consummed(blood_q : int)

@warning_ignore("unused_signal")
signal map_generated(data : MapData)

@warning_ignore("unused_signal")
signal start_background_music

@warning_ignore("unused_signal")
signal reward_chosen

@warning_ignore("unused_signal")
signal beacon_initiated(beacon_pos : Vector2)

@warning_ignore("unused_signal")
signal beacon_stop

@warning_ignore("unused_signal")
signal beacon_start

@warning_ignore("unused_signal")
signal mission_completed

@warning_ignore("unused_signal")
signal shop_entered

# ---- RACE (oval districts) ----
@warning_ignore("unused_signal")
signal race_started
@warning_ignore("unused_signal")
signal lap_completed(lap_count : int)
@warning_ignore("unused_signal")
signal lap_rejected
@warning_ignore("unused_signal")
signal wrong_way_changed(is_wrong_way : bool)
@warning_ignore("unused_signal")
signal pit_entered
@warning_ignore("unused_signal")
## Emitted when the stand is activated (shop opened) during a pit visit
signal pit_stop_used
## stop_done = the stand was used during this visit, whatever the way out
@warning_ignore("unused_signal")
signal pit_exited(stop_done : bool)
@warning_ignore("unused_signal")
signal pit_choice
@warning_ignore("unused_signal")
signal set_new_race



@warning_ignore("unused_signal")
signal end_raid_requested   # ends the raid now: colossi, extraction, exit arrow (tutorial ending)
@warning_ignore("unused_signal")
signal extraction_reached   # the car went through the open extraction zone
@warning_ignore("unused_signal")
signal perfect_drift_hit(hit_position : Vector2)
@warning_ignore("unused_signal")
signal drift_hit_juice(hit_position : Vector2)  # a perfect drift hit allowed to play its freeze / zoom


# ----- HUD ------
@warning_ignore("unused_signal")
signal exit_arrow_target(target : Vector2)
@warning_ignore("unused_signal")
signal coloss_incoming
@warning_ignore("unused_signal")
signal last_ten_secs

# ---- UI -----
@warning_ignore("unused_signal")
signal text_window_closed(message_key: StringName)
@warning_ignore("unused_signal")
signal loading_screen_closed
@warning_ignore("unused_signal")
signal survivor_rescued(survivor : SurvivorData)
@warning_ignore("unused_signal")
signal charm_stored(charm : CharmData)  # bought with every slot full: kept in the inventory, not active yet

# ----- ENEMIES ----
@warning_ignore("unused_signal")
signal poisoned_enemy_died(death_position : Vector2)  # a poisoned enemy died: poison puddle on the ground (to come)
@warning_ignore("unused_signal")
signal horde_destroyed  # last member of a horde killed (end of raid score)
@warning_ignore("unused_signal")
signal final_hordes


# ---- DEAD LAPS -----
@warning_ignore("unused_signal")
signal new_frag
@warning_ignore("unused_signal")
signal new_race_implants_set
@warning_ignore("unused_signal")
signal weapon_damages(damages : int)
@warning_ignore("unused_signal")
signal car_damages(damages : int)
@warning_ignore("unused_signal")
signal drift_ended_points(points : int)
@warning_ignore("unused_signal")
signal blood_payment(blood : int)
@warning_ignore("unused_signal")
signal speed_reached
@warning_ignore("unused_signal")
signal car_blood_absorbed(blood : int)
@warning_ignore("unused_signal")
signal car_blood_loss(blood : int)
@warning_ignore("unused_signal")
signal distance_traveled(distance_meters: int)
@warning_ignore("unused_signal")
signal implant_unplugged


# --- MANEUVER ----
@warning_ignore("unused_signal")
signal maneuver_performed(maneuver_type: ManeuverManager.Type, intensity: float, drift_level: int, is_amplified: bool, attack_angle: float)
@warning_ignore("unused_signal")
signal maneuver_salvo_repeated(maneuver_type : ManeuverManager.Type, intensity : float, drift_level : int, is_amplified : bool, attack_angle : float)
@warning_ignore("unused_signal")
signal combo_changed(multiplier: float, combo_count: int)
@warning_ignore("unused_signal")
signal maneuver_locked(maneuver_type: ManeuverManager.Type)
## Emitted by the ComboManager once a maneuver is rated (read by the maneuver label)
@warning_ignore("unused_signal")
signal maneuver_rated(maneuver_type : ManeuverManager.Type, drift_level : int, is_amplified : bool, perfect_hit : bool)


# ---- CHARMS ------
@warning_ignore("unused_signal")
signal player_invincible(invincible : bool)
@warning_ignore("unused_signal")
signal charm_triggered(ref : int)  # a charm just acted (ShopManager.CONST_REFS value)
@warning_ignore("unused_signal")
signal charm_skull_triggered(floor_reached : bool)
@warning_ignore("unused_signal")
signal drift_hit_chained(victim_count : int)  # a perfect hit projectile burst on other enemies (dart charm)
@warning_ignore("unused_signal")
signal survivor_blood_gained(amount : int)  # blood given back to the driver (dart charm...)
@warning_ignore("unused_signal")
signal active_spikes(trigger : bool)
@warning_ignore("unused_signal")
signal second_life_triggered


# ---- RAID -----
@warning_ignore("unused_signal")
signal run_started  # LoadoutManager.start_run()
@warning_ignore("unused_signal")
signal engine_started  # the engine start-up sound is over: the car can drive
