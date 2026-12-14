extends RefCounted

# One immutable set of classroom scenarios. Generation and demand are game units per second.
const SKIES := ["clear", "cloud", "wind", "calm", "heat"]
const NAMES := ["기본 · 맑음", "흐린 낮", "밤까지 강풍", "잔잔한 바람", "무더운 낮"]
const HINTS := [
	"햇빛이 좋아요. 밤에는 바람이 약해져요.",
	"태양광이 절반으로 줄어요. 밤에 쓸 전기가 남을까요?",
	"밤에도 바람이 세요. 풍력으로 밤을 밝힐 수 있을까요?",
	"풍력이 줄어요. 다른 발전 방법을 함께 써 볼까요?",
	"냉방으로 낮에 전기가 더 필요해요. 어떻게 아낄까요?"
]
const REQUESTS := ["자유 건설", "밭 지키기", "철새 쉼터 지키기", "산란장 지키기"]
const RESIDENTS := ["", "농부가 햇빛 초원의 밭을 남겨 달래요.", "해안 절벽은 철새가 쉬게 비워 둬요.", "물고기가 알을 낳는 강변을 남겨 둬요."]
const REASONS := [
	["햇빛이 오래 드는 초원이라서", "낮에 전기를 넉넉히 만들려고"],
	["바람이 잘 부는 곳이라서", "밤에도 바람을 이용하려고"],
	["냉난방에 드는 전기를 아끼려고", "밤에도 필요한 전기를 줄이려고"],
	["낮에 남는 전기를 밤에 쓰려고", "발전이 부족할 때 꺼내 쓰려고"],
	["강물이 계속 흐르는 곳이라서", "밤에도 강물로 발전하려고"],
	["땅속 열을 쓸 수 있는 곳이라서", "날씨가 변해도 발전하려고"],
	["밀물과 썰물이 있는 바닷가라서", "이번 밤에 물살이 강해져서"],
	["안전 관리 구역이 있어서", "밤에도 전기를 더 만들려고"],
	["재료를 다시 써서 전기를 아끼려고", "새 재료를 만드는 일을 줄이려고"],
	["여럿이 함께 이동하려고", "낮에 남는 전기로 충전하려고"]
]

static func reason(project: int, index: int) -> String:
	if index < 0 or index >= 2 or project < 0 or project >= REASONS.size():
		return "말로 설명하기"
	return REASONS[project][index]

static func weather_name(key: String) -> String:
	return NAMES[maxi(0, SKIES.find(key))]
