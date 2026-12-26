extends GutTest


func test_short_walks_are_not_kept():
	var work := Workout.new()
	work.tick(59.0, 10.0, 100.0)
	work.tick(600.0, 0.0, 100.0)
	assert_false(work.worth_keeping(), "停著不算")
	work.tick(1.0, 10.0, 100.0)
	assert_true(work.worth_keeping())


func test_climb_ignores_ripples_and_jumps():
	var work := Workout.new()
	for i in 100:
		work.tick(1.0, 1.0, 2000.0 + i % 2 * 3.0)
	assert_eq(work.climbed, 0.0, "小起伏不算")
	for i in 101:
		work.tick(1.0, 1.0, 2000.0 + i)
	assert_almost_eq(work.climbed, 100.0, 5.0)
	var before := work.climbed
	work.moved()
	work.tick(1.0, 1.0, 3000.0)
	assert_eq(work.climbed, before, "換地點不算爬升")


func test_averages_count_only_while_stepping():
	var work := Workout.new()
	work.tick(60.0, 100.0, 2000.0, 100.0, 120)
	work.tick(60.0, 100.0, 2000.0, 140.0, 140)
	work.tick(600.0, 0.0, 2000.0, 0.0, 90)
	var done := work.summary()
	assert_eq([done["steps"], done["cadence"], done["heart"], done["minutes"]], [240, 120, 130, 2])
