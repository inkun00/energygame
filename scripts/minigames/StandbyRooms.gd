extends RefCounted

## Positions are shared by the course geometry, room signs and progress HUD.
const END_X := 198.0
const ROOMS: Array[Dictionary] = [
	{"name": "거실", "start": 0.0, "wall": Color("d9ddca"), "floor": Color("ded2b9"), "windows": [1]},
	{"name": "주방", "start": 12.0, "wall": Color("aacbc1"), "floor": Color("dfccb0"), "windows": [0, 3]},
	{"name": "침실", "start": 24.0, "wall": Color("b7b3d8"), "floor": Color("d7beaa"), "windows": [2]},
	{"name": "세탁실", "start": 36.0, "wall": Color("a8cddd"), "floor": Color("becbd2"), "windows": [3]},
	{"name": "서재", "start": 48.0, "wall": Color("a9b997"), "floor": Color("ceb48c"), "windows": [2]},
	{"name": "게임방", "start": 63.0, "wall": Color("737da7"), "floor": Color("b7acbb"), "windows": []},
	{"name": "음악실", "start": 78.0, "wall": Color("c4a391"), "floor": Color("dbb077"), "windows": [0]},
	{"name": "다이닝룸", "start": 93.0, "wall": Color("dfbe91"), "floor": Color("cfac8c"), "windows": [0, 2]},
	{"name": "작업실", "start": 108.0, "wall": Color("9cadb0"), "floor": Color("c2b39b"), "windows": [3]},
	{"name": "상영실", "start": 123.0, "wall": Color("79778a"), "floor": Color("9d8089"), "windows": []},
	{"name": "운동실", "start": 138.0, "wall": Color("96b9c1"), "floor": Color("d5b687"), "windows": [0, 1]},
	{"name": "사진실", "start": 153.0, "wall": Color("bfa1a9"), "floor": Color("b4a5a0"), "windows": []},
	{"name": "온실", "start": 168.0, "wall": Color("aed2b6"), "floor": Color("c8b48b"), "windows": [0, 1, 2, 3]},
	{"name": "차고", "start": 183.0, "wall": Color("8da0a5"), "floor": Color("b2b5ae"), "windows": [0]},
]

const ASSETS := "res://assets/third_party/kenney/standby_house/"
const FLOOR = preload(ASSETS + "floorFull.glb")
const WALL = preload(ASSETS + "wall.glb")
const WINDOW = preload(ASSETS + "wallWindow.glb")
const DIVIDER = preload(ASSETS + "wallDoorwayWide.glb")
const SOFA = preload(ASSETS + "loungeSofa.glb")
const TV_STAND = preload(ASSETS + "cabinetTelevision.glb")
const FLOOR_LAMP = preload(ASSETS + "lampRoundFloor.glb")
const PLANT = preload(ASSETS + "pottedPlant.glb")
const BOOKCASE = preload(ASSETS + "bookcaseOpen.glb")
const CABINET = preload(ASSETS + "kitchenCabinet.glb")
const BED = preload(ASSETS + "bedSingle.glb")
const SIDE_TABLE = preload(ASSETS + "sideTable.glb")
const TABLE_LAMP = preload(ASSETS + "lampRoundTable.glb")
const CEILING_FAN = preload(ASSETS + "ceilingFan.glb")
const STYLE = preload("res://scripts/minigames/MiniGameVisualStyle.gd")

static func index_at(x_pos: float) -> int:
	for i in range(1, ROOMS.size()):
		if x_pos < float(ROOMS[i].start):
			return i - 1
	return ROOMS.size() - 1

