// Browser layer: wireframe 3D drawing, sounds and input routing. Rules and state live in package game.
#+build js
package main

import "base:runtime"
import "core:fmt"
import "core:math"
import "ltt:game"

foreign import canvas "canvas"
@(default_calling_convention = "contextless")
foreign canvas {
	// rgb is 0xRRGGBB; coordinates are logical pixels, y down.
	clear_screen :: proc(rgb: u32) ---
	// A filled polygon of n points (x, y pairs), outlined. fill_alpha 0 leaves it hollow.
	poly :: proc(pts: [^]f32, n: i32, fill: u32, fill_alpha: f32, line: u32, dashed: bool) ---
	line :: proc(x1, y1, x2, y2: f32, rgb: u32) ---
	play_sound :: proc(sound: i32) ---
	// Bitmap text (m5x7). y is the baseline; x is the centre when centered.
	draw_text :: proc(x, y: f32, text: string, rgb: u32, scale: i32, centered: bool) ---
	// True when the page runs on a TV with only a remote (the Fire TV app loads index.html?remote).
	remote_mode :: proc() -> b32 ---
}

W :: 320
H :: 200
HORIZON :: 100
FOV_DEG :: 70
PITCH_DEG :: 14
NEAR :: 0.05
EYE :: 1.5 // eye height; a box is BOX_H tall, so a full stack is just over eye level
BACK :: 0.45 // the camera stands this far behind the centre of the player's cell
BOX_H :: 0.9
BOX_GAP :: 0.06
WALL_H :: 3.0
TRUCK_H :: 2.0
DOOR_W :: 1.5

BG :: 0x050a07
FLOOR_LINE :: 0x1c4a2e
WALL_LINE :: 0x3fa866
TRUCK_LINE :: 0x5ac8fa
TRUCK_FLOOR :: 0x1d4a5e
BOX_LINE :: 0xf2c14e
HILITE :: 0xffffff
TEXT :: 0xd8f5dc
DIM :: 0x6f9a7a

V3 :: [3]f32

Cam :: struct {
	pos:  V3,
	f, r: V3,
}

ctx: runtime.Context
state: game.Game
cam: Cam
focal: f32
pitch_cos, pitch_sin: f32
remote: bool // TV remote only: the hints name its buttons

main :: proc() {
	ctx = context
	remote = bool(remote_mode())
	state = game.new_game()
	focal = (W / 2) / math.tan(f32(FOV_DEG) * math.PI / 360)
	pitch_cos, pitch_sin = math.cos(f32(PITCH_DEG) * math.PI / 180), math.sin(f32(PITCH_DEG) * math.PI / 180)
}

@(export)
press :: proc "c" (cmd: i32) {
	context = ctx
	if cmd < 0 || cmd > i32(max(game.Command)) {return}
	game.press(&state, game.Command(cmd))
}

// Back on a TV remote (the Fire TV wrapper calls it): from a truck or the results card, back to the
// title, returning true; on the title it returns false and the host app exits.
@(export)
back :: proc "c" () -> b32 {
	context = ctx
	if state.phase == .Title {return false}
	state = game.new_game()
	return true
}

// QA: advance the game by secs in 60 Hz frames and draw, for a browser that is not running frames.
@(export)
qa_advance :: proc "c" (secs: f32) {
	context = ctx
	for t: f32 = 0; t < secs; t += 1.0 / 60 {game.update(&state, 1.0 / 60)}
	draw()
}

// QA: everything loaded but the last box, which the player holds at the dock, facing the truck.
@(export)
qa_last_box :: proc "c" () {
	context = ctx
	game.reset_truck(&state)
	state.stacks = {}
	for z in game.TRUCK_Z0 ..< game.TRUCK_Z1 {
		for x in game.TRUCK_X0 ..< game.TRUCK_X1 {state.stacks[z][x] = game.MAX_STACK}
	}
	state.stacks[game.TRUCK_Z1 - 1][4] -= 1
	state.carrying = true
	state.px, state.pz, state.facing = 4, game.TRUCK_Z1, .North
	draw()
}

