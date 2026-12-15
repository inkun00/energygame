extends SceneTree

const Hydro = preload("res://scripts/minigames/HydroGateRun3D.gd")
var faults := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, detail: String) -> void:
	if not ok:
		if faults < 10: push_error(detail)
		faults += 1

func run() -> void:
	var game := Hydro.new()
	root.add_child(game)
	game.set_process(false)
	for gate in 3:
		for hz in [30,60]:
			for reduced in [false,true]:
				exercise(game,gate,hz,reduced)
	game.setup({"index":0},71)
	game.water_level = 15
	game.selected_gate = 2
	for tap in 4: game._tap_selected_gate()
	game._animate_world(0.2)
	check(game.open_gate == -1 and not game.city_light.visible and game.current.discharge == 0,"Dry gate cannot power the city")
	game.queue_free()
	await process_frame
	print("HydroCurrent 3 gates × 2 time steps × 2 effect modes, faults=",faults)
	quit(1 if faults else 0)

func exercise(game, gate: int, hz: int, reduced: bool) -> void:
	game.setup({"index":0},71)
	game.set_practice_mode(true)
	game.action_fx.reduced = reduced
	game.water_level = 95.0
	game.selected_gate = gate
	var integrated := 0.0
	var expected := 0.0
	var dt := 1.0/hz
	for tap in 3: game._tap_selected_gate()
	check(game.open_gate == gate, "A wet gate opens")
	var peak := 0.0
	for tick in range(2*hz):
		var previous: float = game.turbine.rotation.z
		if tick == int(0.6*hz):
			game._close_open_gate(true)
			game.set_running(false)
		if game.running:
			expected += game.power_for_gate(game.water_level,game.open_gate)*dt/3.6
			game._advance_simulation(dt)
		game._animate_world(dt)
		check(angle_difference(previous,game.turbine.rotation.z) <= 0.00001,"Runner may coast but cannot reverse")
		peak = maxf(peak,game.current.discharge)
		if tick == 0:
			check(not game.city_light.visible and game.current.discharge == 0,"Jet must reach blades before spray or generation")
		if reduced:
			check(not game.spray.any(func(p):return p.visible), "Reduced effects suppress mist")
		integrated += game.current.energy*dt/3.6
		check(absf(integrated-game.generated_kwh) < 0.00001, "MW time integral differs from kWh")
	check(peak > 0 and absf(game.generated_kwh-expected)<0.00001,"All admitted energy delivered, including end of practice")
	check(game.current.discharge == 0 and game.turbine_speed == 0 and not game.city_light.visible and not game.current.fall.visible, "Close drains channel and settles runner")
	check(not game.spray.any(func(p):return p.visible) and not game.current.wakes.any(func(p):return p.visible), "No residual spray or rings")
