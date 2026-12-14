extends RefCounted

const ROOMS = preload("res://scripts/minigames/StandbyRooms.gd")
const HOUSE := "res://assets/third_party/kenney/standby_house/"
const APPLIANCES := "res://assets/models/standby_appliances/"

# KERI, 2011년 전국 대기전력 실측 조사, 붙임 1 (p. 7). See docs/standby-power.md.
# Only standby readings are comparable. All active power values are examples.
const KERI_2011_W := {
	"TV": 1.27, "오디오": 4.42, "전자레인지": 2.19, "프린터": 2.61,
	"전기밥솥": 3.47, "디지털 피아노": 0.48, "카메라 충전기": 0.22,
}

# Each station's offset is measured from its own doorway. Zero standby watts
# marks devices that are always in use, such as the refrigerator or water pump.
const BY_ROOM := {
	"거실": [
		{"offset": 2.2, "name": "음악 재생 스피커", "scene": preload(HOUSE + "speaker.glb"), "standby": 0, "active": 12, "scale": 1.8, "tint": Color("68849c")},
		{"offset": 5.0, "name": "TV", "scene": preload(HOUSE + "televisionModern.glb"), "standby": roundi(KERI_2011_W["TV"]), "active": 55, "scale": 1.65, "tint": Color("334b61"), "tutorial_target": true},
		{"offset": 9.0, "name": "오디오", "scene": preload(HOUSE + "radio.glb"), "standby": roundi(KERI_2011_W["오디오"]), "active": 18, "scale": 1.55, "tint": Color("6c86a0")},
	],
	"주방": [
		{"offset": 1.2, "name": "냉장고", "scene": preload(HOUSE + "kitchenFridge.glb"), "standby": 0, "active": 45, "scale": 1.45, "tint": Color("a9d8dc")},
		{"offset": 4.0, "name": "조리 중 토스터", "scene": preload(HOUSE + "toaster.glb"), "standby": 0, "active": 700, "scale": 1.9, "tint": Color("d3a46d")},
		{"offset": 6.5, "name": "전자레인지", "scene": preload(HOUSE + "kitchenMicrowave.glb"), "standby": roundi(KERI_2011_W["전자레인지"]), "active": 1500, "scale": 1.65, "tint": Color("6e7d91")},
		{"offset": 10.0, "name": "커피머신", "scene": preload(HOUSE + "kitchenCoffeeMachine.glb"), "standby": 2, "active": 800, "scale": 1.75, "tint": Color("b06e45")},
	],
	"침실": [
		{"offset": 4.0, "name": "노트북", "scene": preload(HOUSE + "laptop.glb"), "standby": 2, "active": 35, "scale": 1.85, "tint": Color("547891"), "level": 1.05},
		{"offset": 8.0, "name": "모니터", "scene": preload(HOUSE + "computerScreen.glb"), "standby": 2, "active": 22, "scale": 1.55, "tint": Color("43596c"), "level": 1.05},
	],
	"세탁실": [
		{"offset": 3.0, "name": "세탁기", "scene": preload(HOUSE + "washer.glb"), "standby": 0, "active": 500, "scale": 1.35, "tint": Color("8bc3cc")},
		{"offset": 7.0, "name": "건조기", "scene": preload(HOUSE + "dryer.glb"), "standby": 0, "active": 900, "scale": 1.35, "tint": Color("9ba9b8")},
	],
	"서재": [
		{"offset": 2.8, "name": "프린터", "scene": preload(APPLIANCES + "printer.glb"), "standby": roundi(KERI_2011_W["프린터"]), "active": 48},
		{"offset": 10.5, "name": "문서 세단기", "scene": preload(APPLIANCES + "shredder.glb"), "standby": 2, "active": 120},
	],
	"게임방": [
		{"offset": 2.5, "name": "게임 콘솔", "scene": preload(APPLIANCES + "game_console.glb"), "standby": 3, "active": 75},
		{"offset": 9.8, "name": "레이싱 휠", "scene": preload(APPLIANCES + "racing_wheel.glb"), "standby": 2, "active": 28},
	],
	"음악실": [
		{"offset": 4.0, "name": "디지털 피아노", "scene": preload(APPLIANCES + "digital_piano.glb"), "standby": 2, "active": 30},
		{"offset": 11.0, "name": "기타 앰프", "scene": preload(APPLIANCES + "guitar_amp.glb"), "standby": 3, "active": 45},
	],
	"다이닝룸": [
		{"offset": 3.2, "name": "전기밥솥", "scene": preload(APPLIANCES + "rice_cooker.glb"), "standby": roundi(KERI_2011_W["전기밥솥"]), "active": 650},
		{"offset": 10.2, "name": "정수기", "scene": preload(APPLIANCES + "water_dispenser.glb"), "standby": 0, "active": 85},
	],
	"작업실": [
		{"offset": 3.0, "name": "3D 프린터", "scene": preload(APPLIANCES + "filament_printer.glb"), "standby": 4, "active": 150},
		{"offset": 11.5, "name": "인두기", "scene": preload(APPLIANCES + "soldering_station.glb"), "standby": 2, "active": 60},
	],
	"상영실": [
		{"offset": 2.8, "name": "빔프로젝터", "scene": preload(APPLIANCES + "projector.glb"), "standby": 3, "active": 180},
		{"offset": 10.5, "name": "블루레이 플레이어", "scene": preload(APPLIANCES + "disc_player.glb"), "standby": 2, "active": 16},
	],
	"운동실": [
		{"offset": 3.5, "name": "러닝머신", "scene": preload(APPLIANCES + "treadmill.glb"), "standby": 4, "active": 750},
		{"offset": 10.0, "name": "실내 자전거", "scene": preload(APPLIANCES + "exercise_bike.glb"), "standby": 2, "active": 28},
	],
	"사진실": [
		{"offset": 3.4, "name": "사진 스캐너", "scene": preload(APPLIANCES + "scanner.glb"), "standby": 2, "active": 18},
		{"offset": 11.5, "name": "카메라 충전기", "scene": preload(APPLIANCES + "camera_charger.glb"), "standby": 1, "active": 12},
	],
	"온실": [
		{"offset": 3.0, "name": "식물 재배등", "scene": preload(APPLIANCES + "grow_light.glb"), "standby": 2, "active": 32},
		{"offset": 10.8, "name": "급수 펌프", "scene": preload(APPLIANCES + "water_pump.glb"), "standby": 0, "active": 40},
	],
	"차고": [
		{"offset": 2.8, "name": "공기 압축기", "scene": preload(APPLIANCES + "air_compressor.glb"), "standby": 0, "active": 620},
		{"offset": 8.5, "name": "전동 공구 충전기", "scene": preload(APPLIANCES + "drill_charger.glb"), "standby": 2, "active": 65},
	],
}

static func for_round(round_rng: RandomNumberGenerator) -> Array[Dictionary]:
	var devices: Array[Dictionary] = []
	for room in ROOMS.ROOMS:
		var specs: Array = BY_ROOM[room["name"]]
		var candidates: Array[int] = []
		for i in range(specs.size()):
			if int(specs[i]["standby"]) > 0:
				candidates.append(i)
		var idle_index := -1
		if not candidates.is_empty():
			idle_index = candidates[round_rng.randi_range(0, candidates.size() - 1)]
		for i in range(specs.size()):
			var device: Dictionary = specs[i].duplicate()
			device["room"] = room["name"]
			device["x"] = float(room["start"]) + float(device["offset"])
			device["waste"] = i == idle_index or bool(device.get("tutorial_target", false))
			devices.append(device)
	return devices
