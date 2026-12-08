// Rules and state for Load the Truck. No browser imports: tested natively.
package game

// The world is a grid of cells seen from above. x runs east, z runs south. Each cell holds a stack of
// uniform boxes, up to MAX_STACK high. The truck's cargo bay is a block of cells at the north edge of the
// warehouse, open to the warehouse along one side, where its two rear doors are.
GRID_W :: 9
GRID_D :: 13
MAX_STACK :: 2

TRUCK_X0 :: 3 // first truck column
TRUCK_X1 :: 6 // one past the last truck column
TRUCK_Z0 :: 0
TRUCK_Z1 :: 4 // one past the last truck row; also the warehouse's first row (the dock)

TRUCK_CAPACITY :: (TRUCK_X1 - TRUCK_X0) * (TRUCK_Z1 - TRUCK_Z0) * MAX_STACK

START_X :: 4
START_Z :: 7

DOOR_SECONDS :: 0.9

Cell_Kind :: enum u8 {
	Void,
	Floor,
	Truck,
}

Dir :: enum u8 {
	North,
	East,
	South,
	West,
}

DIR_DX := [Dir]int {
	.North = 0,
	.East  = 1,
	.South = 0,
	.West  = -1,
}
DIR_DZ := [Dir]int {
	.North = -1,
	.East  = 0,
	.South = 1,
	.West  = 0,
}

Phase :: enum u8 {
	Title,
	Play,
	Closing, // the doors are swinging shut
	Done, // truck loaded and closed
}

Command :: enum u8 {
	Forward,
	Back,
	Turn_Left,
	Turn_Right,
	Strafe_Left,
	Strafe_Right,
	Action,
}

// Order matches SOUNDS in web/index.html.
Sound :: enum u8 {
	Step,
	Bump,
	Pick,
	Drop,
	Slam,
	Full,
}

Game :: struct {
	stacks:      [GRID_D][GRID_W]u8,
	px, pz:      int,
	facing:      Dir,
	carrying:    bool,
	phase:       Phase,
	door:        f32, // 0 open, 1 closed
	moves:       int, // boxes picked up or put down
	steps:       int,
	time:        f32, // seconds of play on this truck
	trucks:      int, // trucks loaded and closed
	done_t:      f32, // seconds since the doors shut
	message:     string,
	message_t:   f32,
	sounds:      [8]Sound,
	sound_count: int,
}

kind :: proc(x, z: int) -> Cell_Kind {
	if x < 0 || x >= GRID_W || z < 0 || z >= GRID_D {return .Void}
	if z >= TRUCK_Z1 {return .Floor}
	if x >= TRUCK_X0 && x < TRUCK_X1 && z >= TRUCK_Z0 {return .Truck}
	return .Void
}

new_game :: proc() -> Game {
	g: Game
	reset_truck(&g)
	g.phase = .Title
	return g
}

// A fresh warehouse: the pile of boxes, an empty truck with its doors open, the player at the start.
reset_truck :: proc(g: ^Game) {
	g.stacks = {}
	// The pile: two rows of six stacks, two high, which is exactly what the truck holds.
	for z in 9 ..= 10 {
		for x in 1 ..= 6 {
			g.stacks[z][x] = MAX_STACK
		}
	}
	g.px, g.pz = START_X, START_Z
	g.facing = .North
	g.carrying = false
	g.door = 0
	g.moves, g.steps = 0, 0
	g.time = 0
	g.message = ""
	g.phase = .Play
}

boxes_total :: proc(g: ^Game) -> int {
	n := 1 if g.carrying else 0
	for row in g.stacks {
		for s in row {n += int(s)}
	}
	return n
}

truck_boxes :: proc(g: ^Game) -> int {
	n := 0
	for z in TRUCK_Z0 ..< TRUCK_Z1 {
		for x in TRUCK_X0 ..< TRUCK_X1 {n += int(g.stacks[z][x])}
	}
	return n
}

truck_full :: proc(g: ^Game) -> bool {return truck_boxes(g) == TRUCK_CAPACITY}

