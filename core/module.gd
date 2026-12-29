extends Node3D
## Base class for a self-contained game system. List the script in core/modules.gd
## and main.gd creates it once, after the world, and calls the hooks below.
## Reach other systems through "game" (roads, player, traffic, climate, camera,
## effects, profile, hud ...) and other modules through game.module("file_name").

var game


## Called once, after every module exists. The player and world are ready.
func setup(owner) -> void:
	game = owner

## A mode is starting, or free drive resumes. Clear everything transient.
func reset_drive() -> void: pass

## Fixed 60 Hz simulation step, only while driving (never paused or in countdown).
func drive_step(_dt: float) -> void: pass

## Every rendered frame in every state. For visuals only.
func frame(_dt: float) -> void: pass

## New game.game_state: menu, garage, drive, countdown, pause, photo, result ...
func state_changed(_state: String) -> void: pass

func settings_changed(_settings: Dictionary) -> void: pass

## Add or replace entries in the dictionary the HUD draws from.
func hud(_state: Dictionary) -> void: pass

## A driving action from core/input_actions.gd. Return true if it was used.
func action(_name: String) -> bool: return false

## Write anything persistent into game.profile (see profile.record).
func before_save() -> void: pass
