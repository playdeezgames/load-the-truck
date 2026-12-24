# Load the Truck: design record

## The user's decisions (December 8, 2026)

- "a game about putting boxes into a truck."
- "the point of view is wireframe 3d, where the player can only face four cardinal directions."
- "there is a pile of boxes in the warehouse, and the player has to put all of the boxes into a truck to fill
  it completely."
- "the size of each box is uniform."
- "when the truck is full, you have to close the truck doors."
- Controls (December 8, 2026): "q and e to be the "turning" controls and a and d to be the "strafing"
  controls." W/S (or Up/Down) walk, Q/E (or Left/Right) turn, A/D sidestep.
- Roku remote (December 9, 2026): "the left and right should turn, and the rewind and fast forward buttons do
  the strafing." The Roku port is in `/home/yermom/git/roku-of-splorr/apps/load-the-truck`.

## First playable (December 8, 2026; provisional choices, confirm with the user)

- "Load the Truck" was a working name; the user made it the title on December 24, 2026 ("keep title").
- Grid movement, one cell per press, snap turns (no smooth turning).
- A box fills one cell; stacks go two high, in the warehouse and in the truck. The truck is 3 wide, 4 deep,
  2 high: 24 boxes. The pile is 12 stacks of 2 (exactly 24), the same every truck.
- Boxes block walking, so the truck is loaded back to front or the player shuts themself out of the back.
  Any box can be picked up again, including from the truck, so nothing can get stuck.
- Space (or Enter, gamepad A) picks up the top box of the faced stack or puts the carried box on it. Facing a
  full truck from the dock, the same key closes the doors (they swing shut in 0.9 s).
- After the doors shut: time, boxes moved, steps, trucks loaded; Space brings the next (identical) truck.
- Look: green vector lines on black with hidden lines removed (filled faces, painter's order by cell), the
  truck in cyan, boxes in amber, the faced box in white, a dashed box where the carried box would go, the
  carried box hollow at the bottom of the view. The camera stands behind the cell centre and looks down 14°.
- Touch: tap the left or right quarter to turn, the top middle to walk, the bottom middle for the action.
- No saving, no music; small synthesised sounds (step, bump, pick, drop, a chime when full, the door slam).
