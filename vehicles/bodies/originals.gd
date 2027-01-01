extends "res://vehicles/bodies/fleet.gd"
## The first cars of the game and the patrol car, drawn with the same curves as the
## rest of the fleet. They keep their old "model" numbers, which lie below
## Designs.FIRST; Kairo S1 and Solstice R are in imported.gd.

const DATA := {
	1: {"id": "tempest_rs", "badge": "TEMPEST", "plate": "AZ-127", "wheel": 7, "size_step": 2, "tyre": 1,
		"size": [2.07, 0.941, -1.30, 1.289, 0.340], "round": 0.095, "crown": 0.035, "hips": 0.030, "valley": 0.5, "gap": 0.036,
		"top": [[-2.07, 0.66], [-1.95, 0.755], [-1.5, 0.855], [-0.95, 0.925], [0.5, 0.945], [1.6, 0.97], [2.07, 0.95]],
		"side": [[-2.07, 0.68], [-1.8, 0.825], [-1.3, 0.905], [-0.3, 0.885], [0.5, 0.905], [1.29, 0.985], [2.07, 0.945]],
		"plan": [[-2.07, 0.83], [-1.8, 0.94], [-1.3, 1.0], [-0.2, 0.945], [0.6, 0.955], [1.29, 1.0], [1.8, 0.965], [2.07, 0.89]],
		"flank": [[0.0, 0.0], [0.22, 0.014], [0.5, 0.040], [0.78, 0.020], [1.0, 0.018]],
		"nose": [[0.14, 0.05], [0.26, 0.0], [0.5, 0.02], [0.75, 0.10], [0.95, 0.22]],
		"tail": [[0.16, 0.10], [0.36, 0.0], [0.6, 0.03], [0.95, 0.06]], "bow": [0.26, 0.14],
		"sill": [[-2.07, 0.185], [1.7, 0.175], [2.07, 0.24]],
		"roof": [[-1.06, 0.93], [-0.38, 1.395], [0.15, 1.470], [0.95, 1.435], [1.42, 1.335], [1.88, 0.98]],
		"cant": [[-1.06, 0.69], [-0.38, 0.605], [0.3, 0.625], [1.3, 0.575], [1.88, 0.60]],
		"glass": [-0.38, 1.28], "screens": [0.16, 0.11], "dome": 0.035, "rail": 0.06,
		"windows": [[-0.80, 1.06]], "pillars": [0.24], "pillar": 0.05, "skew": [[-0.5, 0.0], [0.24, 0.0], [1.06, 0.50]],
		"eye": 1.13, "hood": [-1.05, 1.18], "bumper": [-2.2, 0.55]},
	2: {"id": "vanta_gt", "badge": "VANTA", "plate": "AZ-282", "wheel": 13, "size_step": 2,
		"size": [2.32, 0.994, -1.393, 1.376, 0.361], "round": 0.085, "crown": 0.030, "hips": 0.018, "valley": 0.56,
		"top": [[-2.32, 0.74], [-2.2, 0.825], [-0.9, 0.90], [0.5, 0.925], [1.3, 0.97], [2.1, 0.965], [2.32, 0.94]],
		"side": [[-2.32, 0.76], [-1.95, 0.875], [-1.35, 0.930], [-0.4, 0.895], [0.4, 0.90], [1.36, 1.015], [2.0, 0.98], [2.32, 0.935]],
		"plan": [[-2.32, 0.895], [-2.0, 0.96], [-1.35, 0.99], [-0.3, 0.935], [0.4, 0.95], [1.38, 1.0], [2.0, 0.965], [2.32, 0.90]],
		"flank": [[0.0, 0.0], [0.2, 0.010], [0.34, 0.042], [0.72, 0.022], [1.0, 0.050]],
		"nose": [[0.16, 0.12], [0.3, 0.02], [0.5, 0.0], [0.75, 0.03], [0.95, 0.12]],
		"tail": [[0.18, 0.14], [0.42, 0.02], [0.7, 0.0], [0.95, 0.05]], "bow": [0.19, 0.14], "curve": 2.7,
		"sill": [[-2.32, 0.22], [-1.8, 0.18], [1.8, 0.18], [2.32, 0.27]],
		"roof": [[-0.86, 0.90], [-0.20, 1.285], [0.22, 1.335], [0.72, 1.30], [1.0, 1.215], [1.66, 0.975]],
		"cant": [[-0.86, 0.70], [-0.20, 0.59], [0.4, 0.605], [1.0, 0.57], [1.66, 0.58]],
		"glass": [-0.20, 0.80], "screens": [0.13, 0.07], "dome": 0.038, "rail": 0.055, "tuck": 0.935,
		"windows": [[-0.62, 0.62]], "pillars": [], "skew": [[-0.5, 0.0], [0.62, 0.45]],
		"eye": 1.05, "hood": [-0.95, 1.13], "bumper": [-2.45, 0.58]},
	3: {"id": "mistral_x", "badge": "MISTRAL", "plate": "AZ-319", "wheel": 3, "size_step": 2, "tyre": 1,
		"size": [2.162, 0.953, -1.311, 1.300, 0.336], "round": 0.115, "crown": 0.045, "hips": 0.026, "valley": 0.45, "gap": 0.032,
		"top": [[-2.162, 0.57], [-2.02, 0.66], [-1.5, 0.755], [-0.95, 0.81], [0.5, 0.86], [1.4, 0.90], [2.0, 0.875], [2.162, 0.83]],
		"side": [[-2.162, 0.61], [-1.85, 0.765], [-1.3, 0.850], [-0.5, 0.80], [0.4, 0.82], [1.3, 0.93], [1.9, 0.885], [2.162, 0.83]],
		"plan": [[-2.162, 0.81], [-1.85, 0.925], [-1.3, 1.0], [-0.2, 0.93], [0.5, 0.945], [1.3, 1.0], [1.85, 0.95], [2.162, 0.84]],
		"flank": [[0.0, 0.0], [0.3, 0.018], [0.58, 0.050], [0.8, 0.042], [1.0, 0.008]],
		"nose": [[0.12, 0.06], [0.24, 0.0], [0.42, 0.03], [0.62, 0.12], [0.85, 0.26]],
		"tail": [[0.14, 0.12], [0.36, 0.01], [0.6, 0.0], [0.85, 0.10]], "bow": [0.28, 0.21],
		"sill": [[-2.162, 0.145], [1.7, 0.145], [2.162, 0.22]],
		"roof": [[-0.96, 0.815], [-0.26, 1.215], [0.2, 1.280], [0.62, 1.250], [1.2, 1.085], [1.80, 0.890]],
		"cant": [[-0.96, 0.665], [-0.26, 0.56], [0.3, 0.575], [0.9, 0.52], [1.80, 0.48]],
		"glass": [-0.26, 0.66], "screens": [0.18, 0.10], "dome": 0.050, "rail": 0.065,
		"windows": [[-0.68, 0.70]], "pillars": [], "skew": [[-0.5, 0.0], [0.70, 0.58]],
		"eye": 0.99, "hood": [-1.0, 1.06], "bumper": [-2.3, 0.50]},
	5: {"id": "patrol", "badge": "POLICE", "plate": "PA-018", "wheel": 4, "size_step": 1,
		"size": [2.338, 0.991, -1.408, 1.410, 0.353], "round": 0.085, "crown": 0.040, "hips": 0.014, "valley": 0.6,
		"top": [[-2.338, 0.72], [-2.2, 0.815], [-1.0, 0.925], [0.9, 0.95], [1.6, 0.975], [2.338, 0.93]],
		"side": [[-2.338, 0.74], [-1.95, 0.875], [-1.3, 0.935], [0.5, 0.94], [1.4, 0.985], [2.338, 0.93]],
		"plan": [[-2.338, 0.88], [-2.0, 0.955], [-1.3, 1.0], [0.0, 0.975], [1.4, 1.0], [2.0, 0.965], [2.338, 0.90]],
		"flank": [[0.0, 0.0], [0.25, 0.014], [0.55, 0.024], [0.8, 0.010], [1.0, 0.04]],
		"nose": [[0.16, 0.08], [0.32, 0.0], [0.6, 0.015], [0.9, 0.12]],
		"tail": [[0.18, 0.10], [0.38, 0.0], [0.62, 0.02], [0.95, 0.08]], "bow": [0.19, 0.14],
		"sill": [[-2.338, 0.22], [1.9, 0.20], [2.338, 0.26]],
		"roof": [[-1.08, 0.93], [-0.40, 1.36], [0.12, 1.43], [0.78, 1.40], [1.12, 1.305], [1.74, 0.975]],
		"cant": [[-1.08, 0.70], [-0.40, 0.605], [0.4, 0.625], [1.05, 0.58], [1.74, 0.60]],
		"glass": [-0.40, 0.98], "screens": [0.14, 0.09], "dome": 0.032, "rail": 0.058, "tuck": 0.95,
		"windows": [[-0.82, 1.14]], "pillars": [0.12, 0.86], "pillar": 0.055, "skew": [[-0.4, 0.0], [0.1, 0.0], [1.14, 0.5]],
		"eye": 1.12, "hood": [-1.1, 1.2], "bumper": [-2.5, 0.6]},
}