@(export)
step :: proc(dt: f64, c: runtime.Context) -> bool {
	context = ctx
	game.update(&state, f32(min(dt, 0.1)))
	for s in game.take_sounds(&state) {play_sound(i32(s))}
	draw()
	free_all(context.temp_allocator)
	return true
}

// --- Camera and projection -------------------------------------------------------------------

dir_v :: proc(d: game.Dir) -> V3 {
	return {f32(game.DIR_DX[d]), 0, f32(game.DIR_DZ[d])}
}

make_cam :: proc(g: ^game.Game) -> Cam {
	f := dir_v(g.facing)
	r := dir_v(game.turn(g.facing, 1))
	pos := V3{f32(g.px) + 0.5, EYE, f32(g.pz) + 0.5} - f * BACK
	return {pos, f, r}
}

to_cam :: proc(p: V3) -> V3 {
	d := p - cam.pos
	y, z := d.y, d.x * cam.f.x + d.z * cam.f.z
	// Pitched down a little, so the floor just ahead is in view.
	return {d.x * cam.r.x + d.z * cam.r.z, y * pitch_cos + z * pitch_sin, z * pitch_cos - y * pitch_sin}
}

project :: proc(c: V3) -> (x, y: f32) {
	return W / 2 + c.x / c.z * focal, HORIZON - c.y / c.z * focal
}

// Clips a camera-space polygon to the near plane and draws it.
draw_cam_poly :: proc(pts: []V3, fill_alpha: f32, line_rgb: u32, dashed := false) {
	clipped: [12]V3
	n := 0
	for i in 0 ..< len(pts) {
		a := pts[i]
		b := pts[(i + 1) % len(pts)]
		a_in, b_in := a.z >= NEAR, b.z >= NEAR
		if a_in {
			clipped[n] = a
			n += 1
		}
		if a_in != b_in {
			t := (NEAR - a.z) / (b.z - a.z)
			clipped[n] = a + (b - a) * t
			n += 1
		}
	}
	if n < 3 {return}
	flat: [24]f32
	for i in 0 ..< n {
		flat[i * 2], flat[i * 2 + 1] = project(clipped[i])
	}
	poly(&flat[0], i32(n), BG, fill_alpha, line_rgb, dashed)
}

draw_world_poly :: proc(pts: []V3, fill_alpha: f32, line_rgb: u32, dashed := false) {
	c: [8]V3
	for p, i in pts {c[i] = to_cam(p)}
	draw_cam_poly(c[:len(pts)], fill_alpha, line_rgb, dashed)
}

draw_world_line :: proc(a, b: V3, rgb: u32) {
	ca, cb := to_cam(a), to_cam(b)
	if ca.z < NEAR && cb.z < NEAR {return}
	if ca.z < NEAR {ca = ca + (cb - ca) * ((NEAR - ca.z) / (cb.z - ca.z))}
	if cb.z < NEAR {cb = cb + (ca - cb) * ((NEAR - cb.z) / (ca.z - cb.z))}
	x1, y1 := project(ca)
	x2, y2 := project(cb)
	line(x1, y1, x2, y2, rgb)
}

BOX_FACES := [6][4]int{{0, 2, 6, 4}, {1, 3, 7, 5}, {0, 1, 5, 4}, {2, 3, 7, 6}, {0, 1, 3, 2}, {4, 5, 7, 6}}

// Draws the faces of a box that face the camera. corners are in camera space; bit 0 of the index is
// the high x, bit 1 the high y, bit 2 the high z.
draw_cam_box :: proc(corners: [8]V3, fill_alpha: f32, line_rgb: u32, dashed: bool) {
	centre: V3
	for c in corners {centre += c}
	centre /= 8
	for face in BOX_FACES {
		q := [4]V3{corners[face[0]], corners[face[1]], corners[face[2]], corners[face[3]]}
		fc := (q[0] + q[1] + q[2] + q[3]) / 4
		n := fc - centre
		if n.x * fc.x + n.y * fc.y + n.z * fc.z >= 0 {continue} // facing away
		draw_cam_poly(q[:], fill_alpha, line_rgb, dashed)
	}
}

