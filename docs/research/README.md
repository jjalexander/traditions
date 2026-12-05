# Research into the original game

Every research result goes into this folder; nothing is kept only in a scratchpad.

This folder holds the research into the original Cultures (2000): how its mechanics work, read from the disassembly of Cultures.exe, the installed game data and the manual. Claims carry evidence tags: **[V]** code read at an address, **[D]** game data, **[M]** manual, **[I]** inferred, **[U]** unknown, **[A]** guessed value. The system docs (`docs/COMBAT.md`, `docs/NEEDS.md`, `docs/PRODUCTION.md`) describe what the engine does and link here for the evidence. Guessed values are listed in `docs/TO_MEASURE.md`. The reports were written with scratch scripts, disassembly dumps, images and probe logs that are not kept in the repository; references to them read "(scratch analysis, not kept)". Where a `*_verify.md` file disagrees with the report it checks, the verify file wins.

## combat/

| File | Summary |
|---|---|
| combat/SPEC.md | Authoritative combat implementation spec, synthesised from the six reports and their verifications below |
| combat/animation.md | Combat animation and graphics: attack/wait sets, turning, hit dip, blood, skeleton death, projectiles |
| combat/animation_verify.md | Skeptic check of animation.md (claims c1-c17) |
| combat/behaviour.md | Targeting and fight behaviour: diplomacy, task state machines, hit resolution, hunting, computer-player AI |
| combat/behaviour_verify.md | Skeptic check of behaviour.md (claims C1-C30) |
| combat/damage.md | Life and damage core: life byte, blow resolution, damage formula, attack timing, regeneration, death, experience |
| combat/damage_verify.md | Skeptic check of damage.md |
| combat/data.md | Combat CIF data and where the exe parses it: creatures, houses, tribes, jobs, projectiles, soldier kit |
| combat/data_verify.md | Skeptic check of data.md |
| combat/orders.md | Player orders and combat UI: selection, attack orders, command ring, soldier windows, alarm bell |
| combat/orders_verify.md | Skeptic check of orders.md (claims C1-C28) |
| combat/ranged.md | Ranged combat: projectiles, archers in the field and in buildings, house attack and condition, barracks kit |
| combat/ranged_verify.md | Skeptic check of ranged.md |
| combat/remaining_mechanics.md | Leftover combat mechanics: idle-soldier cycle, guard states, turning, unattackable right-clicks, defensible buildings |
| combat/stacking.md | Soldiers on one cell: the original's walkers never avoid each other, soldiers spread by scattered goals and the idle cycle; flag 8 is a greeting walk; why our armies stacked, the fix, and per-cell counts before and after |
| combat/buildings.md | Buildings under attack: the two house cells the blow tests, task 44's failure pop, destruction order, the Ruin data and the fire Overlay rows |

## needs/

| File | Summary |
|---|---|
| needs/spec_needs.md | Needs, life force and consumption: food, sleep, conversation, religion, wear, growth, death, with an implementation plan and probe recipes |
| needs/spec_needs_verify.md | Skeptic check of spec_needs.md; corrects when the social check runs and talk gains per event |
| needs/notes.md | Raw evidence log (addresses, accessors, task table) behind spec_needs.md |
| needs/left_out_mechanics.md | Second pass on the 13 needs mechanics the first pass left out, with one probe run; wins over the fork files |
| needs/fork_a.md | Full static trace: death, player elimination, births, families and marriage |
| needs/fork_b.md | Full static trace: soldiers' rest, Eat/Sleep orders, equipment shopping, barracks beer, roads |
| movement/enemy_keep.md | Workers pass over targets near known enemy soldiers and houses (the user's design rule, not the original's) |
| needs/spouse_follow.md | The spouse search follows the target, both ways, until it reaches them; at a house it waits at the door (user observation) |
| needs/spouse_freeze.md | How long the man a Look for spouse targets stands still (unit untraced); a 4.15 s freeze makes marriages rare in autoplay |
| needs/tribe_prayer_sites.md | The tribes' temples carry no MotivateReligion, so a tribe without a headquarters has no prayer site and its level 4-5 workers stop (the user's Mayan spearmaker); the engine ignores map graveyards |
| needs/birth_order_husband.md | The birth order is also the husband's next order at once (user observation; the ring handler's part untraced) |
| needs/food_drain_measured.md | Where settlers' food goes in the engine: walking 84 %, the needs tick 15 %, work 2 %; the rates and step time are the original's |

## production/

