extends Node3D
## Contract for a game mode. The game owns the countdown and calls step() only
## while driving. events.gd provides the four original modes through the same members.

var game
## Id from missions/registry.gd while running, "" when idle.
var mode := ""
var finished := false
var won := false
var reward := 0
var result_text := ""
## One short objective line for the HUD.
var info := ""
var clock := 0.0
## Current objective on the map, or Vector2.INF.
var target := Vector2.INF
var route := PackedVector2Array()
var rivals := PackedVector2Array()
var rank := 1
var total := 1


func setup(owner) -> void:
	game = owner

## Place the player and begin. Must work repeatedly without leaking nodes.
func start(id: String) -> void:
	mode = id

func step(_dt: float, _night: float) -> void: pass

## Put a stuck player back on the course. Return false if no lane is free.
func recover() -> bool: return false

## Extra HUD entries, for example {"lap": 1, "laps": 3}.
func hud(_state: Dictionary) -> void: pass

## Leave no nodes, targets or scores behind.
func cancel() -> void:
	mode = ""
	finished = false
	won = false
	reward = 0
	result_text = ""
	info = ""
	clock = 0.0
	target = Vector2.INF
	route = PackedVector2Array()
	rivals = PackedVector2Array()
	rank = 1
	total = 1


func finish(success: bool, text: String, payout: int = 0) -> void:
	finished = true
	won = success
	reward = payout if success else 0
	result_text = text
	info = text
	target = Vector2.INF
	route = PackedVector2Array()
