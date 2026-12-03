extends RefCounted

const Book = preload("res://scripts/tideward_expedition_content.gd")
const CHOICES := {"M23": ["牧路", "渡路"], "M32": ["营地", "岸灯"], "M42": ["内湾", "外礁"], "M51": ["ship", "seabed"], "M71": ["volcano", "snow"], "M83": ["袖珍本", "村口挂图"], "Y4": ["渡簿", "种谱"], "W5": ["晨市", "静港"], "W3": ["C2", "C3"]}
const VOTES := {"M23": 0, "M32": 2, "M42": 0, "M51": 0, "M71": 0, "M83": 1, "Y4": 3, "W5": 0}

static func fresh() -> Dictionary:
	return {"done": ["M11", "M12"], "steps": {}, "choices": {}, "track": ""}

static func migrate(chapter: int) -> Dictionary:
	var state := fresh()
	var last: String = ["M12", "M14", "M21", "M31", "M33", "M43", "M63", "M64"][chapter]
	for id: String in Book.QUESTS:
		if id.begins_with("M") and id <= last and id not in state.done:
			state.done.append(id)
	for id: String in VOTES:
		if id in state.done:
			state.choices[id] = CHOICES[id][0]
	return state

static func valid(state: Variant) -> bool:
	if not state is Dictionary or not state.get("done") is Array or not state.get("steps") is Dictionary or not state.get("choices") is Dictionary:
		return false
	if not state.get("track") is String or (state.track != "" and state.track not in Book.QUESTS):
		return false
	var seen := {}
	for id in state.done:
		if not id is String or id not in Book.QUESTS or seen.has(id):
			return false
		seen[id] = true
	for id in state.steps:
		var step: Variant = state.steps[id]
		if id not in Book.QUESTS or id in seen or not step is int or step < 0 or step >= Book.QUESTS[id].steps.size():
			return false
	for id in state.choices:
		if id not in CHOICES or state.choices[id] not in CHOICES[id]:
			return false
	if state.get("tide","今晨") not in ["昨夜","今晨"]: return false
	var claims: Variant=state.get("claims",[])
	if not claims is Array or claims.size()>4: return false
	var claimed := {}
	for claim in claims:
		if claim not in ["M24","M34","备一","备二"] or claim in claimed: return false
		claimed[claim]=true
	return "M11" in seen and "M12" in seen

static func main_task(state: Dictionary) -> String:
	for id: String in Book.QUESTS:
		if id.begins_with("M") and id not in state.done:
			return id
	return ""

static func unlocked(gate: String, state: Dictionary) -> bool:
	match gate:
		"": return true
		"pasture": return "M23" in state.done or state.choices.get("M23")=="牧路"
		"proofs": return "Y2" in state.done and "Y3" in state.done
		"red": return "M73" in state.done or ("M72" in state.done and state.choices.get("M71") == "volcano")
		"white": return "M73" in state.done or ("M72" in state.done and state.choices.get("M71") == "snow")
	return gate in state.done

static func available(id: String, state: Dictionary, main: String) -> bool:
	if id in state.done:
		return false
	if id.begins_with("M"):
		return id == main
	var quest: Dictionary = Book.QUESTS[id]
	var chapter := 8 if main.is_empty() else int(main.substr(1, 1))
	if quest.ch > chapter or not unlocked(quest.pre, state):
		return false
	var gate: String = {"A1":"M21","A2":"M43","A3":"M83","B1":"M21","B2":"M61","B3":"M82","C1":"M31","C2":"M33","C3":"M62","D1":"M14","D2":"M54","D3":"M83","E1":"M41","E2":"M62","E3":"M72","F1":"M51","F2":"M54","F3":"M73","X1":"M22","X2":"M31","X3":"M42","X5":"M62"}.get(id,"")
	return unlocked(gate,state)

static func targets(id: String, state: Dictionary) -> PackedStringArray:
	var quest: Dictionary = Book.QUESTS[id]
	var index: int = state.steps.get(id, 0)
	if index >= quest.steps.size(): return []
	var token: String = quest.steps[index]
	var sea: String = state.choices.get("M51", "ship")
	var peak: String = state.choices.get("M71", "volcano")
	if token == "$尺":
		return ["C.C2" if state.choices.get("W3") == "C3" else "C.C3"]
	for prefix in ["$sea", "$alt", "$peak", "$other"]:
		if token.begins_with(prefix):
			var area := sea
			match prefix:
				"$alt": area = "seabed" if sea == "ship" else "ship"
				"$peak": area = peak
				"$other": area = "snow" if peak == "volcano" else "volcano"
			return [area + "." + area + token.right(1)]
	return token.split("|")

static func exits(anchor: String) -> Array:
	var found := []
	for entry: Dictionary in Book.PORTALS:
		if entry.a == anchor:
			found.append([entry.b, entry.gate])
		elif not entry.one and entry.b == anchor:
			found.append([entry.a, entry.gate])
	return found