| File | Summary |
|---|---|
| production/spec_production.md | Resource production: goods, workshop cycle and rates, gathering, landscape growth, storage, transport, mission stock commands, implementation plan |
| production/animal_trades.md | Huntsman, fisherman and shepherd work loops, the animals' life cycle (wandering, no breeding), rabbit respawn at hunter tents, finite fish, wool regrowth, cadaver yields, with implementation rules |
| production/well_drawing.md | Water is drawn at the well by whoever needs it (10 s a bucket), the user's rule in place of the original's self-filling well |
| production/wells_growth_planting.md | Ground water and nutrition (the `oibm` layer, recomputed from terrain patterns and dug water holes), well placement and production, growth sweep and reproduction rules, sowing, the PlantTree handler (trigger not found), scout tree burning, the 30 s idle counter, with corrections to spec_production.md |
| production/well_digging_rule.md | The user's rule in place of "Dig for water": a well may stand wherever holes could wet its ground, its site takes one BuildRiver (115 ticks) a hole on top of BuildTime, and the holes are dug when it is finished |
| production/well_on_snow_probe.md | Probe run on Ice Age: one water hole dug on snow (water 0) lifts two terrain points to 10, the well preview lights only round it, the well is placed, built and makes 1 Water every 360 steps |
| production/trades_data_check.md | Engine-side checks of the animal trades and wells research: the recomputed ground layer against f_010's stored `oibm` (25600/25600), and the installation facts the implementation relies on (trade jobs and houses, animal data, event frames, grain seedlings, test missions) |
| production/merchants_and_stores.md | Merchants' trip loop, mixed-cart loading and foreign trade; warehouse required/minimum/demand, window controls, who honours them, and every per-good capacity read point |
| production/map_border_water.md | The map's black border (`Border 1`, GroundFlagSet 1) and cliffs are off buildable ground but not water; water is a cell whose terrain is a water pattern (flag 2). Fishermen used to fish the border |
| production/fishing_reach.md | Fishing is not local: a catch takes the first fish of the whole water region, so one tent in reach of any shore empties a lake; the original's region builder (six triangles per cell, land flag 4, water flag 2, unbounded flood, under 10 cells erased, 250 at most) and where a lake splits |
| production/construction.md | Construction as player commands: build menu and house unlocks, placement rules (lattice, Base/ExtendedArea flags, slope, well water, fog, 40-cell vicinity) and who checks them, site material counters, BuildTime steps and the 1 s step clock, the builder work loop and auto-assignment, completion, demolition refund, road/fence/water orders and their caps, repair, with corrections |
| production/roads_drawing.md | How a road cell is stored and drawn: the `rtsm` low byte (own mark, east/down-left/down-right neighbour bits, kinds; checked on 580,021 map cells), the second triangle mesh at cell resolution, `road.cif`'s pattern table for roads, water holes and snow (checked on the road atlas), 0x407102 a plain lookup, road steps half a land step in the path search, and what paving removes from the cell (its landscape element, whatever it is: 0x43664b → 0x41e6c6 → 0x41e25a) |
| production/house_stock_display.md | How a workshop shows its stock: the `StockGFX` piles drawn on the house (frame by units, stores excepted) and the house window's goods rows (icon, name, units/capacity, in/out mark) |

## movement/

| File | Summary |
|---|---|
| movement/pathing.md | What is known of the original's path finder (blocked BaseArea and water, WalkOn flags, road and terrain step costs, unknown search and blocked-start rules), an audit of which engine walks went straight (Go to; people trapped on a new site), a capture check, and the engine's [A] choices |

## timing/

| File | Summary |
|---|---|
| timing/timing_verify.md | Check of the timing-probe run: the probe left Cultures.exe idle at the menu; no measurements were taken |

## interface/

Mapping from the old scratch names: r1 = manual_settler_interface, r2 = gui_art_drawing, r3 = gui_art_inventory, r4 = settler_window_and_trade_list_re, r5 = settler_window_completeness_review; research2/mode2, ring, status, text = settler_window_mode2, settler_window_ring, settler_window_status, settler_window_text.

