package cultures

import "core:fmt"
import "core:strings"

// Autoplay metrics (docs/AI.md): one row per player per game minute, read
// from the mission's state by the harness (never by a computer player).
//
// - Population: living settlers, split adults (men, women, soldiers),
//   children and babies (MasterType bits of the trade).
// - Deaths: settlers marked dead; starved is the needs' death counter
//   (Needs_World.starved), killed the rest (wounds).
// - food_avg / sleep_avg: raw needs values (0..10000) averaged over the
//   living settlers whose needs are tracked; starving: food below 1000.
// - by_level: living men (not soldiers) by their trade's job level
//   (jobdescription.cif, JobLevel; carriers and scouts carry levels 6 and 8,
//   so a level is a trade's row, not a rank); trained: men at level >= 1;
//   masters: trades marked master.
// - with_tool: a wooden or iron tool; with_shoes: shoes (the status icons).
// - Soldiers: every soldier type shares one job level, so they are counted
//   per trade instead (soldier_trades "job:count;..."; the soldier's trade is
//   his weapon and rank at once), and soldiers_top_rank counts those whose
//   trade educates to nothing further (EducatesJobType) [I: the top rank].
// - food_stored: GOOD_FOOD over all his houses; goods_stored: all goods.
// - houses_lost: his houses that fell.
// - idle: living men who take a workplace (settler_takes_workplaces) and have
//   none, so neither work nor study.

METRIC_LEVELS :: 10
METRIC_SOLDIER_TRADES :: 16
METRIC_STARVING_FOOD :: 1000

@(private = "file")
metric_count_trade :: proc(trades: ^[METRIC_SOLDIER_TRADES][2]int, count: ^int, job: int) {
	for i in 0 ..< count^ {
		if trades[i][0] == job { trades[i][1] += 1; return }
	}
	if count^ < METRIC_SOLDIER_TRADES { trades[count^] = {job, 1}; count^ += 1 }
}

// player_metrics_trained: men whose trade's job level is 1 or more.
player_metrics_trained :: proc(m: Player_Metrics) -> int {
	trained := 0
	for count, level in m.by_level { if level > 0 { trained += count } }
	return trained
}

Player_Metrics :: struct {
	player:            int,
	alive:             int,
	adults:            int,
	men:               int,
	women:             int,
	soldiers:          int,
	children:          int,
	babies:            int,
	dead:              int,
	starved:           int,
	killed:            int,
	food_avg:          int,
	sleep_avg:         int,
	starving:          int,
	masters:           int,
	by_level:          [METRIC_LEVELS]int,
	soldiers_top_rank: int,
	// Soldiers per trade (job number, count), in the order first met.
	soldier_trades:      [METRIC_SOLDIER_TRADES][2]int,
	soldier_trade_count: int,
	with_tool:         int,
	with_shoes:        int,
	food_stored:       int,
	goods_stored:      int,
	houses:            int,
	houses_lost:       int,
	idle:              int,
	commands_ok:       int,
	commands_refused:  int,
}

