# A well on snow after one dug water hole (probe run)

Question: can a well be built on snow (ground water 0) once one water hole is dug next to it?
`wells_growth_planting.md` §2-§3 predicts yes from the code: one hole adds 10 to the water of the
terrain points round it, `(0 + 10) & 15 = 10`, and a well needs water ≥ 10 on hex rings 1..3.

Run on 2026-11-27 with `tools/original_probe` on the GOG build 227 of Cultures.exe. Mission: Ice
Age (`f_009`), local player 0 (Vikings), at the start of the mission. Captures and logs stay in
`test-tmp` (git-ignored).

Memory read: `oibm` at `[0x4bd04c]` (one byte per terrain point, 160 x 160 on this 320 x 320 map,
water = high nibble), `rtsm` at `[0x4bd048]` (u16 per cell), player 0's order list at
`[0x4bd06c]` (construction.md §9.1).

## Steps and results

1. **Ground before** [O]. Round player 0's base (cells x 41..75, y 176..208) the water nibble is 0
   on almost every terrain point. The only damp patches are meadow (up to 7). At the test cell
   (46, 179), terrain point (23, 89), and on every point within 3 rings, water is 0.
2. **Build menu** [O]. "Dig for water" is listed right under "Build a road" from the start. The
   well is listed indented under Farm once the menu has filled in (the first capture, taken in the
   first seconds of the mission, showed only the start houses).
3. **Order** [O]. "Dig for water", then a click on the snow at (46, 179). Order list entry: type
   3, x 46, y 179, water-hole count 1. A builder took it at once (reservation counting down from
   60). The entry was gone when he started digging, as the code says (§9.3: the original removes
   the order at the start of the work).
4. **Hole** [O]. Cell (46, 179) became `rtsm` 0x51 (bit 0 set, `& 0x30 == 0x10`: a water hole).
   Ground water at terrain points (23, 89) and (23, 90) went from 0 to **10**. No other point in
   rows 86..92 changed. (Two points, not seven: the bonus counts holes on a point's own cell and
   its 6 neighbours, and only those two points have the hole cell in that set.)
5. **Well preview** [O]. With the well picked in the build window, placement mode dims every cell
   where the house cannot go. The only lit ground on screen was a small patch round the hole. The
   rest of the snow, the same ground as before the dig, stayed dark. (The bakery's preview a minute
   earlier lit a wide area of the same snow: the dimming is per house type.)
6. **Well placed** [O]. A click in the lit patch was accepted. Order list: site order type 4,
   house type 20 (`fountain_tent`) at (46, 176). House pool: a new `fountain_tent` for player 0,
   record x 48, y 176. That is three rows from the hole.

7. **Production** [O]. The game ran on at `speed 4`. The builders finished the well by step
   10355 (house flags 0x19, as every finished house). Its Water row then rose by 10 tenths (one
   Water) every 360 world steps: 30 at step 10355, 40 at 10441, 50 at 10801. That is the 30 s
   production tick of `wells_growth_planting.md` §3, with the water ≥ 10 re-check passing.

So **yes: one dug hole is enough for a well on snow, and the well produces there** [O]. That
confirms the [V] reading in `wells_growth_planting.md` §2-§3 and construction.md's well-water
rule.

## Not covered

- Whether a hole cell itself blocks a house footprint: the preview's anchor offset from the cursor
  was not measured, so the lit patch does not tell.
- A hole on meadow (water 6-7) wraps to 0-1 by the code. That was not tried here.
