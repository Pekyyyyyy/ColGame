extends RefCounted
class_name AIRhythm
## Public, deterministic encounter clock. No actor information is shared.
const CALM := 480
const PRESSURE := 1440
const RELEASE := 120
const STRONG_RELEASE := 240

static func sample(elapsed: int) -> Dictionary:
	var age := maxi(0, elapsed)
	if age < CALM:
		return {"phase": "calm", "age": age, "cycle": -1, "remaining": CALM - age}
	var cycle := (age - CALM) / (PRESSURE + RELEASE + CALM)
	age = (age - CALM) % (PRESSURE + RELEASE + CALM)
	if age < PRESSURE:
		return {"phase": "pressure", "age": age, "cycle": cycle, "remaining": PRESSURE - age}
	age -= PRESSURE
	if age < RELEASE:
		return {"phase": "release", "age": age, "cycle": cycle, "remaining": RELEASE - age}
	age -= RELEASE
	return {"phase": "calm", "age": age, "cycle": cycle, "remaining": CALM - age}

static func label(elapsed: int, radius: float) -> String:
	if radius <= 64:
		return "怪物停止追击"
	var rhythm := sample(elapsed)
	var phase: String = "高压" if rhythm.phase == "pressure" else "卸压" if rhythm.phase == "release" else "舒缓"
	return "怪物%s · %d 秒" % [phase, ceili(rhythm.remaining / 60.0)]
