extends SceneTree

# Exercise the real simulation without building thousands of 3D scenes.
# Each digit is the lever to visit in the corresponding five-second period.
const HYDRO = preload("res://scripts/minigames/HydroGateRun3D.gd")
const ROUTES := {
	"lower": "000000", "middle": "111111", "upper": "222222",
	"no_lower": "222121", "no_middle": "022222", "no_upper": "011111", "all": "022121"
}
const FPS := 30
var failures := 0

func _initialize() -> void:
	for s in 3:
		var best := {}
		for route in ROUTES:
			best[route] = -1
			for start in [68,73,76,80,84,87,90]:
				for stop in [0,60,68,74,81,84,87]:
					for extra in [false,true]:
						var path: String = "022020" if extra and route == "no_middle" else ROUTES[route]
						var result := trial(s, path, start, stop, extra)
						if result.is_empty():
							failures += 1
						elif result.qualified:
							best[route] = maxi(best[route], result.score)
		print("Best eligible scores (-1 = none), seed ", s, " ", best)
		for route in ["upper", "no_lower", "no_middle", "all"]:
			if best[route] < 0:
				push_error("Hydro: no eligible run for %s on seed %d" % [route, s])
				failures += 1
		for route in ROUTES:
			if route != "all" and best.all <= best[route] + 35:
				push_error("Hydro: %s rivals the full route on seed %d" % [route,s])
				failures += 1
	print("HydroStrategySweep 2058 trials, failures=", failures)
	for timing in [[0.5, 0.35], [0.6, 0.25], [0.6, 0.35]]:
		var passed := 0
		for s in 15:
			if paced_trial(s, timing[0], timing[1]):
				passed += 1
			else:
				failures += 1
		print("Reaction and tap interval ", timing, " completed with five deliveries ", passed, "/15")
	quit(1 if failures else 0)

# Reproduce the original slow-input probe at the UI's fixed simulation rate.
# React separately to movement, landing, water reaching the lever and closing.
func paced_trial(s: int, reaction: float, interval: float) -> bool:
	const STEP := 1.0 / 60.0
	const ROUTE := [0, 2, 1, 2, 1]
	var game := HYDRO.new()
	game.running = true
	game.hero_y = HYDRO.platform_height(0)
	game.water_level = HYDRO.initial_level_for_seed(s)
	game.rain_seed = s
	var stage := 0
	var jump_from := 0
	var move_at := reaction
	var tap_at := INF
	var close_at := INF
	for tick in 1800:
		var period := int(tick / (60 * HYDRO.SUPPLY_PERIOD))
		var gate: int = ROUTE[stage]
		var floor_before := game.hero_floor_index
		if floor_before >= 0: jump_from = floor_before
		var axis := 0.0
		var jump := false
		if game.elapsed >= move_at and game.selected_gate != gate:
			match gate:
				0: axis = -1.0
				1: axis = 1.0 if game.hero_x < HYDRO.LEVER_X[1] else 0.0
				2:
					jump = floor_before in [0, 1]
					axis = 1.0 if jump_from == 0 else -1.0
		game._advance_hero(STEP, axis, jump)
		if floor_before < 0 and game.hero_floor_index >= 0:
			move_at = game.elapsed + reaction
		if game.open_gate >= 0:
			var done := game.city_supply.period == period and game.city_supply.fulfilled
			var leave := (stage == 0 and (done or period > 0)) or (stage == 1 and period >= 3) \
				or (stage == 2 and (done or game.water_level < 66 or period >= 4)) or (stage == 3 and period >= 5)
			if leave and close_at == INF: close_at = game.elapsed + reaction
			if game.elapsed >= close_at:
				game._close_open_gate(true)
				stage += 1
				move_at = game.elapsed + reaction
				close_at = INF
		elif game.selected_gate == gate and game.water_level > HYDRO.GATE_LEVELS[gate] + 1.0:
			if tap_at == INF: tap_at = game.elapsed + reaction
			if game.elapsed + 0.0001 >= tap_at:
				game._tap_selected_gate()
				tap_at = INF if game.open_gate >= 0 else game.elapsed + interval
		game._advance_simulation(STEP)
		if game.overflowed: break
	var ok := not game.overflowed and game.city_supply.deliveries == 5 and game.managed_closures > 0
	if not ok:
		push_error("Seed %d (%.2f/%.2f) ended at %.2fs with %d deliveries" % [
			s, reaction, interval, game.elapsed, game.city_supply.deliveries])
	game.free()
	return ok

func trial(s: int, path: String, start: int, stop: int, extra: bool) -> Dictionary:
	var game := HYDRO.new()
	game.running = true
	game.hero_y = HYDRO.platform_height(0)
	game.water_level = HYDRO.initial_level_for_seed(s)
	game.rain_seed = s
	var high_open := false
	var jump_from := 0
	for tick in FPS * 30:
		var period := int(tick / (FPS * HYDRO.SUPPLY_PERIOD))
		var gate := int(path[period])
		if game.hero_floor_index >= 0:
			jump_from = game.hero_floor_index
		var axis := 0.0
		var jump := false
		match gate:
			2:
				jump = game.hero_floor_index in [0,1]
				if jump_from == 1 or (jump_from == 2 and game.selected_gate != gate): axis = -1.0
				elif jump_from == 0: axis = 1.0
			1:
				jump = game.hero_floor_index == 0
				if game.hero_x < HYDRO.LEVER_X[1]: axis = 1.0
			0:
				if game.hero_floor_index == 2: axis = 1.0
				elif game.hero_floor_index == 1: axis = -1.0
				elif game.hero_floor_index == 0 and game.hero_x > 0.45: axis = -1.0
				elif game.hero_floor_index == -1 and game.hero_y < HYDRO.platform_height(1): axis = -1.0
		var rebuild := (period == 3 or (extra and period == 1)) and game.water_level <= stop
		var leave_first := period == 0 and tick >= 3 * FPS
		if game.open_gate >= 0 and (gate != game.open_gate or rebuild or leave_first):
			game._close_open_gate(true)
		game._advance_hero(1.0/FPS, axis, jump)
		if game.open_gate < 0 and game.selected_gate == gate and tick % 5 == 0:
			var tap := game.water_level >= start
			if period == 0: tap = gate == 0 and not leave_first
			if period == 3: tap = game.water_level >= maxi(stop+3, start)
			if period == 5: tap = game.water_level > HYDRO.GATE_LEVELS[gate]+1
			if tap:
				game._tap_selected_gate()
				if game.open_gate >= 0 and game.water_level >= 70: high_open = true
		game._advance_simulation(1.0/FPS)
		if game.overflowed: break
	game.finalize_generation_score()
	var result := {"score":game.awarded_points, "qualified":not game.overflowed and high_open and game.managed_closures >= 1}
	game.free()
	return result
