extends RefCounted
# In what order should a courier drop the parcels? The cost matrix comes from RoadGraph.cost_matrix:
# row-major n x n ride seconds, stop 0 is where the round starts, stops 1..n-1 are the parcels, and
# the round ends wherever the last parcel is (an open path, not a loop).
#
# best_path is Held-Karp dynamic programming over subsets: dp[mask][j] is the shortest ride that
# starts at stop 0, visits exactly the parcels in `mask` and ends at parcel j. Its cost is
# O(2^m * m^2) for m parcels, instant for the handful a shift has. greedy_path always rides to the
# nearest parcel left; it is what a hurried courier does, and it is often not the best.
const MAX_PARCELS := 12

# {"order": parcel stops in visiting order (1..n-1), "seconds": total ride}
static func best_path(matrix: PackedFloat32Array, n: int) -> Dictionary:
	var m := n - 1
	if m <= 0:
		return {"order": PackedInt32Array(), "seconds": 0.0}
	assert(m <= MAX_PARCELS)
	var full := (1 << m) - 1
	var dp := PackedFloat64Array()
	dp.resize((full + 1) * m)
	dp.fill(INF)
	var parent := PackedInt32Array()
	parent.resize((full + 1) * m)
	parent.fill(-1)
	for j in range(m):
		dp[(1 << j) * m + j] = matrix[j + 1]
	for mask in range(1, full + 1):
		for j in range(m):
			if mask & (1 << j) == 0:
				continue
			var here: float = dp[mask * m + j]
			if is_inf(here):
				continue
			for k in range(m):
				if mask & (1 << k) != 0:
					continue
				var next := mask | (1 << k)
				var cost: float = here + matrix[(j + 1) * n + k + 1]
				if cost < dp[next * m + k]:
					dp[next * m + k] = cost
					parent[next * m + k] = j
	var last := 0
	for j in range(m):
		if dp[full * m + j] < dp[full * m + last]:
			last = j
	var seconds: float = dp[full * m + last]
	var order := PackedInt32Array()
	var mask := full
	var at := last
	while at >= 0:
		order.insert(0, at + 1)
		var before: int = parent[mask * m + at]
		mask &= ~(1 << at)
		at = before
	return {"order": order, "seconds": seconds}

static func greedy_path(matrix: PackedFloat32Array, n: int) -> Dictionary:
	var order := PackedInt32Array()
	var left: Array = range(1, n)
	var at := 0
	var seconds := 0.0
	while not left.is_empty():
		var pick: int = left[0]
		for stop in left:
			if matrix[at * n + stop] < matrix[at * n + pick]:
				pick = stop
		seconds += matrix[at * n + pick]
		order.append(pick)
		left.erase(pick)
		at = pick
	return {"order": order, "seconds": seconds}

# Ride seconds of visiting the parcels in `order` (stop indices), starting from stop 0.
static func order_seconds(matrix: PackedFloat32Array, n: int, order: PackedInt32Array) -> float:
	var seconds := 0.0
	var at := 0
	for stop in order:
		seconds += matrix[at * n + stop]
		at = stop
	return seconds