| File | Summary |
|---|---|
| interface/manual_settler_interface.md | What the manual says about the settler interface (r1) |
| interface/gui_art_drawing.md | How the engine draws the original GUI art and what in-game windows can reuse (r2) |
| interface/gui_art_inventory.md | Inventory of the art the in-game interface uses, Build 227 (r3) |
| interface/settler_window_and_trade_list_re.md | Cultures.exe RE of the settler window and the Change Trade list (r4) |
| interface/settler_window_completeness_review.md | Completeness review of the character window and Change Trade list (r5) |
| interface/settler_window_mode2.md | Settler window for women and children (mode 2), and open points in mode 1 |
| interface/settler_window_ring.md | The right-click action ring |
| interface/settler_window_status.md | Settler window (mode 1): what each element shows and when |
| interface/settler_window_text.md | FNT text rendering in the in-game GUI: verified recipe |
| interface/lobby_screen.md | The `MP Lobby` screen in gui.cif: its controls (no player rows), the Chat Back anchor, the lobby icons and colour dots in gui_rahmen_packed.bmd, the `Player Color` palette order |
| interface/road_tool.md | The human's road tool: the manual's Build road (row of the build menu, start and end clicks, blue marker stones, Remove marker, S), the marker elements in landscapedefs.cif (Mode 91, player 01 and grey) [M][D], and the engine's tool (R, grey preview, faction-coloured markers, the marker window) [A] |
| interface/house_window_hover_labels.md | House window people box hover text: the label's build (0x448686), role texts 389-394 incl. "lives in home number" and "Constructor", and the home number (families in box order, singles after), confirmed in the original by the user |
| interface/settler_names.md | Settler names: person+0x2c8 (35 chars), random pick per tribe and sex from HumanNames.ini at person creation (births included, sim RNG, no duplicate check), fallbacks, Tribe pre-pass, SetCreatureName and the Rename button |

## rendering/

| File | Summary |
|---|---|
| rendering/spec_fps.md | Frame-rate drop when zoomed out: measurements, root causes and fix spec |
| rendering/spec_fps_verify.md | Independent check of spec_fps.md with a corrected root-cause ranking |
| rendering/head_fallback.md | The Inuit head is a parka; the other tribes' heads lack the Viking work and carry frames; the engine's borrowed or substituted head |
| rendering/spec_heads.md | How the original draws people in three layers (body, head, cap), job hats, tribe ranges |
| rendering/spec_heads_verify.md | Adversarial check of spec_heads.md with a corrected spec |
| rendering/spec_heart.md | The selection heart above a selected creature: art, frame formula, offset, remap, building pulse |
| rendering/spec_heart_verify.md | Check of spec_heart.md (half-scale view, body brightness pulse, player colour remap) |
| rendering/spec_signs.md | House employee signs: art, per-player remap, shield per job, placement, resident banners |
| rendering/spec_signs_verify.md | Check of spec_signs.md (player colour remap, texture-key sentinel) |
| rendering/sign_colours.md | Which draws take a remap table's palette words (signs, houses and their goods) and which its 8-bit remap (hearts, build icons, animals); why violet signs looked brown |

## survey/

| File | Summary |
|---|---|
| survey/job-data.md | Survey of the installed game data for the job system: MasterJob ids, creature, job, tribe, house and goods tables, mission commands |
| survey/tribe_tech_trees.md | Which tribes have a building tree in tribes.cif (only the Vikings), the other tribes' houses and trades, and proposed trees for them (superseded by the shared Viking tree, `docs/JOB_SYSTEM.md`) |
| survey/tribe_survival.md | Whether the Maya, Inuit and Native Americans can feed themselves indefinitely |
| survey/later_games_tribes.md | Civilizations in the later Cultures games, from the recreation projects (five playable, each with a tree; no Maya or Native Americans) |
| survey/manual-rules.md | Game rules from the manual, in the report's own words with section and page references |
| survey/reader-patterns.md | How the repo reads CIF files, writes tests and runs `--check` |
| survey/viewer-integration.md | Mission load path, input, selection and smoke test in the viewer, with suggested hooks for a job system |

## ai/

