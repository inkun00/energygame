extends SceneTree

const Trial = preload("res://scripts/core/VillageEnergyTrial.gd")
const Rules = preload("res://scripts/core/VillagePlacementRules.gd")
var errors := 0

func check(value: bool, message: String) -> void:
	if not value:
		errors += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var gm = root.get_node("GameManager")
	check(gm.has_method("choose_village_conditions"), "Host can set a village challenge")
	if errors: quit(1); return
	gm.players.clear()
	for i in range(4): gm.players.append({"name": str(i), "is_ai": false, "inventory": {}})
	gm._reset_learning_flow()
	gm._start_team_planning_phase()
	check(not gm.choose_village_conditions("invalid", 0), "unknown weather")
	check(gm.set_plan_reason(0, 0, 1), "choose reason")
	check(not gm.set_plan_reason(0, 1, 0), "reject reason for outdated choice")
	gm.select_team_project(0, 4)
	check(not gm.team_plan.reasons.has(0), "switch clears reason")
	gm.confirm_team_plan(0)
	check(gm.choose_village_conditions("cloud", 1) and gm.team_plan.ready.is_empty(), "new forecast unlocks plans")
	var site = Rules.PLACEMENT_CELLS.solar_field[0]
	check(Rules.resolve_placement(gm.CONSTRUCTION_PROJECTS[0], site, {}, 1) == Rules.INVALID_POSITION, "protected field")
	for i in [1,2,3]:
		var id: int = [0, 0, 1, 4][i]
		var terrain: String = ["", "solar_field", "wind_coast", "riverbank"][i]
		var project: Dictionary = gm.CONSTRUCTION_PROJECTS[id]
		check(Rules.resolve_placement(project, Rules.PLACEMENT_CELLS[terrain][0], {}, i) == Rules.INVALID_POSITION, "reject " + terrain)
		check(Rules.resolve_placement(project, Rules.INVALID_POSITION, {}, i) != Rules.INVALID_POSITION, "retain other sites")
	for weather in ["clear","cloud","wind","calm","heat"]:
		gm.choose_village_conditions(weather, 1)
		for plant in [0,1,4,5,6]:
			gm._grant_first_plant_parts(plant)
			check(Trial.forecast(gm.team_plan.support_recipe_ids, weather).success, "%s plant %d retry" % [weather,plant])
	check(Trial.forecast([0,3],"cloud").night_coverage < 1, "cloud limits storage")
	check(Trial.forecast([1],"calm").day_generation < Trial.forecast([1]).day_generation, "calm")
	check(Trial.forecast([1],"wind").night_generation > Trial.forecast([1]).night_generation, "windy night")
	check(Trial.forecast([],"heat").day_demand > 3, "hot day")
	gm._update_team_plan(80)
	check(not gm.team_plan.active and not gm.choose_village_conditions("clear", 0), "no late changes")
	gm._start_energy_trial()
	check(gm.energy_trial.profile.weather == "heat", "same forecast in trial")
	Trial.advance(gm.energy_trial, 40.0)
	gm.finish_energy_trial(0, true)
	check(gm.village_construction_active and gm.energy_trial_retries == 1, "redesign once")
	gm._start_energy_trial()
	check(gm.energy_trial.profile.weather == "heat" and gm.team_plan.request == 1, "retry keeps same constraints")
	gm._reset_learning_flow()
	check(gm.team_plan.weather == "clear" and gm.team_plan.reasons.is_empty(), "fresh session")
	if not errors: print("[PASS] VillageForecastTest")
	quit(1 if errors else 0)
