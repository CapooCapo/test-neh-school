extends RefCounted
# Stage 2b. Bakes the paper's physical look and the ink layer into ONE texture. Depends only on the
# appearance seed and the ink image, never on the tear. Every fragment shares this texture.
const Seeds := preload("res://scripts/paper_puzzle/pp_seeds.gd")

static func default_params() -> Dictionary:
	return {
		"base_color": Color(0.93, 0.9, 0.8),
		"grain": 0.5, "fiber": 0.5, "discoloration": 0.5, "stains": 3, "ink_fade": 0.4,
		"wrinkles": 0.4, "folds": 2, "water_damage": 0.3, "edge_aging": 0.5,
		"intensity": 1.0,
	}

static func _grid(rng: RandomNumberGenerator, gw: int, gh: int) -> PackedFloat32Array:
	var g := PackedFloat32Array()
	g.resize(gw * gh)
	for i in range(g.size()):
		g[i] = rng.randf()
	return g

static func _sample(g: PackedFloat32Array, gw: int, gh: int, u: float, v: float) -> float:
	var fx: float = u * float(gw - 1)
	var fy: float = v * float(gh - 1)
	var x0: int = clampi(int(fx), 0, gw - 2)
	var y0: int = clampi(int(fy), 0, gh - 2)
	var tx: float = smoothstep(0.0, 1.0, fx - float(x0))
	var ty: float = smoothstep(0.0, 1.0, fy - float(y0))
	var a: float = lerpf(g[y0 * gw + x0], g[y0 * gw + x0 + 1], tx)
	var b: float = lerpf(g[(y0 + 1) * gw + x0], g[(y0 + 1) * gw + x0 + 1], tx)
	return lerpf(a, b, ty)

static func _hash01(x: int, y: int, s: int) -> float:
	var n: int = x * 374761393 + y * 668265263 + s * 1274126177
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xFFFF) / 65535.0

static func _shade_line(shade: PackedFloat32Array, w: int, h: int, a: Vector2, b: Vector2, amp: float, half_w: float) -> void:
	var length: float = a.distance_to(b)
	var steps: int = maxi(1, int(length))
	for s in range(steps + 1):
		var p: Vector2 = a.lerp(b, float(s) / float(steps))
		for dy in range(-ceili(half_w), ceili(half_w) + 1):
			for dx in range(-ceili(half_w), ceili(half_w) + 1):
				var x: int = int(p.x) + dx
				var y: int = int(p.y) + dy
				if x < 0 or y < 0 or x >= w or y >= h:
					continue
				var d: float = Vector2(float(dx), float(dy)).length()
				if d <= half_w:
					shade[y * w + x] += amp * (1.0 - d / (half_w + 0.001)) * 0.35

