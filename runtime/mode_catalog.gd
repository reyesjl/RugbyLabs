extends Node

const FIRST_LESSON := 0
const TITLE := "Sprinting and Scoring"
const TACKLING := 1
const PASSING := 2
const RUCK := 3
const KICKING := 4
const SCRUMS := 5
const LINEOUTS := 6
const GOAL_KICKING := 7
const NAMES := [TITLE, "Tackling", "Passing", "Ruck", "Kicking", "Scrums", "Line-Outs", "Goal Kicking"]
const ZOO := -10
const SEVENS := -9
const FREEPLAY := -7

static func zoo_enabled() -> bool:
	return OS.has_feature("editor") and ProjectSettings.get_setting("rugbylabs/development/show_animation_zoo", false) and ResourceLoader.exists("res://tools/previews/animation_zoo.tscn")

static func playable(id: int) -> bool:
	return (id == ZOO and zoo_enabled()) or id == FREEPLAY or id == SEVENS or (id >= 0 and id < NAMES.size())

static func mode_name(id: int) -> String:
	if id == ZOO: return "The Zoo"
	if id == SEVENS: return "Rugby Sevens"
	if id == FREEPLAY: return "Freeplay"
	return NAMES[id]

static func briefing(pad: bool, lesson := FIRST_LESSON) -> String:
	if lesson in [RUCK, SCRUMS]:
		if lesson == RUCK:
			return "After the tackle, tap %s three times to call support. Each runner must bind within five seconds. Then pass from the base to a back (%s) or a closer forward (%s)." % [
				"A" if pad else "T", "LT / RT" if pad else "Q / E", "LB / RB" if pad else "Z / V"]
		return "Feed with %s, then hook with %s as the ball reaches the middle. Drive upfield with %s. Once you win the ball, pass right to your backs with %s." % [
			"A" if pad else "T", "B" if pad else "F", "the left stick" if pad else "W or ↑", "RT" if pad else "E"]
	if lesson in [KICKING, GOAL_KICKING]:
		if lesson == KICKING:
			return "Clear your own 22. Pass right from the ruck to your fly-half with %s. Hold %s, aim diagonally right towards the red touchline, then release." % ["RT" if pad else "E", "A" if pad else "V"]
		var aim := "the left stick" if pad else "A and D or the arrows"
		var kick := "A" if pad else "V"
		return "Aim the arrow between the posts with %s. Press %s to start the meter, press again to set power, then once more as the cursor returns to the centre." % [aim, kick]
	if lesson == LINEOUTS:
		var choices := "A, B or Y" if pad else "1, 2 or 3"
		var directions := "D-pad Down, Right or Up" if pad else "Down, Right or Up arrow"
		return "Win your own throw. Hold %s for the front, middle or back. Call the matching jumper with %s, then release your throw as the lifters raise them." % [choices, directions]
	if lesson == TACKLING:
		var change := "LB" if pad else "Tab"
		var dive := "A" if pad else "T"
		var jockey := "LT" if pad else "Q"
		return "Press %s to switch defenders. Close for a standing tackle, then press %s to practise a dive. In the final round, sprint across to the touchline and tap %s to square up for the tackle." % [change, dive, jockey]
	if lesson == PASSING:
		var right := "RT" if pad else "E"
		var left := "LT" if pad else "Q"
		return "Pass four times right with %s and four times left with %s. Release in yellow for the next runner. Then make a skip pass each way by holding into red." % [right, left]
	var controls := "Ease the left stick sideways to strafe, then push fully to turn and sprint. Press A in goal to ground the ball." if pad else "Use WASD or the arrows to run. Hold Shift to strafe slowly, then release to sprint. Press T in goal to ground the ball."
	return "Beat the defenders and score a try in 15 seconds.\n" + controls
