extends Resource
class_name CarData

## Car name shown in the menus
@export var car_name : String
## Number of seats: how many survivors can be on board
@export var seats : int = 5
@export_group("MANEUVERS")
## Maneuvers the car owns at the start of a run (the others are bought at the shop)
@export var base_maneuvers : Array[ManeuverManager.Type] = []
## How many maneuvers one weapon can be placed on
@export var maneuvers_per_weapon : int = 2
## Car ultimate, triggered by closing a loop (scene with a trigger(polygon, damage_multiplier) method)
@export var ultimate_scene : PackedScene
@export_placeholder("event:/SX/Plr/Car/...") var ultimate_event_path : String = ""  # FMOD loop of this car's ultimate (ultimate_attack: 0 = loop, 1 = fade out)
## Base time (seconds) to recharge the ultimate at combo x1
@export var base_ultimate_recharge_time : float = 20.0

@export_group("COMBO")
## Seconds to chain the next maneuver (ComboManager shortens it as the chain grows)
@export var base_combo_window : float = 4.0
## Multiplier gained per new maneuver, before the streak and amplified bonuses
@export var base_combo_step : float = 0.25
## Multiplier lost per second once the window is over (lower = better)
@export var base_combo_decay : float = 0.2
## Highest combo multiplier the car can reach
@export var base_combo_max : float = 5.0
## Max combo gained by a maneuver at each of its levels (index 0 = level 1). Total = +1.0 at level 5
@export var maneuver_level_combo_max : PackedFloat32Array = [0.1, 0.1, 0.1, 0.1, 0.6]

@export_group("CHARMS")
## Charms equipped at the same time (jobs, charms... add to it through modifiers)
@export var base_charm_slots : int = 5


@export_group("MAIN STATS")
## Forward acceleration with the throttle held (px/s²). Braking = this x brake_multiplier (rigid_car)
@export var base_acceleration := 300
## Top speed in DISPLAY units (speedometer). unscaled_speed() converts it to px/s
@export var base_max_speed := 250
## Max blood of the car. Once empty, the damages go to the driver
@export var base_max_life : int = 250
#@export var base_display_max_speed : int = 250
## Damages dealt to an enemy hit by the car (needs velocity_floor)
@export var base_dmg : int = 15
## Damage bonus while dashing, as a PERCENT_MULT bonus: 1.0 = +100% = damages x2
@export var base_dash_dmg_bonus : float = 1.0
## Radius of the pickup zone around the car (px), applied at the start of each raid
@export var base_collect_radius : float = 30
## Steering multiplier while drifting (x turn_speed). Higher = tighter drifts, faster spins
@export var base_drift_turn_bonus := 3.2
## Duration (seconds) of the burnout launch dash ONLY: the normal dash lasts while the key is held
@export var base_dash_duration := 0.75


@export_group("DRIVING")
## Deceleration without throttle (px/s²). Higher = the car stops sooner when the key is released
@export var friction := 500.0
## Rotation speed at top speed (rad/s). Outside drift, it goes down with the speed
@export var turn_speed := 3.2
## Min speed (px/s) to deal damages when hitting an enemy. No effect on the driving
@export var velocity_floor: float = 50


@export_group("DRIFT")
## Share of the sideways speed lost per PHYSICS FRAME while drifting. Lower = longer, wider slides
@export var drift_grip := 0.015
## Share of the sideways speed lost per PHYSICS FRAME in normal driving. Higher = car on rails
@export var normal_grip := 0.18
## Forward speed lost while drifting fully sideways and steering (share per second). Higher = drifts slow the car more
@export var max_drift_damping := 3.5
## Forward speed (px/s) under which a drift no longer slows the car. NOT the min speed to drift
@export var min_drift_speed := 150.0

## Light trail color per mini-turbo tier (index 0 = not charged).
## The NUMBER of colors sets the number of tiers: 3 colors = tiers 0, 1, 2. Never leave it empty
@export var charge_colors : Array[Color] = [
	Color(1.766, 2.17, 3.0, 0.902),   # tier 0
	Color(0.437, 1.123, 3.0, 0.902),  # tier 1
	Color(0.157, 1.167, 4.395, 0.902),   # tier 2
]

