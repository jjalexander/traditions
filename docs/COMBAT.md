# Combat (first slice)

A soldier of player 0, selected, attacks another player's creature on a
right-click. He walks next to the target, turns to face him, and swings his
attack set until the target dies; an idle enemy soldier within reach answers,
so two swordsmen duel. Life, damage and death follow the original as read in
the combat research (`r_combat/SPEC.md`, cited below as SPEC; it lives in the
research scratchpad, not in this repository). Every value is
in `config/combat.yaml`, which the game re-reads while it runs.

| File | Contents |
|---|---|
| `src/cultures/combat.odin` | Pure rules and per-creature state: damage, hostility, targeting, facing, the attack state machine, blows, arrows, death. |
| `src/cultures/combat_config.odin` | `Combat_Config`, its built-in defaults, the YAML loader with inheritance, the attack resolved against the animation data, and the exporter. |
| `src/cultures/yaml.odin` | A strict reader for our config YAML subset and the typed `Config_Reader` getters (reusable for other configs). |
| `src/cultures/viewer_combat.odin` | Session glue: bodies from walkers, orders to walkers, attack poses, death, hearts, reload, the smoke case. |
| `config/combat.yaml` | Every combat value, commented. |

## Timing: the coordinator's choices

The original swings in ticks of 83 ms; the engine counts seconds in its 60 Hz
step and keeps remainders (docs/ODIN_FOUNDATION.md). For this slice the
coordinator fixed:

| Constant (combat_config.odin) | Value | Meaning |
|---|---|---|
| `ATTACK_FRAME_SECONDS` | 0.083 [A] | One attack frame per original tick, as everywhere else in the engine. |
| `ATTACK_IMPACT_FRAME` | 9 [A] | Attack_Infantry's frame with Event 134: the sword fully extended, entered at 9 x 0.083 = 0.747 s. Used only when a set has no blow Event; the shipped sets' Event lines are [D]. |
| `ATTACK_RECOVER_SECONDS` | 0.33 [A] | The last frame is held this long before the next swing. |