walkable :: proc(g: ^Game, x, z: int) -> bool {
	k := kind(x, z)
	if k == .Void {return false}
	if k == .Truck && g.door > 0 {return false}
	return g.stacks[z][x] == 0
}

faced :: proc(g: ^Game) -> (x, z: int) {
	return g.px + DIR_DX[g.facing], g.pz + DIR_DZ[g.facing]
}

say :: proc(g: ^Game, text: string) {
	g.message = text
	g.message_t = 2.5
}

play :: proc(g: ^Game, s: Sound) {
	if g.sound_count < len(g.sounds) {
		g.sounds[g.sound_count] = s
		g.sound_count += 1
	}
}

// Moves one cell in direction d if the cell is free; otherwise bumps.
step_toward :: proc(g: ^Game, d: Dir) {
	nx, nz := g.px + DIR_DX[d], g.pz + DIR_DZ[d]
	if walkable(g, nx, nz) {
		g.px, g.pz = nx, nz
		g.steps += 1
		play(g, .Step)
	} else {
		play(g, .Bump)
		if kind(nx, nz) == .Void {say(g, "A wall.")} else {say(g, "Boxes in the way.")}
	}
}

turn :: proc(d: Dir, by: int) -> Dir {
	return Dir((int(d) + by + 4) % 4)
}

press :: proc(g: ^Game, cmd: Command) {
	switch g.phase {
	case .Title:
		if cmd == .Action {g.phase = .Play}
		return
	case .Closing:
		return
	case .Done:
		if cmd == .Action {reset_truck(g)}
		return
	case .Play:
	}
	switch cmd {
	case .Forward:
		step_toward(g, g.facing)
	case .Back:
		step_toward(g, turn(g.facing, 2))
	case .Turn_Left:
		g.facing = turn(g.facing, -1)
	case .Turn_Right:
		g.facing = turn(g.facing, 1)
	case .Strafe_Left:
		step_toward(g, turn(g.facing, -1))
	case .Strafe_Right:
		step_toward(g, turn(g.facing, 1))
	case .Action:
		action(g)
	}
}

// Picks up the top box of the faced stack, puts the carried box on it, or closes a full truck.
action :: proc(g: ^Game) {
	x, z := faced(g)
	k := kind(x, z)
	if k == .Void {
		play(g, .Bump)
		say(g, "A wall.")
		return
	}
	if !g.carrying && k == .Truck && truck_full(g) {
		g.phase = .Closing
		g.message = ""
		return
	}
	if g.carrying {
		if g.stacks[z][x] >= MAX_STACK {
			play(g, .Bump)
			say(g, "That stack is as high as it goes.")
			return
		}
		g.stacks[z][x] += 1
		g.carrying = false
		g.moves += 1
		if truck_full(g) {
			play(g, .Full)
			say(g, "The truck is full. Close the doors.")
		} else {
			play(g, .Drop)
		}
		return
	}
	if g.stacks[z][x] == 0 {
		play(g, .Bump)
		if truck_full(g) {say(g, "Face the truck from the dock to close the doors.")} else {say(g, "Nothing there.")}
		return
	}
	g.stacks[z][x] -= 1
	g.carrying = true
	g.moves += 1
	play(g, .Pick)
}

update :: proc(g: ^Game, dt: f32) {
	if g.message_t > 0 {
		g.message_t -= dt
		if g.message_t <= 0 {g.message = ""}
	}
	switch g.phase {
	case .Title:
	case .Done:
		g.done_t += dt
	case .Play:
		g.time += dt
	case .Closing:
		g.door += dt / DOOR_SECONDS
		if g.door >= 1 {
			g.door = 1
			g.phase = .Done
			g.done_t = 0
			g.trucks += 1
			play(g, .Slam)
		}
	}
}

// Hands queued sounds to the caller and empties the queue.
take_sounds :: proc(g: ^Game) -> []Sound {
	n := g.sound_count
	g.sound_count = 0
	return g.sounds[:n]
}