static func build_room(game, index: int) -> void:
	var room := ROOMS[index]
	var left := float(room.start)
	var right := float(ROOMS[index + 1].start) if index + 1 < ROOMS.size() else END_X
	var width := right - left
	# Tiled panels keep the running surface continuous underneath the entire lane.
	for panel in range(4):
		var x := left + panel * width / 4.0
		var floor_tile: Node3D = game._place_model(FLOOR, Vector3(x, -0.02, 1.65), 1.0, 0, "Floor", room.floor)
		floor_tile.scale = Vector3(width / 4.0, 1.0, 3.0)
		var wall_scene := WINDOW if panel in room.windows else WALL
		var wall_panel: Node3D = game._place_model(wall_scene, Vector3(x, 0, -1.35), 2.0, 0, "Wall", room.wall)
		wall_panel.scale.x = width / 4.0
	game._place_model(DIVIDER, Vector3(left, 0, -0.65), 2.0, 90, "RoomDivider", room.wall)
	if index == ROOMS.size() - 1:
		game._place_model(DIVIDER, Vector3(right, 0, -0.65), 2.0, 90, "RoomDivider", room.wall)

	var sign := Label3D.new()
	sign.text = room.name
	sign.position = Vector3(left + width * 0.5, 3.05, -0.8)
	sign.font_size = 40
	sign.pixel_size = 0.006
	sign.outline_size = 8
	sign.modulate = Color("fff1bf")
	game.course_root.add_child(sign)
	_decorate(game, room.name, left)

