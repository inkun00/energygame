extends Node

## GameManager: 4인 보드게임 핵심 세션 및 턴 상태 머신 (Singleton)

signal turn_changed(current_player_idx)
signal player_moved(player_idx, from_tile, to_tile)
signal player_state_changed(player_idx)
signal dice_rolled(player_idx, value)
signal dice_input_time_changed(player_idx, remaining_seconds)
signal quiz_requested(player_idx, quiz_data)
signal quiz_response_window_changed
signal quiz_resolved(player_idx, is_correct)
signal spectator_quiz_bonus_resolved(observer_idx, target_idx, is_correct, bonus_score)
signal game_over(rankings)
signal status_message_posted(msg)
signal kingdom_progress_changed(projects_built, total_projects, kingdom_health)
signal player_inventory_changed(player_idx, inventory)
signal tile_item_collected(tile_index, player_idx, item_id)
signal special_skill_activated(player_idx, target_index, skill)
signal special_skill_completed(player_idx)
signal village_construction_started(inventory)
signal village_construction_changed(inventory, projects_built, kingdom_health)
signal game_time_changed(remaining_seconds, total_seconds)
signal lap_completed(player_idx, lap_number, rank, reward_count)
signal lap_reward_requested(player_idx, rank, reward_count)
signal lap_reward_completed(player_idx, selected_items)
signal open_market_state_changed(state)
signal minigame_started(game_data)
signal minigame_submission_changed(state)
signal minigame_finished(results)
signal adventure_preparation_changed(state)
signal tutorial_turn_finished
signal component_choice_changed(state)
signal team_plan_changed(state)
signal energy_trial_changed(state)

const VillageChallenge = preload("res://scripts/core/VillageChallenge.gd")
const EnergyTrial = preload("res://scripts/core/VillageEnergyTrial.gd")
var component_choices: Dictionary = {}
var component_choice_serial := 0
var team_plan: Dictionary = {"active": false, "remaining": 20.0, "choices": {}, "ready": {}, "weather": "clear", "request": 0, "reasons": {}}
var energy_trial: Dictionary = {}
var energy_trial_retries := 0
var previous_energy_trial: Dictionary = {}
var _learning_update_remaining := 0.0
var _village_result_finalized := false

# Session-only guided practice. Never replicated or persisted; normal setup and
# leaving the board both clear it before another adventure can start.
var guided_tutorial_active := false
var guided_tutorial_step := ""
var local_minigame_practice_round_id := -1

enum TurnState {
	WAIT_ACTION,
	ROLLING_DICE,
	PLAYER_MOVING,
	TILE_EVENT,
	RESOLVING_QUIZ,
	RESOLVING_MINIGAME,
	TURN_END,
	GAME_OVER
}

enum OpenMarketPhase {
	INACTIVE,
	OFFERING,
	TAKING
}

const DICE_ROLL_ANIMATION_SECONDS := 1.10
const PLAYER_DICE_INPUT_SECONDS := 20.0
const AI_SPECIAL_SKILL_USE_CHANCE := 0.5
const AI_POST_SPECIAL_ACTION_DELAY_SECONDS := 1.0
const AI_VILLAGE_BUILD_DELAY_SECONDS := 0.75
const OPEN_MARKET_OFFER_SECONDS := 20.0
const OPEN_MARKET_TAKE_SECONDS := 20.0
const OPEN_MARKET_AI_ACTION_SECONDS := 0.55
# AI가 문제를 읽고 답을 고르는 시간을 기존 3.9초보다 5초 늘렸습니다.
const AI_QUIZ_THINK_SECONDS := 8.9
const AI_WAIT_ACTION_RECOVERY_SECONDS := 4.0
const AI_QUIZ_RECOVERY_GRACE_SECONDS := 2.0
const MAX_PLAYER_COUNT := 4
const DEFAULT_GAME_DURATION_SECONDS := 600
const MIN_GAME_DURATION_SECONDS := 60
const REQUIRED_TEAM_QUIZ_CORRECT := 4
const VILLAGE_RECOVERY_TARGET := 70
const CONSTRUCTION_COMPLETION_REWARD := 5
const TEAM_MATERIAL_REWARD := 2
const QUIZ_CORRECT_SCORE := 10
const SPECTATOR_QUIZ_BONUS_SCORE := QUIZ_CORRECT_SCORE / 2
const QUIZ_PEER_GRACE_SECONDS := 5.0
const MINIGAME_DURATION_SECONDS := 30.0
const MINIGAME_SUBMISSION_GRACE_SECONDS := 1.0
const MINIGAME_READY_COUNTDOWN_SECONDS := 3.0
const MINIGAME_RESULTS_SECONDS := 8.0
const MINIGAME_SCORE_LIMIT := 5000
const MINIGAME_NETWORK_CLOCK_TOLERANCE_SECONDS := 0.5
const MINIGAME_NETWORK_EVENT_LIMIT := 4096
const MINIGAME_RANK_REWARDS: Array[int] = [20, 10, 5, 1]
const MINIGAME_TEAM_PARTS := {
	"solar_align": "solar_panel", "wind_rhythm": "wind_blade", "hydro_gate": "hydro_turbine",
	"grid_balance": "smart_grid", "battery_relay": "battery", "heat_leak": "insulation",
	"standby_hunt": "smart_grid", "energy_sort": "recycled_composite", "eco_commute": "fast_charge_module"
}
const VILLAGE_PLACEMENT_RULES = preload("res://scripts/core/VillagePlacementRules.gd")
const STANDBY_POWER_HUNT = preload("res://scripts/minigames/StandbyPowerHunt3D.gd")
const SMART_GRID_BALANCE = preload("res://scripts/minigames/SmartGridBalance3D.gd")
const HYDRO_GATE_RUN = preload("res://scripts/minigames/HydroGateRun3D.gd")
const ENERGY_SOURCE_SORT = preload("res://scripts/minigames/EnergySourceSort3D.gd")
const BATTERY_SHUTTLE = preload("res://scripts/minigames/BatteryShuttle3D.gd")
const SHARED_SCHOOL_BUS = preload("res://scripts/minigames/SharedSchoolBus3D.gd")
const HEAT_LEAK_DASH = preload("res://scripts/minigames/HeatLeakDash3D.gd")
const MINIGAME_DEFINITIONS := {
	"solar_align": {
		"id": "solar_align", "icon": "☀️", "title": "태양광 패널 대시",
		"objective": "햇빛을 향한 패널 경로로 달리면서 발전 설비와 장애물을 피하세요.",
		"lesson": "패널이 햇빛을 정면으로 받을수록 발전량이 늘어요.",
		"input_hint": "A/D 이동 · Space 점프", "accent": "ffd45c",
		"controls": [
			{"key": "A / D (← / →)", "action": "좌우 레인 이동"},
			{"key": "Space (W / ↑)", "action": "지형물·바위 뛰어넘기"}
		],
		"tip": "태양의 위치(좌/중/우)를 보고 5초마다 변하는 햇빛 각도에 맞춰 올바른 차선으로 미리 이동하세요!"
	},
	"wind_rhythm": {
		"id": "wind_rhythm", "icon": "🌬️", "title": "풍력 터빈 파일럿",
		"objective": "터빈을 풍향에 맞춰 발전하고 위험 돌풍에서는 브레이크로 장비를 보호하세요.",
		"lesson": "풍력 터빈은 바람을 정면으로 받을 때 발전량이 커지고, 지나치게 강한 바람에서는 안전을 위해 멈춥니다.",
		"input_hint": "A/D 회전 · Space 브레이크", "accent": "73d8ff",
		"controls": [
			{"key": "A / D (← / →)", "action": "풍력 터빈 좌우 회전"},
			{"key": "Space", "action": "돌풍 경보 시 브레이크 작동"}
		],
		"tip": "평소에는 바람 방향에 날개를 맞추고, 화면에 돌풍 경보(적색)가 뜨면 즉시 [Space]를 눌러 멈추세요!"
	},
	"grid_balance": {
		"id": "grid_balance", "icon": "⚡", "title": "스마트그리드 시티 컨트롤",
		"objective": "도시에 필요한 만큼 전기를 보내세요. 공급과 수요의 간격이 작을수록 좋아요.",
		"lesson": "전력망은 매 순간 생산량과 소비량이 균형을 이뤄야 도시가 안정적으로 작동합니다.",
		"input_hint": "W/S 또는 ↑/↓ 공급 조절", "accent": "78f0bd",
		"controls": [
			{"key": "W / ↑ (누름)", "action": "누르는 동안 공급을 연속으로 증가"},
			{"key": "S / ↓ (누름)", "action": "누르는 동안 공급을 연속으로 감소"}
		],
		"tip": "변하는 수요선을 보며 W/S를 길게 누르거나 떼어 공급선을 부드럽게 맞추세요. 두 선의 간격이 작을수록 점수가 높아집니다!"
	},
	"standby_hunt": {
		"id": "standby_hunt", "icon": "🔌", "title": "대기전력 플러그 레이스",
		"objective": "거실에서 차고까지 방을 지나며 대기 중인 기기의 플러그를 뽑아 0 W로 만드세요.",
		"lesson": "꺼진 기기의 플러그를 뽑으면 대기전력이 0 W가 됩니다. 작동 중인 스피커·토스터·냉장고 등의 전원을 끄면 안 됩니다.",
		"input_hint": "A/D 이동 · W/↑ 점프 · Space 플러그 뽑기", "accent": "ff9f68",
		"controls": [
			{"key": "A / D (← / →)", "action": "집 안 달리기"},
			{"key": "W / ↑", "action": "소파·가구 뛰어넘기"},
			{"key": "Space", "action": "기기 앞에서 플러그 뽑기"}
		],
		"tip": "방마다 기기가 달라요. ‘대기 중’이면 플러그를 뽑고, ‘사용 중’이면 그대로 지나가세요."
	},
	"hydro_gate": {
		"id": "hydro_gate", "icon": "💧", "title": "수력 발전 낙차 타이밍",
		"objective": "비 예보를 보고 발판을 달리고 점프해 수문에 도착하세요. 연타로 열고 직접 닫아 낙차를 지키며 발전하되, 넘치면 게임 오버!",
		"lesson": "수면과 터빈 출구의 낙차와 물의 유량이 발전량을 결정합니다. 방류를 오래 하면 물이 줄어 다음 발전의 낙차가 작아지고, 폭우 전에 너무 늦게 열면 넘칩니다.",
		"input_hint": "A/D 이동 · W 점프 · Space 연타로 개방 · E 닫기", "accent": "58bfff",
		"controls": [
			{"key": "A / D (← / →)", "action": "발판 좌우 이동"},
			{"key": "W / ↑", "action": "상하 발판 점프"},
			{"key": "Space (연타)", "action": "수문 레버 앞에서 수문 개방"},
			{"key": "E", "action": "개방된 수문 닫기 (물 모으기)"}
		],
		"tip": "발전량은 낙차와 유량에 함께 달려 있어요. 높은 수문이 늘 유리하지는 않아요. 수위와 비 예보를 보고, 넘치기 전에 열어요."
	},
	"energy_sort": {
		"id": "energy_sort", "icon": "⚡", "title": "에너지 배송 레이스",
		"objective": "에너지 물건을 보고 알맞은 곳으로 달려요. 왼쪽은 자연에서 다시 얻는 에너지, 오른쪽은 곧 다시 생기지 않는 화석연료예요.",
		"lesson": "햇빛·바람·물은 자연에서 다시 얻어요. 석탄·석유·천연가스는 생기는 데 아주 오래 걸려서, 쓰는 만큼 곧 다시 생기지 않아요.",
		"input_hint": "A/← 왼쪽 배송 · D/→ 오른쪽 배송", "accent": "9bea72",
		"controls": [
			{"key": "A / ←", "action": "왼쪽 배송장 (재생에너지: 햇빛·바람·물)"},
			{"key": "D / →", "action": "오른쪽 배송장 (화석연료: 석탄·석유·가스)"}
		],
		"tip": "처음에 맞히면 +90점, 틀리면 -30점이에요. 틀린 물건은 이유를 읽고 다시 골라요. 고친 답은 점수 없이 연습해요."
	},
	"battery_relay": {
		"id": "battery_relay", "icon": "🔋", "title": "배터리 에너지 왕복",
		"objective": "햇빛이 강해 전기가 남으면 왼쪽 태양광에서 가운데 배터리로 옮기세요. 흐려서 부족할 때는 배터리 전기를 오른쪽 도시로 보내세요.",
		"lesson": "배터리는 남는 전기를 저장하고, 태양광 발전이 줄어 필요한 전기가 부족할 때 저장 전기를 공급합니다.",
		"input_hint": "A/← 왼쪽 이동 · D/→ 오른쪽 이동", "accent": "c6ff67",
		"controls": [
			{"key": "A / ←", "action": "왼쪽 태양광 발전소 이동"},
			{"key": "D / →", "action": "오른쪽 도시 전력망 이동"}
		],
		"tip": "빈 배터리에 먼저 저장해요(+20점). 흐려서 전기가 부족할 때 도시로 보내요(+80점). 맑을 때는 저장 전기를 아껴요."
	},
	"eco_commute": {
		"id": "eco_commute", "icon": "🚌", "title": "함께 타는 통학 버스",
		"duration": 60.0,
		"objective": "60초 동안 45인승 버스를 운전하세요. 뛰어오는 학생을 기다려 더 태울지, 다음 정류장으로 출발할지 선택하고 학교에 정확히 정차하세요!",
		"lesson": "같은 길을 가는 버스에 여러 명이 함께 타면 운행 에너지를 나눠 써 1인당 사용량이 줄어듭니다.",
		"input_hint": "D 길게 전진 · A 길게 후진 · S 정차 · Space 탑승", "accent": "57e3a0",
		"controls": [
			{"key": "D / → (누름)", "action": "버스 전진 가속"},
			{"key": "A / ← (누름)", "action": "버스 후진 가속"},
			{"key": "S / ↓", "action": "브레이크 및 정차"},
			{"key": "Space", "action": "정류장 정차 후 학생 탑승"}
		],
		"tip": "정류장에 멈춰 학생을 최대한 태우고, 60초 안에 학교 노란 구역에 정확히 멈춰 승객을 모두 하차시키세요!"
	},
	"heat_leak": {
		"id": "heat_leak", "icon": "❄️", "title": "여름 냉방 창문 대시",
		"objective": "에어컨을 켠 여름 교실에서 열린 창문을 찾으세요. 달려가 Space로 닫으면 더운 공기가 멈추고 냉방 에너지 낭비가 줄어듭니다!",
		"lesson": "에어컨을 사용할 때 창문이 열려 있으면 더운 바깥 공기가 계속 들어와 실내 온도를 낮추는 데 전기가 더 듭니다. 창문을 닫으면 냉방 효율이 높아집니다.",
		"input_hint": "A/D 달리기 · 열린 창문 앞에서 Space", "accent": "5ecff2",
		"controls": [
			{"key": "A / D (← / →)", "action": "교실 좌우 이동"},
			{"key": "Space", "action": "열린 창문 앞에서 창문 닫기"}
		],
		"tip": "이 교실은 밖이 덥고 에어컨이 켜져 있어요. 열린 창문을 빨리 닫으면 최대 +110점이에요. 이미 닫힌 창문은 그대로 둬요."
	}
}
# 게임 종료 시 누적 이동 거리 1~4위가 받는 일반 에너지입니다.
# 이 에너지는 최종 순위 계산 전에 지급되어 실제 순위에 반영됩니다.
const MOVEMENT_END_REWARDS: Array[int] = [20, 15, 10, 5]
const SPECIAL_SKILLS_BY_ICON := {
	"res://assets/characters/eco_roster/captain_eco.webp": {"id": "eco_dash", "name": "자연의 돌진", "description": "자연의 길을 열어 앞쪽 1~5칸 타일로 즉시 이동합니다.", "cost": 3, "target_type": "tile", "effect": "move", "range": 5},
	"res://assets/characters/eco_roster/fairy_sparky.webp": {"id": "starlight_charge", "name": "별빛 충전", "description": "자신의 일반 에너지를 3 충전합니다.", "cost": 3, "target_type": "self", "effect": "energy_boost", "amount": 3},
	"res://assets/characters/eco_roster/water_popo.webp": {"id": "purifying_wave", "name": "정화의 물결", "description": "자신에게 방패와 일반 에너지 1을 부여합니다.", "cost": 3, "target_type": "self", "effect": "purify", "amount": 1},
	"res://assets/characters/eco_roster/bear_pongi.webp": {"id": "forest_supply", "name": "숲의 보급", "description": "자신의 개인 보관함에 무작위 건설 재료 1개를 보급합니다.", "cost": 4, "target_type": "self", "effect": "material_supply", "amount": 1},
	"res://assets/characters/eco_roster/solar_fox_sol.webp": {"id": "solar_charge", "name": "태양 충전", "description": "자신의 일반 에너지를 4 충전합니다.", "cost": 3, "target_type": "self", "effect": "energy_boost", "amount": 4},
	"res://assets/characters/eco_roster/wind_rabbit_bori.webp": {"id": "wind_path", "name": "바람길 질주", "description": "바람길을 타고 앞쪽 1~7칸 타일로 즉시 이동합니다.", "cost": 3, "target_type": "tile", "effect": "move", "range": 7},
	"res://assets/characters/eco_roster/recycle_raccoon_ringo.webp": {"id": "recycle_salvage", "name": "재활용 회수", "description": "선택한 미획득 타일의 건설 재료를 회수합니다.", "cost": 3, "target_type": "tile", "effect": "collect_material"},
	"res://assets/characters/eco_roster/earth_turtle_tori.webp": {"id": "earth_barrier", "name": "대지 방벽", "description": "자신에게 다음 미끄럼틀이나 오답 후퇴를 막는 방패를 부여합니다.", "cost": 3, "target_type": "self", "effect": "shield"},
	"res://assets/characters/eco_roster/lightning_bird_pika.webp": {"id": "lightning_leap", "name": "번개 도약", "description": "번개처럼 앞쪽 1~9칸 타일로 즉시 이동합니다.", "cost": 4, "target_type": "tile", "effect": "move", "range": 9},
	"res://assets/characters/eco_roster/mushroom_cat_momo.webp": {"id": "mycelium_harvest", "name": "균사체 채집", "description": "선택한 미획득 타일의 건설 재료를 채집합니다.", "cost": 3, "target_type": "tile", "effect": "collect_material"}
}
const DEFAULT_SPECIAL_SKILL := {"id": "eco_dash", "name": "자연의 돌진", "description": "앞쪽 1~5칸 타일로 즉시 이동합니다.", "cost": 3, "target_type": "tile", "effect": "move", "range": 5}
const ITEM_DEFINITIONS := {
	"solar_panel": {"name": "태양광 패널", "icon": "☀️", "asset": "res://assets/items/solar_panel.webp"},
	"wind_blade": {"name": "풍력 터빈 날개", "icon": "🌬️", "asset": "res://assets/items/wind_blade.webp"},
	"battery": {"name": "에너지 저장 배터리", "icon": "🔋", "asset": "res://assets/items/battery.webp"},
	"insulation": {"name": "고효율 단열재", "icon": "🏠", "asset": "res://assets/items/insulation.webp"},
	"smart_grid": {"name": "스마트 그리드 코어", "icon": "🔌", "asset": "res://assets/items/smart_grid.webp"},
	"hydro_turbine": {"name": "수력 터빈", "icon": "💧", "asset": "res://assets/items/hydro_turbine.webp"},
	"geothermal_core": {"name": "지열 교환 코어", "icon": "♨️", "asset": "res://assets/items/geothermal_core.webp"},
	"tidal_generator": {"name": "조력 발전 기어", "icon": "🌊", "asset": "res://assets/items/tidal_generator.webp"},
	"reactor_control_core": {"name": "원자로 제어 코어", "icon": "⚛️", "asset": "res://assets/items/reactor_control_core.webp"},
	"recycled_composite": {"name": "재생 복합소재", "icon": "♻️", "asset": "res://assets/items/recycled_composite.webp"},
	"fast_charge_module": {"name": "고속 충전 모듈", "icon": "🔋", "asset": "res://assets/items/fast_charge_module.webp"}
}
const CONSTRUCTION_PROJECTS := [
	{"name": "태양광 발전소", "image": "res://assets/buildings/solar_power_plant.webp", "requirements": {"solar_panel": 2, "smart_grid": 1}, "terrains": ["solar_field"], "terrain_label": "햇빛 초원", "health": 35, "message": "햇빛으로 전기를 만드는 태양광 발전소가 완공됐습니다!"},
	{"name": "풍력 발전단지", "image": "res://assets/buildings/wind_power_complex.webp", "requirements": {"wind_blade": 2, "smart_grid": 1}, "terrains": ["wind_plain", "wind_coast"], "terrain_label": "바람 들판 또는 해안 절벽", "health": 35, "message": "바람을 전기로 바꾸는 풍력 발전단지가 돌아가기 시작했습니다!"},
	{"name": "에너지 절약 건물", "image": "res://assets/buildings/efficiency_building.webp", "requirements": {"insulation": 2, "smart_grid": 1}, "terrains": ["eco_city"], "terrain_label": "친환경 도시", "health": 25, "message": "단열과 절전 설비를 갖춘 에너지 절약 건물이 늘어났습니다!"},
	{"name": "에너지 저장소", "image": "res://assets/buildings/energy_storage_facility.webp", "requirements": {"battery": 2, "smart_grid": 1}, "terrains": ["grid_hub"], "terrain_label": "전력망 광장", "health": 25, "message": "남는 전기를 모아 쓰는 에너지 저장소가 완공됐습니다!"},
	{"name": "소수력 발전소", "image": "res://assets/buildings/small_hydro_plant.webp", "requirements": {"hydro_turbine": 2, "smart_grid": 1}, "terrains": ["riverbank"], "terrain_label": "강변 수로", "health": 30, "message": "강물의 흐름을 살린 친환경 소수력 발전소가 완공됐습니다!"},
	{"name": "지열 발전소", "image": "res://assets/buildings/geothermal_power_plant.webp", "requirements": {"geothermal_core": 2, "insulation": 1}, "terrains": ["geothermal_field"], "terrain_label": "지열 온천 지대", "health": 30, "message": "땅속 열을 전기로 바꾸는 지열 발전소가 완공됐습니다!"},
	{"name": "조력 발전소", "image": "res://assets/buildings/tidal_power_plant.webp", "requirements": {"tidal_generator": 2, "battery": 1}, "terrains": ["tidal_lagoon"], "terrain_label": "바닷가 조력 석호", "health": 30, "message": "밀물과 썰물의 힘을 이용하는 조력 발전소가 완공됐습니다!"},
	{"name": "원자력 발전소", "image": "res://assets/buildings/nuclear_power_plant.webp", "requirements": {"reactor_control_core": 2, "smart_grid": 1}, "terrains": ["nuclear_site"], "terrain_label": "안전 관리 부지", "health": 40, "message": "안전 제어 설비를 갖춘 원자력 발전소가 전기를 공급합니다."},
	{"name": "자원순환 생활센터", "category": "친환경 생활", "image": "res://assets/buildings/resource_circulation_center.webp", "requirements": {"recycled_composite": 2, "smart_grid": 1}, "terrains": ["eco_city"], "terrain_label": "친환경 마을", "health": 20, "message": "수리·재사용·분리배출을 한곳에서 실천하는 자원순환 생활센터가 문을 열었습니다!"},
	{"name": "전기 대중교통 허브", "category": "친환경 생활", "image": "res://assets/buildings/electric_transit_hub.webp", "requirements": {"fast_charge_module": 2, "battery": 1}, "terrains": ["grid_hub"], "terrain_label": "다리 옆 전력 광장", "health": 25, "message": "전기 셔틀과 자전거를 편리하게 이용하는 친환경 교통 거점이 완성됐습니다!"}
]
const MATERIAL_DRAW_BAG: Array[String] = [
	"solar_panel", "wind_blade", "battery", "insulation", "smart_grid", "hydro_turbine",
	"geothermal_core", "tidal_generator", "reactor_control_core", "recycled_composite", "fast_charge_module"
]

