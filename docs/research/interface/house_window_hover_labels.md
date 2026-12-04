# House window: the people box's hover labels

The hover text of a figure in a house window's people box (people control 0x4483e9, label routine
0x448686). Engine: `house_person_label` and `house_home_number`, src/cultures/viewer_house_gui.odin.

## Sources

- [V] The label's build, read when the house window was first built (commit f4caa4b, recorded only
  in the code's comments until now): the name; for a man ", ", his trade and two spaces (0x4b2bd0,
  0x4b1e6c); then " (" and ")" (0x4b1268, 0x4b126c) around the roles, each after a space
  (0x4b0a68); "Visitor" inside the brackets when he has no role. The roles come from the place
  flags (0x448738-0x44893d): Worker 0x08, Constructor 0x10, Trainee 0x20, Carrier 0x40. A
  resident's part is " %s %d" with text 393.
- [O] The text rows of `data_v/gg_text/ongame_misc_eng.sal`, printed through the engine's own
  reader (`ingame_text`, library Misc): 389 "Worker", 390 "Constructor", 391 "Trainee",
  392 "Carrier", 393 "lives in home number", 394 "Visitor".
- [O] The user checked the labels in the original game against the engine's captures (a dwelling's
  husband, wife and single man, and a site's builder): the original writes them the same way, a
  resident's as "( lives in home number N)" and a builder's role as "Constructor".
- [O] The user also confirmed the home numbers match the original's: N counts the dwelling's
  homes in the people box's order, one per family (a woman with her husband and linked child) and
  one per resident living alone, as 0x418931 counts the families that fill a dwelling's places
  (two families and a single man: 1, 2, 3).
- [O] The user: a married resident's label has the married sign between the home number and the
  closing bracket, after a space ("... lives in home number 1 <rings>)"); only residents get it,
  not a married visitor or worker who lives elsewhere. The engine draws it with the font's
  rings glyph, '$' (slot 0x04; settler_window_completeness_review.md, "Fonts"), the sign the
  manual's status icons call rings = married (gui_art_inventory.md).

## What the engine shows

- A man: "Name, Trade  (" roles ")"; a woman or child: "Name (" roles ")".
- Roles: his place's role when he holds a place in the house whose window it is; then, when he
  lives there, " lives in home number N", and " $" (the rings) when he is married; "(Visitor)"
  when he has neither.
- A building site's builder (role 0x10): "( Constructor)".

- [O] The user: nobody works in the house he lives in (no house is both a home and a workplace),
  so a label never carries a place role and the home part together. The engine would join them
  ("( Worker lives in home number 1)"), but the case does not arise.
- [O] The user confirmed the whole label, e.g. "Thorarin, <crown> Iron ore miner ( lives in home
  number 1 <rings>)", matches the original. Nothing about these labels is open.
