# Can the Maya, Inuit and Native Americans feed themselves indefinitely

A synthesis of existing findings plus the houses' `Stock` rows (houses.cif, scratch probe),
2026-11-26. Rules here are the original's; the engine still leaves births out (`docs/NEEDS.md`).

## What decides it

- **[V] No one dies of age.** A human's life falls only while food is at 50 or below (−5 per needs
  tick, death at 0; `docs/NEEDS.md` R1) or through combat. A fed population lasts forever without
  births, so the question is whether food keeps coming.
- **[V] Only Food (good 2) is eaten**, one unit when food drops below 2500: +2000 from a store,
  producer or ripe berry bush within WalkRange, or +5000 for one home pantry unit (one carried
  Food is 2 pantry units, 4 with crockery). Food falls by 10 per needs tick of 14.94 s, so a
  settler eating from stores needs about one Food per 50 minutes.
- **[V] Fish and big game are finite.** Animals never breed; a `fish 0n` is n catches, so a water
  body holds the sum of its fish (`research/production/animal_trades.md` §4).
- **[V] The only animal respawn is for `hunter_tent`.** Every 3600 ticks (5 min) the first 3
  manned houses *named* `hunter_tent` per player may get one rabbit (string compare at 0x418060,
  animal_trades.md §2.5). `maya_hunter`, `eskimoes_hunter` and `indians_hunter` never get one.
- **[V] Berry bushes regrow** through their event-1 chain (`docs/PRODUCTION.md`), and anyone of any
  tribe eats at a ripe bush in reach.

## What each tribe's houses produce [D]

| Tribe | Food producers (Stock out 2) | Renewable? |
|---|---|---|
| Maya | farmer, fisher, hunter (also pelt) | fisher and hunter no; farmer see below |
| Inuit | fisher, hunter (also pelt) | no |
| Native Americans | fisher, hunter (also pelt), berry collector | berry collector yes, but only with a scripted master (`tribe_tech_trees.md`) |

- `maya_farmer` stores Food, not Grain, though its workers are the same farmer jobs (58/15) that
  sow and harvest grain at the Viking `farmer_tent`, whose output is Grain (6). How the original's
  Maya farmer turns work into Food is not traced **[U]**. If it farms, the Maya have a renewable
  source of their own.
- Homes of all three take Food in (pantry), so births are possible with a surplus.

## Answer

- **Inuit: no.** Their food is fish and game, both finite, and they get no rabbits. They last only as
  long as the map's fish and animals, plus any berry bushes in reach (rare on snow maps).
- **Native Americans: only through berries.** Fish and game run out; ripe bushes feed anyone near
  them, and a berry collector (staffable only by a scripted master) gathers them.
- **Maya: probably yes, if their farmer farms** ([U] above); otherwise like the Native Americans,
  dependent on bushes.
- In the missions this rarely matters: the other tribes are computer opponents placed with stocked
  stores and scripted masters.
