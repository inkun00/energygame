extends SceneTree

# Compare policies with the same clock, seed and actual game controls.
const INPUT = preload("res://scripts/minigames/MiniGameInput.gd")
const HYDRO = preload("res://scripts/minigames/HydroGateRun3D.gd")
const SOLAR = preload("res://scripts/minigames/SolarPanelDash3D.gd")
const HEAT = preload("res://scripts/minigames/HeatLeakDash3D.gd")
const HOUSE = preload("res://scripts/minigames/StandbyPowerHunt3D.gd")
const SORT = preload("res://scripts/minigames/EnergySourceSort3D.gd")
const BUS = preload("res://scripts/minigames/SharedSchoolBus3D.gd")
const GRID = preload("res://scripts/minigames/SmartGridBalance3D.gd")
const WIND = preload("res://scripts/minigames/WindTurbinePilot3D.gd")
const BATTERY = preload("res://scripts/minigames/BatteryShuttle3D.gd")
var failures := 0
var score := 0
var goals := 0
var stop := 0
var player := {"name":"Strategy", "index":0, "character":0}

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error(detail)

func _run() -> void:
	for scenario in [&"_hydro", &"_controls", &"_recovery", &"_courses"]:
		check(await call(scenario) == true, str(scenario) + " reached end")
	await process_frame
	print("MiniGameStrategy failures=", failures)
	quit(1 if failures else 0)

func _event(points: int, success: bool, _message: String, correct: bool, wind: bool) -> void:
	score = maxi(0, score + (points if success else -points))
	if correct and not (wind and points == 75): goals += 1 # Exclude storm braking from the alignment count.

func _start(scene: GDScript, round_seed: int):
	var game = scene.new()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.setup(player, round_seed)
	game.arcade_event.connect(_event.bind(scene == WIND))
	score = 0
	goals = 0
	return game

func _hydro() -> bool:
	for s in 3:
		var scores := {}
		for route in ["low", "mid", "high", "skip_low", "skip_mid", "return_low", "all"]:
			var game = _start(HYDRO, s)
			var opened := {}
			var jumped_from := -1
			for i in 900:
				var period := int(i / (30 * HYDRO.SUPPLY_PERIOD))
				var gate: int = ["low", "mid", "high"].find(route)
				if gate < 0:
					gate = 2
					if period == 0 and route != "skip_low": gate = 0
					if period in [3,5] and route != "skip_mid":
						gate = 0 if route == "return_low" else 1
					if period == 3 and game.water_level < 80 and game.open_gate < 0: gate = 2
				var keys := []
				if game.open_gate >= 0:
					var close_level := 83.0 if gate == 2 else 65.0
					if gate != game.open_gate or (period == 0 and i >= 90) or (period == 3 and game.water_level <= close_level):
						keys.append(KEY_E)
				elif game.selected_gate != gate:
					if game.hero_floor_index >= 0 and game.hero_floor_index < gate:
						jumped_from = game.hero_floor_index
						keys.append(KEY_W)
					if (gate == 2 and jumped_from == 0) or (gate == 0 and game.hero_floor_index == 2):
						keys.append(KEY_D)
					else:
						keys.append(KEY_A if gate != 1 else KEY_D)
				elif i % 4 == 0:
					var start := period == 0 and gate == 0 and i < 90
					var lull: bool = period in [3,5] and gate != 2 and game.water_level > 80
					var rising: bool = period in [1,2,4] and game.water_level >= 74
					if start or lull or rising:
						keys.append(KEY_SPACE)
				INPUT.simulate_demonstration(game, &"_process", 1.0/30.0, keys)
				if game.open_gate >= 0: opened[game.open_gate] = true
				if game.overflowed: break
			game.finalize_generation_score()
			if route == "return_low":
				check(opened.has(0) and opened.has(2) and not opened.has(1), "return to the lower lever without the middle gate")
			if game.overflowed:
				check(not "위험 낮음" in game.warning_label.text, "no all-clear after flooding")
			scores[route] = score
			if route == "all":
				check(game.city_supply.deliveries == 5, "five distinct supply periods")
				check(score == roundi(game.generated_kwh * HYDRO.SCORE_PER_KWH) + 5 * HYDRO.SUPPLY_BONUS, "generation plus five bonuses")
				check(opened.size() == 3 and not game.overflowed and game.managed_closures > 0 and goals > 0, "hydro complete route %d %s t=%.1f" % [s,opened,game.elapsed])
			game.free()
		print("hydro ", s, " ", scores)
		for route in ["low", "mid", "high", "skip_low", "skip_mid", "return_low"]:
			check(scores.all > scores[route] + 35, "hydro %d ignoring a channel should cost more than 35 points: %s" % [s,route])
	return true