var current_state: TurnState = TurnState.WAIT_ACTION
# 4인 플레이어 데이터 목록
var players: Array[Dictionary] = []
var current_turn_idx: int = 0
var total_turns: int = 0
var is_game_active: bool = false
var adventure_waiting_for_start := false
var adventure_ready_players: Dictionary = {}
var _first_turn_requested := false
var active_quiz_data: Dictionary = {}
var active_quiz_player_idx: int = -1
var active_quiz_time_remaining := 0.0
var last_quiz_choice := ""
var learning_grade := 5
var active_spectator_quiz_attempts: Dictionary = {}
var quiz_collecting_peers := false
var _private_spectator_answers: Dictionary = {}
var _pending_quiz_answer: Dictionary = {}
var team_parts: Dictionary = {}
var game_session_id: int = 0
var projects_built := 0
var kingdom_health := 0
var kingdom_recovered := false
var team_quiz_correct := 0
var ai_fill_count := 0
var village_construction_active := false
var village_finished_players: Dictionary = {}
var built_project_ids: Array[int] = []
var built_project_placements: Dictionary = {}
var built_project_owners: Dictionary = {}
var collected_item_tiles: Dictionary = {}
var special_skill_used_this_turn := false
var game_duration_seconds := DEFAULT_GAME_DURATION_SECONDS
var game_time_remaining := float(DEFAULT_GAME_DURATION_SECONDS)
var lap_finish_orders: Dictionary = {}
var pending_lap_reward: Dictionary = {}
var _last_emitted_time_seconds := -1
var dice_input_time_remaining := 0.0
var _last_emitted_dice_input_seconds := -1
var village_ai_builder_cursor := 0
var village_ai_construction_running := false
var open_market_active := false
var open_market_phase: OpenMarketPhase = OpenMarketPhase.INACTIVE
var open_market_time_remaining := 0.0
var open_market_submitted_players: Dictionary = {}
var open_market_stock: Dictionary = {}
var open_market_take_allowances: Dictionary = {}
var open_market_taken_counts: Dictionary = {}
var _open_market_offers: Dictionary = {}
var _last_open_market_time_seconds := -1
var _open_market_ai_action_remaining := 0.0
var _progress_watch_signature := ""
var _progress_watch_elapsed := 0.0
var active_minigame: Dictionary = {}
var minigame_scores: Dictionary = {}
var minigame_time_remaining := 0.0
var minigame_trigger_player_idx := -1
var minigame_round_count := 0
var _last_minigame_time_seconds := -1
var completed_minigame_ids: Array[String] = []
var minigame_waiting_for_start := false
var minigame_guide_timeout := 45.0
var _last_minigame_guide_second := -1
var minigame_ready_players: Dictionary = {}
var minigame_countdown_remaining := 0.0
var _last_ai_minigame_stats: Dictionary = {}
var _minigame_wall_start_msec := -1
var _minigame_wall_pause_msec := -1
var _ai_minigame_due_seconds: Dictionary = {}

func set_learning_grade(grade: int) -> void:
	learning_grade = clampi(grade, 4, 6)
	QuizDatabase.configure_learning_grade(learning_grade)

func _ready() -> void:
	# 회복 화면으로 게임 트리가 멈추는 동안에도 실제 시간 기준에서 정지 시간을 제외합니다.
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(true)

func _process(delta: float) -> void:
	if get_tree().paused:
		if _minigame_wall_pause_msec < 0:
			_minigame_wall_pause_msec = Time.get_ticks_msec()
		return
	if _minigame_wall_pause_msec >= 0:
		if _minigame_wall_start_msec >= 0:
			_minigame_wall_start_msec += Time.get_ticks_msec() - _minigame_wall_pause_msec
		_minigame_wall_pause_msec = -1
	# 온라인 게임의 시간·턴·AI 처리는 방장 한 곳에서만 진행합니다.
	# 참가자는 방장이 전송한 상태를 표시하므로 프레임 차이로 게임이 갈라지지 않습니다.
	if NetworkManager.is_online and not NetworkManager.is_host:
		return
	if adventure_waiting_for_start:
		return
	_update_ai_progress_watchdog(delta)
	_update_component_choices(delta)
	if bool(team_plan.get("active", false)):
		_update_team_plan(delta)
		return
	if not energy_trial.is_empty() and not village_construction_active and not _village_result_finalized:
		_update_energy_trial(delta)
		return
	if not active_minigame.is_empty():
		_update_minigame(delta)
		return
	if guided_tutorial_active:
		return
	if open_market_active:
		_update_open_market(delta)
		return
	if not is_game_active or village_construction_active or not pending_lap_reward.is_empty():
		return
	var extra_quiz_reading := QuizDatabase.extra_reading_time and current_state == TurnState.RESOLVING_QUIZ
	if not extra_quiz_reading:
		game_time_remaining = maxf(0.0, game_time_remaining - delta)
	var display_seconds := ceili(game_time_remaining)
	if display_seconds != _last_emitted_time_seconds:
		_last_emitted_time_seconds = display_seconds
		game_time_changed.emit(display_seconds, game_duration_seconds)
	if game_time_remaining <= 0.0 and not quiz_collecting_peers and not extra_quiz_reading:
		_start_team_planning_phase()
		return
	_update_player_dice_input_timer(delta)
	if current_state == TurnState.RESOLVING_QUIZ and active_quiz_player_idx >= 0:
		active_quiz_time_remaining = maxf(0.0, active_quiz_time_remaining - delta)
		if quiz_collecting_peers and (active_quiz_time_remaining <= 0.0 or not _awaiting_quiz_peers()):
			_reveal_quiz_answers()
		elif active_quiz_time_remaining <= 0.0:
			on_network_quiz_resolved(active_quiz_player_idx, false, "")

# 게임 초기화 (로비에서 호출)
func setup_game(player_configs: Array[Dictionary], duration_seconds: int = DEFAULT_GAME_DURATION_SECONDS) -> void:
	_reset_learning_flow()
	local_minigame_practice_round_id = -1
	game_session_id += 1
	guided_tutorial_active = false
	guided_tutorial_step = ""
	adventure_waiting_for_start = false
	adventure_ready_players.clear()
	_first_turn_requested = false
	players.clear()
	total_turns = 0
	current_turn_idx = 0
	projects_built = 0
	kingdom_health = 0
	kingdom_recovered = false
	team_quiz_correct = 0
	ai_fill_count = 0
	special_skill_used_this_turn = false
	village_construction_active = false
	village_finished_players.clear()
	QuizDatabase.configure_learning_grade(learning_grade)
	open_market_active = false
	open_market_phase = OpenMarketPhase.INACTIVE
	open_market_time_remaining = 0.0
	open_market_submitted_players.clear()
	open_market_stock.clear()
	open_market_take_allowances.clear()
	open_market_taken_counts.clear()
	_open_market_offers.clear()
	_last_open_market_time_seconds = -1
	_open_market_ai_action_remaining = 0.0
	_progress_watch_signature = ""
	_progress_watch_elapsed = 0.0
	active_minigame.clear()
	minigame_scores.clear()
	_minigame_wall_start_msec = -1
	_minigame_wall_pause_msec = -1
	_ai_minigame_due_seconds.clear()
	minigame_time_remaining = 0.0
	minigame_trigger_player_idx = -1
	minigame_round_count = 0
	_last_minigame_time_seconds = -1
	minigame_waiting_for_start = false
	minigame_ready_players.clear()
	minigame_countdown_remaining = 0.0
	completed_minigame_ids.clear()
	built_project_ids.clear()
	built_project_placements.clear()
	built_project_owners.clear()
	collected_item_tiles.clear()
	active_spectator_quiz_attempts.clear()
	lap_finish_orders.clear()
	pending_lap_reward.clear()
	village_ai_builder_cursor = 0
	village_ai_construction_running = false
	game_duration_seconds = maxi(MIN_GAME_DURATION_SECONDS, duration_seconds)
	game_time_remaining = float(game_duration_seconds)
	_last_emitted_time_seconds = game_duration_seconds
	dice_input_time_remaining = 0.0
	_last_emitted_dice_input_seconds = -1
	if NetworkManager.is_online and not NetworkManager.shared_board_tiles.is_empty():
		BoardGrid.TILE_DATA.clear()
		for shared_tile in NetworkManager.shared_board_tiles:
			BoardGrid.TILE_DATA.append(shared_tile.duplicate(true))
	else:
		BoardGrid.assign_random_shortcuts()
	
	# 싱글플레이와 인원 미달 파티 모두 최대 4인까지 AI 동료로 자동 채웁니다.
	var default_chars = [
		{"name": "캡틴 에코", "icon": "res://assets/characters/eco_roster/captain_eco.webp", "color": Color(0.2, 0.8, 0.3)},
		{"name": "포포", "icon": "res://assets/characters/eco_roster/water_popo.webp", "color": Color(0.2, 0.6, 0.95)},
		{"name": "퐁이", "icon": "res://assets/characters/eco_roster/bear_pongi.webp", "color": Color(0.4, 0.9, 0.8)},
		{"name": "태양 여우 솔", "icon": "res://assets/characters/eco_roster/solar_fox_sol.webp", "color": Color(1.0, 0.58, 0.12)}
	]
	
	var party_size: int = NetworkManager.room_capacity if NetworkManager.is_online else MAX_PLAYER_COUNT
	for i in range(party_size):
		var p_info: Dictionary = {}
		if i < player_configs.size():
			p_info = player_configs[i]
		else:
			p_info = {
				"name": default_chars[i]["name"] + " (AI)",
				"is_ai": true,
				"char_icon": default_chars[i]["icon"],
				"char_color": default_chars[i]["color"]
			}
		# 스파키는 이제 구조 대상이 아니라 왕국의 안내자이므로 플레이어 말로 선택하지 않습니다.
		if p_info.get("char_icon", "") == "res://assets/characters/eco_roster/fairy_sparky.webp":
			p_info = p_info.duplicate(true)
			p_info["char_icon"] = default_chars[i]["icon"]
			p_info["char_color"] = default_chars[i]["color"]
			if "스파키" in str(p_info.get("name", "")):
				p_info["name"] = default_chars[i]["name"] + " (AI)"
			
		var player_data = {
			"index": i,
			"name": p_info.get("name", "플레이어 %d" % (i + 1)),
			"is_ai": p_info.get("is_ai", false),
			"char_icon": p_info.get("char_icon", default_chars[i]["icon"]),
			"char_color": p_info.get("char_color", default_chars[i]["color"]),
			"position": 0,
			"total_tiles_moved": 0,
			"movement_rank": 0,
			"movement_reward_energy": 0,
			"energy": 5, # 초기 에너지 5개
			"skill_energy": 0, # 퀴즈 정답으로만 모으는 특수기술 전용 에너지
			"quiz_correct": 0,
			"bonus_quiz_score": 0,
			"minigame_score_total": 0,
			"minigame_wins": 0,
			"minigame_energy_earned": 0,
			"construction_contribution": 0,
			"inventory": _create_empty_inventory(),
			"project_completion_bonus": 0,
			"laps_completed": 0,
			"last_lap_rank": 0,
			"lap_reward_items": 0,
			"shield": false,
			"skip_turn": false,
			"badges": []
		}
		if player_data["is_ai"]:
			ai_fill_count += 1
		
		players.append(player_data)
		
	is_game_active = true
	active_quiz_data.clear()
	active_quiz_player_idx = -1
	active_quiz_time_remaining = 0.0
	last_quiz_choice = ""
	active_spectator_quiz_attempts.clear()
	current_state = TurnState.WAIT_ACTION
	kingdom_progress_changed.emit(projects_built, CONSTRUCTION_PROJECTS.size(), kingdom_health)
	game_time_changed.emit(game_duration_seconds, game_duration_seconds)
	for player_idx in range(players.size()):
		player_inventory_changed.emit(player_idx, players[player_idx]["inventory"].duplicate(true))
	var party_message := "⚠️ 에너지요정 나라가 낭비와 화석연료 의존으로 위기에 빠졌습니다. 게임판을 탐험해 칸 위의 발전소 건설 자재를 모으세요!"
	if ai_fill_count > 0:
		party_message += " 빈 자리 %d곳은 AI 동료가 함께합니다." % ai_fill_count
	status_message_posted.emit(party_message)

func stop_game() -> void:
	_reset_learning_flow()
	local_minigame_practice_round_id = -1
	game_session_id += 1
	guided_tutorial_active = false
	guided_tutorial_step = ""
	adventure_waiting_for_start = false
	adventure_ready_players.clear()
	_first_turn_requested = false
	is_game_active = false
	current_state = TurnState.WAIT_ACTION
	active_quiz_data.clear()
	active_quiz_player_idx = -1
	active_quiz_time_remaining = 0.0
	last_quiz_choice = ""
	active_spectator_quiz_attempts.clear()
	active_minigame.clear()
	minigame_scores.clear()
	_minigame_wall_start_msec = -1
	_minigame_wall_pause_msec = -1
	_ai_minigame_due_seconds.clear()
	minigame_time_remaining = 0.0
	minigame_trigger_player_idx = -1
	minigame_waiting_for_start = false
	minigame_ready_players.clear()
	minigame_countdown_remaining = 0.0
	_last_minigame_time_seconds = -1
	pending_lap_reward.clear()
	game_time_remaining = 0.0
	dice_input_time_remaining = 0.0
	_last_emitted_dice_input_seconds = -1
	village_ai_construction_running = false
	open_market_active = false
	open_market_phase = OpenMarketPhase.INACTIVE
	open_market_time_remaining = 0.0
	open_market_submitted_players.clear()
	open_market_stock.clear()
	open_market_take_allowances.clear()
	open_market_taken_counts.clear()
	_open_market_offers.clear()


## 참가자 화면에 방장의 권한 상태를 적용하고, 해당 변화에 맞는 기존 UI 신호를 재생합니다.
func apply_network_state(snapshot: Dictionary, event_name: String, event_args: Array) -> void:
	if not NetworkManager.is_online or NetworkManager.is_host:
		return
	_apply_network_values(snapshot)
	_replay_network_event(event_name, event_args)


## 이벤트마다 전체 게임을 덮어쓰지 않고 방장이 보낸 변경분만 적용합니다.
func apply_network_patch(patch: Dictionary, event_name: String, event_args: Array) -> void:
	if not NetworkManager.is_online or NetworkManager.is_host:
		return
	_apply_network_values(patch)
	_replay_network_event(event_name, event_args)


