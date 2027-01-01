extends RefCounted
## What kind of device this is. Desktop and Android share all game code; ask here
## instead of asking the engine, so tests and "--touch" can pretend to be a phone.

## Tests set these. -1 asks the device; 0 and 1 answer for it.
static var forced := -1
static var _device := -1 # asked once; this is read every frame
## Tests set margins here (left, top, right, bottom in screen pixels).
static var forced_insets := Vector4(-1, -1, -1, -1)


## A phone or tablet, or a desktop started with "-- --touch" to try the phone version.
static func mobile() -> bool:
	if forced >= 0:
		return forced == 1
	if _device < 0:
		_device = int(OS.has_feature("mobile") or "--touch" in OS.get_cmdline_user_args())
	return _device == 1


## Screen pixels hidden by camera cutouts and rounded corners: left, top, right, bottom.
static func insets() -> Vector4:
	if forced_insets.x >= 0.0:
		return forced_insets
	if not OS.has_feature("mobile"):
		return Vector4.ZERO
	var safe := DisplayServer.get_display_safe_area()
	var screen := DisplayServer.window_get_size()
	if safe.size.x <= 0 or safe.size.y <= 0:
		return Vector4.ZERO
	return Vector4(maxi(0, safe.position.x), maxi(0, safe.position.y), maxi(0, screen.x - safe.end.x), maxi(0, screen.y - safe.end.y))


## The usable part of a full-screen control, in its own coordinates.
static func safe_rect(extent: Vector2) -> Rect2:
	var edge := insets()
	var screen := Vector2(DisplayServer.window_get_size())
	if forced_insets.x >= 0.0 or screen.x <= 0.0 or screen.y <= 0.0:
		screen = extent
	var scale := extent / screen
	return Rect2(edge.x * scale.x, edge.y * scale.y, extent.x - (edge.x + edge.z) * scale.x, extent.y - (edge.y + edge.w) * scale.y)


## Copy a photo to where the phone's gallery looks. Needs no permission from Android 11 on;
## where it is refused, the photo still exists in the game's own folder.
static func share_photo(path: String) -> bool:
	if not OS.has_feature("android"):
		return false
	var folder := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES).path_join("Alpha Go")
	DirAccess.make_dir_recursive_absolute(folder)
	return DirAccess.copy_absolute(path, folder.path_join(path.get_file())) == OK