| File | Summary |
|---|---|
| ai/computer_player.md | The original computer player: per-player schedule, script conditions and tasks, staffing, builders, homes, births, rebuild-only construction, soldier allocation and fight loop, decision rules usable without cheating, every cheat (stock and soldier top-ups, free certificates, spawning, no fog), corrections to earlier notes |
| ai/heirs_of_vinland_diplomacy.md | Heirs of Vinland (f_005): the five tribes and the mission's starting attitudes, the one alliance (Mayans and Eskimos) and the enemy pairs [D] |
| ai/bone_valley_start.md | Bone Valley's five factions at the start: script lines that treat players differently (diplomacy, AI_UnitLimit, AddHouseStock), certificates at load, inventory per faction (houses, people, trades), and why the tribes die without orders (soldiers have no food source) |
| ai/verification_autoplay.md | Our engine, not the original [O]: the verification autoplays (f_001/f_005/f_010 x seeds 1-3, 300 min) of the weighted warrior draw, kit reach, wild-animal breeding and the pelt reserve, run by run |
| ai/kit_chains_verify9.md | Our engine, not the original [O][V]: why archer and swordsman kits rarely become soldiers in verify9 (kits left in barracks, recruits, the master-shepherd lock, sheep ignored by placement, wood hidden in input rows, reach-test cycles), with the findings that did not hold |
| ai/teardown_replacement.md | Our engine, not the original [O]: how long dead gatherers' huts stood before teardown (verify19), dead houses filled up again by keep-staffed, and the rule that a house comes down only once a replacement has been found, its verify20-25 checks and the causes found for the fall in warriors armed (two of the four fixes measured), the Inuit tribe that lived on a torn-down tent's refund, and salvage (down for its refund when a site wants it), which brought the totals back to the baseline's. Superseded since Dec 2026 by salvage, then a new site (docs/AI.md) |
| ai/hunters_without_store.md | Our engine, not the original [O][V]: hunters sitting in dead tents with pelts (verify24, f_010 seed 3 player 0) because his only store fell to an attack and the AI never built another; the same store losses behind verify24's largest losses of warriors; the rebuild rule and its replay |
| ai/pelt_salvage.md | Our engine, not the original [O][V]: the Vikings' huntsman's site on Heirs of Vinland that lost its pelt to the shoemaker's carrier and could never finish (the user's game and autoplay), salvaging a house near the site for its pelt, why refund piles far from the site lay uncollected, store carriers taking what a site lacks first, and the results |
| ai/mayan_idle_men.md | Our engine, not the original [O][V]: the Mayans on Heirs of Vinland with 80+ idle civilians beside free places: trades a civilian cannot learn without a school, dead and kept-small gatherers, and no recruits all game (no armour, pursue-kit off while food-short, Archer_1 never set aside) |
| ai/mayan_unpaid_mill.md | Our engine, not the original [O][V]: on Bone Valley the Mayans' first mill, placed unpaid, waited for clay with both builders at it (sites are now placed only when paid for, except the first wood hut and a store when he has none); their clay worker's tent never found a site: their only clay within 80 cells is 2 rocks in their base, and a gatherer wanted 3 (now a last fallback takes fewer for stone or clay nothing of his makes) |
| ai/second_woodcutter.md | Our engine, not the original [O][V]: the Vikings' second woodcutter's tent beside a full one with trees in reach (pursue-kit's material path or build-workshop, which is unsettled), and the user's rules: a gatherer's house only as a replacement, and the nearest woodcutters walk out to a reserved spot beyond their reach instead of a new tent; the Native Americans' second woodcutter's tent (`indians_worker`, kept out of the tree) now counts as their woodcutter's tent |
| ai/repair_verify45.md | Our engine, not the original [O]: computer players' repair in verify45/46 (builders sent into the f_001 garrison's reach, the enemy-keep hold, why f_001's player 0 still falls in two seeds: the garrison's war ends earlier), and the Native Americans' stonemason's tent placed with no stone in reach |
| ai/shepherd_sites_verify16.md | Our engine, not the original [O][V]: shepherds' houses built away from sheep or stacked on one flock in verify16, the gone share of a shepherd's trips by distance, the placement and teardown fix, and the houses that stood idle at minute 300 |
| ai/road_planning.md | Our engine, not the original [I][A][O]: the original's computer player issues no road orders. Our script player keeps a heat map of his people's footsteps (gatherers' work walks left out) and orders the road between two doors whose walking time saved most exceeds its stone's price (inverse to his surplus), doors included, pulled onto existing roads; an ordered road's stone is owed until it is paved, withdrawn only when an end building goes (measured: about 2 cells per stone); the bot's builders leave a road for a site or repair; `base` tuned in autoplay |
| ai/bread_chain_sites.md | Our engine, not the original [O][V]: the user saw bakeries and a well far from the mills (Heirs of Vinland); wells anchored only on bakeries and the first centre with a site won, so the chain crept away; now wells also anchor on mills and the site nearest the chain partners wins; traced before and after |
| ai/dwelling_sites.md | Our engine, not the original [O][I]: the user's computer players built homes close to other tribes' bases and far from their stores; nothing is hostile during the peace treaty, so the keep-off saw nobody, and homes went by far food tents with no store counted; the rule now (dwellings keep off every tribe, and go where their families walk least: the husband's trips to work and the wife's food runs, read off the needs rules); later [O]: the first search with a site won, so Mayan homes went by far fishers' tents 72-86 steps from the store; now every search, past the rings too, is weighed by the families' walking (45-54) |