draw_world_box :: proc(lo, hi: V3, fill_alpha: f32, line_rgb: u32, dashed := false) {
	corners: [8]V3
	for i in 0 ..< 8 {
		p := V3{lo.x if i & 1 == 0 else hi.x, lo.y if i & 2 == 0 else hi.y, lo.z if i & 4 == 0 else hi.z}
		corners[i] = to_cam(p)
	}
	draw_cam_box(corners, fill_alpha, line_rgb, dashed)
}

box_at :: proc(x, z, level: int) -> (lo, hi: V3) {
	y := f32(level) * BOX_H
	lo = {f32(x) + BOX_GAP, y, f32(z) + BOX_GAP}
	hi = {f32(x + 1) - BOX_GAP, y + BOX_H - BOX_GAP / 2, f32(z + 1) - BOX_GAP}
	return
}

// --- The scene -------------------------------------------------------------------------------

Cell :: struct {
	x, z: int,
	dist: f32,
}

draw_floor :: proc() {
	for x in 0 ..= game.GRID_W {
		draw_world_line({f32(x), 0, f32(game.TRUCK_Z1)}, {f32(x), 0, f32(game.GRID_D)}, FLOOR_LINE)
	}
	for z in game.TRUCK_Z1 + 1 ..= game.GRID_D {
		draw_world_line({0, 0, f32(z)}, {f32(game.GRID_W), 0, f32(z)}, FLOOR_LINE)
	}
	for x in game.TRUCK_X0 ..= game.TRUCK_X1 {
		draw_world_line({f32(x), 0, f32(game.TRUCK_Z0)}, {f32(x), 0, f32(game.TRUCK_Z1)}, TRUCK_FLOOR)
	}
	for z in game.TRUCK_Z0 ..= game.TRUCK_Z1 {
		draw_world_line({f32(game.TRUCK_X0), 0, f32(z)}, {f32(game.TRUCK_X1), 0, f32(z)}, TRUCK_FLOOR)
	}
}

// A wall on side d of cell (x, z), from y0 to y1, seen from inside the cell.
draw_wall :: proc(x, z: int, d: game.Dir, y0, y1: f32, rgb: u32) {
	fx, fz := f32(x), f32(z)
	a, b: [2]f32
	switch d {
	case .North:
		a, b = {fx, fz}, {fx + 1, fz}
	case .South:
		a, b = {fx, fz + 1}, {fx + 1, fz + 1}
	case .West:
		a, b = {fx, fz}, {fx, fz + 1}
	case .East:
		a, b = {fx + 1, fz}, {fx + 1, fz + 1}
	}
	q := [4]V3{{a[0], y0, a[1]}, {b[0], y0, b[1]}, {b[0], y1, b[1]}, {a[0], y1, a[1]}}
	draw_world_poly(q[:], 1, rgb)
}

// A rear door, from fraction t0 to t1 of its width out from the hinge. left is the west door.
draw_door :: proc(left: bool, t0, t1: f32) {
	phi := math.PI * (1 - state.door)
	dx := math.cos(phi) * (1 if left else -1)
	dz := math.sin(phi)
	hx := f32(game.TRUCK_X0) if left else f32(game.TRUCK_X1)
	hz := f32(game.TRUCK_Z1) + (0.03 if state.door == 0 else 0)
	a := V3{hx + dx * DOOR_W * t0, 0, hz + dz * DOOR_W * t0}
	b := V3{hx + dx * DOOR_W * t1, 0, hz + dz * DOOR_W * t1}
	q := [4]V3{a, b, {b.x, TRUCK_H, b.z}, {a.x, TRUCK_H, a.z}}
	draw_world_poly(q[:], 1, TRUCK_LINE)
	if t1 == 1 { 	// a handle near the free edge
		hy: f32 = TRUCK_H * 0.5
		h0 := a + (b - a) * ((0.9 - t0) / (t1 - t0))
		draw_world_line({h0.x, hy - 0.25, h0.z}, {h0.x, hy + 0.25, h0.z}, TRUCK_LINE)
	}
}

