package cultures

import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"

// Scripted computer players (docs/AI.md, "Scripted computer players"): the
// rule language, in the manner of Age of Empires II's AI scripts. A script is
// a list of rules; every turn each rule whose facts all hold carries out its
// actions, in file order:
//
//   ; a comment runs to the end of the line
//   (defconst food-reserve 3)
//   (defrule
//       (timer-triggered 1)
//       (food-wanted)
//   =>
//       (build-food)
//       (enable-timer 1 15))
//
// Facts read only the player's view (computer_script_ai.odin); actions name
// what to do and the engine side does how (the site search, which man goes
// where), as AoE2's engine places buildings and sends villagers. Goals (32
// numbers), timers (16) and strategic numbers (Script_Sn) are the script's
// memory. A fact is `(name)`, `(name op value)`, `(name arg)` or
// `(name arg op value)`, with op one of < <= == != >= >; `not`, `and` and `or`
// combine facts. Values are integers or defconst names. A script that names an
// unknown fact, action, strategic number or good, or has a malformed rule,
// does not load: the error gives its line.

SCRIPT_GOALS :: 32
SCRIPT_TIMERS :: 16
SCRIPT_DEFAULT_PATH :: "config/ai/default.per"
// The script built in, used when config/ai/default.per is missing.
SCRIPT_BUILT_IN :: #load("../../config/ai/default.per", string)

Script_Op :: enum u8 { Lt, Le, Eq, Ne, Ge, Gt }

// The facts. Shape: what follows the name (Script_Fact_Shape).
Script_Fact_Kind :: enum u8 {
	True,
	False,
	Not,
	And,
	Or,
	Goal,
	Timer_Triggered,
	Sn,
	Tribe,
	Game_Time,
	Population,
	Men,
	Women,
	Soldiers,
	Children,
	Idle_Men,
	Idle_Without_Place,
	Food,
	Goods,
	Food_Per_Head,
	Food_Workers,
	Food_Short,
	Food_Healthy,
	Food_Wanted,
	Food_Stock_Low,
	Food_Staffing_Open,
	Food_Covers_Population,
	Food_Search_Failed,
	Clearing_Waiting,
	Birth_Capacity,
	Births_Ordered,
	House_Count,
	Houses_Built,
	Site_Count,
	Dwelling_Count,
	School_Count,
	Barracks_Count,
	Store_Count,
	Can_Build,
	Homeless_Left,
	School_Needed,
	Certificate_Wanted,
	Makes_Kit,
	Bread_Wanted,
	Unlock_Lines,
	Mastered,
	Hostile_Near_Home,
}

Script_Fact_Shape :: enum u8 {
	Bool,      // (name)
	Num,       // (name op value)
	Arg,       // (name arg)
	Arg_Num,   // (name arg op value)
	Index_Num, // (name n op value): goal, sn
	Index,     // (name n): timer-triggered
	Nested,    // (not fact), (and fact...), (or fact...)
}

Script_Fact_Info :: struct {
	name:  string,
	kind:  Script_Fact_Kind,
	shape: Script_Fact_Shape,
}