# Tempest RS: a wide-arched hatch for closed roads and open ones.
func _tempest_rs(s: float) -> void:
	slab(-1, s, [0, 0.575, 0.52, 0.565, 0.43, 0.315, 0, 0.305], 0.006, LINER, MATTE, 5)
	headlamp(s, [0.47, 0.775, 0.88, 0.815, 0.87, 0.690, 0.52, 0.665], [0.52, 0.757, 0.86, 0.793, 0.855, 0.762, 0.53, 0.726])
	slab(-1, s, [0.61, 0.535, 0.87, 0.56, 0.83, 0.335, 0.64, 0.315], 0.006, LINER)
	beam(-1, s, 0.0, 0.90, 0.205, 0.030, 0.065, CARBON)
	slab(1, s, [0, 0.905, 0.88, 0.915, 0.88, 0.790, 0, 0.770], 0.005, LINER, MATTE, 6)
	taillamp(s, [0.40, 0.895, 0.87, 0.903, 0.87, 0.868, 0.43, 0.860])
	for axle in [front, rear]: arch_lip(s, axle, 0.075, 0.036, WHITE, COAT)
	flank(s, [front + 0.40, 0.285, rear - 0.40, 0.285, rear - 0.40, 0.165, front + 0.40, 0.165], 0.030, CARBON, MATTE, 5)
	if not detail: return
	zone = LAMPS
	for i in 3: slab(-1, s, [0.56 + i * 0.10, 0.722 + i * 0.008, 0.625 + i * 0.10, 0.727 + i * 0.008, 0.620 + i * 0.10, 0.697 + i * 0.007, 0.562 + i * 0.10, 0.692 + i * 0.007], 0.018, ICE, HEAD, 1)
	disc(-1, s, 0.74, 0.445, 0.056, 0.014, Color("fff3c4"), HEAD, 0.0, 0.012, GRAPHITE)
	zone = 0.0
	slats(-1, s, 0.47, 0.525, 0.355, 4, 0.010, 0.014, GRAPHITE, METAL, 0.05)
	slab(-1, s, [0, 0.592, 0.53, 0.582, 0.525, 0.566, 0, 0.576], 0.014, Color("e5233a"), MATTE)
	taillamp(s, [0.50, 0.838, 0.87, 0.846, 0.865, 0.815, 0.53, 0.806], 0.014, AMBER)
	slab(1, s, [0, 0.52, 0.66, 0.50, 0.58, 0.26, 0, 0.26], 0.006, LINER, MATTE, 5)
	door(s, -0.68, 0.34, 0.30)
	handle(s, 0.20, 0.79, WHITE, COAT)
	mirror(s, -0.62)
	seam(s, [0.56, -1.92, 0.66, -1.06])
	if s > 0.0: groove(s, [1.20, 0.90, 1.34, 0.90, 1.34, 0.78, 1.20, 0.78, 1.20, 0.90], 0.006)
	flank(s, [front + 0.39, 0.72, front + 0.50, 0.70, front + 0.46, 0.50, front + 0.41, 0.50], 0.008, LINER)
	# Two sashes in the second colour
	zone = SECOND
	flank(s, [-0.70, 0.52, 0.86, 0.66, 0.86, 0.60, -0.70, 0.42], 0.007, Color("f2f3ee"), COAT, 6)
	flank(s, [-0.70, 0.395, 0.86, 0.58, 0.86, 0.555, -0.70, 0.36], 0.007, Color("e5233a"), COAT, 6)
	zone = 0.0
	for i in 4: lid(s, [0.20, -1.62 + i * 0.085, 0.46, -1.58 + i * 0.085, 0.46, -1.535 + i * 0.085, 0.20, -1.575 + i * 0.085], 0.008, LINER)
	pipe(s, 0.50, 0.33, 0.052, 1.0, 0.07)
	pipe(s, 0.38, 0.33, 0.052, 1.0, 0.07)