doors_swinging :: proc() -> bool {return state.phase == .Closing || state.phase == .Done}

// dock_pass: draw only the dock wall (the north side of the first warehouse row, including the strip
// above the truck's opening); otherwise everything else. draw_scene gives the dock wall and the open
// doors their own pass, so that no wall seam is drawn over a door.
draw_cell :: proc(x, z: int, dock_pass: bool) {
	g := &state
	k := game.kind(x, z)
	h: f32 = TRUCK_H if k == .Truck else WALL_H
	rgb: u32 = TRUCK_LINE if k == .Truck else WALL_LINE
	for d in game.Dir {
		dock := k == .Floor && d == .North && z == game.TRUCK_Z1
		if dock != dock_pass {continue}
		nk := game.kind(x + game.DIR_DX[d], z + game.DIR_DZ[d])
		if nk == .Void {
			draw_wall(x, z, d, 0, h, rgb)
		} else if k == .Floor && nk == .Truck {
			draw_wall(x, z, d, TRUCK_H, WALL_H, WALL_LINE) // above the truck's rear opening
		}
	}
	if dock_pass {return}
	if k == .Truck {
		fx, fz := f32(x), f32(z)
		roof := [4]V3{{fx, TRUCK_H, fz}, {fx + 1, TRUCK_H, fz}, {fx + 1, TRUCK_H, fz + 1}, {fx, TRUCK_H, fz + 1}}
		draw_world_poly(roof[:], 1, TRUCK_LINE)
	}
	fx, fz := game.faced(g)
	is_faced := g.phase == .Play && fx == x && fz == z && !(k == .Truck && game.truck_full(g))
	n := int(g.stacks[z][x])
	for level in 0 ..< n {
		lo, hi := box_at(x, z, level)
		top := level == n - 1
		draw_world_box(lo, hi, 1, HILITE if is_faced && top && !g.carrying else BOX_LINE)
	}
	if is_faced && g.carrying && n < game.MAX_STACK {
		lo, hi := box_at(x, z, n)
		draw_world_box(lo, hi, 0, BOX_LINE, true)
	}
}

draw_scene :: proc() {
	cam = make_cam(&state)
	draw_floor()
	cells: [game.GRID_W * game.GRID_D]Cell
	count := 0
	for z in 0 ..< game.GRID_D {
		for x in 0 ..< game.GRID_W {
			if game.kind(x, z) == .Void {continue}
			dx := f32(x) + 0.5 - cam.pos.x
			dz := f32(z) + 0.5 - cam.pos.z
			cells[count] = {x, z, dx * dx + dz * dz}
			count += 1
		}
	}
	// Far to near (insertion sort; about a hundred cells).
	for i in 1 ..< count {
		c := cells[i]
		j := i - 1
		for j >= 0 && cells[j].dist < c.dist {
			cells[j + 1] = cells[j]
			j -= 1
		}
		cells[j + 1] = c
	}
	// Open doors lie flat against the dock wall, which spans several cells, so cell order alone would
	// let a nearer cell's wall seam cross a door (the user saw it on Roku and Fire TV, December 2026).
	// From the warehouse side: the truck, then the dock wall, then the doors, then the warehouse. From
	// inside the truck the doors are behind the dock wall, so they go first and the wall goes with
	// its cells. (The same order as the Roku port.)
	open_doors := !doors_swinging()
	if cam.pos.z >= f32(game.TRUCK_Z1) {
		for c in cells[:count] {if c.z < game.TRUCK_Z1 {draw_cell(c.x, c.z, false)}}
		for x in 0 ..< game.GRID_W {
			if game.kind(x, game.TRUCK_Z1) == .Floor {draw_cell(x, game.TRUCK_Z1, true)}
		}
		if open_doors {
			draw_door(true, 0, 1)
			draw_door(false, 0, 1)
		}
		for c in cells[:count] {if c.z >= game.TRUCK_Z1 {draw_cell(c.x, c.z, false)}}
	} else {
		if open_doors {
			draw_door(true, 0, 1)
			draw_door(false, 0, 1)
		}
		for c in cells[:count] {
			draw_cell(c.x, c.z, true)
			draw_cell(c.x, c.z, false)
		}
	}
	if doors_swinging() {
		draw_door(true, 0, 1)
		draw_door(false, 0, 1)
	}
}

