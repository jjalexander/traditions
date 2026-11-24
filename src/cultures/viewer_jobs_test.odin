package cultures

import "core:testing"
import rl "vendor:raylib"

@(test)
job_menu_rows_follow_the_cursor_and_the_pointer :: proc(t: ^testing.T) {
	jobs: Job_View
	defer delete(jobs.options)
	for job in 0 ..< 30 { append(&jobs.options, Trade_Option{job = job}) }
	jobs.menu = .Trades
	bottom := job_panel_top(600)

	// A list that has just opened is centred on the cursor.
	jobs.cursor = 20
	jobs.first = -1
	layout := job_menu_layout(&jobs, 800, bottom)
	testing.expect_value(t, layout.count, 30)
	testing.expect_value(t, layout.visible, 11)
	testing.expect_value(t, layout.first, 15)
	testing.expect_value(t, layout.x, i32(800 - JOB_MENU_WIDTH - 16))

	// Afterwards it scrolls only as far as the cursor needs.
	jobs.first = layout.first
	jobs.cursor = 24
	testing.expect_value(t, job_menu_layout(&jobs, 800, bottom).first, 15)
	jobs.cursor = 26
	testing.expect_value(t, job_menu_layout(&jobs, 800, bottom).first, 16)
	jobs.cursor = 3
	testing.expect_value(t, job_menu_layout(&jobs, 800, bottom).first, 3)
	jobs.cursor = 29
	jobs.first = 25
	testing.expect_value(t, job_menu_layout(&jobs, 800, bottom).first, 19)

	// The pointer finds the row drawn under it, and nothing outside the rows.
	jobs.cursor = 20
	jobs.first = -1
	layout = job_menu_layout(&jobs, 800, bottom)
	for row in layout.first ..< layout.first + layout.visible {
		found, ok := job_menu_row_at(layout, job_menu_row_centre(layout, row))
		testing.expect(t, ok)
		testing.expect_value(t, found, row)
	}
	_, on_title := job_menu_row_at(layout, rl.Vector2{f32(layout.x + 20), f32(layout.top + 12)})
	testing.expect(t, !on_title)
	_, left_of_list := job_menu_row_at(layout, rl.Vector2{f32(layout.x - 1), f32(layout.rows_top + 5)})
	testing.expect(t, !left_of_list)
	_, below_rows := job_menu_row_at(layout, rl.Vector2{f32(layout.x + 20), f32(layout.rows_top + i32(layout.visible) * JOB_PANEL_LINE)})
	testing.expect(t, !below_rows)

	// A short list shows every row.
	resize(&jobs.options, 4)
	jobs.cursor = 3
	jobs.first = -1
	layout = job_menu_layout(&jobs, 800, bottom)
	testing.expect_value(t, layout.first, 0)
	testing.expect_value(t, layout.visible, 4)
}