func _apply_network_values(values: Dictionary) -> void:
	var old_preparation := [adventure_waiting_for_start, adventure_ready_players.duplicate(true)]
	if values.has("component_choices"):
		component_choices = (values["component_choices"] as Dictionary).duplicate(true)
	if values.has("component_choice_serial"):
		component_choice_serial = int(values["component_choice_serial"])
	if values.has("team_plan"):
		team_plan = (values["team_plan"] as Dictionary).duplicate(true)
	if values.has("energy_trial"):
		energy_trial = (values["energy_trial"] as Dictionary).duplicate(true)
	if values.has("energy_trial_retries"):
		energy_trial_retries = int(values["energy_trial_retries"])
	if values.has("previous_energy_trial"):
		previous_energy_trial = (values["previous_energy_trial"] as Dictionary).duplicate(true)
	if values.has("players"):
		players.clear()
		for player_value in values["players"]:
			players.append((player_value as Dictionary).duplicate(true))
	if values.has("player_updates"):
		var player_updates: Dictionary = values["player_updates"]
		for player_idx_variant in player_updates.keys():
			var player_idx := int(player_idx_variant)
			if player_idx >= 0 and player_idx < players.size():
				players[player_idx] = (player_updates[player_idx_variant] as Dictionary).duplicate(true)
	if values.has("current_state"):
		current_state = int(values["current_state"])
	if values.has("current_turn_idx"):
		current_turn_idx = int(values["current_turn_idx"])
	if values.has("total_turns"):
		total_turns = int(values["total_turns"])
	if values.has("is_game_active"):
		is_game_active = bool(values["is_game_active"])
	if values.has("adventure_waiting_for_start"):
		adventure_waiting_for_start = bool(values["adventure_waiting_for_start"])
	if values.has("adventure_ready_players"):
		adventure_ready_players = (values["adventure_ready_players"] as Dictionary).duplicate(true)
	if values.has("active_quiz_data"):
		active_quiz_data = (values["active_quiz_data"] as Dictionary).duplicate(true)
	if values.has("active_quiz_player_idx"):
		active_quiz_player_idx = int(values["active_quiz_player_idx"])
	if values.has("active_quiz_time_remaining"):
		active_quiz_time_remaining = float(values["active_quiz_time_remaining"])
	if values.has("last_quiz_choice"):
		last_quiz_choice = str(values["last_quiz_choice"])
	if values.has("learning_grade"):
		var grade := clampi(int(values["learning_grade"]), 4, 6)
		if grade != learning_grade:
			set_learning_grade(grade)
	if values.has("quiz_challenge"):
		QuizDatabase.configure_challenge(bool(values["quiz_challenge"]))
	if values.has("extra_reading_time"):
		QuizDatabase.extra_reading_time = bool(values["extra_reading_time"])
	if values.has("active_spectator_quiz_attempts"):
		active_spectator_quiz_attempts = (values["active_spectator_quiz_attempts"] as Dictionary).duplicate(true)
	if values.has("quiz_collecting_peers"):
		quiz_collecting_peers = bool(values["quiz_collecting_peers"])
	if values.has("team_parts"):
		team_parts = (values["team_parts"] as Dictionary).duplicate(true)
	if values.has("projects_built"):
		projects_built = int(values["projects_built"])
	if values.has("kingdom_health"):
		kingdom_health = int(values["kingdom_health"])
	if values.has("kingdom_recovered"):
		kingdom_recovered = bool(values["kingdom_recovered"])
	if values.has("team_quiz_correct"):
		team_quiz_correct = int(values["team_quiz_correct"])
	if values.has("village_construction_active"):
		village_construction_active = bool(values["village_construction_active"])
	if values.has("village_finished_players"):
		village_finished_players = (values["village_finished_players"] as Dictionary).duplicate(true)
	if values.has("open_market_active"):
		open_market_active = bool(values["open_market_active"])
	if values.has("open_market_phase"):
		open_market_phase = int(values["open_market_phase"])
	if values.has("open_market_time_remaining"):
		open_market_time_remaining = float(values["open_market_time_remaining"])
	if values.has("open_market_submitted_players"):
		open_market_submitted_players = (values["open_market_submitted_players"] as Dictionary).duplicate(true)
	if values.has("open_market_stock"):
		open_market_stock = (values["open_market_stock"] as Dictionary).duplicate(true)
	if values.has("open_market_take_allowances"):
		open_market_take_allowances = (values["open_market_take_allowances"] as Dictionary).duplicate(true)
	if values.has("open_market_taken_counts"):
		open_market_taken_counts = (values["open_market_taken_counts"] as Dictionary).duplicate(true)
	if values.has("built_project_ids"):
		built_project_ids.clear()
		for project_id in values["built_project_ids"]:
			built_project_ids.append(int(project_id))
	if values.has("built_project_placements"):
		built_project_placements = (values["built_project_placements"] as Dictionary).duplicate(true)
	if values.has("built_project_owners"):
		built_project_owners = (values["built_project_owners"] as Dictionary).duplicate(true)
	if values.has("energy_trial") and not energy_trial.is_empty() and not energy_trial.has("renewable_plant_ids"):
		energy_trial["donated_plant_ids"] = _donated_plant_ids()
		EnergyTrial.update_rescue_goal(energy_trial)
	if values.has("collected_item_tiles"):
		collected_item_tiles = (values["collected_item_tiles"] as Dictionary).duplicate(true)
	if values.has("collected_item_update"):
		var collected_update: Dictionary = values["collected_item_update"]
		for tile_idx_variant in collected_update.keys():
			collected_item_tiles[int(tile_idx_variant)] = int(collected_update[tile_idx_variant])
	if values.has("special_skill_used_this_turn"):
		special_skill_used_this_turn = bool(values["special_skill_used_this_turn"])
	if values.has("game_duration_seconds"):
		game_duration_seconds = int(values["game_duration_seconds"])
	if values.has("game_time_remaining"):
		game_time_remaining = float(values["game_time_remaining"])
	if values.has("lap_finish_orders"):
		lap_finish_orders = (values["lap_finish_orders"] as Dictionary).duplicate(true)
	if values.has("pending_lap_reward"):
		pending_lap_reward = (values["pending_lap_reward"] as Dictionary).duplicate(true)
	if values.has("dice_input_time_remaining"):
		dice_input_time_remaining = float(values["dice_input_time_remaining"])
	if values.has("village_ai_construction_running"):
		village_ai_construction_running = bool(values["village_ai_construction_running"])
	if values.has("active_minigame"):
		active_minigame = (values["active_minigame"] as Dictionary).duplicate(true)
	if values.has("minigame_scores"):
		minigame_scores = (values["minigame_scores"] as Dictionary).duplicate(true)
	if values.has("minigame_time_remaining"):
		minigame_time_remaining = float(values["minigame_time_remaining"])
	if values.has("minigame_waiting_for_start"):
		minigame_waiting_for_start = bool(values["minigame_waiting_for_start"])
	if values.has("minigame_guide_timeout"):
		minigame_guide_timeout = float(values["minigame_guide_timeout"])
	if values.has("minigame_ready_players"):
		minigame_ready_players = (values["minigame_ready_players"] as Dictionary).duplicate(true)
	if values.has("minigame_countdown_remaining"):
		minigame_countdown_remaining = float(values["minigame_countdown_remaining"])
	if values.has("minigame_trigger_player_idx"):
		minigame_trigger_player_idx = int(values["minigame_trigger_player_idx"])
	if values.has("minigame_round_count"):
		minigame_round_count = int(values["minigame_round_count"])
	if values.has("completed_minigame_ids"):
		completed_minigame_ids.clear()
		for game_id_variant in values["completed_minigame_ids"]:
			completed_minigame_ids.append(str(game_id_variant))
	if old_preparation != [adventure_waiting_for_start, adventure_ready_players]:
		adventure_preparation_changed.emit(get_adventure_preparation_state())


func _replay_network_event(event_name: String, event_args: Array) -> void:
	if event_name.is_empty() or not has_signal(event_name):
		return
	match event_name:
		"dice_rolled":
			AudioManager.play_dice_sfx()
		"player_moved":
			AudioManager.play_move_sfx()
		"quiz_resolved":
			if event_args.size() >= 2 and bool(event_args[1]):
				AudioManager.play_correct_sfx()
			else:
				AudioManager.play_wrong_sfx()
		"special_skill_activated":
			if event_args.size() >= 3:
				AudioManager.play_special_skill_sfx(str((event_args[2] as Dictionary).get("id", "eco_dash")))
	var signal_call: Array = [StringName(event_name)]
	signal_call.append_array(event_args)
	callv("emit_signal", signal_call)

func start_first_turn() -> void:
	_first_turn_requested = true
	if adventure_waiting_for_start:
		return
	current_turn_idx = 0
	start_turn()

func begin_adventure_preparation() -> void:
	adventure_ready_players.clear()
	adventure_waiting_for_start = false
	for idx in range(players.size()):
		if bool(players[idx].get("is_ai", false)):
			adventure_ready_players[idx] = true
		else:
			adventure_waiting_for_start = true
	adventure_preparation_changed.emit(get_adventure_preparation_state())

func get_adventure_preparation_state() -> Dictionary:
	return {"waiting": adventure_waiting_for_start, "ready_count": adventure_ready_players.size(), "player_count": players.size()}

func confirm_adventure_ready(player_idx: int) -> bool:
	if not is_game_active or not adventure_waiting_for_start or player_idx < 0 or player_idx >= players.size():
		return false
	if NetworkManager.is_online and not NetworkManager.is_host:
		NetworkManager.request_adventure_ready(player_idx)
		return true
	if NetworkManager.is_online:
		adventure_ready_players[player_idx] = true
	else:
		# One laptop shares the board and its guide; one confirmation readies the group.
		for idx in range(players.size()):
			adventure_ready_players[idx] = true
	adventure_waiting_for_start = adventure_ready_players.size() < players.size()
	adventure_preparation_changed.emit(get_adventure_preparation_state())
	if not adventure_waiting_for_start and _first_turn_requested:
		start_first_turn()
	return true

func start_turn() -> void:
	if not is_game_active or adventure_waiting_for_start:
		return
		
	var cur_p = players[current_turn_idx]
	current_state = TurnState.WAIT_ACTION
	special_skill_used_this_turn = false
	dice_input_time_remaining = 0.0
	_last_emitted_dice_input_seconds = -1
	turn_changed.emit(current_turn_idx)
	status_message_posted.emit("[%s] 님의 턴입니다." % cur_p["name"])
	
	# 휴식 턴 체크
	if cur_p["skip_turn"]:
		cur_p["skip_turn"] = false
		player_state_changed.emit(current_turn_idx)
		status_message_posted.emit("💤 [%s] 님은 에코 쉼터에서 쉬어갑니다." % cur_p["name"])
		end_turn()
		return
		
	# AI 봇인 경우 자동 액션
	if cur_p["is_ai"]:
		_schedule_game_action(1.2, _ai_execute_turn)
	else:
		dice_input_time_remaining = PLAYER_DICE_INPUT_SECONDS
		_last_emitted_dice_input_seconds = int(PLAYER_DICE_INPUT_SECONDS)
		dice_input_time_changed.emit(current_turn_idx, int(PLAYER_DICE_INPUT_SECONDS))

func _update_player_dice_input_timer(delta: float) -> void:
	if players.is_empty() or current_state != TurnState.WAIT_ACTION or dice_input_time_remaining <= 0.0:
		return
	var player_idx := current_turn_idx
	if player_idx < 0 or player_idx >= players.size() or bool(players[player_idx].get("is_ai", false)):
		return
	dice_input_time_remaining = maxf(0.0, dice_input_time_remaining - delta)
	var display_seconds := ceili(dice_input_time_remaining)
	if display_seconds != _last_emitted_dice_input_seconds:
		_last_emitted_dice_input_seconds = display_seconds
		dice_input_time_changed.emit(player_idx, display_seconds)
	if dice_input_time_remaining <= 0.0:
		status_message_posted.emit("⏱️ [%s] 주사위 선택 시간이 20초를 넘어 자동으로 굴립니다!" % players[player_idx]["name"])
		execute_roll_dice(player_idx)

func _update_ai_progress_watchdog(delta: float) -> void:
	var cannot_advance := (
		not is_game_active
		or open_market_active
		or village_construction_active
		or not pending_lap_reward.is_empty()
		or players.is_empty()
		or current_turn_idx < 0
		or current_turn_idx >= players.size()
	)
	if cannot_advance:
		_progress_watch_signature = ""
		_progress_watch_elapsed = 0.0
		return
	var player_idx := current_turn_idx
	var is_current_ai := bool(players[player_idx].get("is_ai", false))
	var watched_state := current_state == TurnState.WAIT_ACTION or current_state == TurnState.RESOLVING_QUIZ
	if not is_current_ai or not watched_state:
		_progress_watch_signature = ""
		_progress_watch_elapsed = 0.0
		return
	var signature := "%d:%d:%d:%d" % [game_session_id, total_turns, player_idx, int(current_state)]
	if signature != _progress_watch_signature:
		_progress_watch_signature = signature
		_progress_watch_elapsed = 0.0
	_progress_watch_elapsed += delta
	if current_state == TurnState.WAIT_ACTION and _progress_watch_elapsed >= AI_WAIT_ACTION_RECOVERY_SECONDS:
		# 브라우저가 잠시 중단되거나 예약 콜백이 유실돼도 AI 턴을 다시 진행합니다.
		_progress_watch_elapsed = 0.0
		_ai_execute_turn()
	elif current_state == TurnState.RESOLVING_QUIZ and _progress_watch_elapsed >= float(active_quiz_data.get("ai_think_seconds", AI_QUIZ_THINK_SECONDS)) + AI_QUIZ_RECOVERY_GRACE_SECONDS:
		_progress_watch_elapsed = 0.0
		resolve_ai_quiz_if_pending(player_idx)

func _ai_execute_turn() -> void:
	if current_state != TurnState.WAIT_ACTION:
		return
	var player_idx := current_turn_idx
	# SP가 충분한 AI는 절반의 확률로 캐릭터 고유 기술과 유효 대상을 무작위로
	# 고릅니다. 특수기술은 보너스 행동이므로 사용 후에도 주사위를 굴립니다.
	if can_use_special_skill(player_idx) and randf() < AI_SPECIAL_SKILL_USE_CHANCE:
		var skill := get_player_special_skill(player_idx)
		if _try_ai_use_random_special_skill(player_idx):
			if str(skill.get("effect", "")) == "move":
				return
			_schedule_game_action(AI_POST_SPECIAL_ACTION_DELAY_SECONDS, _ai_roll_after_special.bind(player_idx))
			return
	execute_roll_dice(player_idx)

func _try_ai_use_random_special_skill(player_idx: int) -> bool:
	if not can_use_special_skill(player_idx) or not bool(players[player_idx].get("is_ai", false)):
		return false
	var skill := get_player_special_skill(player_idx)
	var valid_targets := get_valid_special_skill_targets(player_idx)
	if valid_targets.is_empty():
		return false
	var selected_target := valid_targets[randi() % valid_targets.size()]
	return use_special_skill(player_idx, selected_target)

func _ai_roll_after_special(player_idx: int) -> void:
	if not is_game_active or current_turn_idx != player_idx or current_state != TurnState.WAIT_ACTION:
		return
	if not bool(players[player_idx].get("is_ai", false)):
		return
	execute_roll_dice(player_idx)

# 주사위 굴리기 실행
func execute_roll_dice(player_idx: int) -> void:
	if guided_tutorial_active and guided_tutorial_step != "dice":
		return
	if adventure_waiting_for_start or current_state != TurnState.WAIT_ACTION or player_idx != current_turn_idx:
		return
	if NetworkManager.is_online and not NetworkManager.is_host:
		NetworkManager.request_roll_dice(player_idx)
		return
	dice_input_time_remaining = 0.0
	_last_emitted_dice_input_seconds = -1
	var roll_val = 1 if guided_tutorial_active else randi() % 6 + 1
	on_network_dice_rolled(player_idx, roll_val)

func on_network_dice_rolled(player_idx: int, dice_val: int) -> void:
	if not is_game_active or adventure_waiting_for_start or player_idx != current_turn_idx or current_state != TurnState.WAIT_ACTION:
		return
	dice_input_time_remaining = 0.0
	_last_emitted_dice_input_seconds = -1
	current_state = TurnState.ROLLING_DICE
	AudioManager.play_dice_sfx()
	status_message_posted.emit("🎲 [%s] 에너지 주사위를 굴리는 중..." % players[player_idx]["name"])
	dice_rolled.emit(player_idx, dice_val)
	_schedule_game_action(DICE_ROLL_ANIMATION_SECONDS, _finish_dice_roll.bind(player_idx, dice_val))

func _finish_dice_roll(player_idx: int, dice_val: int) -> void:
	if not is_game_active or player_idx != current_turn_idx or current_state != TurnState.ROLLING_DICE:
		return
	current_state = TurnState.PLAYER_MOVING
	var cur_p = players[player_idx]
	var old_pos = cur_p["position"]
	var target_pos = min(BoardGrid.LAST_TILE_INDEX, old_pos + dice_val)
	status_message_posted.emit("🎲 [%s] 주사위 [%d] 등장! %d번 칸으로 전진합니다." % [cur_p["name"], dice_val, target_pos])
	move_player_to(player_idx, target_pos)

# 플레이어 이동 및 타일 이벤트 처리
func move_player_to(player_idx: int, target_tile: int, shortcut_history: Array[int] = []) -> void:
	var cur_p = players[player_idx]
	var from_tile = cur_p["position"]
	cur_p["position"] = target_tile
	_record_player_movement(player_idx, from_tile, target_tile)
	player_moved.emit(player_idx, from_tile, target_tile)
	AudioManager.play_move_sfx()
	
	# 격자 칸별 이동 애니메이션이 끝난 뒤에만 도착 이벤트를 처리합니다.
	var movement_duration := BoardGrid.get_movement_duration(from_tile, target_tile)
	_schedule_game_action(movement_duration + 0.08, _resolve_tile_event.bind(player_idx, target_tile, shortcut_history.duplicate()))

func _resolve_tile_event(player_idx: int, tile_idx: int, shortcut_history: Array[int] = []) -> void:
	var cur_p = players[player_idx]
	var tile = BoardGrid.get_tile_data(tile_idx)
	status_message_posted.emit("📍 [%s] %s 도착! (%s)" % [cur_p["name"], tile["name"], tile["desc"]])
	_collect_tile_item(player_idx, tile_idx)
	
	# 마지막 칸은 게임 종료 지점이 아니라 한 바퀴 완주 지점입니다.
	if tile_idx >= BoardGrid.LAST_TILE_INDEX:
		_handle_lap_completion(player_idx)
		return
		
	match tile["type"]:
		BoardGrid.TileType.LADDER:
			AudioManager.play_ladder_sfx()
			_follow_shortcut(player_idx, tile_idx, int(tile["target"]), shortcut_history, "🪜 [황금 사다리 발동!] %d번 칸으로 지름길 도약!" % tile["target"])
			return
			
		BoardGrid.TileType.SLIDE:
			if cur_p["shield"]:
				cur_p["shield"] = false
				player_state_changed.emit(player_idx)
				status_message_posted.emit("🛡️ [%s] 특수기술 방패로 미끄럼틀 함정을 방어했습니다!" % cur_p["name"])
				end_turn()
			else:
				AudioManager.play_slide_sfx()
				_follow_shortcut(player_idx, tile_idx, int(tile["target"]), shortcut_history, "🛝 [낭비 미끄럼틀!] %d번 칸으로 후퇴합니다..." % tile["target"])
			return
			
		BoardGrid.TileType.POWERPLANT:
			AudioManager.play_correct_sfx()
			var reward_energy: int = tile.get("reward_energy", 2)
			cur_p["energy"] += reward_energy
			player_state_changed.emit(player_idx)
			status_message_posted.emit("⚡ 친환경 발전소 현장 조사 성공! (에너지 +%d)" % reward_energy)
			end_turn()
			
		BoardGrid.TileType.CHANCE_CARD:
			var bonus_item_id := MATERIAL_DRAW_BAG[randi() % MATERIAL_DRAW_BAG.size()]
			var inventory: Dictionary = cur_p["inventory"]
			inventory[bonus_item_id] = int(inventory.get(bonus_item_id, 0)) + 1
			player_inventory_changed.emit(player_idx, inventory.duplicate(true))
			player_state_changed.emit(player_idx)
			status_message_posted.emit("🎁 보너스 건설재료 [%s] 1개를 획득했습니다!" % ITEM_DEFINITIONS[bonus_item_id]["name"])
			end_turn()
			
		BoardGrid.TileType.REST_TURN:
			cur_p["skip_turn"] = true
			player_state_changed.emit(player_idx)
			status_message_posted.emit("☕ 다음 턴에 1회 쉬어갑니다.")
			end_turn()

		BoardGrid.TileType.MINIGAME:
			var minigame_id := str(tile.get("minigame_id", "solar_align"))
			if minigame_id in completed_minigame_ids:
				status_message_posted.emit("✅ 이미 완료한 미니게임입니다. 이 칸은 안전한 일반 타일로 바뀌었습니다.")
				end_turn()
			else:
				_start_minigame(player_idx, minigame_id)
			
		BoardGrid.TileType.QUIZ_CHOSUNG, BoardGrid.TileType.QUIZ_OX, BoardGrid.TileType.QUIZ_CHOICE:
			current_state = TurnState.RESOLVING_QUIZ
			# 게임판에 남아 있는 세 종류의 퀴즈 칸은 모두 4지선다 문제를 출제합니다.
			var quiz = QuizDatabase.get_random_quiz()
			if guided_tutorial_active:
				quiz = {"type": 0, "id": "tutorial_solar", "question": "태양광 패널은 무엇을 이용해 전기를 만들까요?", "options": ["햇빛", "바람", "석탄", "건전지"], "answer": "햇빛", "explanation": "태양광 패널은 햇빛을 전기로 바꿔요. 해가 진 뒤에는 저장한 전기나 다른 발전 시설이 필요해요.", "reward_energy": 2, "time_limit": 25.0}
			active_quiz_data = quiz
			active_quiz_player_idx = player_idx
			active_quiz_time_remaining = float(quiz.get("time_limit", 25.0)) + 1.0
			last_quiz_choice = ""
			_clear_private_quiz()
			active_spectator_quiz_attempts.clear()
			quiz_requested.emit(player_idx, quiz)
			if cur_p["is_ai"]:
				# 학년과 같은 세션의 정답 경험에 맞춘 AI가 읽은 뒤 실제 답을 선택합니다.
				_schedule_game_action(float(quiz.get("ai_think_seconds", AI_QUIZ_THINK_SECONDS)), resolve_ai_quiz_if_pending.bind(player_idx))
				
		_:
			end_turn()

func resolve_ai_quiz_if_pending(player_idx: int) -> void:
	# 예약 콜백과 관전 UI 안전장치가 같은 진입점을 사용합니다. 먼저 도착한 호출만
	# 결과를 확정하고, 뒤늦은 중복 호출은 현재 상태 검사에서 안전하게 무시됩니다.
	if NetworkManager.is_online and not NetworkManager.is_host:
		return
	if not is_game_active or current_state != TurnState.RESOLVING_QUIZ or player_idx != active_quiz_player_idx:
		return
	if player_idx < 0 or player_idx >= players.size() or not bool(players[player_idx].get("is_ai", false)):
		return
	# The companion's accuracy grows within this session and with grade.
	var accuracy := clampf(0.57 + float(learning_grade - 4) * 0.08 + float(players[player_idx].get("quiz_correct", 0)) * 0.015, 0.57, 0.85)
	var is_correct := randf() < accuracy
	var options: Array = active_quiz_data.get("options", []).duplicate()
	var answer := str(active_quiz_data.get("answer", ""))
	options.erase(answer)
	on_network_quiz_resolved(player_idx, is_correct, answer if is_correct else str(options[randi() % options.size()]))