SCRIPT_FACTS := [?]Script_Fact_Info{
	{"true", .True, .Bool},
	{"false", .False, .Bool},
	{"not", .Not, .Nested},
	{"and", .And, .Nested},
	{"or", .Or, .Nested},
	{"goal", .Goal, .Index_Num},
	{"timer-triggered", .Timer_Triggered, .Index},
	{"sn", .Sn, .Index_Num},
	{"tribe", .Tribe, .Arg},
	{"game-time", .Game_Time, .Num},
	{"population", .Population, .Num},
	{"men", .Men, .Num},
	{"women", .Women, .Num},
	{"soldiers", .Soldiers, .Num},
	{"children", .Children, .Num},
	{"idle-men", .Idle_Men, .Num},
	{"idle-without-place", .Idle_Without_Place, .Num},
	{"food", .Food, .Num},
	{"goods", .Goods, .Arg_Num},
	{"food-per-head", .Food_Per_Head, .Num},
	{"food-workers", .Food_Workers, .Num},
	{"food-short", .Food_Short, .Bool},
	{"food-healthy", .Food_Healthy, .Bool},
	{"food-wanted", .Food_Wanted, .Bool},
	{"food-stock-low", .Food_Stock_Low, .Bool},
	{"food-staffing-open", .Food_Staffing_Open, .Bool},
	{"food-covers-population", .Food_Covers_Population, .Bool},
	{"food-search-failed", .Food_Search_Failed, .Bool},
	{"clearing-waiting", .Clearing_Waiting, .Bool},
	{"birth-capacity", .Birth_Capacity, .Bool},
	{"births-ordered", .Births_Ordered, .Num},
	{"house-count", .House_Count, .Arg_Num},
	{"houses-built", .Houses_Built, .Arg_Num},
	{"site-count", .Site_Count, .Num},
	{"dwelling-count", .Dwelling_Count, .Num},
	{"school-count", .School_Count, .Num},
	{"barracks-count", .Barracks_Count, .Num},
	{"store-count", .Store_Count, .Num},
	{"can-build", .Can_Build, .Arg},
	{"homeless-left", .Homeless_Left, .Bool},
	{"school-needed", .School_Needed, .Bool},
	{"certificate-wanted", .Certificate_Wanted, .Bool},
	{"makes-kit", .Makes_Kit, .Bool},
	{"bread-wanted", .Bread_Wanted, .Bool},
	{"unlock-lines", .Unlock_Lines, .Num},
	{"mastered", .Mastered, .Index},
	{"hostile-near-home", .Hostile_Near_Home, .Bool},
}

Script_Action_Kind :: enum u8 {
	Set_Goal,
	Add_Goal,
	Enable_Timer,
	Disable_Timer,
	Set_Sn,
	Disable_Self,
	Build,
	Build_Far,
	Build_Food,
	Scale_Bread,
	Build_Dwelling,
	Build_Clearing,
	Build_School,
	Build_Barracks,
	Build_Store,
	Build_Workshop,
	Build_Path,
	Fill_Places,
	Release_For_Food,
	Staff_Empty_Food,
	Staff_Chain_Carriers,
	Keep_Staffed,
	Feed,
	Pioneer,
	Enroll_Certificate,
	Release_Dead_Ground,
	Demolish_Exhausted,
	Quarry,
	Arm_Recruits,
	Pursue_Kit,
	Supply_Pelts,
	Defend,
	Attack,
	Seek_Spouses,
	Give_Births,
	House_Workers,
	Court_Workers,
}

Script_Action_Shape :: enum u8 {
	None,      // (name)
	Arg,       // (name arg)
	Arg_Num,   // (name arg value)
	Index_Num, // (name n value)
	Index,     // (name n)
}

Script_Action_Info :: struct {
	name:  string,
	kind:  Script_Action_Kind,
	shape: Script_Action_Shape,
}

SCRIPT_ACTIONS := [?]Script_Action_Info{
	{"set-goal", .Set_Goal, .Index_Num},
	{"add-goal", .Add_Goal, .Index_Num},
	{"enable-timer", .Enable_Timer, .Index_Num},
	{"disable-timer", .Disable_Timer, .Index},
	{"set-sn", .Set_Sn, .Index_Num},
	{"disable-self", .Disable_Self, .None},
	{"build", .Build, .Arg},
	{"build-far", .Build_Far, .Arg},
	{"build-food", .Build_Food, .None},
	{"scale-bread", .Scale_Bread, .None},
	{"build-dwelling", .Build_Dwelling, .None},
	{"build-clearing", .Build_Clearing, .Arg},
	{"build-school", .Build_School, .None},
	{"build-barracks", .Build_Barracks, .None},
	{"build-store", .Build_Store, .None},
	{"build-workshop", .Build_Workshop, .None},
	{"build-path", .Build_Path, .Arg},
	{"fill-places", .Fill_Places, .None},
	{"release-for-food", .Release_For_Food, .None},
	{"staff-empty-food", .Staff_Empty_Food, .None},
	{"staff-chain-carriers", .Staff_Chain_Carriers, .None},
	{"keep-staffed", .Keep_Staffed, .Arg_Num},
	{"feed", .Feed, .None},
	{"pioneer", .Pioneer, .None},
	{"enroll-certificate", .Enroll_Certificate, .None},
	{"release-dead-ground", .Release_Dead_Ground, .None},
	{"demolish-exhausted", .Demolish_Exhausted, .None},
	{"quarry", .Quarry, .None},
	{"arm-recruits", .Arm_Recruits, .None},
	{"pursue-kit", .Pursue_Kit, .None},
	{"supply-pelts", .Supply_Pelts, .None},
	{"defend", .Defend, .None},
	{"attack", .Attack, .None},
	{"seek-spouses", .Seek_Spouses, .None},
	{"give-births", .Give_Births, .None},
	{"house-workers", .House_Workers, .None},
	{"court-workers", .Court_Workers, .None},
}