func _controls() -> bool:
	for scene in [GRID, WIND, BATTERY]:
		var seeds := [20,52,56] if scene == GRID else ([86,109,184] if scene == WIND else [0,1,2])
		for s in seeds:
			var fixed_score := 0
			for fixed in [true, false]:
				var game = _start(scene,s)
				for tick in 900:
					var keys := []
					if scene == GRID:
						if fixed:
							if game.supply < 109: keys.append(KEY_W)
						elif absf(game.supply-game.demand) > 0.75:
							keys.append(KEY_W if game.supply < game.demand else KEY_S)
					elif scene == WIND:
						if fixed:
							keys.append(KEY_D)
							if tick in [375,855]: keys.append(KEY_SPACE)
						elif game.storm_phase: keys.append(KEY_SPACE)
						elif absf(game.turbine_yaw-game.wind_angle) > 1.5:
							keys.append(KEY_D if game.turbine_yaw < game.wind_angle else KEY_A)
					elif fixed:
						keys.append(KEY_A if int((tick+20)/40)%2 == 0 else KEY_D)
					elif game.cargo == 2 and game.is_sunny_at(game.elapsed,s): keys.append(KEY_A)
					elif game.cargo: keys.append(KEY_D)
					elif game.is_sunny_at(game.elapsed,s) and game.battery_units < game.BATTERY_CAPACITY: keys.append(KEY_A)
					elif absf(game.hero_x)>0.25: keys.append(KEY_A if game.hero_x>0 else KEY_D)
					INPUT.simulate_demonstration(game,&"_process",1.0/30.0,keys)
				if scene == GRID: score = game.finalize_balance_score()
				if fixed:
					fixed_score = score
					if scene == GRID: check(goals < 2, "grid: fixed supply repeated goals %d" % s)
					if scene == WIND: check(goals == 0, "wind: steering to end stop counts as alignment %d" % s)
				else:
					print(scene.resource_path.get_file(), " ", s, " fixed=",fixed_score," responsive=",score)
					check(score > fixed_score and goals > 0, "responsive controls must outperform repetition")
				game.free()
	return true

func _courses() -> bool:
	var definitions: Dictionary = root.get_node("GameManager").MINIGAME_DEFINITIONS
	for id in ["standby_hunt", "energy_sort", "heat_leak", "eco_commute", "solar_align"]:
		var scene: GDScript = {"standby_hunt": HOUSE, "energy_sort": SORT, "heat_leak": HEAT, "eco_commute": BUS, "solar_align": SOLAR}[id]
		var hz := 60 if scene == SOLAR else 30
		for s in 3:
			var baseline := 0
			for fixed in [true, false]:
				var game = _start(scene, s)
				stop = 0
				for tick in int(definitions[id].get("duration", 30)) * hz:
					if scene == SOLAR: await physics_frame
					var keys := _course_keys(scene, game, tick, fixed)
					INPUT.simulate_demonstration(game, &"_physics_process" if scene == SOLAR else &"_process", 1.0/hz, keys)
				if fixed:
					baseline = score
				else:
					print(id, " ", s, " fixed=", baseline, " responsive=", score)
					check(score > baseline and goals > 0, id + " choosing by state beats repetition")
					if scene == HOUSE:
						check(game.device_records.back().disconnected, "reach and unplug the garage charger")
					elif scene == BUS:
						check(game.delivered_total >= 45, "at least a full busload delivered")
				game.free()
	return true