func _whole_tempest_rs(wing: bool) -> void:
	if wing: aerofoil(Vector3(0, 1.475, 1.56), 0.72, 0.34, CARBON, MATTE, 0.14, 0.20, 0.10)
	else: aerofoil(Vector3(0, 1.395, 1.52), 0.60, 0.30, WHITE, COAT, 0.0, 0.10, 0.06)
	if not detail: return
	diffuser(0.17, 0.50, 5, 0.06)
	scoop(-0.16, 0.26, 0.18, 0.060, _on_roof, CARBON, MATTE)
	badge(0.655, -1, 0.014)
	badge(0.69, 1, 0.014)
	plate(design.plate, 0.61)
	script("TEMPEST", 0.745, 0.40, 0.040, 1.0, ALLOY, 0.010)
	strip(Vector3(0.12, 1.42, 1.10), Vector3(0.12, 1.60, 1.30), 0.008, X, INK)
	interior({"dash": -0.60, "back": 1.35, "seats": [-0.02, 0.74], "tint": Color("23262e"), "piping": Color("3fb4ff")})


# Vanta GT: long bonnet, narrowed eyes, haunches over the driven wheels.
func _vanta_gt(s: float) -> void:
	slab(-1, s, [0, 0.765, 0.87, 0.775, 0.85, 0.630, 0, 0.590], 0.006, LINER, MATTE, 6)
	zone = LAMPS
	slab(-1, s, [0.48, 0.752, 0.85, 0.762, 0.845, 0.725, 0.50, 0.708], 0.016, ICE, HEAD)
	zone = 0.0
	slab(-1, s, [0, 0.47, 0.60, 0.48, 0.66, 0.30, 0, 0.29], 0.006, LINER, MATTE, 5)
	beam(-1, s, 0.0, 0.93, 0.225, 0.034, 0.055, CARBON)
	slab(1, s, [0, 0.890, 0.88, 0.890, 0.87, 0.735, 0, 0.735], 0.006, LINER, MATTE, 6)
	for i in 3: taillamp(s, [0.37 + i * 0.165, 0.872, 0.505 + i * 0.165, 0.872, 0.485 + i * 0.165, 0.752, 0.35 + i * 0.165, 0.752])
	for axle in [front, rear]: arch_lip(s, axle, 0.050, 0.016, WHITE, COAT)
	flank(s, [front + 0.43, 0.265, rear - 0.43, 0.265, rear - 0.43, 0.170, front + 0.43, 0.170], 0.022, CARBON, MATTE, 5)
	if not detail: return
	for i in 3: slab(1, s, [0.392 + i * 0.165, 0.856, 0.484 + i * 0.165, 0.856, 0.470 + i * 0.165, 0.768, 0.378 + i * 0.165, 0.768], 0.018, Color("5a0712"), GLASS, 1)
	slats(-1, s, 0.46, 0.740, 0.625, 5, 0.008, 0.012, GRAPHITE, METAL)
	bar(-1, s, 0.50, 0.84, 0.690, 0.705, 0.014, 0.016, AMBER, LED)
	slats(-1, s, 0.60, 0.440, 0.330, 4, 0.010, 0.012, GRAPHITE, METAL)
	slab(-1, s, [0.70, 0.46, 0.90, 0.50, 0.88, 0.32, 0.74, 0.30], 0.006, LINER)
	door(s, -0.56, 0.56, 0.28)
	handle(s, 0.40, 0.77, WHITE, COAT)
	mirror(s, -0.50)
	seam(s, [0.66, -2.16, 0.72, -0.92])
	seam(s, [0.66, 1.72, 0.70, 2.24])
	flank(s, [front + 0.44, 0.70, front + 0.60, 0.69, front + 0.56, 0.52, front + 0.47, 0.52], 0.008, LINER)
	for i in 3: flank(s, [0.72 + i * 0.07, 0.880, 0.765 + i * 0.07, 0.885, 0.735 + i * 0.07, 0.79, 0.69 + i * 0.07, 0.785], 0.007, LINER)
	# Broad stripes over the bonnet
	zone = SECOND
	for z in 4: lid(s, [0.07, -2.10 + z * 0.29, 0.25, -2.10 + z * 0.29, 0.25, -1.81 + z * 0.29, 0.07, -1.81 + z * 0.29], 0.006, Color("3a4150"), COAT, 2)
	zone = 0.0
	pipe(s, 0.62, 0.34, 0.062, 1.35, 0.08)