// Strategic numbers: the engine side's settings, which rules read and set.
Script_Sn :: enum u8 {
	Builders,          // men kept as builders while the build window offers anything
	Store_Workers,     // workers the staffing gives a store
	Max_Sites,         // sites standing at once
	Sites_Per_Turn,    // sites placed in one turn
	Site_Retry,        // seconds before a failed site search for a house is tried again
	Staff_Period,      // seconds between staffing passes
	Food_Reserve,      // men with a food trade fill-places leaves free while food is not wanted
	Food_Stock_Per_Head, // the stock under which food-stock-low and food-short hold
	Fed_Per_Producer,  // settlers a staffed food house feeds (food-wanted, birth-capacity)
	Fed_Per_Extra_Worker, // settlers each food worker after a house's first adds (birth-capacity)
	Fed_Per_Worker,   // settlers a food worker on live ground feeds (food-short)
	Food_Margin,       // food-wanted's margin over the population
	Surplus,           // goods of each output that let a workshop give a man to food
	Birth_Food_Bar,    // food-healthy's average food bar, percent
	Birth_Pantry,      // food in the home's pantry give-births asks for
	Marry_Roll,        // seek-spouses: chance in 100 per woman per call
	Girl_Roll,         // give-births: a roll at or under this is a girl
	Boy_Roll,          // give-births: at or under this (above girl) a boy
	Bread_Population,  // bread-wanted's population
	Idle_Build,        // (doc only) idle men that make build-workshop worth it
	Keep_Food_Men,     // 1: no live food house's man climbs by Change Trade (pioneer) or counts as a replacement
	Ground_Memory,     // seconds a food house's game or fish stays seen
	Defend_Range,      // cells round his houses defend watches
	Outposts,          // 1: found stores by wanted resources beyond every store's reach
	Fish_Teardown,     // 1: release-dead-ground tears down a fisher's tent whose water is fished out
	Feed_Before_Build, // 1: build-food sends a free man to an own food house's free place before building another
	Land_Growing,      // 1: a gatherer's ground counts its good still growing (young trees)
	Clay_Ladder,       // (script rules) 1: build a clay-worker's tent and staff clay and stone as a ladder
	Game_Teardown,     // seconds with no game in a huntsman's reach before release-dead-ground tears his tent down; 0: never
	Attack_Ratio,      // attack: his army's strength must be at least this percent of the target's
	Attack_Min,        // attack: soldiers an army needs at least
	Defend_Keep,       // attack: fit soldiers that stay home
	Guard_Bonus,       // attack: percent an archer stationed in a tower counts for, against one in the field
}

SCRIPT_SN_NAMES := [Script_Sn]string{
	.Builders = "builders",
	.Store_Workers = "store-workers",
	.Max_Sites = "max-sites",
	.Sites_Per_Turn = "sites-per-turn",
	.Site_Retry = "site-retry",
	.Staff_Period = "staff-period",
	.Food_Reserve = "food-reserve",
	.Food_Stock_Per_Head = "food-stock-per-head",
	.Fed_Per_Producer = "fed-per-producer",
	.Fed_Per_Extra_Worker = "fed-per-extra-worker",
	.Fed_Per_Worker = "fed-per-worker",
	.Food_Margin = "food-margin",
	.Surplus = "surplus",
	.Birth_Food_Bar = "birth-food-bar",
	.Birth_Pantry = "birth-pantry",
	.Marry_Roll = "marry-roll",
	.Girl_Roll = "girl-roll",
	.Boy_Roll = "boy-roll",
	.Bread_Population = "bread-population",
	.Idle_Build = "idle-build",
	.Keep_Food_Men = "keep-food-men",
	.Ground_Memory = "ground-memory",
	.Defend_Range = "defend-range",
	.Outposts = "outposts",
	.Fish_Teardown = "fish-teardown",
	.Feed_Before_Build = "feed-before-build",
	.Land_Growing = "land-growing",
	.Clay_Ladder = "clay-ladder",
	.Game_Teardown = "game-teardown",
	.Attack_Ratio = "attack-ratio",
	.Attack_Min = "attack-min",
	.Defend_Keep = "defend-keep",
	.Guard_Bonus = "guard-bonus",
}

