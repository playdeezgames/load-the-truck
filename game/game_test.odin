#+build !js
package game

import "core:testing"

@(test)
pile_fills_truck_exactly :: proc(t: ^testing.T) {
	g := new_game()
	testing.expect_value(t, boxes_total(&g), TRUCK_CAPACITY)
	testing.expect_value(t, truck_boxes(&g), 0)
	testing.expect(t, walkable(&g, START_X, START_Z))
}

@(test)
title_waits_for_action :: proc(t: ^testing.T) {
	g := new_game()
	press(&g, .Forward)
	testing.expect_value(t, g.pz, START_Z)
	press(&g, .Action)
	testing.expect_value(t, g.phase, Phase.Play)
}

@(test)
walls_and_boxes_block :: proc(t: ^testing.T) {
	g := new_game()
	g.phase = .Play
	g.facing = .South
	press(&g, .Forward) // z 8
	press(&g, .Forward) // the pile at z 9
	testing.expect_value(t, g.pz, 8)
	g.px, g.pz, g.facing = 0, 12, .West
	press(&g, .Forward)
	testing.expect_value(t, g.px, 0)
}

@(test)
pick_and_place :: proc(t: ^testing.T) {
	g := new_game()
	g.phase = .Play
	g.px, g.pz, g.facing = 1, 8, .South
	press(&g, .Action)
	testing.expect(t, g.carrying)
	testing.expect_value(t, int(g.stacks[9][1]), 1)
	press(&g, .Action) // back on the same stack
	testing.expect(t, !g.carrying)
	testing.expect_value(t, int(g.stacks[9][1]), 2)
	press(&g, .Action)
	g.facing = .North
	press(&g, .Action) // onto the empty floor at z 7
	testing.expect_value(t, int(g.stacks[7][1]), 1)
	testing.expect_value(t, boxes_total(&g), TRUCK_CAPACITY)
}

@(test)
full_stack_refuses :: proc(t: ^testing.T) {
	g := new_game()
	g.phase = .Play
	g.px, g.pz, g.facing = 1, 8, .South
	g.carrying = true
	g.stacks[9][1] = MAX_STACK
	press(&g, .Action)
	testing.expect(t, g.carrying)
	testing.expect_value(t, int(g.stacks[9][1]), MAX_STACK)
}

@(test)
doors_need_a_full_truck :: proc(t: ^testing.T) {
	g := new_game()
	g.phase = .Play
	g.px, g.pz, g.facing = 4, 4, .North
	g.stacks[3][4] = 1
	press(&g, .Action) // takes the box rather than closing
	testing.expect(t, g.carrying)
	testing.expect_value(t, g.phase, Phase.Play)
}

// --- A scripted player that loads the whole truck with real commands --------------------------

Point :: struct {
	x, z: int,
}

// Walks to (tx, tz) with Forward and turns, by breadth-first search over free cells.
walk_to :: proc(t: ^testing.T, g: ^Game, tx, tz: int) -> bool {
	prev: [GRID_D][GRID_W]Point
	seen: [GRID_D][GRID_W]bool
	queue: [GRID_W * GRID_D]Point
	head, tail := 0, 0
	queue[tail] = {g.px, g.pz}
	tail += 1
	seen[g.pz][g.px] = true
	for head < tail {
		p := queue[head]
		head += 1
		if p.x == tx && p.z == tz {break}
		for d in Dir {
			n := Point{p.x + DIR_DX[d], p.z + DIR_DZ[d]}
			if walkable(g, n.x, n.z) && !seen[n.z][n.x] {
				seen[n.z][n.x] = true
				prev[n.z][n.x] = p
				queue[tail] = n
				tail += 1
			}
		}
	}
	if !seen[tz][tx] {return false}
	path: [GRID_W * GRID_D]Point
	n := 0
	for p := (Point{tx, tz}); p != (Point{g.px, g.pz}); p = prev[p.z][p.x] {
		path[n] = p
		n += 1
	}
	for i := n - 1; i >= 0; i -= 1 {
		for d in Dir {
			if g.px + DIR_DX[d] == path[i].x && g.pz + DIR_DZ[d] == path[i].z {
				face(g, d)
				break
			}
		}
		press(g, .Forward)
		if g.px != path[i].x || g.pz != path[i].z {return false}
	}
	return true
}

face :: proc(g: ^Game, d: Dir) {
	for g.facing != d {press(g, .Turn_Right)}
}

// Stands next to (x, z) on a reachable free cell and faces it.
approach :: proc(t: ^testing.T, g: ^Game, x, z: int, from: Dir) -> bool {
	sx, sz := x - DIR_DX[from], z - DIR_DZ[from]
	if !walkable(g, sx, sz) && !(g.px == sx && g.pz == sz) {return false}
	if !walk_to(t, g, sx, sz) {return false}
	face(g, from)
	return true
}

fetch_box :: proc(t: ^testing.T, g: ^Game) -> bool {
	for z in TRUCK_Z1 ..< GRID_D {
		for x in 0 ..< GRID_W {
			if g.stacks[z][x] == 0 {continue}
			for d in Dir {
				if approach(t, g, x, z, d) {
					press(g, .Action)
					return g.carrying
				}
			}
		}
	}
	return false
}

@(test)
whole_truck_can_be_loaded_and_closed :: proc(t: ^testing.T) {
	g := new_game()
	press(&g, .Action)
	// Back to front: each cell is filled from the cell south of it.
	for z := TRUCK_Z0; z < TRUCK_Z1; z += 1 {
		for x in TRUCK_X0 ..< TRUCK_X1 {
			for _ in 0 ..< MAX_STACK {
				if !testing.expect(t, fetch_box(t, &g), "no box to fetch") {return}
				if !testing.expect(t, approach(t, &g, x, z, .North), "cannot reach the truck cell") {return}
				press(&g, .Action)
				if !testing.expect(t, !g.carrying, "box not placed") {return}
			}
		}
	}
	testing.expect(t, truck_full(&g))
	testing.expect_value(t, boxes_total(&g), TRUCK_CAPACITY)
	face(&g, .North)
	press(&g, .Action)
	testing.expect_value(t, g.phase, Phase.Closing)
	for _ in 0 ..< 120 {update(&g, 1.0 / 60)}
	testing.expect_value(t, g.phase, Phase.Done)
	testing.expect_value(t, g.trucks, 1)
	press(&g, .Action)
	testing.expect_value(t, g.phase, Phase.Play)
	testing.expect_value(t, truck_boxes(&g), 0)
}
