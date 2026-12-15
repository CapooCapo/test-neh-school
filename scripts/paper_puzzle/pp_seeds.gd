extends RefCounted
# Deterministic seed mixing. Each subsystem derives its random stream from its own seed only,
# so changing one seed never changes another subsystem's result.

static func mix(a: int, b: int) -> int:
	var x: int = a ^ (b + 0x1E3779B97F4A7C15 + (a << 6) + (a >> 2))
	x = x * 0x2545F4914F6CDD1D
	x = x ^ (x >> 29)
	return x & 0x7FFFFFFFFFFFFFFF

static func rng(base: int, a: int = 0, b: int = 0, c: int = 0) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = mix(mix(mix(base, a + 1), b + 7), c + 13)
	return r