// The engine side's defaults: the values measured with the earlier brain
// players v0-v4, since removed (docs/AI.md).
// Policy, not game data.
SCRIPT_SN_DEFAULTS := [Script_Sn]int{
	.Builders = 2,
	.Store_Workers = 2,
	.Max_Sites = 2,
	.Sites_Per_Turn = 1,
	.Site_Retry = 120,
	.Staff_Period = 5,
	.Food_Reserve = 2,
	.Food_Stock_Per_Head = 3,
	.Fed_Per_Producer = 15,
	.Fed_Per_Extra_Worker = 5,
	.Fed_Per_Worker = 10,
	.Food_Margin = 2,
	.Surplus = 15,
	.Birth_Food_Bar = 35,
	.Birth_Pantry = 4,
	.Marry_Roll = 15,
	.Girl_Roll = 5,
	.Boy_Roll = 40,
	.Bread_Population = 40,
	.Idle_Build = 3,
	// 0: with no school, a master in a food house climbs when his house keeps
	// a worker or a free man takes his place (the user's rule: staff by Change
	// Trade); 1 left the Vikings' only hunter master at his tent for hours
	// while the shoemaker's house stood empty (docs/AI.md).
	.Keep_Food_Men = 0,
	.Ground_Memory = 180,
	.Defend_Range = 20,
	.Outposts = 0,
	.Fish_Teardown = 1,
	.Feed_Before_Build = 1,
	.Land_Growing = 1,
	.Clay_Ladder = 1,
	.Game_Teardown = 600,
	// The user's rule: after the peace treaty (combat.yaml), an army attacks
	// once it is half again as strong as what it can see of the target [A].
	.Attack_Ratio = 150,
	.Attack_Min = 4,
	.Defend_Keep = 2,
	.Guard_Bonus = 200,
}

// Good names a script may use in (goods name op value).
SCRIPT_GOOD_NAMES := [GOOD_TYPES]string{
	"stone", "wood", "food", "clay", "pelt", "gold-ore", "grain", "flour",
	"water", "wool", "ore", "gold", "tools-a", "tools-b", "leather-armour", "tunic",
	"shoes", "furniture", "crockery", "iron", "spear", "bow", "sword", "iron-armour",
	"good-24", "oil", "beer", "cadaver",
}

Script_Fact :: struct {
	kind:     Script_Fact_Kind,
	op:       Script_Op,
	arg:      string,
	index:    int,
	value:    int,
	children: [dynamic]Script_Fact,
}

Script_Action :: struct {
	kind:  Script_Action_Kind,
	arg:   string,
	index: int,
	value: int,
}

Script_Rule :: struct {
	facts:   [dynamic]Script_Fact,
	actions: [dynamic]Script_Action,
	line:    int,
}

Script :: struct {
	rules: [dynamic]Script_Rule,
	// The houses its build-path actions name, in file order: the unlock path
	// pioneer and enroll-certificate serve.
	path:  [dynamic]string,
	// Strings the rules point into.
	text:  string,
}

destroy_script :: proc(script: ^Script) {
	destroy_facts :: proc(facts: ^[dynamic]Script_Fact) {
		for &f in facts { destroy_facts(&f.children) }
		delete(facts^)
	}
	for &rule in script.rules {
		destroy_facts(&rule.facts)
		delete(rule.actions)
	}
	delete(script.rules)
	delete(script.path)
	delete(script.text)
	script^ = {}
}

// ---------------------------------------------------------------- reading

Script_Node :: struct {
	atom:  string,
	list:  [dynamic]Script_Node,
	is_list: bool,
	line:  int,
}

@(private = "file")
script_free_nodes :: proc(nodes: ^[dynamic]Script_Node) {
	for &n in nodes { script_free_nodes(&n.list) }
	delete(nodes^)
}

