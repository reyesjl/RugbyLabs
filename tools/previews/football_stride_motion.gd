extends "res://gameplay/contact/contact_motion.gd"

# Offsets are measured in the same world axes as the sampled pose, after
# mirroring and heading changes. Apply them before solving the athlete's limbs.
const SAMPLE_INTERVAL := 0.008
var offsets := PackedVector3Array()
var velocity_offsets := PackedVector3Array()
var transition_time := 0.0

func enter(next: Animation, flip: float, heading: float, duration: float, from_rest: bool) -> void:
	var count := next.get_track_count()
	offsets.resize(count)
	velocity_offsets.resize(count)
	if duration > 0.0:
		var travel := super.sample(Track.HIP, clip.length).slide(Vector3.UP)
		for index in count:
			var end := super.sample(index, clip.length)
			var preceding := super.sample(index, clip.length - SAMPLE_INTERVAL)
			offsets[index] = end - travel if index == Track.HIP else end
			velocity_offsets[index] = Vector3.ZERO if from_rest else (end - preceding) / SAMPLE_INTERVAL
		origin += travel
	clip = next
	mirror = flip
	yaw = heading
	transition_time = duration
	if duration > 0.0:
		for index in count:
			var start := super.sample(index, 0.0)
			offsets[index] -= start
			velocity_offsets[index] -= (super.sample(index, SAMPLE_INTERVAL) - start) / SAMPLE_INTERVAL

func sample(track: Track, t: float) -> Vector3:
	var authored := super.sample(track, t)
	if t >= transition_time:
		return authored
	var u := t / transition_time
	var remaining := (1.0 - u) * (1.0 - u)
	# Cubic Hermite correction matches position and velocity at entry and
	# reaches the authored pose and velocity at the end of the transition.
	return authored + remaining * ((1.0 + 2.0 * u) * offsets[track] + t * velocity_offsets[track])
