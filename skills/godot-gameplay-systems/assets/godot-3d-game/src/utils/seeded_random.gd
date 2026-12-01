class_name SeededRandom
extends RefCounted
## Deterministic RNG for ALL gameplay randomness (spawn jitter, pitch variance,
## VFX trajectories). Never call the global randf()/randi()/randomize() in
## gameplay: the seed() test hook could not make runs reproducible.

var _rng := RandomNumberGenerator.new()
var _seed_value := 1


func _init(seed_value: int = 1) -> void:
	reseed(seed_value)


func reseed(seed_value: int) -> void:
	_seed_value = seed_value
	_rng.seed = seed_value


func get_seed() -> int:
	return _seed_value


## Float in [0, 1).
func next_float() -> float:
	return _rng.randf()


func range_float(from: float, to: float) -> float:
	return _rng.randf_range(from, to)


func range_int(from: int, to: int) -> int:
	return _rng.randi_range(from, to)