// script_read_nodes splits the text into atoms and parenthesised lists.
@(private = "file")
script_read_nodes :: proc(text: string) -> (nodes: [dynamic]Script_Node, err: string, err_line: int) {
	stack := make([dynamic][dynamic]Script_Node, context.temp_allocator)
	lines := make([dynamic]int, context.temp_allocator)
	append(&stack, [dynamic]Script_Node{})
	append(&lines, 1)
	line := 1
	i := 0
	for i < len(text) {
		ch := text[i]
		switch {
		case ch == '\n':
			line += 1
			i += 1
		case ch == ' ' || ch == '\t' || ch == '\r':
			i += 1
		case ch == ';':
			for i < len(text) && text[i] != '\n' { i += 1 }
		case ch == '(':
			append(&stack, [dynamic]Script_Node{})
			append(&lines, line)
			i += 1
		case ch == ')':
			if len(stack) == 1 {
				for &level in stack { script_free_nodes(&level) }
				return nil, "unbalanced ')'", line
			}
			inner := pop(&stack)
			start := pop(&lines)
			append(&stack[len(stack) - 1], Script_Node{list = inner, is_list = true, line = start})
			i += 1
		case:
			start := i
			for i < len(text) && !strings.contains_rune(" \t\r\n();", rune(text[i])) { i += 1 }
			append(&stack[len(stack) - 1], Script_Node{atom = text[start:i], line = line})
		}
	}
	if len(stack) != 1 {
		open := lines[len(lines) - 1]
		for &level in stack { script_free_nodes(&level) }
		return nil, "a '(' is never closed", open
	}
	return stack[0], "", 0
}

@(private = "file")
Script_Reader :: struct {
	consts: map[string]int,
	err:    string,
	line:   int,
}

@(private = "file")
script_fail :: proc(r: ^Script_Reader, line: int, format: string, args: ..any) -> bool {
	if r.err == "" {
		r.err = fmt.aprintf(format, ..args)
		r.line = line
	}
	return false
}

@(private = "file")
script_value :: proc(r: ^Script_Reader, n: ^Script_Node) -> (int, bool) {
	if n.is_list { return 0, script_fail(r, n.line, "expected a number, found a list") }
	if v, ok := strconv.parse_int(n.atom); ok { return v, true }
	if v, ok := r.consts[n.atom]; ok { return v, true }
	return 0, script_fail(r, n.line, "unknown value `%s` (not a number or defconst)", n.atom)
}

@(private = "file")
script_op :: proc(r: ^Script_Reader, n: ^Script_Node) -> (Script_Op, bool) {
	if !n.is_list {
		switch n.atom {
		case "<": return .Lt, true
		case "<=": return .Le, true
		case "==": return .Eq, true
		case "!=": return .Ne, true
		case ">=": return .Ge, true
		case ">": return .Gt, true
		}
	}
	return .Eq, script_fail(r, n.line, "expected a comparison (< <= == != >= >)")
}

@(private = "file")
script_atom :: proc(r: ^Script_Reader, n: ^Script_Node) -> (string, bool) {
	if n.is_list { return "", script_fail(r, n.line, "expected a name, found a list") }
	return n.atom, true
}

@(private = "file")
script_sn :: proc(r: ^Script_Reader, n: ^Script_Node) -> (int, bool) {
	name, ok := script_atom(r, n)
	if !ok { return 0, false }
	for sn in Script_Sn { if SCRIPT_SN_NAMES[sn] == name { return int(sn), true } }
	return 0, script_fail(r, n.line, "unknown strategic number `%s`", name)
}