func _start_minigame(trigger_player_idx: int, minigame_id: String, board_round: bool = true) -> void:
	if not is_game_active or not MINIGAME_DEFINITIONS.has(minigame_id):
		end_turn()
		return
	current_state = TurnState.RESOLVING_MINIGAME
	minigame_round_count += 1
	minigame_trigger_player_idx = trigger_player_idx
	minigame_scores.clear()
	var round_duration := float((MINIGAME_DEFINITIONS[minigame_id] as Dictionary).get("duration", MINIGAME_DURATION_SECONDS))
	minigame_time_remaining = round_duration + MINIGAME_SUBMISSION_GRACE_SECONDS
	_last_minigame_time_seconds = ceili(minigame_time_remaining)
	active_minigame = (MINIGAME_DEFINITIONS[minigame_id] as Dictionary).duplicate(true)
	active_minigame["round_id"] = minigame_round_count
	active_minigame["board_round"] = board_round and not guided_tutorial_active
	active_minigame["seed"] = randi()
	active_minigame["duration"] = round_duration
	var has_human := false
	minigame_ready_players.clear()
	for player_idx in range(players.size()):
		if bool(players[player_idx].get("is_ai", false)):
			minigame_ready_players[player_idx] = true
		else:
			has_human = true
	minigame_waiting_for_start = has_human
	_minigame_wall_start_msec = -1 if has_human else Time.get_ticks_msec()
	_minigame_wall_pause_msec = -1
	_ai_minigame_due_seconds.clear()
	minigame_guide_timeout = 45.0
	_last_minigame_guide_second = ceili(minigame_guide_timeout)
	minigame_countdown_remaining = 0.0
	active_minigame["phase"] = "ready" if has_human else "playing"
	active_minigame["trigger_player_idx"] = trigger_player_idx
	status_message_posted.emit("🎮 [%s] %s 도전! 모두 준비하면 함께 시작합니다." % [players[trigger_player_idx]["name"], active_minigame["title"]])
	minigame_started.emit(active_minigame.duplicate(true))
	minigame_submission_changed.emit(get_minigame_state())
	if not has_human:
		_schedule_ai_minigame_scores(round_duration, minigame_id)

func start_minigame_action(player_idx: int, round_id: int) -> bool:
	if active_minigame.is_empty() or int(active_minigame.get("round_id", -1)) != round_id:
		return false
	if str(active_minigame.get("phase", "")) != "ready" or player_idx < 0 or player_idx >= players.size():
		return false
	if bool(players[player_idx].get("is_ai", false)):
		return false
	if NetworkManager.is_online and not NetworkManager.is_host:
		NetworkManager.request_minigame_ready(player_idx, round_id)
		return true
	if minigame_ready_players.has(player_idx):
		return false
	minigame_ready_players[player_idx] = true
	minigame_submission_changed.emit(get_minigame_state())
	if minigame_ready_players.size() >= players.size():
		_start_minigame_countdown()
	return true

func _start_minigame_countdown() -> void:
	if active_minigame.is_empty() or str(active_minigame.get("phase", "")) != "ready":
		return
	minigame_waiting_for_start = false
	minigame_countdown_remaining = MINIGAME_READY_COUNTDOWN_SECONDS
	active_minigame["phase"] = "countdown"
	minigame_submission_changed.emit(get_minigame_state())

func _begin_minigame() -> void:
	if active_minigame.is_empty() or str(active_minigame.get("phase", "")) != "countdown":
		return
	active_minigame["phase"] = "playing"
	_minigame_wall_start_msec = Time.get_ticks_msec()
	_minigame_wall_pause_msec = -1
	minigame_countdown_remaining = 0.0
	var round_duration := float(active_minigame.get("duration", MINIGAME_DURATION_SECONDS))
	minigame_time_remaining = round_duration + MINIGAME_SUBMISSION_GRACE_SECONDS
	_last_minigame_time_seconds = ceili(minigame_time_remaining)
	var minigame_id := str(active_minigame.get("id", ""))
	minigame_submission_changed.emit(get_minigame_state())
	_schedule_ai_minigame_scores(round_duration, minigame_id)

func _schedule_ai_minigame_scores(round_duration: float, minigame_id: String) -> void:
	for player_idx in range(players.size()):
		if bool(players[player_idx].get("is_ai", false)):
			var delay := round_duration - randf_range(2.0, 5.0) if minigame_id == "eco_commute" else randf_range(3.0, 7.0)
			_ai_minigame_due_seconds[player_idx] = delay
			_schedule_game_action(delay, _submit_ai_minigame_score.bind(player_idx, minigame_round_count))

func set_local_minigame_practice(round_id: int, practicing: bool) -> void:
	# Offline pupils may finish practice before the ready timer starts again.
	# Online practice never delays the host or any other participant.
	if not practicing:
		if local_minigame_practice_round_id == round_id:
			local_minigame_practice_round_id = -1
		return
	if not NetworkManager.is_online and round_id >= 0 and int(active_minigame.get("round_id", -2)) == round_id and str(active_minigame.get("phase", "")) == "ready":
		local_minigame_practice_round_id = round_id
		minigame_guide_timeout = 45.0

func _update_minigame(delta: float) -> void:
	var phase := str(active_minigame.get("phase", ""))
	if phase == "ready":
		# 연결이 끊겨 AI로 대체된 참가자는 더 이상 준비 버튼을 누를 수 없습니다.
		for player_idx in range(players.size()):
			if bool(players[player_idx].get("is_ai", false)):
				minigame_ready_players[player_idx] = true
		if minigame_ready_players.size() >= players.size():
			_start_minigame_countdown()
			return
		minigame_guide_timeout -= delta
		if guided_tutorial_active or (not NetworkManager.is_online and local_minigame_practice_round_id >= 0 and local_minigame_practice_round_id == int(active_minigame.get("round_id", -2))):
			minigame_guide_timeout = 45.0
		if minigame_guide_timeout <= 0.0:
			_start_minigame_countdown()
		elif ceili(minigame_guide_timeout) != _last_minigame_guide_second:
			_last_minigame_guide_second = ceili(minigame_guide_timeout)
			minigame_submission_changed.emit(get_minigame_state())
		return
	if phase == "countdown":
		var previous_second := ceili(minigame_countdown_remaining)
		minigame_countdown_remaining = maxf(0.0, minigame_countdown_remaining - delta)
		if minigame_countdown_remaining <= 0.0:
			_begin_minigame()
		elif ceili(minigame_countdown_remaining) != previous_second:
			minigame_submission_changed.emit(get_minigame_state())
		return
	if phase != "playing":
		return
	minigame_time_remaining = maxf(0.0, minigame_time_remaining - delta)
	var round_total := float(active_minigame.get("duration", MINIGAME_DURATION_SECONDS)) + MINIGAME_SUBMISSION_GRACE_SECONDS
	if _minigame_wall_start_msec >= 0:
		var wall_elapsed := float(Time.get_ticks_msec() - _minigame_wall_start_msec) / 1000.0
		minigame_time_remaining = minf(minigame_time_remaining, maxf(0.0, round_total - wall_elapsed))
	var round_elapsed := round_total - minigame_time_remaining
	for ai_idx in _ai_minigame_due_seconds:
		if round_elapsed >= float(_ai_minigame_due_seconds[ai_idx]) and not minigame_scores.has(ai_idx):
			_submit_ai_minigame_score(int(ai_idx), int(active_minigame.get("round_id", -1)))
	if str(active_minigame.get("phase", "")) != "playing":
		return
	var display_seconds := ceili(minigame_time_remaining)
	if display_seconds != _last_minigame_time_seconds:
		_last_minigame_time_seconds = display_seconds
		minigame_submission_changed.emit(get_minigame_state())
	if minigame_time_remaining <= 0.0:
		for player_idx in range(players.size()):
			if not minigame_scores.has(player_idx):
				var fallback_score := _generate_ai_minigame_score(player_idx) if bool(players[player_idx].get("is_ai", false)) else 0
				minigame_scores[player_idx] = {"score": fallback_score, "stats": {"timed_out": true}}
		_finalize_minigame()

func submit_network_minigame_score(player_idx: int, score: Variant, learning_stats: Variant, round_id: Variant) -> bool:
	# Remote results are claims, not authoritative score state. Keep trusted AI and
	# offline submissions on the existing path; validate network claims before it.
	if not NetworkManager.is_host or get_tree().paused:
		return false
	if active_minigame.is_empty() or str(active_minigame.get("phase", "")) != "playing":
		return false
	if player_idx < 0 or player_idx >= players.size() or bool(players[player_idx].get("is_ai", false)) or minigame_scores.has(player_idx):
		return false
	if typeof(round_id) != TYPE_INT or round_id != int(active_minigame.get("round_id", -1)):
		return false
	if typeof(score) != TYPE_INT or score < 0 or score > MINIGAME_SCORE_LIMIT or not (learning_stats is Dictionary):
		return false
	for field in ["correct", "attempts", "best_streak"]:
		var value: Variant = learning_stats.get(field)
		if typeof(value) != TYPE_INT or value < 0 or value > MINIGAME_NETWORK_EVENT_LIMIT:
			return false
	var attempts: int = learning_stats["attempts"]
	var correct: int = learning_stats["correct"]
	if learning_stats.has("concept_attempts"):
		var concept_attempts: Variant = learning_stats["concept_attempts"]
		if typeof(concept_attempts) != TYPE_INT or concept_attempts < correct or concept_attempts > attempts:
			return false
	if learning_stats.has("hydro_managed_closures"):
		var closures: Variant = learning_stats["hydro_managed_closures"]
		if typeof(closures) != TYPE_INT or closures < 0 or closures > attempts:
			return false
	if correct > attempts or int(learning_stats["best_streak"]) > attempts or (score > 0 and attempts == 0):
		return false
	var game_id := str(active_minigame.get("id", ""))
	var duration := float(active_minigame.get("duration", MINIGAME_DURATION_SECONDS))
	var elapsed := clampf(duration + MINIGAME_SUBMISSION_GRACE_SECONDS - minigame_time_remaining, 0.0, duration)
	if minigame_time_remaining > MINIGAME_SUBMISSION_GRACE_SECONDS + MINIGAME_NETWORK_CLOCK_TOLERANCE_SECONDS:
		# A hydro overflow legitimately submits early. With no drainage, this seed
		# reaches overflow first; every playable trajectory takes at least as long.
		if game_id != "hydro_gate" or elapsed + MINIGAME_NETWORK_CLOCK_TOLERANCE_SECONDS < _earliest_hydro_overflow_seconds():
			return false
	var ceiling := 0
	match game_id:
		"solar_align":
			ceiling = correct * 100 + (attempts - correct) * 30
		"wind_rhythm":
			# Repeated generation ticks do not all increment `correct`.
			if correct > 2:
				return false # At most two alignment/storm pairs in a 30-second round.
			ceiling = attempts * 75
		"grid_balance":
			var phase_limit := ceili(minf(duration, elapsed + MINIGAME_NETWORK_CLOCK_TOLERANCE_SECONDS) / SMART_GRID_BALANCE.DEMAND_PHASE_SECONDS)
			if attempts > phase_limit:
				return false
			ceiling = 3000 if attempts > 0 else 0
		"standby_hunt":
			ceiling = correct * STANDBY_POWER_HUNT.score_for_saved_watts(4)
		"hydro_gate":
			var peak_power := 0.0
			for gate_index in range(HYDRO_GATE_RUN.GATE_LEVELS.size()):
				peak_power = maxf(peak_power, HYDRO_GATE_RUN.power_for_gate(100.0, gate_index))
			ceiling = ceili(peak_power * 1000.0 * (elapsed + MINIGAME_NETWORK_CLOCK_TOLERANCE_SECONDS) / 3600.0 * HYDRO_GATE_RUN.SCORE_PER_KWH)
		"energy_sort":
			ceiling = correct * ENERGY_SOURCE_SORT.CORRECT_POINTS
		"battery_relay":
			# The battery starts empty; each supplied unit needs a prior stored unit.
			if correct > attempts - correct:
				return false
			ceiling = correct * BATTERY_SHUTTLE.SUPPLY_POINTS + (attempts - correct) * BATTERY_SHUTTLE.STORE_POINTS
		"eco_commute":
			# Each counted success is one delivered busload. Use the most generous
			# possible per-person efficiency bonus, including short valid journeys.
			ceiling = correct * SHARED_SCHOOL_BUS.BUS_CAPACITY * 27
		"heat_leak":
			ceiling = correct * HEAT_LEAK_DASH.score_for_close(0.0)
		_:
			return false
	if score > ceiling:
		return false
	return submit_minigame_score(player_idx, score, learning_stats, round_id)

func _earliest_hydro_overflow_seconds() -> float:
	var seed_value := int(active_minigame.get("seed", 0))
	var remaining_water := 100.0 - HYDRO_GATE_RUN.initial_level_for_seed(seed_value)
	var seconds := 0.0
	for _segment in range(HYDRO_GATE_RUN.RAIN_PROFILES[0].size()):
		var inflow := HYDRO_GATE_RUN.inflow_for_time(seconds, seed_value)
		if remaining_water <= inflow * HYDRO_GATE_RUN.RAIN_SEGMENT_SECONDS:
			return seconds + remaining_water / inflow
		remaining_water -= inflow * HYDRO_GATE_RUN.RAIN_SEGMENT_SECONDS
		seconds += HYDRO_GATE_RUN.RAIN_SEGMENT_SECONDS
	return seconds

func submit_minigame_score(player_idx: int, score: int, learning_stats: Dictionary = {}, round_id: int = -1) -> bool:
	if active_minigame.is_empty() or str(active_minigame.get("phase", "")) != "playing":
		return false
	if round_id >= 0 and int(active_minigame.get("round_id", -1)) != round_id:
		return false
	if NetworkManager.is_online and not NetworkManager.is_host:
		NetworkManager.request_minigame_score(player_idx, score, learning_stats, int(active_minigame.get("round_id", -1)))
		return true
	if player_idx < 0 or player_idx >= players.size() or minigame_scores.has(player_idx):
		return false
	var safe_stats := {
		"correct": clampi(int(learning_stats.get("correct", 0)), 0, 100),
		"attempts": clampi(int(learning_stats.get("attempts", 0)), 0, 100),
		"best_streak": clampi(int(learning_stats.get("best_streak", 0)), 0, 100)
	}
	safe_stats["concept_attempts"] = clampi(int(learning_stats.get("concept_attempts", safe_stats["attempts"])), 0, int(safe_stats["attempts"]))
	safe_stats["hydro_managed_closures"] = clampi(int(learning_stats.get("hydro_managed_closures", 0)), 0, int(safe_stats["attempts"]))
	minigame_scores[player_idx] = {"score": clampi(score, 0, MINIGAME_SCORE_LIMIT), "stats": safe_stats}
	minigame_submission_changed.emit(get_minigame_state())
	if minigame_scores.size() >= players.size():
		_finalize_minigame()
	return true

func _submit_ai_minigame_score(player_idx: int, round_id: int) -> void:
	if active_minigame.is_empty() or int(active_minigame.get("round_id", -1)) != round_id or str(active_minigame.get("phase", "")) != "playing" or minigame_scores.has(player_idx):
		return
	if player_idx < 0 or player_idx >= players.size() or not bool(players[player_idx].get("is_ai", false)):
		return
	var score := _generate_ai_minigame_score(player_idx)
	submit_minigame_score(player_idx, score, _last_ai_minigame_stats)

func _record_ai_simulation_stats(correct: int, attempts: int, concept_attempts: int = -1, closures: int = 0) -> void:
	_last_ai_minigame_stats = {"correct": correct, "attempts": attempts, "best_streak": 1 if correct > 0 else 0, "concept_attempts": attempts if concept_attempts < 0 else concept_attempts, "hydro_managed_closures": closures}

