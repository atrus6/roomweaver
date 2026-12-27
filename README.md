# Roomweaver

A data-only procedural level generator for Godot 4.7: a **3D graph of rooms
joined by walkable pathways**, in the spirit of classic roguelike room-and-corridor
maps. It produces plain data (`RWLevel`); turning that into meshes and gameplay is
up to your game. MIT licensed.

![Screenshot](media/screenshot_demo.png)

## Quick start

```gdscript
var profile := RWGenerationProfile.new()      # or load a .tres
var templates : Array[RWRoomTemplate] = [...]  # your room kinds
var gen := RWGenerator.new()
var level := gen.generate(profile, templates, 1234)
if level == null:
    push_error(str(gen.last_report))
for room in level.rooms:      # RWRoom: position, yaw, size, role, doors...
    pass
for pw in level.pathways:     # RWPathway: points + segment_kinds (FLAT/RAMP/STAIRS/LANDING)
    pass
```

Same inputs + seed always give the same level. `level.to_json()` /
`RWLevel.from_json()` for saving and sharing.

## What you supply

- **`RWRoomTemplate`**: id, shape, size range, door sockets (x/z normalised to
  the footprint, y in metres, outward normal), allowed roles, weight, depth
  limits, max copies, yaw step.
- **`RWGenerationProfile`**: room count, critical path length, placement
  volume and spacing, height noise, loop chance, role rules
  (`RWRoleRule`: role, count, placement CRITICAL_PATH/BRANCH/DEAD_END/ANY,
  progress range, priority), pathway limits (width, max length, ramp/stair
  slopes, landings, clearance, door stubs), retry budget.

## Pipeline (`RWGenerator.stages`, each swappable)

1. `RWStagePlaceRooms`: dart-throw centres in the volume; heights from noise.
2. `RWStageCandidateEdges`: Gabriel graph minus too-long/blocked links.
3. `RWStageSpanningTree`: MST + random extra edges for loops.
4. `RWStageStartGoal`: graph diameter → start/goal and critical path.
5. `RWStageAssignRoles`: start/goal, rules by priority, default role, difficulty.
6. `RWStagePickTemplates`: weighted, filtered by role/depth/sockets/space.
7. `RWStageAssignDoors`: rotate rooms so sockets face neighbours; create doors.
8. `RWStageRoutePathways`: stubs + straight/bent/switchback bodies, slope
   classification, landings, clearance against rooms and pathways.
9. `RWStageFinalize`: recompute critical path, validate, bounds.

A failing stage rejects the attempt; the generator retries with the next
sub-seed (`profile.max_attempts`). Each stage draws from its own RNG stream
derived from (seed, stage, attempt), so changing one stage doesn't reshuffle
the others.

## Modular pathways

Set `profile.modular = true` to build every pathway from fixed modules on a
lattice, so a game can draw them with authored pieces that never stretch
(`RWStageRouteModular` replaces `RWStageRoutePathways`):

- Rooms snap to a `module_length` lattice in 90° rotations, footprints to
  multiples of two modules, and floors to `room_height_step`; doors must face
  the lattice axes (use four face-centre sockets).
- Modules: `run` (constant slope class, signed up/down), `transition` (one
  slope class to another), `diag` (flat diagonal step) and `turn` (flat, 45°
  or 90°). Class k rises `slope_units[k]` rise units per axis module.
- Each pathway's floor plan is an A* search over (cell, heading) avoiding
  rooms and other pathways; a dynamic programme then picks every module's
  slope so the climb is exact; detours through offset waypoints are tried if
  needed.
- `RWPathway.points` stays a walkable centreline (module ends plus transition
  midpoints and turn corners); the per-module arrays `module_kinds`,
  `module_point`, `module_class_in/out` and `module_turn` say which piece goes
  where.

## Tools

- **`RWPreview3D`** (`@tool` node): draws a level in the editor. Rooms by role
  colour, doors as arrows, pathways by segment kind, gold critical path.
  Buttons: Generate, Re-roll seed, Export JSON.
- **`RWStageFinalize.validate(level, profile, report)`**: validate any level.

## Demo

Open the project and press Play to generate levels from the example room templates in `demo/example_config.gd`. Drag to orbit.

## Tests

```bash
godot4 --headless --path . --script res://tests/roomweaver_tests.gd -- seeds=200
```

## License

MIT, see [LICENSE](LICENSE). Made by Bearsif Industries.
