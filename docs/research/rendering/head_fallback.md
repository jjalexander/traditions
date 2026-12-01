# Heads without frames: the other tribes in Viking work, and the engine's fallback

Date: 2026-12-01. Trigger: the user saw a "shirtless headless Inuit farmer" and "many shirtless
Inuits" in a game whose factions match f_005 (Vikings, two Native American tribes, Maya, Inuit).

## Findings

### The Inuit head is a parka [D]

Sprite sizes in the installed BMDs, bob 48 (`BaseCharacter_Walk_E` frame 0) and bob 0
(`BaseCharacter_Walk_SW` frame 0), width x height with the hotspot:

| Layer | bob 48 | bob 0 |
|---|---|---|
| body (`Base_Charakter_packed`) | 29x30 (-14,-23) | 24x34 (-12,-23) |
| head 00 (Viking man) | 18x21 (-5,-31) | 20x20 (-11,-28) |
| head 09 (Inuit man) | 23x30 (-13,-34) | 25x32 (-14,-34) |
| head 10 (Inuit woman) | 18x33 (-13,-37) | 23x32 (-9,-37) |
| head 11 (Native American man) | 20x26 (-7,-31) | 13x28 (-8,-34) |
| head 13 (Maya man) | 18x26 (-6,-39) | 17x30 (-10,-41) |

Heads 09 and 10 reach from above the head to the waist: the hood and fur coat are the overlay, and
the body under them is the Viking body in the person's colours. Without the overlay an Inuit shows a
headless Viking torso. That is the "shirtless headless" look: one cause, not two.

### The other tribes' heads lack the Viking work and carry frames [D]

Probe (scratch, not kept): for every human, non-baby creature type, every animation its walk style
and its `Animation`/`AnimationX`/`WalkType` slots name, every frame whose body sprite exists was
checked for a record in each head of each tribe's range (`bmd_bob`, the original's lookup rule).

- **Inuit head 09** lacks frames in most Viking civilian jobs. For example, the farmer's harvest
  (22 of 22 frames per direction), throw-out (26) and scythe walk (12), and the carrier's walks
  carrying wood, grain, flour, water, wool, ore, nuggets, tools, clothes, box, pots, iron, weapons,
  armour, boots, bottles and gold (12 of 12 each). It also lacks frames for the builder, the miners,
  the smiths, the miller, the baker, the weaver and others.
- **Inuit head 10** (women) lacks the pots and box walks (`Woman_00_Walk_Pots_*`, `_Box_*`).
- **Native American heads 11 and 12** lack the farmer (24 animations), the berry collector (12),
  one carrier walk (6), the weaponsmith (7) and single animations of several crafts.
- **Maya heads 13 and 14** lack one or two animations of a dozen crafts.
- **Children's heads 15 and 16** have no gaps.
- **Viking heads 00-04** lack 1-2 animations of the baker (heads 00, 01, 03, 04) and of the potter
  (03, 04).

The original's renderer skips a head with no record silently (0x484760; `spec_heads.md` 1.3), and in
the original the Maya, Inuit and Native Americans have no tree and do not take these jobs
(`docs/JOB_SYSTEM.md`). So the gaps of heads 09-17 appear only because this engine gives those tribes
the Viking tree. The Viking gaps are the original's own and show there too [I].

### Where a borrowed walk frame fits [D]

A carry or tool walk has as many frames as the plain walk in the same direction. A Viking reference
head (which has both) shows whether the head sits in the same place in both:

| Plain walk vs | Reference | Hotspot difference per frame |
|---|---|---|
| `BaseCharacter_Walk_Wood_SW` | head 00 | 0-2 px |
| `BaseCharacter_Walk_Grain_E` | head 00 | 0 |
| `BaseCharacter_Walk_toolsa_NE` | head 00 | 0 |
| `BaseCharacter_Walk_Scythe_E` | head 00 | 0-2 px |
| `Woman_00_Walk_Pots_SW` | head 06 | 9-11 px (the pots ride on the head) |
| `Woman_00_Walk_Box_E` | head 06 | 10-13 px |

Renders (scratch, not kept) agree: the Inuit parka from the plain walk sits right on the men's carry
and scythe walks and floats above the women's pots walk and the bent harvest pose.

## Engine design: the fallback (`head_source`, `src/cultures/person_overlays.odin`)

Draw-only. It changes no head or cap byte, no random draw and no animation. Autoplay is unaffected:
the f_005 seed-1 90-minute hash is the same before and after.

1. A head with a frame for the bob draws it, as in the original.
2. For heads 09-17 only: on a carry or tool walk (a walk style's animation whose base type's plain walk
   in the same direction has the same body library and frame count, `creature_walk_donor`), the
   person's own head is drawn at the plain walk's matching frame. This applies when the first
   substitute that has both frames moves at most `HEAD_DONOR_SHIFT` (2) pixels between them. Inuit
   carriers keep their parka.
3. Otherwise the first head in `head_substitutes` with a frame there is drawn. The heads were chosen by
   look, through each tribe's colour table:
   - Inuit man: Viking 04 (a brown hood), then 03-00.
   - Inuit woman: 06, then 17.
   - Native American man: 11, 12, then the Maya 13, 14 (black hair and a headband), then the Viking
     heads.
   - Maya man: 13, 14, then the Viking heads.
   - Inuit children: the Viking children's heads.
4. Viking heads have no substitutes and keep the original's gaps.

Coverage after the fallback [D, probe through `creature_overlay_source`]: every (tribe, type, head,
animation) that can occur was checked. That excludes `escimo *` and `indian *` types under another
tribe, and jobs 79-87 for the Inuit and Native Americans (`tribe_creation_job`). Result: 0 frames
without a head. 357,031 frames show the person's own head, 9,576 a borrowed walk frame and 53,676 a
substitute.

The same resolver feeds the drawn sprite, the click test (`creature_cached_layer`, the house window's
figures) and the texture probe's comparison, so what is clicked is what is drawn.

## Open

- Whether the original draws an Inuit `druid_master` headless in the 8 animations head 09 lacks
  (`spec_heads.md` section 3) stays [U]. The engine now substitutes there.
- The substitute look is the engine's choice, and the user may veto it.