// player_metrics counts one player's state. economy may be nil.
player_metrics :: proc(session: ^Job_Session, economy: ^Economy, player: int) -> (m: Player_Metrics) {
	m.player = player
	book := &session.book
	food_sum, sleep_sum, tracked := 0, 0, 0
	for &entry in session.settlers {
		if entry.player != player { continue }
		if entry.dead { m.dead += 1; continue }
		m.alive += 1
		flags, level, top := 0, 0, true
		if job_type, known := job_type_for(book, entry.jobs.job); known { flags, level, top = job_type.flags, job_type.level, !job_type.has_educates }
		level = clamp(level, 0, METRIC_LEVELS - 1)
		switch {
		case flags & MASTER_TYPE_BABY != 0: m.babies += 1
		case flags & MASTER_TYPE_CHILD != 0: m.children += 1
		case flags & MASTER_TYPE_SOLDIER != 0:
			m.adults += 1; m.soldiers += 1
			if top { m.soldiers_top_rank += 1 }
			metric_count_trade(&m.soldier_trades, &m.soldier_trade_count, entry.jobs.job)
		case flags & MASTER_TYPE_MALE != 0:
			m.adults += 1; m.men += 1
			m.by_level[level] += 1
			if settler_takes_workplaces(book, entry.jobs.job) && entry.workplace < 0 { m.idle += 1 }
		case: m.adults += 1; m.women += 1
		}
		if job_is_master(book, entry.jobs.job) { m.masters += 1 }
		gear := entry.needs.gear
		if .Wooden_Tool in gear || .Iron_Tool in gear { m.with_tool += 1 }
		if .Shoes in gear { m.with_shoes += 1 }
		if entry.needs.tracked {
			tracked += 1
			food_sum += entry.needs.food
			sleep_sum += entry.needs.sleep
			if entry.needs.food < METRIC_STARVING_FOOD { m.starving += 1 }
		}
	}
	if tracked > 0 { m.food_avg, m.sleep_avg = food_sum / tracked, sleep_sum / tracked }
	if economy != nil && player >= 0 && player < MAX_JOB_PLAYERS { m.starved = economy.needs.starved[player] }
	m.starved = min(m.starved, m.dead)
	m.killed = m.dead - m.starved
	for &place, w in session.workplaces {
		if place.player != player { continue }
		if place.destroyed { m.houses_lost += 1; continue }
		m.houses += 1
		if economy == nil || w >= len(economy.stocks) { continue }
		for good in 0 ..< GOOD_TYPES {
			units := stock_units(&economy.stocks[w], good)
			m.goods_stored += units
			if good == GOOD_FOOD { m.food_stored += units }
		}
	}
	return
}

// player_metrics_score folds a row into one number for comparing computer
// player versions on the same map and seed: people alive and trained count
// for, deaths, starvation, idleness and fallen houses against. The weights are
// a fixed convention of the harness [A], not a game rule.
player_metrics_score :: proc(m: Player_Metrics) -> int {
	return m.alive * 10 + player_metrics_trained(m) * 3 + m.masters * 5 + m.with_tool * 2 + m.with_shoes * 2 +
		m.soldiers * 3 + m.soldiers_top_rank * 2 + m.food_stored -
		m.starving * 5 - m.dead * 20 - m.houses_lost * 30 - m.idle * 2
}

// player_metrics_csv_header and player_metrics_csv_row write the CSV rows.
player_metrics_csv_header :: proc(b: ^strings.Builder) {
	strings.write_string(b, "minute,player,alive,adults,men,women,soldiers,children,babies,dead,starved,killed,food_avg,sleep_avg,starving,masters,trained")
	for level in 0 ..< METRIC_LEVELS { fmt.sbprintf(b, ",level%d", level) }
	strings.write_string(b, ",soldiers_top_rank,soldier_trades,with_tool,with_shoes,food_stored,goods_stored,houses,houses_lost,idle,commands_ok,commands_refused,score\n")
}

player_metrics_csv_row :: proc(b: ^strings.Builder, minute: int, m: Player_Metrics) {
	fmt.sbprintf(b, "%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d", minute, m.player, m.alive, m.adults, m.men, m.women, m.soldiers, m.children, m.babies, m.dead, m.starved, m.killed, m.food_avg, m.sleep_avg, m.starving, m.masters, player_metrics_trained(m))
	for count in m.by_level { fmt.sbprintf(b, ",%d", count) }
	fmt.sbprintf(b, ",%d,", m.soldiers_top_rank)
	for i in 0 ..< m.soldier_trade_count { fmt.sbprintf(b, "%s%d:%d", i > 0 ? ";" : "", m.soldier_trades[i][0], m.soldier_trades[i][1]) }
	fmt.sbprintf(b, ",%d,%d,%d,%d,%d,%d,%d,%d,%d,%d\n", m.with_tool, m.with_shoes, m.food_stored, m.goods_stored, m.houses, m.houses_lost, m.idle, m.commands_ok, m.commands_refused, player_metrics_score(m))
}
