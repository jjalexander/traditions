package cultures

// The mission advances in fixed steps of SIM_STEP whatever the render rate. Each
// frame adds its real duration to an accumulator and runs one step per whole
// SIM_STEP in it; the remainder (alpha) places what is drawn between the last two
// steps.
SIM_STEP :: 1.0 / 60.0
// A longer frame (a hitch, a dragged window) counts as this long, so the steps it
// owes cannot snowball into more slow frames.
SIM_MAX_FRAME :: 0.25
// Frame times rarely sum to an exact multiple of SIM_STEP in binary; a step due
// up to this much rounding runs now rather than a frame late. The accumulator
// keeps the difference, so nothing drifts.
SIM_STEP_SLACK :: 1e-6

// Game speeds the player can pick; the step stays 1/60 s of game time, so a faster
// game runs more steps per real second and plays out exactly as at 1x.
SIM_SPEEDS :: [?]f64{0.25, 0.5, 1, 2, 4, 8, 16}
SIM_NORMAL_SPEED :: 2 // index of 1x in SIM_SPEEDS

Sim_Clock :: struct {
	accumulator: f64,
	// Steps run since start, for the rate readout.
	steps:       int,
	// Index into SIM_SPEEDS, offset so the zero value is normal speed.
	speed_step:  int,
}

// sim_clock_speed is the clock's game-time multiplier.
sim_clock_speed :: proc(clock: ^Sim_Clock) -> f64 {
	speeds := SIM_SPEEDS
	return speeds[clamp(SIM_NORMAL_SPEED + clock.speed_step, 0, len(speeds) - 1)]
}

// sim_clock_change_speed moves to the next faster (+1) or slower (-1) speed,
// stopping at the ends.
sim_clock_change_speed :: proc(clock: ^Sim_Clock, direction: int) {
	clock.speed_step = clamp(clock.speed_step + direction, -SIM_NORMAL_SPEED, len(SIM_SPEEDS) - 1 - SIM_NORMAL_SPEED)
}

// sim_clock_advance adds one frame's real time, scaled by the game speed, and
// returns how many steps are due. The hitch clamp applies to the real time, so a
// long frame at 8x owes at most 8 * SIM_MAX_FRAME of game time.
sim_clock_advance :: proc(clock: ^Sim_Clock, frame_seconds: f64) -> (steps: int) {
	clock.accumulator += clamp(frame_seconds, 0, SIM_MAX_FRAME) * sim_clock_speed(clock)
	for clock.accumulator >= SIM_STEP - SIM_STEP_SLACK {
		clock.accumulator -= SIM_STEP
		steps += 1
	}
	clock.steps += steps
	return
}

// sim_clock_alpha is how far the clock is into the next step, in [0, 1).
sim_clock_alpha :: proc(clock: ^Sim_Clock) -> f32 {
	return f32(clamp(clock.accumulator / SIM_STEP, 0, 1 - SIM_STEP_SLACK))
}

// sim_clock_reset drops the time not yet stepped, so a load or a stay in the menus
// is not caught up afterwards.
sim_clock_reset :: proc(clock: ^Sim_Clock) {
	clock.accumulator = 0
}

// sim_lerp is the drawn value between the previous and the current step: exactly
// previous at alpha 0 and current at alpha 1.
sim_lerp :: proc(previous, current, alpha: f32) -> f32 {
	return previous * (1 - alpha) + current * alpha
}