// The box in the player's arms, low in the view.
draw_held_box :: proc() {
	lo := V3{-0.3, -0.62, 0.9}
	hi := V3{0.3, -0.3, 1.4}
	corners: [8]V3
	for i in 0 ..< 8 {
		corners[i] = {lo.x if i & 1 == 0 else hi.x, lo.y if i & 2 == 0 else hi.y, lo.z if i & 4 == 0 else hi.z}
	}
	draw_cam_box(corners, 0, BOX_LINE, false) // hollow, so it hides nothing
}

// --- HUD -------------------------------------------------------------------------------------

DIR_NAMES := [game.Dir]string {
	.North = "N",
	.East  = "E",
	.South = "S",
	.West  = "W",
}

text :: proc(x, y: f32, s: string, rgb: u32 = TEXT, scale: i32 = 1, centered := false) {
	draw_text(x, y, s, rgb, scale, centered)
}

clock :: proc(buf: []u8, secs: f32) -> string {
	s := int(secs)
	return fmt.bprintf(buf, "%d:%02d", s / 60, s % 60)
}

draw_hud :: proc() {
	g := &state
	buf: [64]u8
	tbuf: [16]u8
	switch g.phase {
	case .Title:
		fill_band(52, 96)
		text(W / 2, 74, "LOAD THE TRUCK", HILITE, 2, true)
		text(W / 2, 92, "Put every box in the truck. Fill it. Close the doors.", TEXT, 1, true)
		if remote {
			text(W / 2, 105, "Up/Down: walk   Left/Right: turn", DIM, 1, true)
			text(W / 2, 115, "Rewind/Fast-forward: sidestep   Back: quit", DIM, 1, true)
			text(W / 2, 125, "Select: pick up / put down / close the doors", DIM, 1, true)
			text(W / 2, 141, "Press Select to start", HILITE, 1, true)
		} else {
			text(W / 2, 106, "W/S or Up/Down: walk   Q/E or Left/Right: turn", DIM, 1, true)
			text(W / 2, 117, "A/D: sidestep   Space: pick up / put down / close the doors", DIM, 1, true)
			text(W / 2, 136, "Press Space to start", HILITE, 1, true)
		}
		return
	case .Play, .Closing:
		text(4, 10, fmt.bprintf(buf[:], "TRUCK %d/%d", game.truck_boxes(g), game.TRUCK_CAPACITY))
		text(W / 2, 10, fmt.bprintf(buf[:], "FACING %s", DIR_NAMES[g.facing]), TEXT, 1, true)
		text(W - 32, 10, clock(tbuf[:], g.time))
		if g.carrying {draw_held_box()}
		if g.message != "" {text(W / 2, H - 8, g.message, HILITE, 1, true)}
	case .Done:
		if g.done_t < 1.2 {return} // a moment to look at the shut doors
		fill_band(60, 84)
		text(W / 2, 82, "TRUCK LOADED", HILITE, 2, true)
		text(W / 2, 100, fmt.bprintf(buf[:], "Time %s   Boxes moved %d   Steps %d", clock(tbuf[:], g.time), g.moves, g.steps), TEXT, 1, true)
		text(W / 2, 112, fmt.bprintf(buf[:], "Trucks loaded: %d", g.trucks), DIM, 1, true)
		text(W / 2, 130, "Press Select for the next truck" if remote else "Press Space for the next truck", HILITE, 1, true)
	}
}

fill_band :: proc(y, h: f32) {
	pts := [8]f32{0, y, W, y, W, y + h, 0, y + h}
	poly(&pts[0], 4, BG, 0.85, BG, false)
}

draw :: proc() {
	clear_screen(BG)
	draw_scene()
	draw_hud()
}
