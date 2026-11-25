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

Sim_Clock :: struct {
	accumulator: f64,
	// Steps run since start, for the rate readout.
	steps:       int,
}

// sim_clock_advance adds one frame's real time and returns how many steps are due.
sim_clock_advance :: proc(clock: ^Sim_Clock, frame_seconds: f64) -> (steps: int) {
	clock.accumulator += clamp(frame_seconds, 0, SIM_MAX_FRAME)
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
