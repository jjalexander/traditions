# Combat remaining mechanics (agent a738af8986a1e4786, static reading, no game run)

Tags: [V] code at address, [D] data, [M] manual, [I] inferred, [U] unknown.

## 0. Correction to SPEC 3.1-3.3
- Success pop (0x452b1a): raises parent state, no last-popped code; brain returns busy; next tick empty stack -> selector 0x45a637.
- Failure pop (0x452b3c): +0xfc = code, last-popped switch 0x45a52e -> Waiting same tick.
- Success: Waiting state 3, Guard state 3 (after strike), Guard relocation arrival, Goto_Position arrival. Failure: Guard with no target, task 43 target gone.
- So after Waiting / Guard strike / Go to, the selector runs and gives Soldier_Guard (no workplace, 0x45ac3a): 12-cell guard range read once per idle cycle.

## 1. Idle soldiers
Selector order (first match): pending order (+0x11c != 0x35); baby/child growth; job change; food < 2500 (beer bit drinks; else hungry message max once/3000 ms; soldiers never fetch food); blocked cell -> Search_Free_Position(34); rest < 2500 -> Sleep(24); soldier: no workplace -> Guard(13), built barracks -> Goto_Workhouse(33), other -> Guard_House(47).

Idle cycle (transitions [V], offsets [I]): S wait(72) starts; S+72 success pop; S+73 selector -> Guard; S+74 Guard 0 fails -> Waiting; S+75 Waiting 0->1; S+76 spread to free cell if needed; S+77 next wait. Period ~77 ticks (6.4 s).

Event 140 (action 21, 0x45b614, task mode 3 only): not inside and enemy in AttackRange -> stop (cancels wait), clear stack, push 13 unless present. Guard runs next tick.

Soldier_Guard (0x4590f2) state 0:
1. rand & 3 == 0 and cell not free standing (0x4563d3) -> relocate to free cell (0x455067, limit 0x3c), state 2, success on arrival. Before enemy test.
2. Enemy in AttackRange -> face, state 2.
3. Stance 1 (default, no UI changes it): 0x4555ab(12) nearest hostile soldier else nearest hostile adult; walk to free cell near him with intent 4 (stop when any enemy in AttackRange); state 1.
4. Else failure -> Waiting.
State 1: enemy in AttackRange -> face, state 2, else failure. State 2: attack anim 2000 at stored cell. State 3: success -> Guard again next tick (no wait between strikes). 0xff on entry -> 0 (failed walk retried).
Guard swing period [I]: anim + 3 brain ticks + turn (task 43: anim + 2).

Guard sources: every Waiting end; after strike/relocation; Go to arrival (no reaction en route); new creature; cleared stack (hit while asleep -> Guard only if rest >= 2500; ejected from house with no workplace; Leave barracks). 0x413544 is not a Guard path.

Stop! (0x455428): refused for non-soldiers and while asleep. Restores appearance, clears slots, keeps mode, walk-to-own-cell. Next tick mode 1 finishes and raises Guard 0 -> 1: AttackRange only, 12-cell chase skipped once.

Recruits: barracks assignment clears workplace, Stay_in_barracks(51) (walk in; leaves when food or rest < 2500, message 0x12 for food; never searches enemies). Kitting (options 0..8, 0x415e03) doesn't touch the stack. Exits: Go to (walk leaves house; arrival -> Guard), Leave barracks option 11 (clears stack; door cell blocked -> task 34, else Guard; [U] whether entry cells carry map bit 0), hunger/fatigue.