@(private = "file")
script_read_fact :: proc(r: ^Script_Reader, n: ^Script_Node) -> (fact: Script_Fact, ok: bool) {
	if !n.is_list || len(n.list) == 0 || n.list[0].is_list { return {}, script_fail(r, n.line, "a fact is a list that starts with its name") }
	name := n.list[0].atom
	info: ^Script_Fact_Info
	for &f in SCRIPT_FACTS { if f.name == name { info = &f } }
	if info == nil { return {}, script_fail(r, n.line, "unknown fact `%s`", name) }
	fact.kind = info.kind
	args := n.list[1:]
	want := 0
	switch info.shape {
	case .Bool: want = 0
	case .Num: want = 2
	case .Arg, .Index: want = 1
	case .Arg_Num, .Index_Num: want = 3
	case .Nested:
		if len(args) == 0 || (info.kind == .Not && len(args) != 1) { return {}, script_fail(r, n.line, "`%s` takes %s", name, info.kind == .Not ? "one fact" : "facts") }
		for &a in args {
			child := script_read_fact(r, &a) or_return
			append(&fact.children, child)
		}
		return fact, true
	}
	if len(args) != want { return {}, script_fail(r, n.line, "`%s` takes %d values, found %d", name, want, len(args)) }
	switch info.shape {
	case .Bool, .Nested:
	case .Num:
		fact.op = script_op(r, &args[0]) or_return
		fact.value = script_value(r, &args[1]) or_return
	case .Arg:
		fact.arg = script_atom(r, &args[0]) or_return
	case .Index:
		fact.index = script_value(r, &args[0]) or_return
	case .Arg_Num:
		fact.arg = script_atom(r, &args[0]) or_return
		fact.op = script_op(r, &args[1]) or_return
		fact.value = script_value(r, &args[2]) or_return
	case .Index_Num:
		if info.kind == .Sn {
			fact.index = script_sn(r, &args[0]) or_return
		} else {
			fact.index = script_value(r, &args[0]) or_return
		}
		fact.op = script_op(r, &args[1]) or_return
		fact.value = script_value(r, &args[2]) or_return
	}
	if info.kind == .Goods {
		found := false
		for g in SCRIPT_GOOD_NAMES { if g == fact.arg { found = true } }
		if !found { return {}, script_fail(r, n.line, "unknown good `%s`", fact.arg) }
	}
	if info.kind == .Goal && (fact.index < 1 || fact.index > SCRIPT_GOALS) { return {}, script_fail(r, n.line, "goal %d is not 1-%d", fact.index, SCRIPT_GOALS) }
	if info.kind == .Timer_Triggered && (fact.index < 1 || fact.index > SCRIPT_TIMERS) { return {}, script_fail(r, n.line, "timer %d is not 1-%d", fact.index, SCRIPT_TIMERS) }
	return fact, true
}

@(private = "file")
script_read_action :: proc(r: ^Script_Reader, n: ^Script_Node) -> (action: Script_Action, ok: bool) {
	if !n.is_list || len(n.list) == 0 || n.list[0].is_list { return {}, script_fail(r, n.line, "an action is a list that starts with its name") }
	name := n.list[0].atom
	info: ^Script_Action_Info
	for &a in SCRIPT_ACTIONS { if a.name == name { info = &a } }
	if info == nil { return {}, script_fail(r, n.line, "unknown action `%s`", name) }
	action.kind = info.kind
	args := n.list[1:]
	want := [Script_Action_Shape]int{.None = 0, .Arg = 1, .Arg_Num = 2, .Index = 1, .Index_Num = 2}
	if len(args) != want[info.shape] { return {}, script_fail(r, n.line, "`%s` takes %d values, found %d", name, want[info.shape], len(args)) }
	switch info.shape {
	case .None:
	case .Arg: action.arg = script_atom(r, &args[0]) or_return
	case .Arg_Num:
		action.arg = script_atom(r, &args[0]) or_return
		action.value = script_value(r, &args[1]) or_return
	case .Index: action.index = script_value(r, &args[0]) or_return
	case .Index_Num:
		if info.kind == .Set_Sn {
			action.index = script_sn(r, &args[0]) or_return
		} else {
			action.index = script_value(r, &args[0]) or_return
		}
		action.value = script_value(r, &args[1]) or_return
	}
	switch info.kind {
	case .Set_Goal, .Add_Goal:
		if action.index < 1 || action.index > SCRIPT_GOALS { return {}, script_fail(r, n.line, "goal %d is not 1-%d", action.index, SCRIPT_GOALS) }
	case .Enable_Timer, .Disable_Timer:
		if action.index < 1 || action.index > SCRIPT_TIMERS { return {}, script_fail(r, n.line, "timer %d is not 1-%d", action.index, SCRIPT_TIMERS) }
	case .Set_Sn, .Disable_Self, .Build, .Build_Far, .Build_Food, .Scale_Bread, .Build_Dwelling, .Build_Clearing, .Build_School, .Build_Barracks, .Build_Store, .Build_Workshop, .Build_Path, .Fill_Places, .Release_For_Food, .Staff_Empty_Food, .Staff_Chain_Carriers, .Keep_Staffed, .Feed, .Pioneer, .Enroll_Certificate, .Release_Dead_Ground, .Demolish_Exhausted, .Quarry, .Arm_Recruits, .Pursue_Kit, .Supply_Pelts, .Defend, .Attack, .Seek_Spouses, .Give_Births, .House_Workers, .Court_Workers:
	}
	return action, true
}