func _generate_ai_minigame_score(player_idx: int) -> int:
	_record_ai_simulation_stats(0, 0)
	var round_seed := int(active_minigame.get("seed", 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = round_seed + player_idx * 7919 + 101
	if str(active_minigame.get("id", "")) == "solar_align":
		# AI도 패널 12개와 구름 장애물을 차례로 판정합니다. 난이도 차이는
		# 올바른 차선 선택률과 점프 반응률로 만들어 무작위 점수 지급을 피합니다.
		var simulated_score := 0
		var successful_panels := 0
		var panel_accuracy := rng.randf_range(0.58, 0.88)
		var jump_accuracy := rng.randf_range(0.62, 0.92)
		for gate_index in range(12):
			if rng.randf() <= panel_accuracy:
				successful_panels += 1
				simulated_score += 100
			else:
				simulated_score = maxi(0, simulated_score - 25)
			if gate_index % 2 == 1:
				simulated_score += 30 if rng.randf() <= jump_accuracy else -20
		_record_ai_simulation_stats(successful_panels, 18, 12)
		return maxi(0, simulated_score)
	if str(active_minigame.get("id", "")) == "wind_rhythm":
		# AI도 여섯 번의 일반 풍향 정렬과 두 번의 위험 돌풍 대응을
		# 각각 판정합니다. 풍속이 높고 정렬 반응이 정확할수록 점수가 큽니다.
		var simulated_score := 0
		var aligned_phases := 0
		var safe_storms := 0
		var scored_ticks := 0
		var alignment_skill := rng.randf_range(0.58, 0.90)
		var storm_reaction := rng.randf_range(0.68, 0.95)
		for phase_index in range(8):
			if phase_index in [3, 7]:
				if rng.randf() <= storm_reaction:
					safe_storms += 1
					simulated_score += 75
				else:
					simulated_score = maxi(0, simulated_score - 35)
				continue
			var simulated_wind_speed := rng.randi_range(7, 22)
			var aligned_ticks := rng.randi_range(5, 9) if rng.randf() <= alignment_skill else rng.randi_range(1, 4)
			if aligned_ticks >= 5:
				aligned_phases += 1
			scored_ticks += aligned_ticks
			simulated_score += aligned_ticks * (7 + int(round(float(simulated_wind_speed) * 0.85)))
		_record_ai_simulation_stats(mini(safe_storms, aligned_phases), scored_ticks + 2)
		return maxi(0, simulated_score)
	if str(active_minigame.get("id", "")) == "grid_balance":
		# 모두 같은 도시 수요 seed를 사용합니다. AI도 W/S와 같은 최대 변화 속도로
		# 공급을 움직이고, 실제 평균 간격과 1초 유지 행동을 계산합니다.
		var control_skill := rng.randf_range(0.58, 0.91)
		var demand_rng := RandomNumberGenerator.new()
		demand_rng.seed = round_seed
		var demand := float(demand_rng.randi_range(5, 8) * 10)
		var demand_target := demand
		var supply := 50.0
		var desired_supply := supply
		var reaction_remaining := lerpf(1.4, 0.3, control_skill)
		var reaction_seconds := lerpf(1.4, 0.3, control_skill)
		var aim_error := lerpf(10.0, 1.0, control_skill)
		var gap_integral := 0.0
		var phase_elapsed := 0.0
		var stable_time := 0.0
		var phase_adjusted := false
		var ever_adjusted := false
		var phase_scored := false
		var stable_phases := 0
		var attempts := 0
		const STEP := 0.05
		for _tick in range(600):
			reaction_remaining -= STEP
			if reaction_remaining <= 0.0:
				desired_supply = demand + rng.randf_range(-aim_error, aim_error)
				reaction_remaining += reaction_seconds
			var previous_supply := supply
			if absf(desired_supply - supply) > 1.0:
				supply = clampf(supply + signf(desired_supply - supply) * SMART_GRID_BALANCE.SUPPLY_CHANGE_SPEED * STEP, 20.0, 120.0)
			phase_adjusted = phase_adjusted or not is_equal_approx(previous_supply, supply)
			ever_adjusted = ever_adjusted or phase_adjusted
			demand = lerpf(demand, demand_target, 1.0 - exp(-STEP * 1.15))
			var gap := absf(supply - demand)
			gap_integral += gap * STEP
			if gap <= SMART_GRID_BALANCE.BALANCE_TOLERANCE and phase_adjusted and not phase_scored:
				stable_time += STEP
				if stable_time >= 1.0:
					stable_phases += 1
					attempts += 1
					phase_scored = true
			else:
				stable_time = 0.0
			phase_elapsed += STEP
			if phase_elapsed >= SMART_GRID_BALANCE.DEMAND_PHASE_SECONDS:
				if phase_adjusted and not phase_scored:
					attempts += 1
				phase_elapsed = 0.0
				phase_scored = false
				phase_adjusted = false
				stable_time = 0.0
				var event: Dictionary = SMART_GRID_BALANCE.DEMAND_EVENTS[demand_rng.randi_range(0, SMART_GRID_BALANCE.DEMAND_EVENTS.size() - 1)]
				var previous_target := demand_target
				demand_target = clampf(demand_target + float(event["delta"]), 30.0, 110.0)
				if is_equal_approx(previous_target, demand_target):
					phase_adjusted = ever_adjusted
		var average_gap := gap_integral / 30.0
		_record_ai_simulation_stats(stable_phases, attempts)
		_last_ai_minigame_stats["grid_average_gap"] = average_gap
		return SMART_GRID_BALANCE.score_for_average_gap(average_gap) if ever_adjusted else 0
	if str(active_minigame.get("id", "")) == "standby_hunt":
		# 사람과 같은 코스에서 제한 시간 내에 도달한 기기만 점검합니다.
		var course_rng := RandomNumberGenerator.new()
		course_rng.seed = round_seed
		var simulated_score := 0
		var successful_cuts := 0
		var cuts := 0
		var recognition_skill := rng.randf_range(0.62, 0.91)
		var pace := STANDBY_POWER_HUNT.RUN_SPEED * rng.randf_range(0.72, 0.94)
		var distance := 1.0 + pace * float(active_minigame.get("duration", MINIGAME_DURATION_SECONDS))
		for device in STANDBY_POWER_HUNT.DEVICES.for_round(course_rng):
			if float(device["x"]) > distance:
				break
			if bool(device["waste"]):
				cuts += 1
				if rng.randf() <= recognition_skill:
					successful_cuts += 1
					simulated_score += STANDBY_POWER_HUNT.score_for_saved_watts(int(device["standby"]))
				else:
					simulated_score = maxi(0, simulated_score - 24)
			elif rng.randf() > recognition_skill:
				cuts += 1
				simulated_score = maxi(0, simulated_score - 48)
		_record_ai_simulation_stats(successful_cuts, cuts)
		return maxi(0, simulated_score)
	if str(active_minigame.get("id", "")) == "hydro_gate":
		# AI도 플레이어와 같은 강우·시작 수위를 겪고, 수문까지 이동한 뒤
		# 연타로 열고 방류를 멈추는 시점을 판단합니다.
		var water_level := HYDRO_GATE_RUN.initial_level_for_seed(round_seed)
		var generated_kwh := 0.0
		var open_gate := -1
		var open_start_level := 0.0
		var open_elapsed := 0.0
		var charge := 0.0
		var timing_skill := rng.randf_range(0.58, 0.92)
		var target_level := lerpf(68.0, 75.0, timing_skill) + rng.randf_range(-2.0, 2.0)
		var mash_rate := lerpf(6.0, 9.5, timing_skill)
		var station := 1
		var target_gate := 1
		var travel_remaining := lerpf(2.8, 1.8, timing_skill)
		var opened_gates := 0
		var managed_closures := 0
		var overflowed := false
		const STEP := 0.05
		for tick in range(600):
			var elapsed := float(tick) * STEP
			var overflow_eta := HYDRO_GATE_RUN.dry_overflow_seconds(water_level, elapsed, round_seed)
			if open_gate < 0:
				if travel_remaining > 0.0:
					travel_remaining -= STEP
					if travel_remaining <= 0.0:
						station = target_gate
				elif water_level >= target_level or (overflow_eta >= 0.0 and overflow_eta < 2.0):
					if water_level > HYDRO_GATE_RUN.GATE_LEVELS[station] + 1.0:
						charge += STEP * mash_rate * HYDRO_GATE_RUN.CHARGE_PER_TAP
						if charge >= 1.0:
							opened_gates += 1
							open_gate = station
							open_start_level = water_level
							open_elapsed = 0.0
							charge = 0.0
			var flow := HYDRO_GATE_RUN.flow_for_gate(water_level, open_gate)
			generated_kwh += HYDRO_GATE_RUN.power_for_gate(water_level, open_gate) * 1000.0 * STEP / 3600.0
			water_level += (HYDRO_GATE_RUN.inflow_for_time(elapsed + STEP * 0.5, round_seed) - flow * HYDRO_GATE_RUN.DRAIN_PER_FLOW) * STEP
			if open_gate >= 0:
				open_elapsed += STEP
				var can_rebuild_head := HYDRO_GATE_RUN.inflow_for_time(elapsed, round_seed) < 13.0 or water_level < 70.0
				var ready_to_close := open_elapsed > lerpf(1.5, 2.3, timing_skill) and water_level < open_start_level - lerpf(5.0, 9.0, timing_skill)
				if water_level <= HYDRO_GATE_RUN.GATE_LEVELS[open_gate] + 1.0 or (can_rebuild_head and ready_to_close):
					# 마른 수문 자동 정지는 플레이어가 닫아 낙차를 다시 확보한 행동이 아닙니다.
					if water_level > HYDRO_GATE_RUN.GATE_LEVELS[open_gate] + 1.0 and can_rebuild_head and ready_to_close:
						managed_closures += 1
					open_gate = -1
					var predicted_level := water_level + HYDRO_GATE_RUN.inflow_for_time(elapsed + 1.5, round_seed) * 2.0
					target_gate = 2 if predicted_level >= 85.0 and water_level >= 65.0 else 1
					travel_remaining = absf(float(target_gate - station)) * lerpf(2.2, 1.5, timing_skill)
					target_level = (lerpf(81.0, 87.0, timing_skill) if target_gate == 2 else lerpf(67.0, 75.0, timing_skill)) + rng.randf_range(-2.0, 2.0)
			if water_level >= 100.0:
				overflowed = true
				break
		_record_ai_simulation_stats(0 if overflowed else opened_gates, opened_gates + managed_closures, -1, 0 if overflowed else managed_closures)
		_last_ai_minigame_stats["hydro_overflowed"] = overflowed
		return clampi(roundi(generated_kwh * HYDRO_GATE_RUN.SCORE_PER_KWH), 0, MINIGAME_SCORE_LIMIT)
	if str(active_minigame.get("id", "")) == "energy_sort":
		# AI도 같은 순서의 6종 원천을 30초간 실제 배송 횟수와 구분 정확도로 판정합니다.
		var knowledge := rng.randf_range(0.67, 0.89)
		var delivery_seconds := rng.randf_range(1.18, 1.68)
		var score_total := 0
		var deliveries := int(30.0 / delivery_seconds)
		var retry_cost := 0
		var first_attempts := 0
		var correct_deliveries := 0
		for step in range(deliveries):
			if step + retry_cost >= deliveries:
				break
			var source: Dictionary = ENERGY_SOURCE_SORT.source_for_step(round_seed, step)
			first_attempts += 1
			var target_bin := int(source["kind"]) if rng.randf() < knowledge else 1 - int(source["kind"])
			if target_bin == int(source["kind"]):
				correct_deliveries += 1
				score_total += ENERGY_SOURCE_SORT.CORRECT_POINTS
			else:
				score_total = maxi(0, score_total - ENERGY_SOURCE_SORT.WRONG_PENALTY)
				retry_cost += 1 # Correct the same item without points, spending another trip.
		_record_ai_simulation_stats(correct_deliveries, first_attempts + retry_cost, first_attempts)
		return clampi(score_total, 0, MINIGAME_SCORE_LIMIT)
	if str(active_minigame.get("id", "")) == "battery_relay":
		# AI도 같은 5초 햇빛/구름 주기에 따라 발전소↔배터리↔도시를 왕복합니다.
		var battery_units := BATTERY_SHUTTLE.INITIAL_CHARGE
		var score_total := 0
		var pace := rng.randf_range(0.58, 0.90)
		var stored_units := 0
		var supplied_units := 0
		for phase_index in range(30):
			var possible_trips := clampi(roundi(1.0 + pace * 2.0 + rng.randf_range(-0.55, 0.45)), 1, 3)
			if phase_index % 2 != 0:
				continue # A shuttle trip needs about two seconds.
			possible_trips = 1
			if BATTERY_SHUTTLE.is_sunny_at(float(phase_index), round_seed):
				var stored := mini(possible_trips, BATTERY_SHUTTLE.BATTERY_CAPACITY - battery_units)
				stored_units += stored
				battery_units += stored
				score_total += stored * BATTERY_SHUTTLE.STORE_POINTS
			else:
				var supplied := mini(possible_trips, battery_units)
				supplied_units += supplied
				battery_units -= supplied
				score_total += supplied * BATTERY_SHUTTLE.SUPPLY_POINTS
		_record_ai_simulation_stats(supplied_units, stored_units + supplied_units)
		return clampi(score_total, 0, MINIGAME_SCORE_LIMIT)
	if str(active_minigame.get("id", "")) == "eco_commute":
		# AI도 60초 동안 정차할 정류장과 뛰어오는 학생을 기다릴지를 골라 승객을 모읍니다.
		var score_total := 0
		var driving_skill := rng.randf_range(0.58, 0.91)
		var trips := 2 if driving_skill < 0.82 else 3
		var delivered_trips := 0
		for trip in range(trips):
			var riders := 0
			for stop in range(SHARED_SCHOOL_BUS.STOP_OFFSETS.size()):
				if rng.randf() < driving_skill:
					var total_at_stop := rng.randi_range(15, 19)
					var runners := rng.randi_range(5, 11)
					var waited := rng.randf() < driving_skill * 0.82
					var boarded := total_at_stop if waited else total_at_stop - runners
					riders = mini(SHARED_SCHOOL_BUS.BUS_CAPACITY, riders + boarded)
			if rng.randf() < driving_skill + 0.08:
				if riders > 0:
					delivered_trips += 1
				score_total += SHARED_SCHOOL_BUS.score_for_trip(riders, SHARED_SCHOOL_BUS.SCHOOL_OFFSET)
		_record_ai_simulation_stats(delivered_trips, trips)
		return clampi(score_total, 0, MINIGAME_SCORE_LIMIT)
	if str(active_minigame.get("id", "")) == "heat_leak":
		# 이미 열린 창문은 다음 바람에서 새로 열지 않습니다. 처음 열린 시각을
		# 보존하여 늦게 닫을수록 사람과 같은 점수 감소를 받습니다.
		var score_total := 0
		var close_skill := rng.randf_range(0.67, 0.89)
		var closed_windows := 0
		var attempts := 0
		var opened: Array[bool] = [false, false, false, false, false, false]
		var opened_since: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
		var actions: Array[Dictionary] = []
		var next_wave := 0
		var hero_x := 0.0
		var target_window := -1
		var action_delay := 0.0
		const STEP := 0.05
		for tick in range(600):
			var elapsed := float(tick) * STEP
			while next_wave < HEAT_LEAK_DASH.WAVE_COUNT and elapsed >= HEAT_LEAK_DASH.wave_time(round_seed, next_wave):
				var newly_opened := 0
				for window_idx in HEAT_LEAK_DASH.wave_positions(round_seed, next_wave):
					if opened[window_idx]:
						continue
					opened[window_idx] = true
					opened_since[window_idx] = elapsed
					actions.append({"kind": "open", "window": window_idx, "time": elapsed, "wave": next_wave})
					newly_opened += 1
					if newly_opened >= HEAT_LEAK_DASH.OPEN_PER_WAVE:
						break
				next_wave += 1
			action_delay = maxf(0.0, action_delay - STEP)
			if target_window < 0 and action_delay <= 0.0:
				var closest_distance := INF
				for window_idx in range(opened.size()):
					var distance := absf(hero_x - float(HEAT_LEAK_DASH.WINDOW_X[window_idx]))
					if opened[window_idx] and distance < closest_distance:
						closest_distance = distance
						target_window = window_idx
				# 판단을 잘못한 경우에는 실제 닫힌 창문을 점검해 감점받습니다.
				if target_window >= 0 and rng.randf() > close_skill:
					target_window = rng.randi_range(0, opened.size() - 1)
			if target_window < 0:
				continue
			hero_x = move_toward(hero_x, float(HEAT_LEAK_DASH.WINDOW_X[target_window]), HEAT_LEAK_DASH.RUN_SPEED * STEP)
			if absf(hero_x - float(HEAT_LEAK_DASH.WINDOW_X[target_window])) > HEAT_LEAK_DASH.CLOSE_REACH:
				continue
			attempts += 1
			if opened[target_window]:
				var points := HEAT_LEAK_DASH.score_for_close(elapsed - opened_since[target_window])
				score_total += points
				closed_windows += 1
				actions.append({"kind": "close", "window": target_window, "time": elapsed, "since": opened_since[target_window], "points": points})
				opened[target_window] = false
			else:
				score_total = maxi(0, score_total - 15)
				actions.append({"kind": "miss", "window": target_window, "time": elapsed})
			target_window = -1
			action_delay = rng.randf_range(0.4, 1.2)
		_record_ai_simulation_stats(closed_windows, attempts)
		_last_ai_minigame_stats["heat_actions"] = actions
		return clampi(score_total, 0, MINIGAME_SCORE_LIMIT)
	return rng.randi_range(520, 1120)

func get_minigame_state() -> Dictionary:
	return {
		"active": not active_minigame.is_empty(),
		"game": active_minigame.duplicate(true),
		"time_remaining": minigame_time_remaining,
		"ready_count": minigame_ready_players.size(),
		"ready_players": minigame_ready_players.keys(),
		"guide_remaining": maxf(0.0, minigame_guide_timeout) if minigame_waiting_for_start else 0.0,
		"countdown_remaining": minigame_countdown_remaining,
		"submitted_count": minigame_scores.size(),
		"player_count": players.size(),
		"submitted_players": minigame_scores.keys()
	}

func has_minigame_goal_actions(game_id: String, score: int, stats: Dictionary) -> bool:
	# Recorded goal actions are separate from competition and are not mastery.
	var correct := int(stats.get("correct", 0))
	var attempts := int(stats.get("attempts", 0))
	var concept_attempts := int(stats.get("concept_attempts", attempts))
	if score <= 0 or correct <= 0 or correct > attempts:
		return false
	match game_id:
		"solar_align":
			return correct >= 3 and concept_attempts >= correct and float(correct) / float(concept_attempts) >= 0.6
		"energy_sort", "standby_hunt", "heat_leak":
			return correct >= 2 and concept_attempts >= correct and float(correct) / float(concept_attempts) >= 0.6
		"hydro_gate":
			return correct >= 1 and int(stats.get("hydro_managed_closures", 0)) >= 1
		"battery_relay", "eco_commute":
			return correct >= 1
		"wind_rhythm":
			return correct >= 1 # UI reports pairs of alignment and newly chosen storm brake.
		"grid_balance":
			return correct >= 2
	return false

func _finalize_minigame() -> void:
	if active_minigame.is_empty() or str(active_minigame.get("phase", "")) != "playing":
		return
	active_minigame["phase"] = "results"
	minigame_time_remaining = 0.0
	var order: Array[int] = []
	for player_idx in range(players.size()):
		if not minigame_scores.has(player_idx):
			minigame_scores[player_idx] = {"score": 0, "stats": {}}
		order.append(player_idx)
	order.sort_custom(func(a: int, b: int):
		var score_a := int((minigame_scores[a] as Dictionary).get("score", 0))
		var score_b := int((minigame_scores[b] as Dictionary).get("score", 0))
		return score_a > score_b if score_a != score_b else a < b
	)
	var results: Array[Dictionary] = []
	var previous_score := -1
	var shared_rank := 0
	for order_index in range(order.size()):
		var player_idx := order[order_index]
		var entry: Dictionary = minigame_scores[player_idx]
		var player_score := int(entry.get("score", 0))
		if order_index == 0 or player_score != previous_score:
			shared_rank = order_index + 1
		previous_score = player_score
		var reward_index := mini(shared_rank - 1, MINIGAME_RANK_REWARDS.size() - 1)
		var goal_checked := has_minigame_goal_actions(str(active_minigame.get("id", "")), player_score, entry.get("stats", {}))
		var reward := MINIGAME_RANK_REWARDS[reward_index] if goal_checked else 0
		var result_rank := shared_rank if player_score > 0 else 0
		players[player_idx]["energy"] = int(players[player_idx].get("energy", 0)) + reward
		players[player_idx]["minigame_score_total"] = int(players[player_idx].get("minigame_score_total", 0)) + int(entry.get("score", 0))
		players[player_idx]["minigame_energy_earned"] = int(players[player_idx].get("minigame_energy_earned", 0)) + reward
		if result_rank == 1 and goal_checked:
			players[player_idx]["minigame_wins"] = int(players[player_idx].get("minigame_wins", 0)) + 1
		player_state_changed.emit(player_idx)
		results.append({
			"rank": result_rank,
			"goal_checked": goal_checked,
			"player_idx": player_idx,
			"name": players[player_idx]["name"],
			"score": int(entry.get("score", 0)),
			"reward": reward,
			"stats": (entry.get("stats", {}) as Dictionary).duplicate(true)
		})
	var completed_id := str(active_minigame.get("id", ""))
	if bool(active_minigame.get("board_round", false)):
		var reached := 0
		for entry in results:
			if not bool(players[int(entry["player_idx"])].get("is_ai", false)) and bool(entry["goal_checked"]):
				reached += 1
		var required := team_goal_required()
		var part: String = MINIGAME_TEAM_PARTS[completed_id]
		if reached >= required:
			team_parts[part] = int(team_parts.get(part, 0)) + 1
		active_minigame["team_goal_result"] = {"part": part, "reached": reached, "required": required, "awarded": reached >= required}
	if not completed_id.is_empty() and completed_id not in completed_minigame_ids:
		completed_minigame_ids.append(completed_id)
	status_message_posted.emit("이번 미니게임이 끝났어요. 순위와 목표 행동을 함께 확인해요.")
	active_minigame["results"] = results.duplicate(true)
	minigame_finished.emit(results)
	_schedule_game_action(MINIGAME_RESULTS_SECONDS, _complete_minigame_turn.bind(minigame_round_count))

func team_goal_required() -> int:
	var human_count := 0
	for player in players:
		if not bool(player.get("is_ai", false)): human_count += 1
	return floori(human_count / 2.0) + 1

func _complete_minigame_turn(round_id: int) -> void:
	if active_minigame.is_empty() or int(active_minigame.get("round_id", -1)) != round_id:
		return
	active_minigame.clear()
	minigame_scores.clear()
	minigame_time_remaining = 0.0
	minigame_trigger_player_idx = -1
	end_turn()

func submit_spectator_quiz_guess(observer_idx: int, target_idx: int, choice: String) -> Dictionary:
	var result := {"accepted": false}
	if not is_game_active or current_state != TurnState.RESOLVING_QUIZ or target_idx != active_quiz_player_idx:
		return result
	if observer_idx < 0 or observer_idx >= players.size() or target_idx < 0 or target_idx >= players.size():
		return result
	if observer_idx == target_idx or bool(players[observer_idx].get("is_ai", false)):
		return result
	if active_spectator_quiz_attempts.has(observer_idx) or choice not in active_quiz_data.get("options", []):
		return result

	active_spectator_quiz_attempts[observer_idx] = true
	_private_spectator_answers[observer_idx] = choice
	result["accepted"] = true
	quiz_response_window_changed.emit()
	if quiz_collecting_peers and not _awaiting_quiz_peers():
		_reveal_quiz_answers()
	return result

func _awaiting_quiz_peers() -> bool:
	for idx in range(players.size()):
		if idx != active_quiz_player_idx and not bool(players[idx].get("is_ai", false)) and (NetworkManager.is_online or idx == 0) and not active_spectator_quiz_attempts.has(idx):
			return true
	return false

func quiz_peer_grace_seconds() -> float:
	return QUIZ_PEER_GRACE_SECONDS * (2.0 if QuizDatabase.extra_reading_time else 1.0)

func _clear_private_quiz() -> void:
	_private_spectator_answers.clear()
	_pending_quiz_answer.clear()
	quiz_collecting_peers = false

func _follow_shortcut(player_idx: int, from_tile: int, target_tile: int, shortcut_history: Array[int], message: String) -> void:
	var updated_history := shortcut_history.duplicate()
	if from_tile not in updated_history:
		updated_history.append(from_tile)
	if target_tile in updated_history or updated_history.size() >= BoardGrid.TILE_COUNT:
		status_message_posted.emit("⚠️ 사다리·미끄럼틀 반복 구간을 감지해 현재 칸에서 이동을 멈춥니다.")
		end_turn()
		return
	status_message_posted.emit(message)
	_schedule_game_action(0.8, move_player_to.bind(player_idx, target_tile, updated_history))

# 퀴즈 결과 처리
func on_network_quiz_resolved(player_idx: int, is_correct: bool, selected_choice: String = "") -> void:
	if not is_game_active or current_state != TurnState.RESOLVING_QUIZ or player_idx != active_quiz_player_idx:
		return
	if not _pending_quiz_answer.is_empty():
		return
	_pending_quiz_answer = {"correct": is_correct, "choice": selected_choice}
	if not guided_tutorial_active and _awaiting_quiz_peers():
		quiz_collecting_peers = true
		active_quiz_time_remaining = quiz_peer_grace_seconds()
		quiz_response_window_changed.emit()
		return
	_reveal_quiz_answers()

func _reveal_quiz_answers() -> void:
	var player_idx := active_quiz_player_idx
	var is_correct := bool(_pending_quiz_answer["correct"])
	var selected_choice := str(_pending_quiz_answer["choice"])
	quiz_collecting_peers = false
	for idx: int in _private_spectator_answers:
		var correct: bool = _private_spectator_answers[idx] == active_quiz_data["answer"]
		var bonus := SPECTATOR_QUIZ_BONUS_SCORE if correct else 0
		players[idx]["bonus_quiz_score"] = int(players[idx].get("bonus_quiz_score", 0)) + bonus
		spectator_quiz_bonus_resolved.emit(idx, player_idx, correct, bonus)
		player_state_changed.emit(idx)
	var cur_p = players[player_idx]
	var resolved_quiz := active_quiz_data.duplicate(true)
	last_quiz_choice = selected_choice
	quiz_resolved.emit(player_idx, is_correct)
	if is_correct:
		var reward_energy: int = active_quiz_data.get("reward_energy", 2)
		cur_p["energy"] += reward_energy
		cur_p["skill_energy"] += reward_energy
		cur_p["quiz_correct"] += 1
		team_quiz_correct += 1
		kingdom_progress_changed.emit(projects_built, CONSTRUCTION_PROJECTS.size(), kingdom_health)
		AudioManager.play_correct_sfx()
		status_message_posted.emit("정답! 에너지 +%d · 기술 에너지 +%d · 필요한 부품 1개를 고르세요." % [reward_energy, reward_energy])
		_offer_quiz_component(player_idx)
	else:
		AudioManager.play_wrong_sfx()
		if cur_p["shield"]:
			cur_p["shield"] = false
			status_message_posted.emit("🛡️ 오답이지만 방패 쉴드로 후퇴를 방어했습니다!")
		else:
			var prev_pos = max(0, cur_p["position"] - 1)
			var penalty_from_pos := int(cur_p["position"])
			cur_p["position"] = prev_pos
			_record_player_movement(player_idx, penalty_from_pos, prev_pos)
			player_moved.emit(player_idx, penalty_from_pos, prev_pos)
			status_message_posted.emit("❌ 아쉽습니다! 오답 페널티로 1칸 뒤로 물러납니다.")
	player_state_changed.emit(player_idx)
	active_quiz_data.clear()
	active_quiz_player_idx = -1
	active_quiz_time_remaining = 0.0
	active_spectator_quiz_attempts.clear()
	_clear_private_quiz()
	# Practice advances only when the child closes the explanation. A hidden
	# reading timer must not cancel the review and strand the tutorial stage.
	if guided_tutorial_active:
		return
	var review_turn := total_turns
	_schedule_game_action(quiz_result_reading_seconds(resolved_quiz, learning_grade), func():
		if total_turns == review_turn and current_turn_idx == player_idx and current_state == TurnState.RESOLVING_QUIZ and not open_market_active and not village_construction_active:
			if component_choices.has(player_idx):
				finish_quiz_review(player_idx)
			else:
				end_turn()
	)

func _reset_learning_flow() -> void:
	_clear_private_quiz()
	team_parts.clear()
	component_choices.clear()
	component_choice_serial = 0
	team_plan = {"active": false, "remaining": 20.0, "choices": {}, "ready": {}, "weather": "clear", "request": 0, "reasons": {}}
	energy_trial.clear()
	energy_trial_retries = 0
	previous_energy_trial.clear()
	_learning_update_remaining = 0.0
	_village_result_finalized = false

func get_component_choice_state() -> Dictionary:
	return {"choices": component_choices.duplicate(true), "serial": component_choice_serial}

func get_team_plan_state() -> Dictionary:
	return team_plan.duplicate(true)

func _donated_plant_ids() -> Array[int]:
	var ids: Array[int] = []
	for id in EnergyTrial.RENEWABLE_PROJECT_IDS:
		if built_project_owners.get(id, 0) == -1:
			ids.append(id)
	return ids

func get_renewable_plant_ids() -> Array[int]:
	return EnergyTrial.renewable_plant_ids(built_project_ids, _donated_plant_ids())

func get_energy_trial_state() -> Dictionary:
	var state := energy_trial.duplicate(true)
	if not state.is_empty():
		state["can_retry"] = energy_trial_retries < 1 and not bool(state.get("success", false))
		state["summary"] = {"success": state["success"], "renewable_plant_ids": state["renewable_plant_ids"],
			"power_target_met": state["power_target_met"], "coverage": state["coverage"],
			"daytime_coverage": state["daytime_coverage"], "night_coverage": state["night_coverage"]}
		if EnergyTrial.is_complete(state):
			var summary := EnergyTrial.summarize(state, CONSTRUCTION_PROJECTS)
			summary["comparison"] = EnergyTrial.comparison(previous_energy_trial, summary)
			state["summary"] = summary
			if guided_tutorial_active:
				var personal := EnergyTrial.summarize(state, CONSTRUCTION_PROJECTS, 0)
				personal["comparison"] = EnergyTrial.comparison(previous_energy_trial.get("personal", {}), personal)
				state["practice_result"] = personal
	return state

func _component_options(player_idx: int) -> Array[String]:
	var options: Array[String] = []
	var goals: Array = [int((team_plan.get("choices", {}) as Dictionary).get(player_idx, [0, 3, 2, 4][player_idx % 4]))]
	for goal in (team_plan.get("choices", {}) as Dictionary).values():
		if not int(goal) in goals:
			goals.append(int(goal))
	var inventory := get_team_inventory()
	for goal in goals:
		if int(goal) < 0 or int(goal) >= CONSTRUCTION_PROJECTS.size() or int(goal) in built_project_ids:
			continue
		var recipe: Dictionary = CONSTRUCTION_PROJECTS[int(goal)]["requirements"]
		for item in recipe:
			if int(inventory.get(item, 0)) < int(recipe[item]) and not str(item) in options:
				options.append(str(item))
	for item in ["solar_panel", "battery", "smart_grid", "hydro_turbine", "insulation"]:
		if not item in options:
			options.append(item)
	return options.slice(0, 3)

func _offer_quiz_component(player_idx: int) -> void:
	component_choice_serial += 1
	component_choices[player_idx] = {"token": component_choice_serial, "options": _component_options(player_idx), "phase": "waiting", "remaining": 8.0, "project_idx": int((team_plan["choices"] as Dictionary).get(player_idx, [0, 3, 2, 4][player_idx % 4]))}
	component_choice_changed.emit(get_component_choice_state())

func finish_quiz_review(player_idx: int) -> void:
	if NetworkManager.is_online and not NetworkManager.is_host:
		NetworkManager.request_learning_action("quiz_review", {"player_idx": player_idx})
		return
	if not component_choices.has(player_idx) or not is_game_active:
		return
	var choice: Dictionary = component_choices[player_idx]
	if str(choice.get("phase", "")) != "waiting":
		return
	choice["phase"] = "choosing"
	component_choice_changed.emit(get_component_choice_state())

func choose_quiz_component(player_idx: int, item_id: String, token: int) -> bool:
	if NetworkManager.is_online and not NetworkManager.is_host:
		NetworkManager.request_learning_action("quiz_component", {"player_idx": player_idx, "item_id": item_id, "token": token})
		return true
	if player_idx < 0 or player_idx >= players.size() or not component_choices.has(player_idx) or not is_game_active:
		return false
	var choice: Dictionary = component_choices[player_idx]
	if int(choice.get("token", -1)) != token or str(choice.get("phase", "")) != "choosing" or not item_id in choice.get("options", []):
		return false
	# Consume before signals: repeated RPCs and review timers cannot grant twice.
	component_choices.erase(player_idx)
	var inventory: Dictionary = players[player_idx]["inventory"]
	inventory[item_id] = int(inventory.get(item_id, 0)) + 1
	player_inventory_changed.emit(player_idx, inventory.duplicate(true))
	component_choice_changed.emit(get_component_choice_state())
	status_message_posted.emit("%s: %s +1" % [players[player_idx]["name"], ITEM_DEFINITIONS[item_id]["name"]])
	if current_turn_idx == player_idx and current_state == TurnState.RESOLVING_QUIZ:
		end_turn()
	return true

func _update_component_choices(delta: float) -> void:
	for idx_value in component_choices.keys():
		var idx := int(idx_value)
		var choice: Dictionary = component_choices[idx]
		if str(choice.get("phase", "")) != "choosing":
			continue
		var old_second := ceili(float(choice["remaining"]))
		choice["remaining"] = maxf(0.0, float(choice["remaining"]) - delta)
		if float(choice["remaining"]) <= 0.0 or bool(players[idx].get("is_ai", false)):
			choose_quiz_component(idx, str(choice["options"][0]), int(choice["token"]))
		elif old_second != ceili(float(choice["remaining"])):
			component_choice_changed.emit(get_component_choice_state())

func select_team_project(player_idx: int, project_idx: int) -> bool:
	if NetworkManager.is_online and not NetworkManager.is_host:
		NetworkManager.request_learning_action("team_project", {"player_idx": player_idx, "project_idx": project_idx})
		return true
	if player_idx < 0 or player_idx >= players.size() or project_idx < 0 or project_idx >= CONSTRUCTION_PROJECTS.size():
		return false
	if not is_game_active and not bool(team_plan.get("active", false)):
		return false
	if team_plan["choices"].get(player_idx, -1) != project_idx:
		team_plan.get("reasons", {}).erase(player_idx)
	team_plan["choices"][player_idx] = project_idx
	team_plan["ready"].erase(player_idx)
	team_plan_changed.emit(get_team_plan_state())
	return true

func choose_village_conditions(weather: String, request: int) -> bool:
	if guided_tutorial_active or (NetworkManager.is_online and not NetworkManager.is_host) or not team_plan.get("active", false):
		return false
	if weather not in VillageChallenge.SKIES or request < 0 or request >= VillageChallenge.REQUESTS.size():
		return false
	if weather == trial_weather() and request == int(team_plan.get("request", 0)): return true
	if not team_plan.get("extended", false):
		team_plan["remaining"] += 25.0
		team_plan["extended"] = true
	team_plan["revision"] = int(team_plan.get("revision", 0)) + 1
	team_plan["weather"] = weather
	team_plan["request"] = request
	team_plan["ready"] = {}
	team_plan_changed.emit(get_team_plan_state())
	return true

func trial_weather() -> String:
	return str(team_plan.get("weather", "clear"))

func set_plan_reason(player_idx: int, project_idx: int, reason: int) -> bool:
	if player_idx < 0 or player_idx >= players.size() or reason < -1 or reason > 1 or project_idx < 0 or project_idx >= CONSTRUCTION_PROJECTS.size():
		return false
	if NetworkManager.is_online and not NetworkManager.is_host:
		NetworkManager.request_learning_action("team_reason", {"player_idx": player_idx, "project_idx": project_idx, "reason": reason})
		return true
	if not team_plan.get("active", false) or team_plan["choices"].get(player_idx, -1) != project_idx or team_plan["ready"].has(player_idx):
		return false
	if not team_plan.has("reasons"): team_plan["reasons"] = {}
	team_plan["reasons"][player_idx] = reason
	team_plan_changed.emit(get_team_plan_state())
	return true

func _start_team_planning_phase() -> void:
	if bool(team_plan.get("active", false)) or village_construction_active or not energy_trial.is_empty():
		return
	# Earned choices survive the exploration deadline; settle them once before planning.
	for idx in component_choices.keys():
		var choice: Dictionary = component_choices[idx]
		choice["phase"] = "choosing"
		choose_quiz_component(int(idx), str(choice["options"][0]), int(choice["token"]))
	is_game_active = false
	active_quiz_data.clear()
	active_quiz_player_idx = -1
	active_quiz_time_remaining = 0.0
	pending_lap_reward.clear()
	open_market_active = false
	current_state = TurnState.GAME_OVER
	team_plan["active"] = true
	team_plan["remaining"] = 20.0
	team_plan["ready"] = {}
	for idx in range(players.size()):
		if not team_plan["choices"].has(idx):
			team_plan["choices"][idx] = [0, 3, 2, 4][idx % 4]
		if players[idx].get("is_ai", false): team_plan["reasons"][idx] = 0
	team_plan_changed.emit(get_team_plan_state())
	status_message_posted.emit("모은 부품으로 어떤 시설을 지을까요? 친구들과 골라 보세요.")

func confirm_team_plan(player_idx: int) -> bool:
	if NetworkManager.is_online and not NetworkManager.is_host:
		NetworkManager.request_learning_action("team_confirm", {"player_idx": player_idx, "revision": team_plan.get("revision", 0)})
		return true
	if not bool(team_plan.get("active", false)) or player_idx < 0 or player_idx >= players.size():
		return false
	team_plan["ready"][player_idx] = true
	team_plan_changed.emit(get_team_plan_state())
	if team_plan["ready"].size() == players.size():
		_finish_team_planning()
	return true

func _update_team_plan(delta: float) -> void:
	var old_second := ceili(float(team_plan["remaining"]))
	team_plan["remaining"] = maxf(0.0, float(team_plan["remaining"]) - delta)
	for idx in range(players.size()):
		if bool(players[idx].get("is_ai", false)):
			team_plan["ready"][idx] = true
	if float(team_plan["remaining"]) <= 0.0 or team_plan["ready"].size() == players.size():
		_finish_team_planning()
	elif old_second != ceili(float(team_plan["remaining"])):
		team_plan_changed.emit(get_team_plan_state())

func _finish_team_planning() -> void:
	team_plan["active"] = false
	team_plan_changed.emit(get_team_plan_state())
	_start_village_construction_phase()

func _start_energy_trial() -> void:
	village_construction_active = false
	village_ai_construction_running = false
	energy_trial = EnergyTrial.create_state(built_project_ids, players.size(), _donated_plant_ids(), trial_weather())
	energy_trial["ready"] = {}
	energy_trial["retry_available"] = energy_trial_retries < 1
	energy_trial["retry_count"] = energy_trial_retries
	_learning_update_remaining = 0.0
	energy_trial_changed.emit(get_energy_trial_state())

func set_energy_trial_mode(player_idx: int, mode: String) -> bool:
	if NetworkManager.is_online and not NetworkManager.is_host:
		NetworkManager.request_learning_action("trial_mode", {"player_idx": player_idx, "mode": mode})
		return true
	if energy_trial.is_empty() or village_construction_active or _village_result_finalized:
		return false
	if not EnergyTrial.set_mode(energy_trial, player_idx, mode):
		return false
	energy_trial_changed.emit(get_energy_trial_state())
	return true

func _update_energy_trial(delta: float) -> void:
	if EnergyTrial.is_complete(energy_trial):
		for idx in range(players.size()):
			if bool(players[idx].get("is_ai", false)):
				energy_trial["ready"][idx] = true
		if energy_trial["ready"].size() == players.size():
			_finalize_village_evaluation()
		return
	for idx in range(players.size()):
		if bool(players[idx].get("is_ai", false)):
			EnergyTrial.set_mode(energy_trial, idx, "supply" if str(energy_trial["phase"]) == "night" else "store")
	var old_phase := str(energy_trial["phase"])
	EnergyTrial.advance(energy_trial, delta)
	_learning_update_remaining -= delta
	if _learning_update_remaining <= 0.0 or str(energy_trial["phase"]) != old_phase:
		_learning_update_remaining = 0.1
		energy_trial_changed.emit(get_energy_trial_state())

func retry_practice_energy_trial() -> bool:
	if not guided_tutorial_active or NetworkManager.is_online or energy_trial.is_empty() or not EnergyTrial.is_complete(energy_trial) or _village_result_finalized:
		return false
	if previous_energy_trial.is_empty():
		previous_energy_trial = EnergyTrial.summarize(energy_trial, CONSTRUCTION_PROJECTS)
		previous_energy_trial["personal"] = EnergyTrial.summarize(energy_trial, CONSTRUCTION_PROJECTS, 0)
	_start_energy_trial()
	return true

func finish_energy_trial(player_idx: int, retry: bool = false, remove_project: int = -1, support_project: int = -1) -> void:
	if NetworkManager.is_online and not NetworkManager.is_host:
		NetworkManager.request_learning_action("trial_finish", {"player_idx": player_idx, "retry": retry, "remove_project": remove_project, "support_project": support_project, "attempt": energy_trial_retries})
		return
	if guided_tutorial_active or player_idx < 0 or player_idx >= players.size() or energy_trial.is_empty() or not EnergyTrial.is_complete(energy_trial) or _village_result_finalized or village_construction_active or energy_trial.get("ready", {}).has(player_idx):
		return
	if retry and not bool(energy_trial.get("success", false)) and energy_trial_retries < 1:
		if remove_project != -1 or support_project != -1:
			if not _apply_trial_redesign(remove_project, support_project):
				return
		previous_energy_trial = EnergyTrial.summarize(energy_trial, CONSTRUCTION_PROJECTS)
		energy_trial_retries += 1
		energy_trial.clear()
		energy_trial_changed.emit(get_energy_trial_state())
		_start_village_construction_phase()
		var assisted: Array = team_plan.get("support_recipe_ids", [])
		if not assisted.is_empty():
			var facility_names := PackedStringArray()
			for id in assisted:
				facility_names.append(CONSTRUCTION_PROJECTS[id]["name"])
			status_message_posted.emit("모둠 창고에 부족한 건설 부품을 보충했어요. 지도에 %s 시설을 지어 보세요." % ", ".join(facility_names))
		if support_project != -1:
			kingdom_progress_changed.emit(projects_built, CONSTRUCTION_PROJECTS.size(), kingdom_health)
		return
	energy_trial["ready"][player_idx] = true
	energy_trial_changed.emit(get_energy_trial_state())
	if energy_trial["ready"].size() == players.size():
		_finalize_village_evaluation()

func _apply_trial_redesign(remove_project: int, support_project: int) -> bool:
	if support_project < 0 or support_project >= CONSTRUCTION_PROJECTS.size() or support_project in built_project_ids:
		return false
	if remove_project != -1 and remove_project not in built_project_ids:
		return false
	var placements := built_project_placements.duplicate(true)
	placements.erase(remove_project)
	var project: Dictionary = CONSTRUCTION_PROJECTS[support_project]
	var placement := VILLAGE_PLACEMENT_RULES.resolve_placement(project, VILLAGE_PLACEMENT_RULES.INVALID_POSITION, placements, int(team_plan.get("request", 0)))
	if placement == VILLAGE_PLACEMENT_RULES.INVALID_POSITION:
		return false
	if remove_project != -1:
		built_project_ids.erase(remove_project)
		built_project_owners.erase(remove_project)
	if support_project in EnergyTrial.RENEWABLE_PROJECT_IDS and get_renewable_plant_ids().is_empty():
		_grant_first_plant_parts(support_project)
	else:
		# The team may supplement its design with one donated facility, without a builder reward.
		placements[support_project] = placement
		built_project_ids.append(support_project)
		built_project_owners[support_project] = -1
	built_project_placements = placements
	projects_built = built_project_ids.size()
	kingdom_health = 0
	for id in built_project_ids:
		kingdom_health += int(CONSTRUCTION_PROJECTS[id]["health"])
	kingdom_health = mini(100, kingdom_health)
	return true

func _grant_first_plant_parts(project_id: int) -> void:
	# The rescue goal requires construction, even when the class needs help getting started.
	var recipes: Array[int] = [project_id]
	var proposed := built_project_ids.duplicate()
	proposed.append(project_id)
	if not EnergyTrial.forecast(proposed, trial_weather())["can_cover"]:
		# Allow an empty-handed team to design a viable grid on its one retry.
		for companion in [3, 2, 0, 1, 4, 5, 6]:
			if companion not in proposed and EnergyTrial.forecast(proposed + [companion], trial_weather())["can_cover"]:
				recipes.append(companion)
				break
	var needed := {}
	for id in recipes:
		var requirements: Dictionary = CONSTRUCTION_PROJECTS[id]["requirements"]
		for part in requirements:
			needed[part] = int(needed.get(part, 0)) + int(requirements[part])
	var inventory := get_team_inventory()
	for part in needed:
		var missing := int(needed[part]) - int(inventory.get(part, 0))
		if missing > 0:
			team_parts[part] = int(team_parts.get(part, 0)) + missing
	team_plan["support_recipe_ids"] = recipes

static func quiz_result_reading_seconds(quiz: Dictionary, grade: int = 5) -> float:
	var reading_characters := str(quiz.get("explanation", "")).length() + str(quiz.get("answer", "")).length()
	var characters_per_second := 8.0 if grade <= 4 else 10.0
	var seconds := clampf(3.0 + float(reading_characters) / characters_per_second, 7.0, 12.0)
	return seconds * 2.0 if QuizDatabase.extra_reading_time else seconds

# 턴 종료 및 다음 플레이어 전환
func end_turn() -> void:
	if not is_game_active:
		return
	if guided_tutorial_active:
		dice_input_time_remaining = 0.0
		current_state = TurnState.WAIT_ACTION
		tutorial_turn_finished.emit()
		return
	dice_input_time_remaining = 0.0
	_last_emitted_dice_input_seconds = -1
	total_turns += 1
	current_turn_idx = (current_turn_idx + 1) % players.size()
	current_state = TurnState.WAIT_ACTION
	_schedule_game_action(0.6, start_turn)

func _handle_lap_completion(player_idx: int) -> void:
	if not is_game_active or player_idx < 0 or player_idx >= players.size():
		return
	var player: Dictionary = players[player_idx]
	var lap_number := int(player.get("laps_completed", 0)) + 1
	var finish_order: Array = lap_finish_orders.get(lap_number, [])
	if player_idx in finish_order:
		return
	finish_order.append(player_idx)
	lap_finish_orders[lap_number] = finish_order
	var rank := finish_order.size()
	var reward_count := maxi(0, 4 - rank)
	player["laps_completed"] = lap_number
	player["last_lap_rank"] = rank
	player_state_changed.emit(player_idx)
	lap_completed.emit(player_idx, lap_number, rank, reward_count)
	status_message_posted.emit("🏁 [%s] %d바퀴 %d등 완주! 원하는 발전소 부품 %d개를 받습니다." % [player["name"], lap_number, rank, reward_count])
	if reward_count <= 0:
		_complete_lap_reward(player_idx, [])
		return
	pending_lap_reward = {
		"player_idx": player_idx,
		"rank": rank,
		"remaining": reward_count,
		"total": reward_count,
		"selected_items": []
	}
	current_state = TurnState.TILE_EVENT
	if player.get("is_ai", false):
		for _reward_index in range(reward_count):
			_grant_lap_reward_item(player_idx, _choose_ai_lap_reward_item(player_idx))
	else:
		lap_reward_requested.emit(player_idx, rank, reward_count)

func claim_lap_reward(player_idx: int, item_id: String) -> bool:
	if pending_lap_reward.is_empty() or int(pending_lap_reward.get("player_idx", -1)) != player_idx:
		return false
	if not ITEM_DEFINITIONS.has(item_id) or int(pending_lap_reward.get("remaining", 0)) <= 0:
		return false
	_grant_lap_reward_item(player_idx, item_id)
	return true

func _grant_lap_reward_item(player_idx: int, item_id: String) -> void:
	if pending_lap_reward.is_empty() or not ITEM_DEFINITIONS.has(item_id):
		return
	var inventory: Dictionary = players[player_idx]["inventory"]
	inventory[item_id] = int(inventory.get(item_id, 0)) + 1
	players[player_idx]["construction_contribution"] += 1
	players[player_idx]["lap_reward_items"] += 1
	var selected_items: Array = pending_lap_reward.get("selected_items", [])
	selected_items.append(item_id)
	pending_lap_reward["selected_items"] = selected_items
	pending_lap_reward["remaining"] = int(pending_lap_reward.get("remaining", 0)) - 1
	player_inventory_changed.emit(player_idx, inventory.duplicate(true))
	player_state_changed.emit(player_idx)
	status_message_posted.emit("🎁 [%s] 완주 보상으로 %s을(를) 선택했습니다. (%d개 남음)" % [players[player_idx]["name"], ITEM_DEFINITIONS[item_id]["name"], int(pending_lap_reward["remaining"])])
	if int(pending_lap_reward["remaining"]) <= 0:
		_complete_lap_reward(player_idx, selected_items)

func _choose_ai_lap_reward_item(player_idx: int) -> String:
	var inventory: Dictionary = players[player_idx].get("inventory", {})
	var best_item := MATERIAL_DRAW_BAG[0]
	var best_missing := 999
	for project in CONSTRUCTION_PROJECTS:
		var requirements: Dictionary = project["requirements"]
		var missing_total := 0
		var missing_item := ""
		for requirement_id_variant in requirements:
			var requirement_id := str(requirement_id_variant)
			var missing := maxi(0, int(requirements[requirement_id]) - int(inventory.get(requirement_id, 0)))
			missing_total += missing
			if missing > 0 and missing_item.is_empty():
				missing_item = requirement_id
		if missing_total > 0 and missing_total < best_missing:
			best_missing = missing_total
			best_item = missing_item
	return best_item

func _complete_lap_reward(player_idx: int, selected_items: Array) -> void:
	if player_idx < 0 or player_idx >= players.size():
		return
	pending_lap_reward.clear()
	current_state = TurnState.TURN_END
	var from_tile := int(players[player_idx].get("position", BoardGrid.LAST_TILE_INDEX))
	players[player_idx]["position"] = 0
	player_moved.emit(player_idx, from_tile, 0)
	player_state_changed.emit(player_idx)
	lap_reward_completed.emit(player_idx, selected_items.duplicate())
	status_message_posted.emit("🔄 [%s] 님이 출발 칸으로 돌아와 다음 바퀴를 준비합니다." % players[player_idx]["name"])
	end_turn()

## After the reconnect grace period, finish any action that used to require this human.
func take_over_disconnected_player(player_idx: int) -> void:
	if player_idx < 0 or player_idx >= players.size():
		return
	players[player_idx]["is_ai"] = true
	player_state_changed.emit(player_idx)
	status_message_posted.emit("%s님이 돌아오지 않아 AI가 이어서 플레이합니다." % players[player_idx]["name"])
	if adventure_waiting_for_start:
		confirm_adventure_ready(player_idx)
	elif int(pending_lap_reward.get("player_idx", -1)) == player_idx:
		var rewards_left := int(pending_lap_reward.get("remaining", 0))
		for _item in range(rewards_left):
			claim_lap_reward(player_idx, _choose_ai_lap_reward_item(player_idx))
	elif not active_minigame.is_empty():
		if str(active_minigame.get("phase", "")) == "playing":
			_schedule_game_action(0.2, _submit_ai_minigame_score.bind(player_idx, int(active_minigame.get("round_id", -1))))
	elif village_construction_active:
		village_finished_players.erase(player_idx)
		_schedule_village_ai_construction()
	elif not open_market_active and current_turn_idx == player_idx:
		if current_state == TurnState.WAIT_ACTION:
			_schedule_game_action(0.2, _ai_execute_turn)
		elif current_state == TurnState.RESOLVING_QUIZ:
			_schedule_game_action(0.2, resolve_ai_quiz_if_pending.bind(player_idx))


func _schedule_game_action(delay_seconds: float, callback: Callable) -> void:
	var scheduled_session := game_session_id
	get_tree().create_timer(delay_seconds, false).timeout.connect(func():
		if is_game_active and scheduled_session == game_session_id:
			callback.call()
	)

func get_player_special_skill(player_idx: int) -> Dictionary:
	if player_idx < 0 or player_idx >= players.size():
		return DEFAULT_SPECIAL_SKILL.duplicate(true)
	var icon_path := str(players[player_idx].get("char_icon", ""))
	return (SPECIAL_SKILLS_BY_ICON.get(icon_path, DEFAULT_SPECIAL_SKILL) as Dictionary).duplicate(true)

func can_use_special_skill(player_idx: int) -> bool:
	if guided_tutorial_active:
		return false
	if not is_game_active or adventure_waiting_for_start or village_construction_active or player_idx < 0 or player_idx >= players.size():
		return false
	if current_state != TurnState.WAIT_ACTION or current_turn_idx != player_idx:
		return false
	if special_skill_used_this_turn:
		return false
	var skill := get_player_special_skill(player_idx)
	return int(players[player_idx].get("skill_energy", 0)) >= int(skill.get("cost", 0))

func get_valid_special_skill_targets(player_idx: int) -> Array[int]:
	var valid_targets: Array[int] = []
	if player_idx < 0 or player_idx >= players.size():
		return valid_targets
	var skill := get_player_special_skill(player_idx)
	var target_type := str(skill.get("target_type", "tile"))
	var effect := str(skill.get("effect", ""))
	if target_type == "self":
		valid_targets.append(player_idx)
	elif target_type == "player":
		for target_player_idx in range(players.size()):
			valid_targets.append(target_player_idx)
	elif effect == "move":
		var current_position := int(players[player_idx].get("position", 0))
		var furthest_target: int = mini(BoardGrid.LAST_TILE_INDEX - 1, current_position + int(skill.get("range", 1)))
		for target_tile in range(current_position + 1, furthest_target + 1):
			valid_targets.append(target_tile)
	else:
		for target_tile in range(1, BoardGrid.LAST_TILE_INDEX):
			if effect != "collect_material" or not collected_item_tiles.has(target_tile):
				valid_targets.append(target_tile)
	return valid_targets

func use_special_skill(player_idx: int, target_index: int) -> bool:
	if not can_use_special_skill(player_idx):
		status_message_posted.emit("⚠️ 특수기술은 자신의 턴에, 퀴즈 특수 에너지가 충분할 때만 사용할 수 있습니다.")
		return false
	var skill := get_player_special_skill(player_idx)
	var target_type := str(skill.get("target_type", "tile"))
	var effect := str(skill.get("effect", ""))
	if not _is_valid_special_skill_target(player_idx, target_index, target_type, effect, skill):
		return false

	var player: Dictionary = players[player_idx]
	player["skill_energy"] = int(player.get("skill_energy", 0)) - int(skill.get("cost", 0))
	special_skill_used_this_turn = true
	if effect == "move":
		current_state = TurnState.PLAYER_MOVING
	player_state_changed.emit(player_idx)
	AudioManager.play_special_skill_sfx(str(skill.get("id", "eco_dash")))
	special_skill_activated.emit(player_idx, target_index, skill.duplicate(true))
	status_message_posted.emit("⚡ [%s] %s 발동!" % [player["name"], skill["name"]])

	match effect:
		"move":
			_move_player_with_special_skill(player_idx, target_index)
			return true
		"energy_boost":
			players[target_index]["energy"] += int(skill.get("amount", 0))
			player_state_changed.emit(target_index)
			status_message_posted.emit("☀️ [%s] 님이 일반 에너지 +%d를 받았습니다." % [players[target_index]["name"], int(skill.get("amount", 0))])
		"purify":
			players[target_index]["shield"] = true
			players[target_index]["energy"] += int(skill.get("amount", 0))
			player_state_changed.emit(target_index)
			status_message_posted.emit("💧 [%s] 님이 정화 방패와 일반 에너지 +%d를 받았습니다." % [players[target_index]["name"], int(skill.get("amount", 0))])
		"shield":
			players[target_index]["shield"] = true
			player_state_changed.emit(target_index)
			status_message_posted.emit("🛡️ [%s] 님에게 대지 방벽이 생겼습니다." % players[target_index]["name"])
		"material_supply":
			var supply_item_id := MATERIAL_DRAW_BAG[randi() % MATERIAL_DRAW_BAG.size()]
			var target_inventory: Dictionary = players[target_index]["inventory"]
			target_inventory[supply_item_id] = int(target_inventory.get(supply_item_id, 0)) + int(skill.get("amount", 1))
			player_inventory_changed.emit(target_index, target_inventory.duplicate(true))
			player_state_changed.emit(target_index)
			status_message_posted.emit("🌲 [%s] 님이 %s을(를) 보급받았습니다." % [players[target_index]["name"], ITEM_DEFINITIONS[supply_item_id]["name"]])
		"collect_material":
			_collect_tile_item(player_idx, target_index)

	# 특수기술은 주사위와 별개의 턴당 1회 보너스 행동입니다.
	special_skill_completed.emit(player_idx)
	status_message_posted.emit("특수기술 완료 · 이어서 중앙 주사위를 굴릴 수 있습니다.")
	return true


func _move_player_with_special_skill(player_idx: int, target_tile: int) -> void:
	var player: Dictionary = players[player_idx]
	var from_tile := int(player.get("position", 0))
	player["position"] = target_tile
	_record_player_movement(player_idx, from_tile, target_tile)
	player_moved.emit(player_idx, from_tile, target_tile)
	AudioManager.play_move_sfx()
	var movement_duration := BoardGrid.get_movement_duration(from_tile, target_tile)
	_schedule_game_action(movement_duration + 0.08, _finish_special_skill_move.bind(player_idx, target_tile))


func _finish_special_skill_move(player_idx: int, target_tile: int) -> void:
	if not is_game_active or current_turn_idx != player_idx or current_state != TurnState.PLAYER_MOVING:
		return
	# 보너스 이동으로 도착한 칸에서는 개인 재료만 획득하고, 칸 이벤트와 턴 종료는
	# 이어서 굴릴 주사위 이동이 처리하도록 남겨 둡니다.
	_collect_tile_item(player_idx, target_tile)
	current_state = TurnState.WAIT_ACTION
	player_state_changed.emit(player_idx)
	special_skill_completed.emit(player_idx)
	status_message_posted.emit("특수 이동 완료 · 이제 중앙 주사위를 굴릴 수 있습니다.")
	if bool(players[player_idx].get("is_ai", false)):
		_schedule_game_action(AI_POST_SPECIAL_ACTION_DELAY_SECONDS, _ai_roll_after_special.bind(player_idx))

func _is_valid_special_skill_target(player_idx: int, target_index: int, target_type: String, effect: String, skill: Dictionary) -> bool:
	if target_type == "self":
		if target_index != player_idx:
			status_message_posted.emit("⚠️ 이 특수기술은 자신에게만 사용할 수 있습니다.")
			return false
		return true
	if target_type == "player":
		if target_index < 0 or target_index >= players.size():
			status_message_posted.emit("⚠️ 특수기술을 받을 플레이어를 선택하세요.")
			return false
		return true
	if target_index <= 0 or target_index >= BoardGrid.LAST_TILE_INDEX:
		status_message_posted.emit("⚠️ 출발·도착 칸을 제외한 게임판 타일을 선택하세요.")
		return false
	if effect == "move":
		var current_position := int(players[player_idx].get("position", 0))
		var max_target: int = mini(BoardGrid.LAST_TILE_INDEX, current_position + int(skill.get("range", 1)))
		if target_index <= current_position or target_index > max_target:
			status_message_posted.emit("⚠️ %s: 현재 위치보다 앞의 %d칸 이내 타일을 선택하세요." % [skill["name"], int(skill.get("range", 1))])
			return false
	elif effect == "collect_material" and collected_item_tiles.has(target_index):
		status_message_posted.emit("⚠️ 이 타일의 건설 재료는 이미 다른 플레이어가 획득했습니다.")
		return false
	return true

func get_tile_item_id(tile_idx: int) -> String:
	# 출발·도착 칸을 제외한 1~98번 칸에 모든 건설 재료를 최대한 고르게 배치합니다.
	if tile_idx <= 0 or tile_idx >= BoardGrid.LAST_TILE_INDEX:
		return ""
	return MATERIAL_DRAW_BAG[(tile_idx - 1) % MATERIAL_DRAW_BAG.size()]

func _collect_tile_item(player_idx: int, tile_idx: int) -> bool:
	if not is_game_active or village_construction_active or kingdom_recovered:
		return false
	if player_idx < 0 or player_idx >= players.size() or collected_item_tiles.has(tile_idx):
		return false
	var item_id := get_tile_item_id(tile_idx)
	if item_id.is_empty():
		return false
	# 획득 상태를 먼저 기록해 같은 프레임에 여러 플레이어가 도착해도 중복 지급되지 않게 합니다.
	collected_item_tiles[tile_idx] = player_idx
	var item_data: Dictionary = ITEM_DEFINITIONS[item_id]
	var inventory: Dictionary = players[player_idx]["inventory"]
	inventory[item_id] = int(inventory.get(item_id, 0)) + 1
	players[player_idx]["construction_contribution"] += 1
	player_inventory_changed.emit(player_idx, inventory.duplicate(true))
	player_state_changed.emit(player_idx)
	tile_item_collected.emit(tile_idx, player_idx, item_id)
	status_message_posted.emit("%s %s 획득! [%s] 님의 건설 공헌 +1" % [item_data["icon"], item_data["name"], players[player_idx]["name"]])
	return true

func _create_empty_inventory() -> Dictionary:
	var inventory := {}
	for item_id in ITEM_DEFINITIONS:
		inventory[item_id] = 0
	return inventory

func get_player_inventories() -> Array[Dictionary]:
	var inventories: Array[Dictionary] = []
	for player in players:
		inventories.append(player.get("inventory", _create_empty_inventory()).duplicate(true))
	return inventories


func _start_open_market_phase() -> void:
	if open_market_active or village_construction_active or kingdom_recovered:
		return
	pending_lap_reward.clear()
	is_game_active = false
	current_state = TurnState.GAME_OVER
	if _total_all_player_materials() <= 0:
		status_message_posted.emit("🧰 교환할 부품이 없어 바로 친환경 마을 건설을 시작합니다.")
		_start_village_construction_phase()
		return
	open_market_active = true
	open_market_phase = OpenMarketPhase.OFFERING
	open_market_time_remaining = OPEN_MARKET_OFFER_SECONDS
	open_market_submitted_players.clear()
	open_market_stock = _create_empty_inventory()
	open_market_take_allowances.clear()
	open_market_taken_counts.clear()
	_open_market_offers.clear()
	_last_open_market_time_seconds = ceili(open_market_time_remaining)
	_open_market_ai_action_remaining = 0.35
	status_message_posted.emit("🛒 오픈마켓 준비! 각자 내놓을 부품을 고릅니다. 모두 결정하면 동시에 공개됩니다.")
	_emit_open_market_state()


func submit_open_market_offer(player_idx: int, requested_offer: Dictionary) -> bool:
	if not open_market_active or open_market_phase != OpenMarketPhase.OFFERING:
		return false
	if player_idx < 0 or player_idx >= players.size() or open_market_submitted_players.has(player_idx):
		return false
	var inventory: Dictionary = players[player_idx].get("inventory", {})
	var clean_offer := _create_empty_inventory()
	for item_id_variant in ITEM_DEFINITIONS.keys():
		var item_id := str(item_id_variant)
		clean_offer[item_id] = clampi(int(requested_offer.get(item_id, 0)), 0, int(inventory.get(item_id, 0)))
	_open_market_offers[player_idx] = clean_offer
	open_market_submitted_players[player_idx] = true
	status_message_posted.emit("🔒 [%s] 님이 판매 선택을 확정했습니다. 내용은 모두 결정한 뒤 공개됩니다." % players[player_idx]["name"])
	_emit_open_market_state()
	if open_market_submitted_players.size() >= players.size():
		_reveal_open_market_offers()
	return true


func take_open_market_item(player_idx: int, item_id: String) -> bool:
	if not open_market_active or open_market_phase != OpenMarketPhase.TAKING:
		return false
	if player_idx < 0 or player_idx >= players.size() or not ITEM_DEFINITIONS.has(item_id):
		return false
	var allowance := int(open_market_take_allowances.get(player_idx, 0))
	var already_taken := int(open_market_taken_counts.get(player_idx, 0))
	if already_taken >= allowance or int(open_market_stock.get(item_id, 0)) <= 0:
		return false
	open_market_stock[item_id] = int(open_market_stock[item_id]) - 1
	open_market_taken_counts[player_idx] = already_taken + 1
	var inventory: Dictionary = players[player_idx]["inventory"]
	inventory[item_id] = int(inventory.get(item_id, 0)) + 1
	player_inventory_changed.emit(player_idx, inventory.duplicate(true))
	status_message_posted.emit("⚡ [%s] 님이 선착순으로 %s을(를) 가져갔습니다! (%d/%d)" % [players[player_idx]["name"], ITEM_DEFINITIONS[item_id]["name"], already_taken + 1, allowance])
	_emit_open_market_state()
	if _open_market_stock_total() <= 0:
		_finish_open_market_phase()
	return true


func get_open_market_state() -> Dictionary:
	return {
		"active": open_market_active,
		"phase": int(open_market_phase),
		"time_remaining": ceili(open_market_time_remaining),
		"submitted_players": open_market_submitted_players.duplicate(true),
		"player_count": players.size(),
		"stock": open_market_stock.duplicate(true),
		"allowances": open_market_take_allowances.duplicate(true),
		"taken_counts": open_market_taken_counts.duplicate(true)
	}


func _update_open_market(delta: float) -> void:
	open_market_time_remaining = maxf(0.0, open_market_time_remaining - delta)
	var display_seconds := ceili(open_market_time_remaining)
	if display_seconds != _last_open_market_time_seconds:
		_last_open_market_time_seconds = display_seconds
		_emit_open_market_state()
	_open_market_ai_action_remaining -= delta
	if _open_market_ai_action_remaining <= 0.0:
		_open_market_ai_action_remaining = OPEN_MARKET_AI_ACTION_SECONDS
		if open_market_phase == OpenMarketPhase.OFFERING:
			_submit_one_ai_market_offer()
		elif open_market_phase == OpenMarketPhase.TAKING:
			_take_one_ai_market_item()
	if open_market_time_remaining > 0.0 or not open_market_active:
		return
	if open_market_phase == OpenMarketPhase.OFFERING:
		for player_idx in range(players.size()):
			if open_market_submitted_players.has(player_idx):
				continue
			var timed_offer := _choose_ai_market_offer(player_idx) if bool(players[player_idx].get("is_ai", false)) else {}
			submit_open_market_offer(player_idx, timed_offer)
	elif open_market_phase == OpenMarketPhase.TAKING:
		_auto_fill_open_market_quotas()
		if open_market_active:
			_finish_open_market_phase()


func _reveal_open_market_offers() -> void:
	if not open_market_active or open_market_phase != OpenMarketPhase.OFFERING:
		return
	open_market_stock = _create_empty_inventory()
	open_market_take_allowances.clear()
	open_market_taken_counts.clear()
	# 모든 선택을 검증·차감한 뒤 한 번에 공개합니다. 개별 제출 순서는 시장에 드러나지 않습니다.
	for player_idx in range(players.size()):
		var inventory: Dictionary = players[player_idx]["inventory"]
		var offer: Dictionary = _open_market_offers.get(player_idx, _create_empty_inventory())
		var offer_total := 0
		for item_id_variant in ITEM_DEFINITIONS.keys():
			var item_id := str(item_id_variant)
			var amount := clampi(int(offer.get(item_id, 0)), 0, int(inventory.get(item_id, 0)))
			inventory[item_id] = int(inventory.get(item_id, 0)) - amount
			open_market_stock[item_id] = int(open_market_stock.get(item_id, 0)) + amount
			offer_total += amount
		open_market_take_allowances[player_idx] = offer_total
		open_market_taken_counts[player_idx] = 0
	for player_idx in range(players.size()):
		player_inventory_changed.emit(player_idx, (players[player_idx]["inventory"] as Dictionary).duplicate(true))
	open_market_phase = OpenMarketPhase.TAKING
	open_market_time_remaining = OPEN_MARKET_TAKE_SECONDS
	_last_open_market_time_seconds = ceili(open_market_time_remaining)
	_open_market_ai_action_remaining = 0.25
	status_message_posted.emit("🛍️ 오픈마켓 공개! 자신이 올린 개수만큼 원하는 부품을 선착순으로 가져가세요.")
	_emit_open_market_state()
	if _open_market_stock_total() <= 0:
		_finish_open_market_phase()


func _finish_open_market_phase() -> void:
	if not open_market_active:
		return
	open_market_active = false
	open_market_phase = OpenMarketPhase.INACTIVE
	open_market_time_remaining = 0.0
	status_message_posted.emit("✅ 부품 교환 완료! 팀 재료를 합쳐 마을을 지어요. 실제 부품 제공과 건설에 보너스 에너지를 받아요.")
	_emit_open_market_state()
	_start_village_construction_phase()


func _emit_open_market_state() -> void:
	open_market_state_changed.emit(get_open_market_state())


func _submit_one_ai_market_offer() -> void:
	for player_idx in range(players.size()):
		if bool(players[player_idx].get("is_ai", false)) and not open_market_submitted_players.has(player_idx):
			submit_open_market_offer(player_idx, _choose_ai_market_offer(player_idx))
			return


func _take_one_ai_market_item() -> void:
	for player_idx in range(players.size()):
		if not bool(players[player_idx].get("is_ai", false)):
			continue
		if int(open_market_taken_counts.get(player_idx, 0)) >= int(open_market_take_allowances.get(player_idx, 0)):
			continue
		var item_id := _best_market_item_for_player(player_idx)
		if not item_id.is_empty():
			take_open_market_item(player_idx, item_id)
		return


func _choose_ai_market_offer(player_idx: int) -> Dictionary:
	var offer := _create_empty_inventory()
	if player_idx < 0 or player_idx >= players.size():
		return offer
	var inventory: Dictionary = players[player_idx].get("inventory", {})
	var target_requirements: Dictionary = {}
	var least_missing := 999999
	for project_index in range(CONSTRUCTION_PROJECTS.size()):
		if project_index in built_project_ids:
			continue
		var requirements: Dictionary = CONSTRUCTION_PROJECTS[project_index]["requirements"]
		var missing := 0
		for item_id_variant in requirements.keys():
			var item_id := str(item_id_variant)
			missing += maxi(0, int(requirements[item_id]) - int(inventory.get(item_id, 0)))
		if missing < least_missing:
			least_missing = missing
			target_requirements = requirements
	for item_id_variant in ITEM_DEFINITIONS.keys():
		var item_id := str(item_id_variant)
		var keep_count := int(target_requirements.get(item_id, 0))
		offer[item_id] = maxi(0, int(inventory.get(item_id, 0)) - keep_count)
	return offer


func _best_market_item_for_player(player_idx: int) -> String:
	if player_idx < 0 or player_idx >= players.size():
		return ""
	var inventory: Dictionary = players[player_idx].get("inventory", {})
	var before_missing := _minimum_unbuilt_project_missing(inventory)
	var best_item := ""
	var best_gain := -1
	for item_id_variant in ITEM_DEFINITIONS.keys():
		var item_id := str(item_id_variant)
		if int(open_market_stock.get(item_id, 0)) <= 0:
			continue
		var simulated := inventory.duplicate(true)
		simulated[item_id] = int(simulated.get(item_id, 0)) + 1
		var gain := before_missing - _minimum_unbuilt_project_missing(simulated)
		if gain > best_gain:
			best_gain = gain
			best_item = item_id
	return best_item


func _minimum_unbuilt_project_missing(inventory: Dictionary) -> int:
	var least_missing := 999999
	for project_index in range(CONSTRUCTION_PROJECTS.size()):
		if project_index in built_project_ids:
			continue
		var missing := 0
		var requirements: Dictionary = CONSTRUCTION_PROJECTS[project_index]["requirements"]
		for item_id_variant in requirements.keys():
			var item_id := str(item_id_variant)
			missing += maxi(0, int(requirements[item_id]) - int(inventory.get(item_id, 0)))
		least_missing = mini(least_missing, missing)
	return 0 if least_missing == 999999 else least_missing


func _auto_fill_open_market_quotas() -> void:
	for player_idx in range(players.size()):
		while open_market_active and int(open_market_taken_counts.get(player_idx, 0)) < int(open_market_take_allowances.get(player_idx, 0)):
			var item_id := _best_market_item_for_player(player_idx)
			if item_id.is_empty() or not take_open_market_item(player_idx, item_id):
				break


func _open_market_stock_total() -> int:
	var total := 0
	for amount in open_market_stock.values():
		total += int(amount)
	return total


func _total_all_player_materials() -> int:
	var total := 0
	for player in players:
		for amount in (player.get("inventory", {}) as Dictionary).values():
			total += int(amount)
	return total

func _start_village_construction_phase() -> void:
	if village_construction_active or kingdom_recovered:
		return
	pending_lap_reward.clear()
	open_market_active = false
	open_market_phase = OpenMarketPhase.INACTIVE
	village_construction_active = true
	village_finished_players.clear()
	is_game_active = false
	current_state = TurnState.GAME_OVER
	status_message_posted.emit("친구들과 모은 부품으로 시설을 지으세요. 모두 마치면 낮과 밤의 전기 공급을 확인해요.")
	village_construction_started.emit(get_player_inventories())
	# 모든 사람이 자신의 건설을 마친 뒤 AI도 남은 공동 재료로 시설을 건설합니다.
	_schedule_village_ai_construction()

func get_team_inventory() -> Dictionary:
	var inventory := _create_empty_inventory()
	for item in team_parts:
		inventory[item] += int(team_parts[item])
	for player in players:
		for item_id in inventory:
			inventory[item_id] += int((player.get("inventory", {}) as Dictionary).get(item_id, 0))
	return inventory

func _all_humans_finished_construction() -> bool:
	for player_idx in range(players.size()):
		if not bool(players[player_idx].get("is_ai", false)) and not village_finished_players.has(player_idx):
			return false
	return true

func finish_village_construction(player_idx: int) -> bool:
	if not village_construction_active or player_idx < 0 or player_idx >= players.size() or bool(players[player_idx].get("is_ai", false)):
		return false
	village_finished_players[player_idx] = true
	village_construction_changed.emit(get_player_inventories(), projects_built, kingdom_health)
	if _all_humans_finished_construction():
		if _has_ai_players():
			_schedule_village_ai_construction()
		else:
			evaluate_village(true)
	return true

func can_build_village_project(project_index: int, player_idx: int = -1) -> bool:
	if not village_construction_active or project_index < 0 or project_index >= CONSTRUCTION_PROJECTS.size() or project_index in built_project_ids:
		return false
	if player_idx < 0:
		return not get_project_builder_indices(project_index).is_empty()
	if player_idx >= players.size():
		return false
	if not bool(players[player_idx].get("is_ai", false)) and village_finished_players.has(player_idx):
		return false
	var requirements: Dictionary = CONSTRUCTION_PROJECTS[project_index]["requirements"]
	var inventory := get_team_inventory()
	for requirement_item_id in requirements:
		var item_id := str(requirement_item_id)
		if inventory.get(item_id, 0) < int(requirements[item_id]):
			return false
	return true

func get_project_builder_indices(project_index: int) -> Array[int]:
	var builders: Array[int] = []
	for player_idx in range(players.size()):
		if can_build_village_project(project_index, player_idx):
			builders.append(player_idx)
	return builders

func build_village_project(project_index: int, player_idx: int = -1, map_position: Vector2 = Vector2(-1, -1)) -> bool:
	if player_idx < 0:
		var builders := get_project_builder_indices(project_index)
		if builders.is_empty():
			return false
		player_idx = builders[0]
	if not can_build_village_project(project_index, player_idx):
		return false
	var project: Dictionary = CONSTRUCTION_PROJECTS[project_index]
	# Validate the shared cell before spending any team material. Two remote
	# builders may select the same free pad before either receives the other's RPC.
	var placement := VILLAGE_PLACEMENT_RULES.resolve_placement(project, map_position, built_project_placements, int(team_plan.get("request", 0)))
	if placement == VILLAGE_PLACEMENT_RULES.INVALID_POSITION:
		return false
	village_finished_players.erase(player_idx)
	# The builder contributes first, then the team supplies the missing parts.
	var contributor_order: Array[int] = [player_idx]
	for other_idx in range(players.size()):
		if other_idx != player_idx:
			contributor_order.append(other_idx)
	for requirement_item_id in project["requirements"]:
		var item_id := str(requirement_item_id)
		var remaining := int(project["requirements"][item_id])
		var shared_used := mini(remaining, int(team_parts.get(item_id, 0)))
		if shared_used > 0:
			team_parts[item_id] -= shared_used
			remaining -= shared_used
		for contributor_idx in contributor_order:
			var contributor_inventory: Dictionary = players[contributor_idx]["inventory"]
			var used := mini(remaining, int(contributor_inventory.get(item_id, 0)))
			if used <= 0:
				continue
			contributor_inventory[item_id] -= used
			remaining -= used
			players[contributor_idx]["energy"] += used * TEAM_MATERIAL_REWARD
			player_inventory_changed.emit(contributor_idx, contributor_inventory.duplicate(true))
			player_state_changed.emit(contributor_idx)
			if remaining == 0:
				break
	built_project_ids.append(project_index)
	built_project_placements[project_index] = placement
	built_project_owners[project_index] = player_idx
	players[player_idx]["project_completion_bonus"] += 1
	players[player_idx]["energy"] += CONSTRUCTION_COMPLETION_REWARD
	projects_built = built_project_ids.size()
	kingdom_health = mini(100, kingdom_health + int(project["health"]))
	player_state_changed.emit(player_idx)
	kingdom_progress_changed.emit(projects_built, CONSTRUCTION_PROJECTS.size(), kingdom_health)
	village_construction_changed.emit(get_player_inventories(), projects_built, kingdom_health)
	status_message_posted.emit("🏗️ 팀 재료로 %s 완공! 건설자 에너지 +%d · 부품 제공자 1개당 +%d. 모두 건설을 마치면 결과를 확인해요." % [project["name"], CONSTRUCTION_COMPLETION_REWARD, TEAM_MATERIAL_REWARD])
	return true

func evaluate_village(allow_during_ai_construction: bool = false) -> void:
	if not village_construction_active:
		return
	if village_ai_construction_running and not allow_during_ai_construction:
		status_message_posted.emit("🤖 AI 플레이어가 발전소를 선택하고 있습니다. 잠시 후 마을 완성도를 확인하세요.")
		return
	_start_energy_trial()

func _finalize_village_evaluation() -> void:
	if _village_result_finalized or energy_trial.is_empty() or not EnergyTrial.is_complete(energy_trial):
		return
	_village_result_finalized = true
	kingdom_recovered = bool(energy_trial.get("success", false))
	village_construction_active = false
	village_ai_construction_running = false
	_award_movement_end_rewards()
	var rankings = players.duplicate(true)
	for p in rankings:
		# 일반 에너지가 최종 순위를 결정합니다. 기존 활동 점수는 에너지가
		# 같은 플레이어 사이에서만 사용하는 동점 판정값으로 남깁니다.
		p["final_score"] = int(p.get("energy", 0))
		p["ranking_tiebreak_score"] = int(p.get("laps_completed", 0)) * 30 + int(p.get("quiz_correct", 0)) * QUIZ_CORRECT_SCORE + int(p.get("bonus_quiz_score", 0)) + int(p.get("construction_contribution", 0)) * 8
	rankings.sort_custom(func(a, b):
		var energy_a := int(a.get("energy", 0))
		var energy_b := int(b.get("energy", 0))
		if energy_a != energy_b:
			return energy_a > energy_b
		var tiebreak_a := int(a.get("ranking_tiebreak_score", 0))
		var tiebreak_b := int(b.get("ranking_tiebreak_score", 0))
		if tiebreak_a != tiebreak_b:
			return tiebreak_a > tiebreak_b
		return int(a.get("index", 0)) < int(b.get("index", 0))
	)
	var previous: Dictionary = {}
	for idx in range(rankings.size()):
		var entry: Dictionary = rankings[idx]
		var tied: bool = not previous.is_empty() and entry["final_score"] == previous["final_score"] and entry["ranking_tiebreak_score"] == previous["ranking_tiebreak_score"]
		entry["rank"] = previous["rank"] if tied else idx + 1
		entry["shared_rank"] = tied
		if tied: previous["shared_rank"] = true
		previous = entry
	game_over.emit(rankings)
	if kingdom_recovered:
		status_message_posted.emit("낮에도 밤에도 마을에 전기를 보냈어요!")
	else:
		status_message_posted.emit("전기가 부족한 시간이 있었어요. 낮과 밤의 결과를 확인해 보세요.")

func _record_player_movement(player_idx: int, from_tile: int, to_tile: int) -> void:
	if player_idx < 0 or player_idx >= players.size():
		return
	# 미끄럼틀과 오답 후퇴는 이동 경쟁에 이득이 되지 않도록 전진한 칸만 셉니다.
	players[player_idx]["total_tiles_moved"] = int(players[player_idx].get("total_tiles_moved", 0)) + maxi(0, to_tile - from_tile)

func _award_movement_end_rewards() -> void:
	var movement_order: Array[int] = []
	for player_idx in range(players.size()):
		movement_order.append(player_idx)
	movement_order.sort_custom(func(a, b):
		var distance_a := int(players[a].get("total_tiles_moved", 0))
		var distance_b := int(players[b].get("total_tiles_moved", 0))
		if distance_a != distance_b:
			return distance_a > distance_b
		return a < b
	)

	var previous_distance := -1
	var movement_rank := 0
	for order_index in range(movement_order.size()):
		var player_idx := movement_order[order_index]
		var distance := int(players[player_idx].get("total_tiles_moved", 0))
		if distance != previous_distance:
			movement_rank = order_index + 1
			previous_distance = distance
		var reward_index := mini(movement_rank - 1, MOVEMENT_END_REWARDS.size() - 1)
		var reward_energy := MOVEMENT_END_REWARDS[reward_index] if distance > 0 else 0
		players[player_idx]["movement_rank"] = movement_rank
		players[player_idx]["movement_reward_energy"] = reward_energy
		players[player_idx]["energy"] = int(players[player_idx].get("energy", 0)) + reward_energy
		player_state_changed.emit(player_idx)

	if not movement_order.is_empty():
		var champion_idx := movement_order[0]
		status_message_posted.emit("🏃 이동왕 [%s] · 총 %d칸 이동 · 순위 에너지 +%d!" % [players[champion_idx]["name"], players[champion_idx].get("total_tiles_moved", 0), players[champion_idx].get("movement_reward_energy", 0)])

func _schedule_village_ai_construction() -> void:
	if village_ai_construction_running or not village_construction_active or not _has_ai_players() or not _all_humans_finished_construction():
		return
	village_ai_construction_running = true
	_schedule_next_village_ai_construction(AI_VILLAGE_BUILD_DELAY_SECONDS)

func _schedule_next_village_ai_construction(delay_seconds: float) -> void:
	var scheduled_session := game_session_id
	get_tree().create_timer(delay_seconds, false).timeout.connect(func():
		if scheduled_session != game_session_id or not village_construction_active:
			village_ai_construction_running = false
			return
		if _run_one_ai_village_construction():
			if village_construction_active:
				_schedule_next_village_ai_construction(AI_VILLAGE_BUILD_DELAY_SECONDS)
			return
		village_ai_construction_running = false
		if _all_humans_finished_construction():
			evaluate_village(true)
	)

func _run_one_ai_village_construction() -> bool:
	if not village_construction_active or players.is_empty():
		return false
	for offset in range(players.size()):
		var player_idx := (village_ai_builder_cursor + offset) % players.size()
		if not bool(players[player_idx].get("is_ai", false)):
			continue
		var project_index := _choose_ai_village_project(player_idx)
		if project_index < 0:
			continue
		village_ai_builder_cursor = (player_idx + 1) % players.size()
		status_message_posted.emit("%s: %s 건설" % [players[player_idx]["name"], CONSTRUCTION_PROJECTS[project_index]["name"]])
		return build_village_project(project_index, player_idx)
	return false

func _choose_ai_village_project(player_idx: int) -> int:
	var candidates: Array[int] = []
	for project_index in range(CONSTRUCTION_PROJECTS.size()):
		if can_build_village_project(project_index, player_idx):
			candidates.append(project_index)
	if candidates.is_empty():
		return -1
	# Finish the team's chosen redesign before spending its shared materials elsewhere.
	for project_id in team_plan.get("support_recipe_ids", []):
		if project_id in candidates:
			return project_id
	if get_renewable_plant_ids().is_empty():
		var plants := EnergyTrial.renewable_plant_ids(candidates)
		if not plants.is_empty():
			candidates = plants
	var recommended := int((team_plan.get("choices", {}) as Dictionary).get(player_idx, -1))
	if recommended in candidates:
		return recommended
	# Choose a facility that improves the actual day/night supply, not scenery points.
	candidates.sort_custom(func(a: int, b: int):
		var first := built_project_ids.duplicate()
		first.append(a)
		var second := built_project_ids.duplicate()
		second.append(b)
		var first_supply: Dictionary = EnergyTrial.forecast(first, trial_weather())
		var second_supply: Dictionary = EnergyTrial.forecast(second, trial_weather())
		return float(first_supply["coverage"]) + float(first_supply["night_coverage"]) > float(second_supply["coverage"]) + float(second_supply["night_coverage"])
	)
	return candidates[0]

func _all_players_are_ai() -> bool:
	if players.is_empty():
		return false
	for player in players:
		if not bool(player.get("is_ai", false)):
			return false
	return true

func _has_ai_players() -> bool:
	for player in players:
		if bool(player.get("is_ai", false)):
			return true
	return false