func _whole_vanta_gt(wing: bool) -> void:
	if wing: aerofoil(Vector3(0, 1.17, 2.10), 0.90, 0.30, CARBON, MATTE, 0.20, 0.16, 0.10)
	else: aerofoil(Vector3(0, 1.005, 2.20), 0.86, 0.18, WHITE, COAT, 0.03, 0.0, -0.16)
	if not detail: return
	diffuser(0.15, 0.52, 4, 0.05)
	scoop(-1.62, -1.02, 0.30, 0.046, func(x, z): return surface(x, z), WHITE, COAT)
	badge(0.685, -1, 0.018)
	plate(design.plate, 0.50, 0.0, 0.46)
	script("VANTA", 0.812, 0.30, 0.046, 1.0, ALLOY, 0.014)
	interior({"dash": -0.42, "back": 1.15, "seats": [0.20, 0.82], "tint": Color("4a281b"), "piping": Color("ff9526")})


# Mistral X: a round-shouldered coupe with a tuner's wing.
func _mistral_x(s: float) -> void:
	slab(-1, s, [0, 0.475, 0.50, 0.470, 0.56, 0.235, 0, 0.215], 0.006, LINER, MATTE, 5)
	headlamp(s, [0.44, 0.640, 0.84, 0.735, 0.865, 0.630, 0.50, 0.560], [0.505, 0.632, 0.825, 0.708, 0.832, 0.672, 0.525, 0.598])
	slab(-1, s, [0.64, 0.455, 0.88, 0.495, 0.84, 0.270, 0.66, 0.245], 0.006, LINER)
	beam(-1, s, 0.0, 0.90, 0.160, 0.026, 0.075, CARBON)
	slab(1, s, [0, 0.775, 0.86, 0.785, 0.85, 0.650, 0, 0.640], 0.005, LINER, MATTE, 6)
	for x in [0.52, 0.715]: disc(1, s, x, 0.713, 0.056, 0.016, LENS, TAIL, 0.022, 0.012, GRAPHITE)
	for axle in [front, rear]: arch_lip(s, axle, 0.065, 0.026, WHITE, COAT)
	flank(s, [front + 0.40, 0.245, rear - 0.40, 0.245, rear - 0.40, 0.130, front + 0.40, 0.130], 0.034, CARBON, MATTE, 5)
	if not detail: return
	zone = LAMPS
	disc(-1, s, 0.60, 0.598, 0.020, 0.022, ICE, HEAD)
	zone = 0.0
	slab(-1, s, [0.72, 0.655, 0.85, 0.682, 0.855, 0.655, 0.73, 0.630], 0.018, AMBER, LED, 2)
	slats(-1, s, 0.50, 0.420, 0.270, 3, 0.010, 0.012, GRAPHITE, METAL)
	# The intercooler behind the intake
	for i in 5: bar(-1, s, 0.0, 0.42, 0.400 - i * 0.030, 0.398 - i * 0.030, 0.006, 0.009, STEEL, METAL)
	disc(1, s, 0.35, 0.713, 0.040, 0.014, AMBER, LED, 0.0, 0.010, GRAPHITE)
	slab(1, s, [0, 0.43, 0.62, 0.42, 0.56, 0.22, 0, 0.22], 0.006, LINER, MATTE, 5)
	door(s, -0.62, 0.48, 0.24)
	handle(s, 0.34, 0.69, WHITE, COAT)
	mirror(s, -0.56, WHITE, COAT, 0.92)
	seam(s, [0.44, -1.96, 0.62, -0.98])
	seam(s, [0.50, 1.86, 0.58, 2.06])
	for i in 4: lid(s, [0.18, -1.50 + i * 0.09, 0.40, -1.46 + i * 0.09, 0.40, -1.41 + i * 0.09, 0.18, -1.45 + i * 0.09], 0.008, LINER)
	flank(s, [front + 0.40, 0.66, front + 0.54, 0.64, front + 0.50, 0.44, front + 0.42, 0.44], 0.008, LINER)
	# A brush stroke in the second colour
	zone = SECOND
	flank(s, [-0.78, 0.36, 0.84, 0.60, 0.92, 0.66, -0.78, 0.30], 0.007, Color("d46bff"), COAT, 7)
	flank(s, [-0.50, 0.295, 0.84, 0.50, 0.84, 0.525, -0.50, 0.275], 0.007, Color("f2f3ee"), COAT, 7)
	zone = 0.0
	pipe(s, 0.52, 0.275, 0.074, 1.0, 0.09)