// script_parse reads a script; on failure `err` (allocated) says what and
// `line` where, and the script is empty.
script_parse :: proc(text: string) -> (script: Script, err: string, line: int) {
	script.text = strings.clone(text)
	nodes, read_err, read_line := script_read_nodes(script.text)
	defer script_free_nodes(&nodes)
	if read_err != "" {
		delete(script.text)
		return {}, strings.clone(read_err), read_line
	}
	r := Script_Reader{}
	defer delete(r.consts)
	for &n in nodes {
		if !n.is_list || len(n.list) == 0 || n.list[0].is_list {
			script_fail(&r, n.line, "expected (defconst ...) or (defrule ...)")
			break
		}
		switch n.list[0].atom {
		case "defconst":
			if len(n.list) != 3 || n.list[1].is_list { script_fail(&r, n.line, "(defconst name value)"); break }
			v, ok := script_value(&r, &n.list[2])
			if ok { r.consts[n.list[1].atom] = v }
		case "defrule":
			rule := Script_Rule{line = n.line}
			arrow := -1
			for &part, k in n.list[1:] {
				if !part.is_list && part.atom == "=>" { arrow = k + 1 }
			}
			if arrow < 0 { script_fail(&r, n.line, "a rule needs `=>` between its facts and actions") }
			for k in 1 ..< len(n.list) {
				if arrow < 0 || k == arrow { continue }
				if k < arrow {
					if f, ok := script_read_fact(&r, &n.list[k]); ok { append(&rule.facts, f) }
				} else {
					if a, ok := script_read_action(&r, &n.list[k]); ok {
						append(&rule.actions, a)
						if a.kind == .Build_Path {
							known := false
							for p in script.path { if p == a.arg { known = true } }
							if !known { append(&script.path, a.arg) }
						}
					}
				}
			}
			if arrow >= 0 && (len(rule.facts) == 0 || len(rule.actions) == 0) { script_fail(&r, n.line, "a rule needs at least one fact and one action") }
			append(&script.rules, rule)
		case:
			script_fail(&r, n.line, "expected (defconst ...) or (defrule ...), found `%s`", n.list[0].atom)
		}
		if r.err != "" { break }
	}
	if r.err != "" {
		destroy_script(&script)
		return {}, r.err, r.line
	}
	return script, "", 0
}

// script_load reads config/ai/default.per (or `path`), else the built-in copy,
// and prints one line. False with the error printed when it does not parse.
script_load :: proc(path := SCRIPT_DEFAULT_PATH) -> (script: Script, ok: bool) {
	text, read_error := os.read_entire_file(path, context.allocator)
	defer delete(text)
	source := path
	body := string(text)
	if read_error != nil {
		source = "the built-in script"
		body = SCRIPT_BUILT_IN
	}
	parsed, err, line := script_parse(body)
	if err != "" {
		fmt.eprintfln("SCRIPT %s:%d: %s", source, line, err)
		delete(err)
		return {}, false
	}
	return parsed, true
}

// ---------------------------------------------------------------- running

script_compare :: proc(a: int, op: Script_Op, b: int) -> bool {
	switch op {
	case .Lt: return a < b
	case .Le: return a <= b
	case .Eq: return a == b
	case .Ne: return a != b
	case .Ge: return a >= b
	case .Gt: return a > b
	}
	return false
}

// script_tribe_name: the name (tribe vikings) matches: lower case, spaces as '-'.
script_tribe_name :: proc(tribe: int) -> string {
	switch tribe {
	case 0, 1: return "vikings"
	case 2: return "mayans"
	case 3: return "eskimos"
	case 4: return "native-americans"
	}
	return "other"
}
