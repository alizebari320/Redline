extends RefCounted
## Car paint finishes for the garage. A car built by cars.gd exposes its paint as
## car.finish, a ShaderMaterial of rendering/car.gdshader:
##
##   Paint.apply(car.finish, Color("ef382e"), Paint.PEARL, Color("4f8cff"))
##   car.finish.set_shader_parameter("dirt", 0.4)   # 0 clean .. 1 rally stage
##
## Store the index, never the name. Append new finishes at the end.

const GLOSS := 0 ## Solid colour under clear coat
const METALLIC := 1 ## Aluminium flake under clear coat, the factory finish
const PEARL := 2 ## Turns towards a second colour at grazing angles
const SATIN := 3
const MATTE := 4
const CHROME := 5 ## Tinted mirror
const CARBON := 6 ## Lacquered twill weave tinted by the colour
const NAMES := ["Gloss", "Metallic", "Pearl", "Satin", "Matte", "Chrome", "Carbon"]


static func apply(material: ShaderMaterial, colour: Color, finish: int = METALLIC, pearl := Color("598cff")) -> void:
	material.set_shader_parameter("paint", colour)
	material.set_shader_parameter("finish", clampi(finish, 0, NAMES.size() - 1))
	material.set_shader_parameter("pearl", pearl)