func _course_keys(scene: GDScript, game, tick: int, fixed: bool) -> Array:
	if scene == SORT:
		if game.returning_to_center: return []
		var left: bool = int(tick/50)%2 == 0 if fixed else game.current_source.kind == 0
		return [KEY_A if left else KEY_D]
	if scene == HEAT:
		if fixed:
			var sweep := [KEY_A if int((tick+40)/90)%2 == 0 else KEY_D]
			if tick%8 == 0: sweep.append(KEY_SPACE)
			return sweep
		var gap := INF
		for window in game.windows:
			if window.open and absf(window.x-game.hero_x) < absf(gap):
				gap = window.x-game.hero_x
		if gap == INF: return []
		return [KEY_SPACE] if absf(gap)<0.65 else [KEY_A if gap<0 else KEY_D]
	if scene == HOUSE:
		var keys := [KEY_D]
		var target: Dictionary = game._nearest_unresolved_device()
		if (fixed and tick%7 == 0) or (not fixed and not target.is_empty() and target.waste):
			keys.append(KEY_SPACE)
		var x: float = game.hero.position.x
		var jump := x >= 25.0 and x <= 26.0
		for barrier in game.barrier_records:
			if barrier.x > x and barrier.x-x < 2.65: jump = true
		if jump and not game.jump_was_down: keys.append(KEY_W)
		return keys
	if scene == BUS:
		var segment := int(stop/4)
		var index := stop%4
		var offset := BUS.SCHOOL_OFFSET if index == 3 else float(BUS.STOP_OFFSETS[index])
		var gap: float = segment * BUS.SEGMENT_LENGTH + offset - game.bus_x
		if gap > game.bus_speed * game.bus_speed / (2.0 * BUS.BRAKE) + 0.36: return [KEY_D]
		var keys := [KEY_S]
		if absf(game.bus_speed) <= BUS.STOP_SPEED_LIMIT and absf(gap) < BUS.SCHOOL_REACH:
			if index == 3:
				stop += 1
			else:
				var station: Dictionary = game.segments[segment].stops[index]
				if not game.space_was_down and station.waiting > 0: keys.append(KEY_SPACE)
				if fixed or game.passengers >= BUS.BUS_CAPACITY: stop += 3-index
				elif station.states.all(func(state): return state.boarded): stop += 1
		return keys
	if fixed: return [KEY_A, KEY_SPACE]
	var gap: float = SOLAR.LANES[game._correct_lane_for_current_sun()] - game.hero_body.position.x
	var keys := []
	if absf(gap) > 0.15: keys.append(KEY_A if gap < 0 else KEY_D)
	for hazard in game.terrain_obstacles:
		if not hazard.resolved and game.hero_body.position.z - hazard.node.position.z < 3.2:
			keys.append(KEY_SPACE)
	return keys

func _recovery() -> bool:
	var supply := HYDRO.CitySupply.new()
	supply.advance(4.0, 1.6, 12.0)
	check(supply.deliveries == 0, "supply cannot straddle two windows")
	supply.advance(10.0, 1.0, 12.0)
	supply.advance(11.0, 0.1, 0.0)
	supply.advance(11.1, 1.0, 12.0)
	check(supply.deliveries == 0, "a power interruption breaks the streak")
	supply.advance(12.1, 2.9, 12.0)
	check(supply.deliveries == 1, "sustained power pays once per window")
	# Starting at 70%, the first 2.5 seconds add 21.25 points before heavy rain.
	check(is_equal_approx(HYDRO.dry_overflow_seconds(70.0,20.0,0), 2.5 + 8.75/30.0), "second rain ramp in forecast")
	var hydro = _start(HYDRO, 0)
	hydro.elapsed = 23.0
	hydro.water_level = 93.0
	hydro._update_visuals()
	check("넘침 위험" in hydro.level_label.text and "넘침까지" in hydro.warning_label.text, "warn before releasing water")
	hydro.open_gate = 2
	hydro._update_visuals()
	check("넘침 위험" not in hydro.level_label.text and "위험 낮음" in hydro.warning_label.text, "high water with sufficient discharge")
	hydro.free()
	var wind = _start(WIND, 86)
	for tick in 900:
		var keys := []
		if tick == 0: keys.append(KEY_D)
		if tick in [375,855]: keys.append(KEY_SPACE)
		INPUT.simulate_demonstration(wind,&"_process",1.0/30.0,keys)
	check(goals == 0, "wind: one old tap cannot claim a future centred direction")
	wind.free()
	var game = _start(BATTERY, 1)
	game.elapsed = 10.1
	game.hero_x = game.CITY_X
	game.cargo = 2
	for tick in 24: INPUT.simulate_demonstration(game,&"_process",1.0/30.0,[KEY_A])
	check(game.battery_units == 1 and game.cargo == 0 and score == 0, "return unused cargo without a second reward")
	game.elapsed = 18.8
	game.city_energy_remaining = 1.0
	game.hero_x = 0.0
	game._try_station_action()
	check(game.cargo == 0 and game.battery_units == 1, "avoid withdrawing when reserve covers remaining demand")
	game.city_energy_remaining = 0.0
	game._try_station_action()
	check(game.cargo == 2 and game.battery_units == 0, "can withdraw again during shortage")
	game.free()
	var gm = root.get_node("GameManager")
	check(not gm.has_minigame_goal_actions("energy_sort",180,{"attempts":2,"correct":2}), "two visible examples alone cannot qualify")
	return true
