extends RefCounted
## Every menu screen. name: script. Pages opened by main.gd use its state names;
## the rest open with game.command("page:<name>").

const TABLE := {
	"menu": "res://ui/pages/main_menu.gd",
	"pause": "res://ui/pages/pause.gd",
	"events": "res://ui/pages/events.gd",
	"career": "res://ui/pages/career.gd",
	"garage": "res://ui/pages/garage.gd",
	"settings": "res://ui/pages/settings.gd",
	"controls": "res://ui/pages/controls.gd",
	"map": "res://ui/pages/map.gd",
	"result": "res://ui/pages/result.gd",
	"driver": "res://ui/pages/driver.gd",
	"bindings": "res://ui/pages/bindings.gd",
	"customize": "res://ui/pages/customize.gd",
	"dealership": "res://ui/pages/dealership.gd",
	"tuning": "res://ui/pages/tuning.gd",
	"testdrive": "res://ui/pages/test_drive.gd",
	"replay": "res://ui/pages/replay.gd",
	"replays": "res://ui/pages/replays.gd",
	"multiplayer": "res://ui/pages/online.gd",
	"online_host": "res://ui/pages/online_host.gd",
	"lobby": "res://ui/pages/lobby.gd",
	"estate": "res://ui/pages/estate.gd",
	"touch_layout": "res://ui/pages/touch_layout.gd",
}
## Pages by other systems that the main menu offers once they exist: [name, title].
const EXTRAS := [["dealership", "Dealership"], ["multiplayer", "Online"], ["replays", "Replays"]]
