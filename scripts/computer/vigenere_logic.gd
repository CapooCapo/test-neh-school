extends RefCounted
# Vigenère cipher and its automatic break. Pure static functions, no UI, no scene.
# A Vigenère key is a word: each letter of the message is shifted by the matching letter of the key,
# and the key repeats. Case is kept and non-letters pass through without using up a key letter.
# Breaking it has two steps. First the key length: split the letters into L columns (every L-th
# letter). If L is the real key length, each column was shifted by one number only, so it has the
# letter pattern of plain English and a high index of coincidence (about 0.067). A wrong L mixes
# several shifts and gives a flat pattern (about 0.04). Second the key letters: each column is a
# Caesar cipher, so cipher_logic.gd's best_shift (chi-squared against English) finds its shift.
const Caesar := preload("res://scripts/computer/cipher_logic.gd")
const ALPHABET := 26
const IC_TOLERANCE := 0.008

# The key reduced to shifts 0..25. Anything that is not an ASCII letter is dropped.
static func key_shifts(key: String) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in range(key.length()):
		var c: int = key.unicode_at(i)
		if c >= 65 and c <= 90:
			out.append(c - 65)
		elif c >= 97 and c <= 122:
			out.append(c - 97)
	return out

# sign is 1 to encrypt and -1 to decrypt. An empty key leaves the text as it is.
static func apply(text: String, key: String, sign: int) -> String:
	var shifts: PackedInt32Array = key_shifts(key)
	if shifts.is_empty():
		return text
	var out := ""
	var used := 0
	for i in range(text.length()):
		var c: int = text.unicode_at(i)
		var base := -1
		if c >= 65 and c <= 90:
			base = 65
		elif c >= 97 and c <= 122:
			base = 97
		if base < 0:
			out += text[i]
			continue
		var k: int = shifts[used % shifts.size()]
		out += char(base + posmod(c - base + sign * k, ALPHABET))
		used += 1
	return out

static func encrypt(text: String, key: String) -> String:
	return apply(text, key, 1)

static func decrypt(text: String, key: String) -> String:
	return apply(text, key, -1)

# Only the ASCII letters, upper-cased, in order.
static func letters_only(text: String) -> String:
	var out := ""
	for i in range(text.length()):
		var c: int = text.unicode_at(i)
		if (c >= 65 and c <= 90) or (c >= 97 and c <= 122):
			out += text[i].to_upper()
	return out

# Probability that two letters picked from the text are the same letter. About 0.067 for English,
# about 0.038 for random letters. Returns 0 for fewer than two letters.
static func index_of_coincidence(text: String) -> float:
	var letters: String = letters_only(text)
	var n: int = letters.length()
	if n < 2:
		return 0.0
	var counts: PackedInt32Array = Caesar.letter_counts(letters)
	var pairs := 0.0
	for i in range(ALPHABET):
		pairs += float(counts[i]) * float(counts[i] - 1)
	return pairs / (float(n) * float(n - 1))

# Every length-th letter starting at offset.
static func column(letters: String, length: int, offset: int) -> String:
	var out := ""
	var i := offset
	while i < letters.length():
		out += letters[i]
		i += length
	return out

# Mean index of coincidence over the columns for a guessed key length.
static func average_ic(letters: String, length: int) -> float:
	if length < 1:
		return 0.0
	var total := 0.0
	for offset in range(length):
		total += index_of_coincidence(column(letters, length, offset))
	return total / float(length)

# The smallest length whose score is within IC_TOLERANCE of the best. Multiples of the real length
# score as well as the real one, so the smallest is taken. Returns 0 when there are no letters.
static func estimate_key_length(cipher: String, max_length := 12) -> int:
	var letters: String = letters_only(cipher)
	if letters.is_empty():
		return 0
	var scores: Array[float] = []
	var top := 0.0
	for length in range(1, max_length + 1):
		var score: float = average_ic(letters, length)
		scores.append(score)
		top = maxf(top, score)
	for i in range(scores.size()):
		if scores[i] >= top - IC_TOLERANCE:
			return i + 1
	return 1

# The key (upper case) for a known length: one best_shift per column.
static func recover_key(cipher: String, length: int) -> String:
	var letters: String = letters_only(cipher)
	var key := ""
	for offset in range(length):
		key += char(65 + Caesar.best_shift(column(letters, length, offset)))
	return key

# The whole break. Needs enough letters (several hundred for a key of 6 to 8 letters).
static func crack(cipher: String, max_length := 12) -> Dictionary:
	var length: int = estimate_key_length(cipher, max_length)
	if length == 0:
		return {"length": 0, "key": "", "plain": cipher}
	var key: String = recover_key(cipher, length)
	return {"length": length, "key": key, "plain": decrypt(cipher, key)}
