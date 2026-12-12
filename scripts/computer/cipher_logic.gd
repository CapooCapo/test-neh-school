extends RefCounted
# Caesar cipher and letter-frequency analysis. Pure functions with no scene or file access, so the
# same code runs in the Cipher app and in tools/validate_cipher.gd.
# Only the letters A-Z and a-z are shifted. Spaces, digits, punctuation and any other character
# (Vietnamese letters included) pass through unchanged.
const ALPHABET := 26
# Expected share of each letter A..Z in ordinary English text, in percent.
const ENGLISH := [
	8.167, 1.492, 2.782, 4.253, 12.702, 2.228, 2.015, 6.094, 6.966, 0.153, 0.772, 4.025, 2.406,
	6.749, 7.507, 1.929, 0.095, 5.987, 6.327, 9.056, 2.758, 0.978, 2.360, 0.150, 1.974, 0.074,
]

# Moves every letter forward by amount places, wrapping from Z to A. A negative amount moves back.
static func shift_text(text: String, amount: int) -> String:
	var step: int = posmod(amount, ALPHABET)
	var out := ""
	for i in range(text.length()):
		var code: int = text.unicode_at(i)
		if code >= 65 and code <= 90:
			out += char(65 + (code - 65 + step) % ALPHABET)
		elif code >= 97 and code <= 122:
			out += char(97 + (code - 97 + step) % ALPHABET)
		else:
			out += text[i]
	return out

# Undoes a shift of amount places.
static func decode(cipher: String, amount: int) -> String:
	return shift_text(cipher, -amount)

# How many times each letter A..Z appears, ignoring case. Other characters are not counted.
static func letter_counts(text: String) -> PackedInt32Array:
	var counts := PackedInt32Array()
	counts.resize(ALPHABET)
	for i in range(text.length()):
		var code: int = text.unicode_at(i)
		if code >= 97 and code <= 122:
			code -= 32
		if code >= 65 and code <= 90:
			counts[code - 65] += 1
	return counts

static func letter_total(counts: PackedInt32Array) -> int:
	var total := 0
	for value in counts:
		total += value
	return total

# Each letter's share of the letters counted, in percent. All zero when there are no letters.
static func frequencies(counts: PackedInt32Array) -> PackedFloat32Array:
	var shares := PackedFloat32Array()
	shares.resize(ALPHABET)
	var total: int = letter_total(counts)
	if total == 0:
		return shares
	for i in range(ALPHABET):
		shares[i] = 100.0 * counts[i] / total
	return shares

# Chi-squared distance between the counts and what English would give for the same number of
# letters. Smaller means closer to English. INF when there are no letters to judge.
static func chi_squared(counts: PackedInt32Array) -> float:
	var total: int = letter_total(counts)
	if total == 0:
		return INF
	var score := 0.0
	for i in range(ALPHABET):
		var expected: float = float(ENGLISH[i]) * total / 100.0
		var diff: float = counts[i] - expected
		score += diff * diff / expected
	return score

# The shift that was most likely used to make the cipher: try all 26 and keep the one whose
# decoded text is closest to English. 0 when there are no letters.
static func best_shift(cipher: String) -> int:
	var best := 0
	var best_score := INF
	for amount in range(ALPHABET):
		var score: float = chi_squared(letter_counts(decode(cipher, amount)))
		if score < best_score:
			best_score = score
			best = amount
	return best