All three are [A: coordinator's choice; original swing period unknown], listed
in docs/TO_MEASURE.md with the probe recipe that settles them. Every other
guessed value is tagged [A] in config/combat.yaml and listed there too.

A swordsman's swing plays the set's 11 frames in its own order (sprites
8 9 10 11 12 13 14 0 2 4 6 within each direction block), lands the blow at
0.747 s, ends at 0.913 s and holds until 1.243 s, when the next swing starts if
the target is still in reach. In the config these become `swing_seconds`
(0.913, the frames spread evenly over it), `impact_frame` (9) and
`pause_seconds` (0.33). The original's own period is about 13 ticks (1.08 s)
including brain ticks and turns, unmeasured (SPEC 3.4, 7 Q1).

Reload log line, per load: `COMBAT config reloaded from config/combat.yaml: 14
units, 0 warnings; soldier_a: swing 0.913 s, impact at 0.747 s, pause 0.33 s,
cycle 1.243 s`.

## What follows the original

- **Life** 0..200, starting full (CreatureData+0x12a, 0x45a0f3; SPEC 1.2). It
  lives in one field, `Job_Settler.life` (job_session.odin), which combat and
  the needs both read and write: combat sets it to the unit's `max_life` when
  the mission starts, a blow subtracts the damage (`combat_hit`), the needs'
  `needs_tick` heals and starves it (+2 / -5 per 180 ticks, SPEC 2.4), and
  any rule that brings it to 0 (a blow, starvation) is a death that combat
  carries out on its next step (`combat_step`, the single death path).
  Combat writes the unit's `max_life` into `Settler_Needs.life_max` each step,
  so a hero with more life also heals up to it.
- **Damage** = attack x (100 - defence) / 100, integer division, no randomness;
  an attack of 0 counts as 10 (SPEC 2.1, 0x45b2e2, 0x412133). Swordsman I
  against swordsman I: 25 a blow, dead after 8.
- **Stats** from creatures.cif `AttackDefense` and `AttackRange`, now parsed
  into `Creature_Type` (SPEC 1.1): swordsman 50/50, 60/55, 70/60, reach 1;
  spearman 20/30, 25/30, 30/30, reach 2; archer 15/20, 25/20, 35/20, reach
  8/12/18; guard radius 12 for all.
- **The blow lands on the captured cell**, the cell the target stood on when
  the swing started (0x452ccc). At the impact frame a target no longer on that
  cell, or out of reach, is missed (SPEC 2.3). Only the target is tested.
- **Targets**: adult humans of a hostile player only. No friendly fire,
  children, babies or animals (0x415b8c); critters (player 255) are not
  settlers and never targets.
- **Hostility**: the mission's `SetDiplomacy a b v` lines are read; a player is
  an enemy when the attacker's attitude is at most 30 (0x41c0fa). Before them,
  attitudes start at 100 to oneself, 50 between other players, and 30 [A]
  between player 0 and everyone else (0x41be60, the kind-1 vs kind-2 rule,
  which is [P] in SPEC 1.3). Every hit lowers the victim's attitude toward the attacker
  by 100 (0x45bd38), so a struck neutral answers.
- **Attack task** (Soldier_Attack_Creature, SPEC 3.4): in reach, face, swing,
  repeat; out of reach, follow through the walker pool and pathfinding, with a
  per-cell "stop within reach" intent in walkers.odin; target dead, stop and
  stand. No time or distance limit. A started swing always plays to its last
  frame: the brain does not run during the animation (SPEC 3.4), so the
  target's death or flight is noticed only when the swing ends.
- **Facing** by the 0x423d6c sector formula, turning one 60-degree step per 4
  ticks (0.332 s) while showing walk frame 0 of the new direction (SPEC 6.2).
- **Fighting back** (Soldier_Guard, SPEC 3.2-3.3): an idle soldier looks for
  an enemy within his reach (wait event 140, 0x45b614), every 0.498 s [A];
  finding one, he faces him and strikes exactly once, without chasing, then
  idles and looks again. A struck soldier is not made to answer directly (the
  original only wakes him, 0x45bd1c step 10): the hit lowers his side's
  attitude, so his next look finds the attacker. Two swordsmen therefore duel,
  the ordered one swinging every 1.243 s, the answering one every 1.411 s.
- **Death** at life 0, at once (0x45a2ad, 0x411203): the settler is marked dead
  in the job session, his workplace place is freed, his walker releases what it
  had claimed and stops for good, his draw is hidden, and the selection, ring
  and window close if he was selected. Indices never move.
- **Order of resolution**: creatures act in settler order within a step (the
  original's table order, SPEC 8.2), so a soldier killed earlier in the step
  lands no blow.
- **Hearts**: the selection heart and the settler window's heart show the real
  life (`selection_heart_sprite`, SPEC 5.4).
- **Drawing**: the attack frame is the direction block's BobOffset plus the
  frame's sprite index, drawn by the creature renderer with head and cap
  overlays, player colours and per-frame hotspots.

## config/combat.yaml

The file mirrors the original's data, so each value maps to where it comes
from. Units are keyed by their creatures.cif `Name` (`soldier_a`,
`spearman_b`, `"indian soldier"`); `attack`/`defence` are `AttackDefense`,
`reach`/`guard_radius` are `AttackRange`, `animation` is the `AnimationX ...
2000` set (the six names are it plus `_E _SE _SW _W _NW _NE`), `frames` is the
set's `Bobs`, `direction_blocks` its six `BobOffset`s and `impact_frame` the
frame of its `Event 134/136` (arrow `135`). Each block opens with the two
values most often tuned:

```yaml
units:
  soldier_a:
    swing_seconds: 0.913    # how long one swing takes: 11 frames x 0.083 s
    pause_seconds: 0.330    # rest after a swing before the next
    animation: BaseCharacter_attack_infantry
    frames: [8, 9, 10, 11, 12, 13, 14, 0, 2, 4, 6]
    impact_frame: 9         # at 9 x 0.913 / 11 = 0.747 s
    ...
```

Global sections: `damage` (divisor 100, missing attack 10), `life` (200 for
creatures without a unit), `hostility` (threshold 30, starting attitudes, drop
per hit, clamp), `targets` (children, babies, animals, own side, non-hostile),
`blow` (`captured_cell` or `target`, miss out of reach), `engage` (idle
engage on or off, `reach` or `guard_radius`, check period), `chase` (follow, give
up after, repath period), `facing` (turn, seconds per step), `death` (corpse
seconds), `arrows` (flight formula), `defaults` (keys every unit inherits).
Every key is commented in the file with its unit and source.

Rules of the file:

- A missing file or key keeps the built-in value (`combat_default_config`); a
  bad value or an unknown key logs `COMBAT warning: config/combat.yaml:<line>:
  ...` and keeps it. A frame index outside the direction block, or an
  impact frame outside the list, falls back to the animation's own Bobs or
  Event.
- `frames: from_animation`, `impact_frame: from_event`,
  `direction_blocks: from_animation`, `block_sprites: from_animation` and
  `attack/defence/reach/guard_radius: from_cif` read the value from the game
  data instead.
- `impact_frame: [3, 9]` lands two blows per swing.
- `regen_life` / `regen_seconds` add extra healing on top of the needs; keep
  0, because the needs own the original's +2 per 180 ticks when fed.
- The file is read at mission start and re-read when its modification time
  changes, checked about once a second from the frame loop, outside the sim
  step. A reload re-binds every unit and settler; running swings continue with
  the new timings.

### Export

`traditions --game <Cultures> --export-combat-config <out.yaml>` reads
creatures.cif and z_animation_descriptions.cif through the engine's readers and
writes a unit for every creature type with `AttackDefense`/`AttackRange` and a
six-direction attack set (14 types), with swing = frames x ticks per frame
(max(1, 12 / Speed)) x 0.083 s and pause 0.33 s. It writes only the path given.
The shipped `config/combat.yaml` is exactly that export of the GOG
installation, and it equals the built-in defaults (test
`combat_shipped_config_equals_the_built_in_defaults`).

### Heroes and special units

A unit block may take another's values with `inherits` and override any key.
A unit whose key is not a creatures.cif Name names the type it applies to with
`creature`. A mission individual is targeted by `named`, the mission text row
his `SetCreatureName <x> <y> <row>` gives him (that is how the campaign names
its characters; no hero creature type exists in creatures.cif), and `mission`,
the map's file stem, scopes the row to one mission. Inheritance resolves at
load time; cycles and unknown parents are warned and fall back to the built-in
values. A named unit wins over the type's unit.

```yaml
units:
  hero_example:
    inherits: soldier_c
    named: 20             # SetCreatureName <x> <y> 20
    mission: c1_10
    swing_seconds: 0.700
    max_life: 400
    impact_frame: [5, 9]  # two blows per swing
```

## Smoke

`--smoke-test game` loads c1_10, which has swordsmen I of player 0 and of
player 2 (`SetDiplomacy 0 2 30`; player 2 rates player 0 at 50 until struck).
It forces a config reload, places player 0's first swordsman a few cells east
of player 2's first through the walker pool, selects him and right-clicks the
target's sprite. The order goes to whichever hostile swordsman I the pick finds
on top there (in c1_10 settler 34 stands over 33), and it runs sim steps until
one dies. It checks each blow's time against the config (first swing +
0.747 s + k x 1.243 s, within one step), the target's life falling
200 -> 175 -> 150 ..., the answer blows (player 2 answers through his idle
look once the first hit has made player 0 his enemy), the death and release,
and that the hearts change. `test-tmp/game-combat.png` is captured on frame 5 of the second
swing.

## Differences from the original

- Timing: the frames spread evenly over `swing_seconds`, and the pause is the
  coordinator's 0.33 s, not the original's brain ticks (about 2 ticks plus
  turns, unmeasured).
- Only the target is tested at the impact; the original also hits the first
  hostile creature on the captured cell and its six neighbours, and houses and
  milestones (SPEC 2.3).
- No skeleton: the original places `human_skeleton_NN`, a one-shot landscape
  animation; the engine's landscape drawer loops every element, so the creature
  is removed without one (`corpse_seconds` can keep him drawn).
- No hit dip, blood splat, minimap marker, sounds (Infantry swing, ManHit,
  Jingle_Horn) or death message.
- Idle engagement is a periodic check [A], not the wait animations' event-140
  frames, and the idle soldier does not turn back to SE or play a wait
  animation between strikes. Among enemies in reach he takes soldiers first,
  then the nearest; the original's ring-scan order for ties is not modelled.
- Left out as not researched or not yet built (mechanics, not guessed): the
  1-in-4 Soldier_Guard relocation and the guard-radius pursuit after a stack
  clear (SPEC 3.3); what follow mode does when the attacker stands on the
  target's own cell (he waits); the turn-draw variant without head and cap.
- Archers are configured and shoot an arrow that lands after the original's
  flight time on the captured cell (SPEC 4.1), but no arrow is drawn; this path
  has no smoke coverage yet.
- One selected soldier at a time; no groups, double-click class selection or
  box selection.
- Facing after a walk comes from his last step; a soldier who has not walked
  has no known facing [A], so his first swing is not delayed by a turn.
- A right-click on another player's creature that the order refuses (not
  hostile, a child) falls through to the engine's existing walk order; what
  the original does with such a click is not researched.

## Left for later stages

Archers' projectiles and drawing, towers and defensible buildings (garrison,
the alarm bell, Civil_defense), attacks on buildings and milestones, building
damage and destruction, the computer player's soldiers and its AI tasks,
groups and group moves, the help call (rings 7..29), civilian flight, needs and
regeneration, the stat block and life text in the settler window, the
skeleton's one-shot animation, and the original's Mode default (play once) in
the animation reader.
