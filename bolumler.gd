extends RefCounted

const COUNT := 2400
const MAP_SIZE := 10
const INTRO_GOALS := [5, 6, 7, 8, 10, 6, 7, 8, 9, 12]

static func goal(number: int) -> int:
	if number <= INTRO_GOALS.size():
		return INTRO_GOALS[number - 1]
	return 9 + mini(5, (number - 11) / 200) + (number * 17 + number / 13) % 6

static func building(number: int) -> int:
	if number <= INTRO_GOALS.size():
		return int(number > 5)
	return number % 2

static func speed_bonus(number: int) -> float:
	if number <= INTRO_GOALS.size():
		return 0.0
	return minf(45.0, float(number) * 0.025) + float((number * 7) % 11) * 1.5

static func tile(number: int, next_layer: int) -> int:
	if number <= INTRO_GOALS.size():
		return next_layer % 5
	var sequence := (number - 11) * 17
	var digit: int = (sequence / [1, 5, 25, 125, 625, 3125][next_layer % 6]) % 5
	return (digit + next_layer + next_layer / 6) % 5

static func starts_left(number: int, layer: int) -> bool:
	return (layer + maxi(number - 10, 0)) % 2 == 0

static func adds_crown(number: int) -> bool:
	return number == 5 or number == 10 or number > 10
