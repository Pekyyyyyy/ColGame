extends RefCounted
class_name Mulberry32
## The ZIP's uint32 PRNG. Split multiplication avoids signed int64 overflow.

var state: int

func _init(seed_value: int) -> void:
	state = seed_value & 0xffffffff

static func multiply(a: int, b: int) -> int:
	var low := (a & 0xffff) * (b & 0xffff)
	var high := ((a >> 16) * (b & 0xffff) + (a & 0xffff) * (b >> 16)) & 0xffff
	return (low + (high << 16)) & 0xffffffff

func next() -> float:
	state = (state + 0x6d2b79f5) & 0xffffffff
	var value := multiply(state ^ (state >> 15), state | 1)
	value = (value ^ ((value + multiply(value ^ (value >> 7), value | 61)) & 0xffffffff)) & 0xffffffff
	return float((value ^ (value >> 14)) & 0xffffffff) / 4294967296.0

func between(low: float, high: float) -> float:
	return lerpf(low, high, next())

func index(count: int) -> int:
	return int(next() * count)
