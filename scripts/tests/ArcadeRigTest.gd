extends SceneTree
const Sort = preload("res://scripts/minigames/EnergySourceSort3D.gd")
const Keys = preload("res://scripts/minigames/MiniGameInput.gd")

func _initialize() -> void:
	test.call_deferred()

func test() -> void:
	var errors := 0
	var game := Sort.new()
	root.add_child(game)
	for file in DirAccess.get_files_at("res://assets/models/board_pawns"):
		if not file.ends_with(".glb"): continue
		var worst := 0.0
		for rate in [30,60]:
			game.setup({"char_icon":"res://assets/characters/eco_roster/" + file.get_basename() + ".webp"}, 31)
			var dt: float = 1.0 / rate
			for frame in 2 * rate:
				Keys.release_all()
				if frame >= rate / 4:
					Keys.set_touch(KEY_A if frame < rate / 2 else KEY_D, true)
				game._process(dt)
				game.hero._process(dt)
				if game.lift.visible and game.icon_anchor.visible and game.icon_anchor.position.y < game.lift.position.y + 0.144:
					push_error("Tray intersected lift " + file)
					errors += 1
				if game.hero.rig.grip > 0.99:
					worst = maxf(worst, game.hero.rig.wrist_error)
			Keys.release_all()
		print(file, " peak grip error ", worst)
		if worst > 0.035:
			push_error("Missing grip " + file)
			errors += 1
	game.queue_free()
	await process_frame
	quit(errors)