@export_group("VFX")
## Car sprite, applied to CarSprite at the start of each raid
@export var car_sprite: Texture2D
#@export var car_explosion: SpriteFrames

var drifting : bool = false

# ------- STATS THAT CAN BE MODIFIED -----------

# Saved as integers in the .tres files: never remove or reorder an entry, add new ones at the end.
# NITRO_UP, MAX_FUEL and MAX_NITRO no longer have a statistic, they only keep the numbering
enum Car_Stats {
	N_A,
	ACCELERATION,
	MAX_SPEED,
	MAX_LIFE,
	DMG,
	DASH_DMG_BONUS,
	DASH_DURATION,
	NITRO_UP,
	COLLECT_RADIUS,
	DRIFT_TURN_BONUS,
	MAX_FUEL,
	MAX_NITRO,
	COMBO_WINDOW,
	COMBO_STEP,
	COMBO_DECAY,
	COMBO_MAX,
	ULTIMATE_RECHARGE_SPEED,
	DRIFT_CHARGE_SPEED,
	DRIFT_HIT_POWER,
	CHARM_SLOTS
}

# Same rule: saved as integers in the .tres files
enum Car_Upgrades {
	N_A,
	ENGINE,
	TURBO,
	SHIELD,
	CARBON,
	TANK,
	NITRO,
	WHEELS,
	BUMPER,
	REAR_BUMPER
}

var acceleration: Statistic
var max_speed: Statistic
var max_life: Statistic

var dmg: Statistic
var dash_dmg_bonus : Statistic #dmg during dash
var dash_duration : Statistic #dash duration
var collect_radius : Statistic
var drift_turn_bonus : Statistic
var charm_slots : Statistic              # charms equipped at the same time
var combo_window : Statistic
var combo_step : Statistic
var combo_decay : Statistic              # lower is better
var combo_max : Statistic
var ultimate_recharge_speed : Statistic  # multiplier on the recharge speed
var drift_charge_speed : Statistic       # multiplier on the drift charge speed
var drift_hit_power : Statistic          # multiplier on the perfect drift hit burst damages (rear bumper)

## Level of each car part for this run (0 = not upgraded)
var part_levels : Dictionary[Car_Upgrades, int] = {}
var mastered_parts : Array[Car_Upgrades] = []

var stat_modifiers : Array[Modifier] = []
@warning_ignore("unused_signal")
signal stat_adjusted(stat : Statistic )

var current_life : int

#--- Charms -----
var invincible : bool = false
var combo_repeat_gain : float = 0.0
var free_amplify_chance : float = 0.0  #dice charm
var salvo_repeat_chance : float = 0.0  #rabbit foot charm
var wall_keeps_drift : bool = false  #hammer charm
var low_blood_amplify_ratio : float = 0.0
var blood_to_bank_ratio : float = 0.0
var is_unlocked : bool = false
var second_life_enabled : bool = false
var second_life_ratio : float = 0.5
var second_life_used : bool = false
var rocket_enabled : bool = false
var ram_enabled : bool = false
var overdrive_enabled : bool = false
var combo_floor : float = 1.0
var drift_hit_freeze_duration : float = 0.0  #cop job

func init_stats() -> void:
	if CarManager.unlocked_cars.has(self):
		is_unlocked = true

	acceleration = Statistic.new(base_acceleration)
	max_speed = Statistic.new(base_max_speed)
	max_life = Statistic.new(base_max_life)
	dmg = Statistic.new(base_dmg)
	dash_dmg_bonus = Statistic.new(base_dash_dmg_bonus)
	dash_duration = Statistic.new(base_dash_duration)
	collect_radius = Statistic.new(base_collect_radius)
	drift_turn_bonus = Statistic.new(base_drift_turn_bonus)
	combo_window = Statistic.new(base_combo_window)
	combo_step = Statistic.new(base_combo_step)
	combo_decay = Statistic.new(base_combo_decay)
	combo_max = Statistic.new(base_combo_max)
	ultimate_recharge_speed = Statistic.new(1.0)
	drift_charge_speed = Statistic.new(1.0)
	drift_hit_power = Statistic.new(1.0)
	charm_slots = Statistic.new(base_charm_slots)

	invincible = false
	combo_repeat_gain = 0.0
	free_amplify_chance = 0.0
	salvo_repeat_chance = 0.0
	blood_to_bank_ratio = 0.0
	low_blood_amplify_ratio = 0.0
	combo_floor = 1.0
	wall_keeps_drift = false
	second_life_enabled = false
	second_life_used = false
	rocket_enabled = false
	ram_enabled = false
	overdrive_enabled = false
	drift_hit_freeze_duration = 0.0

	part_levels.clear()
	mastered_parts.clear()


