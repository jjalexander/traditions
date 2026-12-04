# The road tool: what the original shows, and what the engine does (Dec 2026)

The user asked for the human's road tool. The engine's road orders, paving and drawing are in
research/production/construction.md §9 and roads_drawing.md.

## The original

- **Manual p.33, 14.2.2.1 "Build a road"** [M]:
  - Build road is a row of the Build House menu.
  - After choosing it, the player clicks a starting point and then a finishing point "within the
    lit area".
  - Blue marker stones then lie along the road's path.
  - The number of markers is limited. When there are too many, the player waits until part of the
    road is built.
  - A note: clicking a marker opens a window with a "Remove marker" button, which takes that order
    back.
  - 14.2.2.2 Dig for water works the same way (not modelled).
- **Hotkey**: S is "build road" (manual p.52, research/interface/manual_settler_interface.md §6) [M].
- **Marker art** (`data_v/ve_graphics/landscape/landscapedefs.cif`, read with the engine's parser) [D]:
  - every element is Mode 91, one frame each;
  - `build_house_player01`, `build_road_player01`, `build_fence_player01` and
    `build_water_player01` are FirstBob 0-3 with remap `sign_Player01`;
  - `build_road_grey`, `build_fence_grey` and `build_water_grey` are FirstBob 1-3 with remap `grau`.
  - Only player 01's elements exist, so each player's colour presumably comes from swapping the
    remap at draw time, as for the house signs [I]. Mode 91 draws take the 8-bit remap
    (research/rendering/sign_colours.md) [V].
  - Where the grey elements are used was not traced [U]. A preview, or other players' markers,
    are both possible.
- **Order list and limit**: 100 road orders per player (construction.md §9.1, 0x42fc1f) [V].
- The marker drawing, the marker window's layout and the menu's row order were not read [U].

## The engine (`viewer_road_tool.odin`)

- The build window's last row, "Build road", or the R key starts the tool [A]. In the engine,
  S scrolls the camera, as do W, A and D.
- Click the start, then the end. The tool sends `Command_Plan_Road` (command 47). Escape or a
  right click gives up. There is no lit-area test, because the engine has no fog.
- Once the start is set, grey markers (`build_road_grey`) show the cells the order would mark
  under the pointer. They come from the command's own rule (`economy_road_line`): the walking
  path, cells free for a road order, at most his orders left under 100 [I: the grey elements' use].
  The line under the pointer counts them.
- Every road order shows `build_road_player01` in its player's faction colour. The colour is drawn
  through the sign table's palette words, as for the house signs. That is the engine's
  one-colour-per-faction choice (sign_colours.md), not the original's 8-bit remap. Only the local
  player's markers are shown; a spectator sees every player's. The markers are drawn over the
  map, not sorted with the creatures [A].
- Clicking one of his markers selects it. A window at the bottom right, in the waiting site's
  frame, offers Remove marker (`Command_Cancel_Road`, command 48) [A: the button reuses Burn
  house's sprite 144].

Nothing here has been seen in a running game yet.