## 2. Turning and idle visuals
- wait(6) -> 0x413f89(72, 0xffff): sim rand % WaitAnimation count. Infantry wait_Infantry_1/_2, Pikeman _1/_2, Archer wait_Archer_SW, Eskimo archer civilian Juggle waits. 72-tick counter counts through turn and animation.
- Start (0x413fee): StartDirection (+0x3e, 100 none) differs -> turn then play; Replays +0x3a (>=1). Turn: one 60deg step per 4 ticks, each step shows new direction's walk frame 0 not advanced; at turn end anim restarts frame 0 and steps same tick (frame f at turn_end + f - 1).
- Play: one frame per tick, events on frame entry. End: facing snaps to EndDirection (+0x3f), last frame held. Viking waits Mode 1 (play once, hold to 72). Indian/Eskimo Mode 0 (loop, events re-fire). Same looping set continues; finished Viking set restarts; after StartDirection turn always restarts.
- Face target (0x45321e -> request 7 -> 0x414082): no turn animation. TurnSpeed 64 accumulates per tick, step at 256 (0x423c7b): ticks 1-3 hold old pose, step every 4 ticks, max 3 steps (12 ticks) for 180. Already facing -> finishes next animation tick. Head/cap omission (0x417401) is walking only; for turns [U] (lead 0x4137eb).
- Event 140 frames from turn end: Infantry_1 6,14,23; Infantry_2 6,14; Pikeman 1/2 5,10,15,20,25; Archer_SW 6,14,23. Units without 140 (Eskimo spearman, Eskimo archer, Indian spearman wait_1) still engage via Guard; SPEC 3.2 "never auto-engage" wrong.

## 3. Right-clicks that cannot attack
- Ground move (0x44cff6) only when nothing or a landscape object under cursor. Creature/house -> 0x4324b5 -> 0x4328b9: refused click never becomes a walk. click_click on every creature/house click. Animals pickable; occupants not.
- Own unit: selected (ring opens [I]). Neutral/friendly/animal: only click_click. Enemy child: nothing. Enemy baby: order 0xE + ok voice, task 43 pops at adult test. Hostile adult, no soldier selected: nothing. Non-hostile foreign house: nothing. Own house: order 0x1e per creature; ok voice per success, "no" voice per failure (m1no..m4no by id&3, f1no/f2no). Barracks -> Stay_in_barracks; State-128 house with free slot -> archer-class Guard_House; melee into tower -> no.
- No refusal cursor. click_fail not used for these.
- Target on own cell: task 43 skips centre cell, follow succeeds at distance < 2 -> stands and re-tests every 1-2 ticks. Idle: Waiting spreads / Guard relocates 1/4 -> steps aside. Archers (R > 2) bucket search accepts distance 0 in Guard.

## 4. Buildings
- Unfinished defensible house: station path 0x415d09 checks State 0x80, archer class (jobs 40, 44, 79-81), free slot; not finished flag. Guard_House pushes Goto_Workhouse, 0x412277 fails for flag-4 house for non-builders before any walk -> Waiting cycles; walks in first cycle after completion. No Soldier_Guard while assigned (only event 140). Enter needs flag 8.
- Occupants stay on map at entry cell (0x4126d6 sets 0x48, links list; only remover 0x411f1d on creature removal). Searches don't exclude insiders -> targetable. Melee (0x45b101) tests hostile house before creatures on all 7 cells -> never hurts occupants. Arrows (0x43192e): house test centre cell only; neighbour cells hit first hostile adult -> entry cell next to captured cell can wound occupant. Destruction ejects everyone alive, empty stack.

## 5. Where life is shown (person+0x170+0x12a, 0..200)
Heart over selected creature (0x413ab3, draw flags bit 0; mini-views 0x10/0x14 no heart; 0x448572, 0x44ff13 unresolved). Settler window modes 1 and 2: heart (101,35), "%d%%" tooltip rect (94,28,14x14). Selection rows (mode 3) heart at (+0x7b,+0x1f); grid (mode 4) (x+2,y-40). Minimised settler window (0x444198, 188x66, max 5, y = 0x19 + i*0x37) heart at (0x3f,0x2d). F7 List of Characters (0x442211, 646x556) heart at (+0x55,+0x1e). Barracks window 50x8 life bar, "%d%%" tooltip. Not shown for enemies, house tooltips or occupant lists.

## SPEC edits implied
3.1 case 1 failure pops only; 3.2 Guard every cycle, add wait details; 3.3 Guard after every strike, relocation order, chase target, Stop skip; 3.12 diagram; 6.2 3-tick hold and per-step restart; 5.1 no walk fallback (docs/COMBAT.md wrong), "no" voice; 4 unfinished station inert, occupants targetable.

## Unknowns
Entry cells map bit 0; head/cap during turns; draw flags 0x448572/0x44ff13; exact idle-cycle tick offsets.
