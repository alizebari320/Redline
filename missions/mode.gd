extends Node3D
## Contract for a game mode. The game owns the countdown and calls step() only
## while driving. events.gd provides the four original modes through the same members.

const Registry = preload("res://missions/registry.gd")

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
## Settings of this start: the registry entry, then whatever the career asked for.
var options := {}
## 3 gold, 2 silver, 1 bronze, 0 none.
var medal := 0
## The figure that personal records compare, or negative when there is none.
var score := -1.0
## Medal targets, best first, in the unit named by the registry ("time", "score", "speed").
var medals: Array = []
## A line for the subtitles: {"who": name, "text": words}. The career module collects it.
var chatter := {}


func setup(owner) -> void:
	game = owner


## Registry entry plus whatever a career event or daily challenge asked for.
func _take_options(id: String) -> void:
	options = Registry.TABLE.get(id, {}).duplicate(true)
	var career = game.module("career")
	if career:
		options.merge(career.options_for(id), true)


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
	options = {}
	medal = 0
	score = -1.0
	medals = []
	chatter = {}


func finish(success: bool, text: String, payout: int = 0) -> void:
	finished = true
	won = success
	reward = payout if success else 0
	result_text = text
	info = text
	target = Vector2.INF
	route = PackedVector2Array()


## Best medal whose target this value reaches. Times count down, everything else up.
func rate(value: float) -> int:
	var lower: bool = options.get("unit", "time") == "time"
	for i in medals.size():
		if value <= medals[i] + 0.0005 if lower else value >= medals[i] - 0.0005:
			return 3 - i
	return 0


## End a mode that is judged by a figure. Bronze is enough to win; better medals pay more.
func judge(value: float, text: String) -> void:
	score = value
	medal = rate(value)
	finish(medal > 0, text, prize(medal))


func prize(result: int) -> int:
	return roundi(options.get("payout", 0) * [0.0, 1.0, 1.2, 1.5][clampi(result, 0, 3)] / 10.0) * 10
