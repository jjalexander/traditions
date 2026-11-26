# The multiplayer lobby screen (`MP Lobby`)

What the installed GUI data says about the original's lobby, read for the engine's player selection
screen (`src/cultures/lobby.odin`, `src/cultures/viewer_lobby.odin`; CULTURES_UI_FORMAT.md, "Lobby").
Sources: `data/gui/gui.cif` read through `parse_gui` (a scratch dump of the screen's fields, not
kept, and `tools/probes/gui_report.odin "MP Lobby"`), and `gui_rahmen_packed.bmd` sprites written
with `tools/probes/sprite_sheet.odin` and looked at by eye (scratch images, not kept). Cultures.exe
was not run or disassembled for this note.

## The declared screen [D]

`GUI_SCREEN "MP Lobby"` uses the common menu background (`GUI\Graphics\Background.bmp`, so the
animated Viking with the shield is drawn), resolution 800x600, and these controls besides the
common menu ornaments, the Tooltip, MoorH and Game Version fields:

| Control | Kind | Rect (x, y, w, h) | Notes |
|---|---|---|---|
| Screen Title | custom field | 250,0,374,76 | sprite 16 (the plaque), style `Shield_Top` |
| Screen Title Text | field | 250,0,374,76 | text id 60, "Lobby" in the English table |
| Map Pic Back | custom field | 0,0,219,196 | sprite 22, style `MapBox` (the parchment box) |
| Map Pic | field | 18,23,175,130 | the map's preview picture |
| Map Info | field | 10,0,190,180 | the map's name |
| Chat Back | custom field | 190,325,0,0 | sprite 54, 464x124, hotspot -232,-63 |
| Chat Listbox | list box | 195,361,445,80 | font `Papyrus10_NoBackground`, row spacing 25 |
| Chat Input | input | 195,323,450,30 | text id 3251, max length 80 (last argument) [I] |
| Error Text | field | 180,455,500,30 | runtime text |
| Start Game | bitmap button | 670,370,52,52 | action id 146, sprites 27/28 (the crossed swords), tooltip text 3250 |
| BackToMainMenu | bitmap button | 662,481,133,75 | action id 106 (Back), sprites 17/18 (the signpost), style `Arrow`, tooltip text 3252 |

The screen declares **no player rows**: the slot list (type icon, name, tribe, colour, team) is
filled by the executable at runtime and its positions are not in the data [U]. The engine places
its rows itself [A] (docs/TO_MEASURE.md, Interface).

`Chat Back` has an empty rect. Its sprite is centred by its hotspot; centred on (190,325) it would
cross the Viking, while drawn from that point as its top-left corner it frames exactly the chat
input and list (195..645, 323..441). The engine draws it from the corner [I].

## Lobby art in `gui_rahmen_packed.bmd` [D, by eye]

Seen with `Palette_Default_White.pcx` (the `Default` style's records):

| Sprite | Look | Engine use |
|---|---|---|
| 25 / 26 | small round x and check buttons | none |
| 27 / 28 / 29 | crossed swords (two looks) and a large check, round | 27/28 are the Start Game button |
| 49 / 50 | small check / x in a circle | none |
| 51 / 52 / 53 | shield-like discs | none |
| 64 | computer screen and keyboard | a Computer slot's type icon |
| 65 / 66 | a plug, and a pulled plug | none: the engine has no open or closed slots |
| 67 / 68 | Viking helmet (two looks) | 67 is a Human slot's type icon |
| 69 | Viking helmet crossed out | none |
| 70 / 71 | computer, and computer crossed out | none |
| 72 | grey disc | the colour dot, drawn through a `Player Color <name>` palette |

Which of these the original assigns to which slot state was not read [U]. The look (helmet =
human, computer = computer player, plug = open slot, pulled plug = closed slot) is the reading by
eye [I]. No tribe icon was found in this library; the engine writes the tribe's name.

## Player colours [D]

`gui.cif` declares ten palette sets `Player Color Blue`, `Red`, `Yellow`, `Cyan`, `Green`,
`Violet`, `White`, `Orange`, `Brown`, `Black` (each `Palette_Lobby_Color_<name>.pcx`, then a
`_Bright` record and further records). The engine's player colour indices agree with this order
at 0 (blue), 6 (white) and 9 (black) (`CRITTER_COLOUR_PREFERENCE`, person_colors.odin), so the
declaration order is taken as the colour index [I].

## Player names [D]

Bone Valley's script (`data_m\f_010.cif`) gives each player `NameTribe <p> <id>` and
`NameChief <p> <id>` in StartUp (ids 10/11, 20/21, ... 50/51). The ids resolve through the map's
text file `data_m\f_010txt.cif`: `sn <id> "..."` sets an id and each following `s "..."` takes the
next id, so `sn 10` is the tribe ("The Sorensens") and the `s` after it id 11, the chief ("Ejorn
Sorens"). Player 1 is "The Steinthors" led by "Gunnar Steinthor"; the user saw the same names on
the original's diplomacy screen. The lobby names a computer player by NameChief
(docs/research/combat/data.md §10, 0x46acc8).

## Related evidence elsewhere

- `docs/research/combat/data.md` §10: the mission-list header reader keeps a per-slot
  `PureAIPlayer` byte, Tribe, NameTribe and NameChief, and the lobby writes player kind 2
  (computer). [V] there; how the lobby's rows use them is not traced [U].
- `mission_player_colors` (person_colors.odin): lobby games ignore the script's `PlayerColor` in
  the original (byte 0x4bcdb1). The engine's lobby shows and keeps the mission's colours.