static func bake(ink: Image, params: Dictionary, appearance_seed: int) -> Image:
	var p: Dictionary = default_params()
	p.merge(params, true)
	var w: int = ink.get_width()
	var h: int = ink.get_height()
	var inten: float = float(p["intensity"])
	var rng: RandomNumberGenerator = Seeds.rng(appearance_seed)
	var disc_grid: PackedFloat32Array = _grid(rng, 18, 26)
	var fade_grid: PackedFloat32Array = _grid(rng, 10, 14)
	var water_grid: PackedFloat32Array = _grid(rng, 6, 8)
	var stains: Array = []
	for _i in range(int(p["stains"])):
		stains.append({"c": Vector2(rng.randf() * float(w), rng.randf() * float(h)), "r": rng.randf_range(0.04, 0.12) * float(w), "s": rng.randf_range(0.5, 1.0) * inten, "ring": rng.randf_range(0.5, 1.0)})

	var shade := PackedFloat32Array()
	shade.resize(w * h)
	shade.fill(0.0)
	for _i in range(int(p["folds"])):
		var vertical: bool = rng.randf() < 0.5
		var pos: float = rng.randf_range(0.3, 0.7)
		if vertical:
			var x0: float = pos * float(w)
			_shade_line(shade, w, h, Vector2(x0, 0), Vector2(x0 + rng.randf_range(-3.0, 3.0), float(h)), -0.5 * inten, 2.0)
			_shade_line(shade, w, h, Vector2(x0 + 4.0, 0), Vector2(x0 + 4.0, float(h)), 0.25 * inten, 3.0)
		else:
			var y0: float = pos * float(h)
			_shade_line(shade, w, h, Vector2(0, y0), Vector2(float(w), y0 + rng.randf_range(-3.0, 3.0)), -0.5 * inten, 2.0)
			_shade_line(shade, w, h, Vector2(0, y0 + 4.0), Vector2(float(w), y0 + 4.0), 0.25 * inten, 3.0)
	for _i in range(int(float(p["wrinkles"]) * inten * 10.0)):
		var a: Vector2 = Vector2(rng.randf() * float(w), rng.randf() * float(h))
		var dir: Vector2 = Vector2.from_angle(rng.randf() * TAU)
		var b: Vector2 = a + dir * rng.randf_range(0.15, 0.4) * float(w)
		_shade_line(shade, w, h, a, b, -0.18, 1.5)
		_shade_line(shade, w, h, a + dir.orthogonal() * 3.0, b + dir.orthogonal() * 3.0, 0.14, 1.5)
	for _i in range(int(float(p["fiber"]) * inten * float(w * h) / 500.0)):
		var a: Vector2 = Vector2(rng.randf() * float(w), rng.randf() * float(h))
		var b: Vector2 = a + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(3.0, 9.0)
		_shade_line(shade, w, h, a, b, rng.randf_range(-0.07, 0.07), 0.8)

	var base: Color = p["base_color"]
	var grain: float = float(p["grain"]) * inten
	var discol: float = float(p["discoloration"]) * inten
	var water: float = float(p["water_damage"]) * inten
	var edge_age: float = float(p["edge_aging"]) * inten
	var fade_amt: float = float(p["ink_fade"]) * inten
	var seed_i: int = appearance_seed & 0x7FFFFFFF
	var ink_data: PackedByteArray = ink.get_data()
	var out := PackedByteArray()
	out.resize(w * h * 3)
	var m: float = float(mini(w, h))
	for y in range(h):
		var v: float = float(y) / float(h - 1)
		for x in range(w):
			var u: float = float(x) / float(w - 1)
			var i: int = y * w + x
			var r: float = base.r + shade[i]
			var g: float = base.g + shade[i]
			var b: float = base.b + shade[i]
			var n: float = (_hash01(x, y, seed_i) * 2.0 - 1.0) * grain * 0.05
			r += n
			g += n
			b += n
			var t: float = (_sample(disc_grid, 18, 26, u, v) - 0.5) * discol
			if t > 0.0:
				r -= t * 0.12
				g -= t * 0.2
				b -= t * 0.32
			else:
				r -= t * 0.04
				g -= t * 0.04
				b -= t * 0.04
			var dark: float = 0.0
			for s in stains:
				var d: float = Vector2(float(x), float(y)).distance_to(s["c"]) / float(s["r"])
				dark += (exp(-d * d * 2.0) * 0.18 + exp(-pow((d - 0.95) * 6.0, 2.0)) * 0.28 * float(s["ring"])) * float(s["s"])
			var wv: float = _sample(water_grid, 6, 8, u, v)
			dark += exp(-pow((wv - 0.62) * 18.0, 2.0)) * water * 0.12
			var e: float = float(mini(mini(x, w - 1 - x), mini(y, h - 1 - y))) / m
			var ea: float = clampf(1.0 - e / 0.1, 0.0, 1.0)
			dark += ea * ea * edge_age * 0.35
			r -= dark * 0.45
			g -= dark * 0.7
			b -= dark * 1.1
			var a: float = float(ink_data[i * 4 + 3]) / 255.0
			if a > 0.0:
				a *= 1.0 - _sample(fade_grid, 10, 14, u, v) * fade_amt * 0.75
				var ir: float = float(ink_data[i * 4]) / 255.0
				var ig: float = float(ink_data[i * 4 + 1]) / 255.0
				var ib: float = float(ink_data[i * 4 + 2]) / 255.0
				r = r * (1.0 - a) + r * ir * a
				g = g * (1.0 - a) + g * ig * a
				b = b * (1.0 - a) + b * ib * a
			out[i * 3] = clampi(roundi(r * 255.0), 0, 255)
			out[i * 3 + 1] = clampi(roundi(g * 255.0), 0, 255)
			out[i * 3 + 2] = clampi(roundi(b * 255.0), 0, 255)
	return Image.create_from_data(w, h, false, Image.FORMAT_RGB8, out)