func _whole_mistral_x(wing: bool) -> void:
	if wing: aerofoil(Vector3(0, 1.20, 1.98), 0.88, 0.30, CARBON, MATTE, 0.30, 0.20, 0.12)
	else: aerofoil(Vector3(0, 1.055, 2.00), 0.80, 0.22, WHITE, COAT, 0.17, 0.05, 0.06)
	if not detail: return
	diffuser(0.16, 0.52, 6, 0.07)
	badge(0.535, -1, 0.012)
	plate(design.plate, 0.52, 0.0, 0.46)
	script("MISTRAL X", 0.815, 0.44, 0.038, 1.0, ALLOY, 0.008)
	interior({"dash": -0.52, "back": 1.10, "seats": [0.08, 0.70], "tint": Color("211e2c"), "piping": Color("d46bff")})
	for s in [-1.0, 1.0]:
		strip(Vector3(s * 0.50, 0.74, 0.52), Vector3(s * 0.44, 1.18, 0.50), 0.034, -Z, Color("d46bff"))
		strip(Vector3(s * 0.44, 1.16, 0.50), Vector3(-s * 0.44, 0.84, 0.54), 0.030, -Z, Color("d46bff"))


# The patrol car: a full-size saloon with a push bar and a lit roof.
func _patrol(s: float) -> void:
	slab(-1, s, [0, 0.735, 0.44, 0.735, 0.38, 0.480, 0, 0.470], 0.006, LINER, MATTE, 4)
	headlamp(s, [0.48, 0.770, 0.89, 0.800, 0.88, 0.660, 0.50, 0.630], [0.52, 0.750, 0.865, 0.776, 0.86, 0.725, 0.53, 0.695])
	slab(-1, s, [0, 0.43, 0.80, 0.44, 0.74, 0.28, 0, 0.27], 0.006, LINER, MATTE, 5)
	taillamp(s, [0.52, 0.890, 0.89, 0.890, 0.88, 0.745, 0.60, 0.745])
	var tint := Color("227aff") if s < 0.0 else LENS
	var flash := BLUE if s < 0.0 else RED
	box(Vector3(s * 0.330, _roof_top() + 0.098, 0.129), Vector3(0.433, 0.081, 0.196), tint, flash)
	bar(-1, s, 0.06, 0.30, 0.62, 0.615, 0.050, 0.030, tint, flash)
	# White doors carry the word.
	for i in 6: # in bands, which follow the curve of the door
		var high := 0.845 - i * 0.098
		flank(s, [-0.80, high, 0.94, high, 0.94, high - 0.098, -0.80, high - 0.098], 0.007, Color("e6eaee"), MATTE, 8) # paint would tint a coated white
	letters("POLICE", side(s, 0.06, 0.60, 0.026), -Z * s, Y, 1.13, 0.176, Color("102343"), MATTE, 0.228)
	box(Vector3(s * 0.38, 0.50, -length - 0.085), Vector3(0.060, 0.40, 0.11), INK)
	if not detail: return
	zone = LAMPS
	slab(-1, s, [0.53, 0.690, 0.86, 0.718, 0.855, 0.690, 0.54, 0.655], 0.016, AMBER, LED)
	zone = 0.0
	slats(-1, s, 0.41, 0.700, 0.500, 6, 0.010, 0.012, GRAPHITE, METAL, 0.05)
	slats(-1, s, 0.72, 0.400, 0.310, 3, 0.010, 0.012, GRAPHITE, METAL)
	slab(1, s, [0.60, 0.820, 0.88, 0.820, 0.88, 0.785, 0.60, 0.785], 0.020, AMBER, LED)
	slab(1, s, [0.60, 0.780, 0.88, 0.780, 0.88, 0.755, 0.60, 0.755], 0.020, Color("f4f7fa"), METAL)
	for i in 2: door(s, -0.72 + i * 0.88, 0.14 + i * 0.82, 0.28, 0.02)
	handle(s, 0.0, 0.80, INK)
	handle(s, 0.82, 0.82, INK)
	mirror(s, -0.66)
	seam(s, [0.62, -2.16, 0.72, -1.10])
	seam(s, [0.66, 1.80, 0.70, 2.26])
	for axle in [front, rear]: arch_lip(s, axle, 0.030, 0.010, WHITE, COAT)
	flank(s, [front + 0.42, 0.285, rear - 0.42, 0.285, rear - 0.42, 0.20, front + 0.42, 0.20], 0.012, CARBON, MATTE, 4)
	# Spotlight on the pillar
	var lamp := Vector3(s * (waist(-0.72) + 0.02), 1.06, -0.78)
	ring(lamp, X, Y, 0.0, 0.052, -Z, ICE, HEAD, 14)
	ring(lamp + Z * 0.07, X, Y, 0.052, 0.052, Vector3.ZERO, GRAPHITE, METAL, 14, -Z * 0.07)
	pipe(s, 0.60, 0.315, 0.042, 1.3, 0.05)

func _roof_top() -> float:
	return cabin_height(0.129)

func _whole_patrol(_wing: bool) -> void:
	var p := Vector3(0, _roof_top() + 0.098, 0.129)
	box(p - Y * 0.050, Vector3(1.096, 0.051, 0.212), INK)
	box(p, Vector3(0.214, 0.096, 0.205), GRAPHITE)
	box(Vector3(0, 0.47, -length - 0.115), Vector3(0.84, 0.06, 0.06), INK)
	if not detail: return
	box(Vector3(0, 0.60, -length - 0.115), Vector3(0.84, 0.05, 0.05), INK)
	box(p + Y * 0.047, Vector3(1.06, 0.014, 0.208), CARBON)
	badge(0.78, 1, 0.014)
	plate(design.plate, 0.60)
	plate(design.plate, 0.345, 0.0, 0.44, -1.0, 0.02)
	strip(Vector3(0.20, 1.40, 0.80), Vector3(0.20, 1.78, 1.05), 0.010, X, INK)
	interior({"dash": -0.60, "back": 1.25, "seats": [-0.04, 0.76], "tint": Color("23262d"), "piping": Color("4a5566")})