func get_car_stat(stat : Car_Stats) -> Statistic:
	match stat:
		Car_Stats.ACCELERATION: return acceleration
		Car_Stats.MAX_SPEED: return max_speed
		Car_Stats.MAX_LIFE: return max_life
		Car_Stats.DMG: return dmg
		Car_Stats.DASH_DMG_BONUS: return dash_dmg_bonus
		Car_Stats.DASH_DURATION: return dash_duration
		Car_Stats.COLLECT_RADIUS: return collect_radius
		Car_Stats.DRIFT_TURN_BONUS: return drift_turn_bonus
		Car_Stats.COMBO_WINDOW: return combo_window
		Car_Stats.COMBO_STEP: return combo_step
		Car_Stats.COMBO_DECAY: return combo_decay
		Car_Stats.COMBO_MAX: return combo_max
		Car_Stats.ULTIMATE_RECHARGE_SPEED: return ultimate_recharge_speed
		Car_Stats.DRIFT_CHARGE_SPEED: return drift_charge_speed
		Car_Stats.DRIFT_HIT_POWER: return drift_hit_power
		Car_Stats.CHARM_SLOTS: return charm_slots
	return null

func unscaled_speed()-> float:
	return max_speed.get_value() * StatsManager.max_speed / StatsManager.display_max_speed

func get_part_level(part : Car_Upgrades) -> int:
	return part_levels.get(part, 0)

## One more level on a car part: its modifier on each of its target stats. False when maxed
func upgrade_part(part_boost : BoostData) -> bool:
	if !part_boost.is_car_part():
		return false
	var level : int = get_part_level(part_boost.car_part)
	if level >= part_boost.get_max_level():
		return false
	for target_stat : BoostData.Target_Stats in part_boost.target_stats:
		var stat : Statistic = part_boost.get_car_stat(target_stat, self)
		if stat != null:
			stat.add_modifier(part_boost.make_part_modifier(level))
	part_levels[part_boost.car_part] = level + 1
	# Max level reached: the part level 5 bonus turns on
	if level + 1 >= part_boost.get_max_level() and !mastered_parts.has(part_boost.car_part):
		mastered_parts.append(part_boost.car_part)
		# Level 5 bonus: a charm granted in its own slot
		CharmsManager.grant_mastery(part_boost.mastery_charm)
	return true


## Undoes the last level of a car part (level-up screen). False when the part is at level 0
func downgrade_part(part_boost : BoostData) -> bool:
	if !part_boost.is_car_part():
		return false
	var level : int = get_part_level(part_boost.car_part)
	if level <= 0:
		return false
	# Same source as the modifier upgrade_part() added for this level
	var source : String = part_boost.make_part_modifier(level - 1).source
	for target_stat : BoostData.Target_Stats in part_boost.target_stats:
		var stat : Statistic = part_boost.get_car_stat(target_stat, self)
		if stat != null:
			stat.remove_modifiers_from(source)
	part_levels[part_boost.car_part] = level - 1
	# Max level undone: its charm is taken back
	if mastered_parts.has(part_boost.car_part):
		mastered_parts.erase(part_boost.car_part)
		CharmsManager.revoke_mastery(part_boost.mastery_charm)
	return true


## Level 5 bonus of a car part (Engine: overdrive, Bumper: ram, Rear bumper: rocket, Wheels: spikes, Tank: second life)
func has_part_mastery(part : Car_Upgrades) -> bool:
	return mastered_parts.has(part)