static func _decorate(game, room_name: String, x: float) -> void:
	# Furniture stays behind the device stations. Wall-mounted landmarks can be
	# seen while approaching a room without looking like additional jump barriers.
	match room_name:
		"거실":
			game._place_model(SOFA, Vector3(x + 2.4, 0, -0.45), 1.3, 180, "Sofa")
			game._place_model(TV_STAND, Vector3(x + 4.9, 0, -0.7), 1.2, 0, "TvCabinet")
			game._place_model(FLOOR_LAMP, Vector3(x + 10.6, 0, -0.65), 1.35, 0, "LivingLamp")
			game._place_model(PLANT, Vector3(x + 0.8, 0, -0.65), 1.35, 0, "LivingPlant")
		"주방":
			for offset in [1.0, 4.7, 11.0]:
				game._place_model(CABINET, Vector3(x + offset, 0, -0.65), 1.2, 0, "KitchenCabinet")
		"침실":
			game._place_model(BED, Vector3(x + 1.8, 0, -0.55), 1.25, 90, "Bed")
			game._place_model(SIDE_TABLE, Vector3(x + 6, 0, -0.55), 1.25, 0, "SideTable")
			game._place_model(TABLE_LAMP, Vector3(x + 6, 0.5, -0.55), 1.1, 0, "BedLamp")
			game._place_model(BOOKCASE, Vector3(x + 10.4, 0, -0.65), 1.3, 0, "Bookcase")
			game._place_model(CEILING_FAN, Vector3(x + 9, 3.3, -0.2), 1.35, 0, "CeilingFan")
		"세탁실":
			_box(game, Vector3(x + 7.6, 1.96, -1.12), Vector3(4.7, 0.05, 0.06), Color("71858c"))
			for i in range(4):
				var cloth_color: Color = [Color("f3ca8e"), Color("9db6cb"), Color("dba5a0"), Color("ece5cf")][i]
				_box(game, Vector3(x + 5.9 + i, 1.59, -1.08), Vector3(0.63, 0.73, 0.06), cloth_color)
		"서재":
			for offset in [1.2, 2.1, 9.1, 10.0, 10.9]:
				game._place_model(BOOKCASE, Vector3(x + offset, 0, -0.73), 2.15, 0, "Bookcase")
			game._place_model(FLOOR_LAMP, Vector3(x + 7, 0, -0.8), 1.9, 0, "LivingLamp")
		"게임방":
			# A pair of pixel-art invaders on the wall above the consoles.
			for offset in [2.5, 10.0]:
				var origin := Vector3(x + offset, 1.9, -1.16)
				for side in [-1, 1]:
					_box(game, origin + Vector3(side * 0.40, 0.25, 0), Vector3(0.18, 0.25, 0.07), Color("8be0da"))
					_box(game, origin + Vector3(side * 0.58, -0.12, 0), Vector3(0.18, 0.34, 0.07), Color("8be0da"))
					_box(game, origin + Vector3(side * 0.23, 0.01, 0.06), Vector3(0.15, 0.13, 0.06), Color("443d60"))
				_box(game, origin, Vector3(1.03, 0.30, 0.07), Color("8be0da"))
			game._place_model(SOFA, Vector3(x + 8.5, 0, -0.5), 1.6, 180, "GamingCouch", Color("a79acb"))
		"음악실":
			# Stepped acoustic panels repeat the silhouette of a sound level meter.
			var heights := [0.55, 0.86, 1.28, 1.6, 1.15, 0.76, 0.46]
			for i in range(heights.size()):
				var h: float = heights[i]
				_box(game, Vector3(x + 5.0 + i * 0.68, 1.3, -1.1), Vector3(0.48, h, 0.16), Color("8e5d47"))
			game._place_model(SIDE_TABLE, Vector3(x + 13.1, 0, -0.65), 1.6, 0, "SideTable")
		"다이닝룸":
			_box(game, Vector3(x + 7.5, 0.8, -0.70), Vector3(3.0, 0.14, 0.64), Color("956741"))
			for offset in [6.25, 8.75]:
				_box(game, Vector3(x + offset, 0.4, -0.7), Vector3(0.14, 0.8, 0.42), Color("835e48"))
			game._place_model(PLANT, Vector3(x + 7.4, 0.87, -0.70), 0.84, 0, "Centerpiece")
			for offset in [5.1, 9.4]:
				game._place_model(SIDE_TABLE, Vector3(x + offset, 0, -0.60), 1.0, 0, "SideTable")
		"작업실":
			_box(game, Vector3(x + 7.6, 1.49, -1.14), Vector3(3.7, 1.55, 0.12), Color("a27d56"))
			for i in range(4):
				var pos := Vector3(x + 6.45 + i * 0.75, 1.5, -1.0)
				_box(game, pos, Vector3(0.10, 0.71, 0.10), Color("655649"))
				_box(game, pos + Vector3(0.06, 0.34, 0), Vector3(0.40, 0.16, 0.14), Color("b1c3bf"))
			game._place_model(CABINET, Vector3(x + 6.4, 0, -0.70), 1.7, 0, "ToolCabinet", Color("8ea4a6"))
		"상영실":
			_box(game, Vector3(x + 7.5, 1.46, -1.14), Vector3(4.25, 2.10, 0.12), Color("463a50"))
			_box(game, Vector3(x + 7.5, 1.46, -1.05), Vector3(3.98, 1.85, 0.09), Color("eddfc6"))
			for offset in [6.2, 9.25]:
				game._place_model(SOFA, Vector3(x + offset, 0, -0.43), 1.6, 180, "CinemaSeat", Color("ae5a66"))
		"운동실":
			for offset in [9.6, 12.5]:
				_box(game, Vector3(x + offset, 1.14, -1.06), Vector3(0.16, 2.2, 0.15), Color("916344"))
			for rung in range(6):
				_box(game, Vector3(x + 11.05, 0.38 + rung * 0.31, -1.04), Vector3(2.94, 0.075, 0.13), Color("c49a68"))
		"사진실":
			_box(game, Vector3(x + 7.3, 2.17, -1.14), Vector3(7.5, 0.045, 0.06), Color("594f55"))
			for i in range(5):
				var pos := Vector3(x + 4.4 + i * 1.45, 1.72, -1.07)
				var print_color: Color = [Color("739e9c"), Color("bb8169"), Color("837fa7")][i % 3]
				_box(game, pos, Vector3(0.85, 0.91, 0.07), Color("f4e6cf"))
				_box(game, pos + Vector3(0, 0.065, 0.05), Vector3(0.70, 0.64, 0.06), print_color)
		"온실":
			for i in range(6):
				var size := 1.3 + 0.45 * (i % 3)
				game._place_model(PLANT, Vector3(x + 1.3 + i * 2.35, 0, -0.75), size, 0, "GreenhousePlant", Color("99bd83"))
		"차고":
			_box(game, Vector3(x + 8.6, 1.18, -1.16), Vector3(5.1, 2.36, 0.15), Color("778e95"))
			for i in range(6):
				_box(game, Vector3(x + 8.6, 0.2 + i * 0.37, -1.05), Vector3(4.78, 0.05, 0.08), Color("a6b5b3"))
			_box(game, Vector3(x + 8.6, 0.65, -0.95), Vector3(0.54, 0.09, 0.12), Color("4a575a"))

static func _box(game, center: Vector3, size: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var prop := MeshInstance3D.new()
	prop.mesh = mesh
	prop.material_override = STYLE.material(color)
	prop.position = center
	game.course_root.add_child(prop)
