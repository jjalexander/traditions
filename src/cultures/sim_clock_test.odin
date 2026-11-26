package cultures

import "core:testing"

@(test)
sim_clock_runs_one_step_per_sixtieth_of_a_second :: proc(t: ^testing.T) {
	clock: Sim_Clock
	testing.expect_value(t, sim_clock_advance(&clock, 1.0 / 60), 1)
	testing.expect_value(t, sim_clock_advance(&clock, 0.05), 3)
	testing.expect_value(t, sim_clock_advance(&clock, 0), 0)
	testing.expect_value(t, clock.steps, 4)

	// Fast frames run no step until a whole one has passed: 16 ms, then 17 ms.
	fast: Sim_Clock
	for _ in 0 ..< 16 { testing.expect_value(t, sim_clock_advance(&fast, 0.001), 0) }
	testing.expect_value(t, sim_clock_advance(&fast, 0.001), 1)

	// 1/120 s frames step every second frame.
	half: Sim_Clock
	counts: [6]int
	for &count in counts { count = sim_clock_advance(&half, 1.0 / 120) }
	testing.expect_value(t, counts, [6]int{0, 1, 0, 1, 0, 1})

	// A 40 ms frame runs two steps and keeps the 6.67 ms over for the next.
	slow: Sim_Clock
	testing.expect_value(t, sim_clock_advance(&slow, 0.04), 2)
	testing.expect_value(t, sim_clock_advance(&slow, 0.01), 1)
}

@(test)
sim_clock_speed_scales_game_time :: proc(t: ^testing.T) {
	clock: Sim_Clock
	testing.expect_value(t, sim_clock_speed(&clock), 1)
	// One real second runs 60 steps at 1x, 120 at 2x, 480 at 8x, 15 at 0.25x.
	for expected in ([]struct{ direction: int, speed: f64, steps: int }{{0, 1, 60}, {1, 2, 120}, {2, 8, 480}, {-5, 0.25, 15}}) {
		sim_clock_change_speed(&clock, expected.direction)
		testing.expect_value(t, sim_clock_speed(&clock), expected.speed)
		steps := 0
		for _ in 0 ..< 100 { steps += sim_clock_advance(&clock, 0.01) }
		testing.expect_value(t, steps, expected.steps)
	}
	// The speeds stop at their ends.
	sim_clock_change_speed(&clock, -3)
	testing.expect_value(t, sim_clock_speed(&clock), 0.25)
	sim_clock_change_speed(&clock, 20)
	testing.expect_value(t, sim_clock_speed(&clock), 16)
	// The hitch clamp limits real time: a 10 s frame at 8x owes 2 s of game time.
	hitch: Sim_Clock
	sim_clock_change_speed(&hitch, 3)
	testing.expect_value(t, sim_clock_advance(&hitch, 10), 120)
}

@(test)
sim_clock_caps_a_long_frame_at_a_quarter_second :: proc(t: ^testing.T) {
	quarter, hitch, longer: Sim_Clock
	testing.expect_value(t, sim_clock_advance(&quarter, 0.25), 15)
	testing.expect_value(t, sim_clock_advance(&hitch, 10), 15)
	testing.expect_value(t, sim_clock_advance(&longer, 0.3), 15)
	testing.expect_value(t, hitch.accumulator, quarter.accumulator)
	// A negative frame time adds nothing.
	backwards: Sim_Clock
	testing.expect_value(t, sim_clock_advance(&backwards, -1), 0)
	testing.expect_value(t, backwards.accumulator, 0)
}

@(test)
sim_clock_does_not_drift :: proc(t: ^testing.T) {
	// Ten minutes at 144 fps, and 700 s of 7 ms frames that never line up with a step.
	Case :: struct { frame: f64, frames: int, expected: int }
	cases := [?]Case{{1.0 / 144, 144 * 600, 36000}, {0.007, 100000, 42000}}
	for test_case in cases {
		clock: Sim_Clock
		total := 0
		for _ in 0 ..< test_case.frames {
			total += sim_clock_advance(&clock, test_case.frame)
			testing.expect(t, clock.accumulator >= -SIM_STEP_SLACK && clock.accumulator < SIM_STEP)
		}
		testing.expect(t, abs(total - test_case.expected) <= 1, "step count drifted")
		testing.expect_value(t, clock.steps, total)
	}
}

@(test)
sim_clock_alpha_is_the_part_of_the_next_step :: proc(t: ^testing.T) {
	clock: Sim_Clock
	testing.expect_value(t, sim_clock_alpha(&clock), 0)
	_ = sim_clock_advance(&clock, 0.025)
	testing.expect(t, abs(sim_clock_alpha(&clock) - 0.5) < 1e-4)
	// Alpha stays in [0, 1) over frame times of every phase.
	frame := 0.0013
	for _ in 0 ..< 5000 {
		_ = sim_clock_advance(&clock, frame)
		alpha := sim_clock_alpha(&clock)
		testing.expect(t, alpha >= 0 && alpha < 1)
		frame = frame * 1.37 > 0.03 ? 0.0011 : frame * 1.37
	}
	// A reset drops the remainder: the next frame starts a step from nothing.
	sim_clock_reset(&clock)
	testing.expect_value(t, sim_clock_alpha(&clock), 0)
	testing.expect_value(t, sim_clock_advance(&clock, 0.01), 0)
}

@(test)
sim_lerp_reaches_both_steps_exactly :: proc(t: ^testing.T) {
	values := [?][2]f32{{0, 1}, {-3.7, 12.25}, {1234.567, 1234.568}, {0.1, -0.3}}
	for pair in values {
		testing.expect_value(t, sim_lerp(pair[0], pair[1], 0), pair[0])
		testing.expect_value(t, sim_lerp(pair[0], pair[1], 1), pair[1])
	}
	testing.expect_value(t, sim_lerp(10, 20, 0.5), 15)
}
