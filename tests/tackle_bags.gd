extends "res://tests/field_locomotion.gd"

var game: Drill
var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)

func replay() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate() as Drill
	preload("res://tests/contact_course.gd").install(game)
	root.add_child(game)
	game.enter_pitch()
	game.pad = PAD
	game.set_physics_process(false)
	var square := await approach(0.0, false)
	var glance := await approach(0.44, false)
	var drive := await approach(0.0, true)
	# Compare the braced strike with an ordinary run at the charge clip’s entry pace.
	var jog := await approach(0.0, false, 0.59)
	check(square.y > deg_to_rad(40.0), "A square hit failed to tip the upright bag")
	check(glance.x < square.x and glance.z > square.z, "A glancing hit behaved like a square hit")
	check(drive.x > jog.x, "A committed drive failed to transfer more momentum")

	var off_center := await approach(0.32, false, 1.0, 4.0)
	check(off_center.y > deg_to_rad(70), "An off-center running hit skated the bag upright")
	var bag := game.course.bags[0]
	var rest := Transform3D(Basis(Vector3.BACK, -PI / 2), Vector3(-1.2, bag.RADIUS, -8.0))
	game.reset_drill()
	for hit in 2:
		bag.transform = rest
		bag.linear_velocity = Vector3.ZERO
		bag.angular_velocity = Vector3.ZERO
		game.player.position = Vector3(0, 0, -7.28)
		game.track_carrier_colliders()
		for frame in 200:
			await physics_frame
			game.course.advance(DT, game.player.position)
		check(bag.global_basis.y.dot(Vector3.UP) < 0.1, "Bag reset beside the runner")
		var before := bag.to_global(Vector3.UP * bag.HEIGHT * 0.5)
		game.velocity = Vector3.FORWARD * 5.0
		game.move_on_pitch(Vector3.FORWARD * 1.4)
		check(game.player.position.z > -8.0, "Sweep passed through the far end of the bag")
		for frame in 12: await physics_frame
		var travel := before.distance_to(bag.to_global(Vector3.UP * bag.HEIGHT * 0.5))
		check(travel > 0.05, "A settled bag ignored hit %d" % (hit + 1))
		check(game.course.bag_count == 1, "Repeat contact changed the drill score")

	# Re-arm near the end of the countdown. Moving clear should let the bag
	# rack after the new delay even when the player remains in the station.
	bag.transform = rest
	bag.linear_velocity = Vector3.ZERO
	bag.angular_velocity = Vector3.ZERO
	game.player.position = Vector3(0, 0, -6.8)
	game.track_carrier_colliders()
	for tick in 140:
		await physics_frame
		game.course.advance(DT, game.player.position)
	game.move_on_pitch(Vector3.FORWARD * 1.4)
	game.player.position = Vector3(0, 0, -6.4)
	game.track_carrier_colliders()
	for tick in 100:
		await physics_frame
		game.course.advance(DT, game.player.position)
	check(not bag.transform.is_equal_approx(bag.start), "Bag reset too soon after another touch")
	for tick in 400:
		await physics_frame
		game.course.advance(DT, game.player.position)
		if bag.global_basis.y.dot(Vector3.UP) > 0.99 and bag.position.distance_to(bag.start.origin) < 0.02: break
	check(bag.global_basis.y.dot(Vector3.UP) > 0.99 and bag.position.distance_to(bag.start.origin) < 0.02, "Settled bag failed to rack on its own")

	# A trapped bag cannot yield. Repeated full-stick input must stay on this side.
	bag.freeze = true
	bag.transform = rest
	game.player.position = Vector3(0, 0, -7)
	game.track_carrier_colliders()
	axis(JOY_AXIS_LEFT_Y, -1)
	for tick in 65:
		await physics_frame
		game._physics_process(DT)
	check(game.player.position.z > -7.8, "Runner crossed a pinned bag")
	# A clearly separated boot path must also be free to pass the end.
	game.player.position = Vector3(-2.2, 0, -7)
	game.track_carrier_colliders()
	for tick in 60:
		await physics_frame
		game._physics_process(DT)
	check(game.player.position.z < -9.5, "Bag blocked a clear path outside its end")
	bag.freeze = false
	game.reset_drill()
	check(bag.transform.is_equal_approx(bag.start) and game.course.bag_count == 0, "Manual rack failed")
	print("Bag tests ", "FAILED" if failed else "passed", ". Square / glance / drive peak bag speeds: ", square.x, ", ", glance.x, ", ", drive.x)
	game.queue_free()
	await process_frame
	quit(1 if failed else 0)

# x = peak bag speed, y = greatest tilt, z = minimum carrier pace after impact.
func approach(offset: float, drive: bool, pace := 1.0, approach_distance := 6.0) -> Vector3:
	game.reset_drill(game.course.bags[0].start.origin + Vector3(offset, 0, approach_distance))
	axis(JOY_AXIS_LEFT_Y, -pace)
	axis(JOY_AXIS_RIGHT_Y, 0)
	var bag := game.course.bags[0]
	var result := Vector3(0, 0, INF)
	var upright_travel := 0.0
	for tick in 105:
		await physics_frame
		if drive and game.player.position.z < bag.start.origin.z + 1.65: axis(JOY_AXIS_RIGHT_Y, -1)
		game._physics_process(DT)
		result.x = maxf(result.x, bag.linear_velocity.length())
		result.y = maxf(result.y, bag.global_basis.y.angle_to(Vector3.UP))
		if result.y < deg_to_rad(30):
			upright_travel = maxf(upright_travel, (bag.position - bag.start.origin).slide(Vector3.UP).length())
		if bag.counted:
			result.z = minf(result.z, game.velocity.length())
	check(bag.counted, "Runner missed an upright bag on the test line")
	check(upright_travel < bag.RADIUS * 2.0, "Bag slid a full width on its base before tipping: %.2f m" % upright_travel)
	return result
