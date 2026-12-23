extends GutTest

const SEEDS := 500


func test_same_seed_same_weather():
	var a := Weather.new(42)
	var b := Weather.new(42)
	assert_eq(a.hours, b.hours)
	assert_eq(a.forecast, b.forecast)
	assert_eq(a.temperature(700.0, 3000.0), b.temperature(700.0, 3000.0))
	assert_ne(a.hours, Weather.new(43).hours)


func test_afternoon_is_wetter_and_forecast_accuracy():
	var wet := [0, 0]
	var right := [0, 0]
	for seed_value in SEEDS:
		var weather := Weather.new(seed_value)
		for hour in range(6, 18):
			if weather.hours[hour] in [Weather.Kind.FOG, Weather.Kind.RAIN]:
				wet[0 if hour < 12 else 1] += 1
		for day in 2:
			for half in 2:
				if weather.forecast[day][half] == weather.actual(day, half):
					right[day] += 1
	assert_gt(wet[1], wet[0])
	var first: float = right[0] / (SEEDS * 2.0)
	var second: float = right[1] / (SEEDS * 2.0)
	assert_between(first, 0.7, 0.9)
	assert_lt(second, first)


func test_summit_is_colder_and_windier():
	var weather := Weather.new(1)
	for clock in range(0, 2880, 120):
		assert_lt(weather.temperature(clock, 3944.0), weather.temperature(clock, 2606.0))
		assert_gt(weather.wind(clock, 3944.0, 10.9), weather.wind(clock, 2606.0, 0.0))
