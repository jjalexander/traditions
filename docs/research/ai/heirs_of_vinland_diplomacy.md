# Heirs of Vinland: starting diplomacy

Heirs of Vinland is `data_m/f_005.map`. Its mission script sets every pair's attitude with 20
`SetDiplomacy <from> <to> <value>` lines [D: the mission's StartUp, as the autoplay harness prints
them, `AUTOPLAY script SetDiplomacy ...`, e.g. test-tmp/verify40/f_005_1.txt]. The values hold from
minute 0 and replace the engine's defaults (100 toward oneself, 50 between players).

## Players

| Slot | Tribe |
|---|---|
| 0 | Vikings |
| 1 | Native Americans |
| 2 | Native Americans |
| 3 | Mayans |
| 4 | Eskimos (Inuit) |

## Attitudes (row toward column)

| From \ to | 0 Vikings | 1 Native Am. | 2 Native Am. | 3 Mayans | 4 Eskimos |
|---|---|---|---|---|---|
| 0 Vikings | 100 | 50 | 30 | 30 | 50 |
| 1 Native Am. | 50 | 100 | 50 | 30 | 50 |
| 2 Native Am. | 30 | 50 | 100 | 50 | 50 |
| 3 Mayans | 30 | 30 | 50 | 100 | 70 |
| 4 Eskimos | 50 | 50 | 50 | 70 | 100 |

Every pair is set the same both ways.

## What it means in the engine

The engine reads an attitude of 30 or below as an enemy and 70 or above as a friend, neutral
between (docs/COMBAT.md, hostility; the friend line is ChangeDiplomacy's [V]):

- **The one alliance:** Mayans (3) and Eskimos (4), friends both ways (70).
- **Enemies from the start:** Vikings and Mayans (0-3), Vikings and the second Native American tribe
  (0-2), and the first Native American tribe and the Mayans (1-3), all at 30 both ways.
- **Neutral (50):** every other pair. The two Native American tribes (1-2) are neutral to each other,
  as are the Eskimos to the Vikings and both Native American tribes.

During the peace treaty nobody is hostile, whatever the attitudes say (`combat_peace`). After it,
a computer player's declared war (`Command_Declare_War`) moves only its own attitude toward the
target to the enemy line, and hits between soldiers lower the victim's attitude toward the
attacker (docs/COMBAT.md), so these values describe the start only [I].
