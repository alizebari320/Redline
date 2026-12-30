extends "res://car_mesh.gd"
## Dimensions are half-extents in metres. Each model has its own wheelbase,
## beltline, glasshouse, fenders, lighting signature and aero package.

const LENS = Color("ff1630")
const NIGHT = Color("070a12")
const TINT = Color("5579a0")
const SMOKE = Color("405878")
const AMBER = Color("ff8b24")
const RACING = Color("202533")
const Panels = preload("res://car_mesh.gd")
const BADGES = ["KAIRO", "TEMPEST", "VANTA", "MISTRAL", "SOLSTICE", "POLICE"]

# Half length, half width, front and rear axle, radius, nose, hood, tail, roof,
# then longitudinal positions of cowl, front roof rail, back rail and deck.
const MODELS = [
	[2.215, 0.983, -1.355, 1.340, 0.347, 0.635, 0.772, 0.842, 1.275, -0.945,-0.222, 0.419, 1.436],
	[2.071, 0.941, -1.300, 1.289, 0.340, 0.714, 0.874, 0.905, 1.475, -1.059,-0.390, 1.232, 1.942],
	[2.320, 0.994, -1.393, 1.376, 0.361, 0.755, 0.877, 0.907, 1.338, -0.786,-0.128, 0.619, 1.430],
	[2.162, 0.953, -1.311, 1.300, 0.336, 0.657, 0.766, 0.834, 1.285, -0.878,-0.174, 0.519, 1.362],
	[2.254, 1.018, -1.395, 1.353, 0.352, 0.565, 0.719, 0.805, 1.174, -1.210,-0.450, 0.240, 1.347],
	[2.338, 0.991, -1.408, 1.410, 0.353, 0.740, 0.869, 0.910, 1.431, -1.005,-0.356, 0.741, 1.521]
]

var id: int
var detail: bool
var length: float
var width: float
var front: float
var rear: float
var radius: float
var nose: float
var hood: float
var tail: float
var roof: float
var cowl: float
var rail_f: float
var rail_r: float
var deck: float
var glazing: Panels
## True leaves the tail clear for a spoiler from vehicles/customization.gd.
var bare := false

func _init(model: int, high: bool):
	id = model
	detail = high
	var d = MODELS[id]
	length = d[0]
	width = d[1]
	front = d[2]
	rear = d[3]
	radius = d[4]
	nose = d[5]
	hood = d[6]
	tail = d[7]
	roof = d[8]
	cowl = d[9]
	rail_f = d[10]
	rail_r = d[11]
	deck = d[12]

func construct(wing: bool) -> ArrayMesh:
	var slices = _stations()
	if detail:
		glazing = Panels.new()
	for s in [-1.0,1.0]:
		_flank(s, slices)
		_canopy(s)
		_front(s)
		_back(s)
		if detail:
			_trim(s)
		else:
			for z in [front,rear]:
				var p = Vector3(s*(width-0.006),radius,z)
				ring(p,Y,Z,0.0,radius,s*X,RUBBER,MATTE,8)
				ring(p,Y,Z,radius,radius,Vector3.ZERO,RUBBER,MATTE,8,-s*X*0.251)
				ring(p+s*X*0.005,Y,Z, 0.0,radius*0.62,s*X,STEEL,METAL,8)
	var floor_z = length-0.101
	quad(Vector3(-width*0.82,0.154,-floor_z),Vector3(width*0.82,0.154,-floor_z),
		Vector3(width*0.82,0.154,floor_z),Vector3(-width*0.82,0.154,floor_z), -Y,INK)
	if detail:
		_badging()
		var first = tags.size()
		_interior()
		for i in range(first,tags.size()): tags[i].y = 2.0 # recoloured by the interior choice
	if bare: pass
	elif wing or id == 1 or id == 3:
		_wing(wing)
	elif detail:
		_lip()
	if id == 5:
		_patrol()
	var result = mesh()
	if detail:
		glazing.add_surface(result)
	return result

func _stations() -> PackedFloat32Array:
	var a = radius+0.041
	var result = PackedFloat32Array([-length])
	if detail:
		result.append(-length+0.22)
	for axle in [front,rear]:
		result.append(axle-a-0.01)
		var steps = 12 if detail else 4
		for i in range(steps+1):
			result.append(axle-a*cos(i*PI/steps))
		result.append(axle+a+0.01)
		if axle == front:
			result.append(0.0)
	if detail:
		result.append(length-0.22)
	result.append(length)
	return result

func _height(z: float) -> float:
	if z < cowl:
		var t = clampf((z+length)/(cowl+length),0.0,1.0)
		return lerpf(nose,hood, t*(1.53-0.53*t))
	return lerpf(hood,tail, clampf((z-cowl)/(length-cowl),0.0,1.0))

func _width(z: float) -> float:
	var swell = minf(absf(z-front),absf(z-rear))
	var waist = smoothstep(0.17,1.16,swell) * (0.067 if id in [0,4] else 0.037)
	var taper = smoothstep(length-0.47,length,absf(z)) * (0.084 if z < 0.0 else 0.045)
	return width-waist-taper

func _cut(x: float, z: float) -> float:
	var amount = maxf(absf(x)-0.45,0.0)*0.11 + maxf(absf(x)-0.80,0.0)*0.40
	return z - signf(z)*amount*smoothstep(length-0.45,length,absf(z))*(1.15 if z < 0 else 0.75)

func _section(s: float, z: float) -> PackedVector3Array:
	var gap = minf(absf(z-front),absf(z-rear))
	var h = _height(z)
	var w = _width(z)
	var a = radius+0.041
	var arch = radius+sqrt(maxf(0.0,a*a-gap*gap)) if gap <= a+0.0001 else 0.154
	var peak = maxf(arch+0.108, h+(0.119 if z < 0.0 else 0.081)*(1.0-smoothstep(0.05,0.79,gap)))
	var line = maxf(arch+0.028,peak-0.098)
	var mix_in = smoothstep(0.10,0.49,line-arch) * (1.0-smoothstep(length-0.36,length,absf(z)))
	var xs = [0.0,0.45,0.62,0.80,0.915,0.975,1.0,1.0-0.006*mix_in,1.0-0.053*mix_in,1.0-0.030*mix_in,1.0-0.013*mix_in]
	var ys = [h+0.009,h+0.004,h-0.006,peak,peak-0.013,peak-0.048,line,lerpf(arch,line,0.80),lerpf(arch,line,0.37),lerpf(arch,line,0.115),arch]
	var section = PackedVector3Array()
	for i in ([0,1,2,3,4,5,6,7,8,9,10] if detail else [0,3,6,10]):
		section.append(Vector3(s*w*xs[i],ys[i],_cut(xs[i],z)))
	return section

func _panel_normal(rows: Array, i: int, j: int, s: float) -> Vector3:
	var prev = rows[maxi(i-1,0)]
	var next = rows[mini(i+1,rows.size()-1)]
	var across = rows[i][j+1]-rows[i][j]
	return ((next[j]+next[j+1]-prev[j]-prev[j+1]).cross(across)*s).normalized()

func _flank(s: float, slices: PackedFloat32Array) -> void:
	var rows: Array[PackedVector3Array] = []
	for z in slices:
		rows.append(_section(s,z))
	var tones = [1.0,0.94,0.99,1.0,0.97,0.92,0.98,0.88,0.75,0.94] if detail else [1.0,0.97,0.87]
	for i in range(rows.size()-1):
		var a = rows[i]
		var b = rows[i+1]
		for j in range(a.size()-1):
			var ta = _panel_normal(rows,i,j,s)
			var tb = _panel_normal(rows,i+1,j,s)
			var k = tones[j]
			quad(a[j],a[j+1],b[j+1],b[j],ta+tb,Color(k,k,k),COAT,ta,tb)
		if detail and (a[-1].y > 0.16 or b[-1].y > 0.16):
			var recess = -s*X*0.305
			quad(a[-1],b[-1],b[-1]+recess,a[-1]+recess,-Y,INK)
			var axle = front if a[-1].z < 0.0 else rear
			tri(a[-1]+recess,b[-1]+recess,Vector3(s*(width-0.305),0.156,axle),s*X,NIGHT)
			var lip = s*X*0.004
			strip(a[-1]+lip,b[-1]+lip,0.021 if id in [1,3] else 0.012,s*X,CARBON if id in [1,3] else Color("cbd0d6"),MATTE if id in [1,3] else COAT)
	for row in [rows.front(),rows.back()]:
		var outward = Z*signf(row[0].z)
		for j in range(6 if detail else 2):
			var a = row[j]
			var b = row[j+1]
			quad(a,b,Vector3(b.x,0.154,b.z),Vector3(a.x,0.154,a.z),outward,WHITE,COAT)

func _canopy(s: float) -> void:
	# A dedicated translucent glass surface for the player; distant vehicles
	# use the opaque glass finish on their single combined surface.
	var windows: Panels = glazing if detail else self
	var half_roof = width * [0.651,0.711,0.675,0.651,0.628,0.702][id]
	var zs = [cowl,lerpf(cowl,rail_f,0.82),rail_f,(rail_f+rail_r)*0.5,rail_r,lerpf(rail_r,deck,0.19),deck]
	var hs = [hood+0.018,roof-0.058,roof-0.012,roof,roof-0.017,roof-0.063,_height(deck)+0.019]
	var ws = [width*0.798,half_roof+0.03,half_roof,half_roof+0.006,half_roof,half_roof+0.028,width*0.742]
	var last = PackedVector3Array()
	for i in ([0,1,2,3,4,5,6] if detail else [0,2,4,6]):
		var z: float = zs[i]
		var h: float = hs[i]
		var w: float = ws[i]
		var foot = _height(z)+0.028+0.050*smoothstep(0.25,deck,z)
		var x = s*_width(z)*(0.845 if id != 4 else 0.843)
		var a = Vector3(0,h+0.009,z)
		var b = Vector3(s*(w-0.063),h-0.018,z)
		var c = Vector3(s*w,h-0.035,z)
		var d = Vector3(x,foot,z)
		if i == 0 or i == 6:
			d = Vector3(x,_height(z)-0.021,z)
		var e = Vector3(x*1.045,_height(z)-0.094,z)
		if not last.is_empty():
			var panel = i in [3,4]
			var shade = (i == 5 or i == 6) and id in [0,3,4]
			if panel:
				quad(last[0],last[1],b,a,Y,WHITE,COAT)
			else:
				windows.quad(last[0],last[1],b,a,Y,SMOKE if shade else TINT,GLASS)
			quad(last[1],last[2],c,b,Y+s*X, WHITE,COAT)
			if i == 6 and id != 1:
				var k = last[3].lerp(d,0.46)
				windows.tri(last[2],last[3],k,s*X,SMOKE,GLASS)
				quad(last[2],k,d,c,s*X,WHITE,COAT)
				if detail:
					strip(last[2]+s*X*0.006,k+s*X*0.006,0.023,s*X,INK)
			else:
				windows.quad(last[2],last[3],d,c,s*X,SMOKE,GLASS)
			if detail:
				quad(last[3],last[4],e,d,s*X,WHITE,COAT)
				strip(last[3]+s*X*0.006,d+s*X*0.006,0.019,s*X,CARBON)
				strip(last[2]+s*X*0.005,c+s*X*0.005,0.018,s*X,INK)
				if not panel:
					strip(last[1]+Y*0.004,b+Y*0.004,0.023,Y,INK)
				if id == 2 and panel:
					_stripe(last[0],last[1],a,b)
				if i == 4:
					var t = 0.25 if id in [1,5] else 0.74
					strip(last[2].lerp(c,t)+s*X*0.012,last[3].lerp(d,t)+s*X*0.012,0.074,s*X,INK)
				if i == 6 and id in [0,3,4]:
					var count = 6 if id == 4 else 4
					for j in range(count):
						var t = 0.19 + 0.7*j/count
						var p = last[0].lerp(a,t)+Y*0.006
						var q = last[1].lerp(b,t)+Y*0.006
						strip(p,q,0.061 if id == 4 else 0.008,Y+Z,CARBON)
		last = PackedVector3Array([a,b,c,d,e])
	# Seal the base of both windscreens where the cross section meets the hood.
	for z in [cowl,deck]:
		var w = width*(0.798 if z == cowl else 0.742)
		var a = Vector3(0,_height(z)+0.028,z)
		var b = Vector3(s*(w-0.063),_height(z)+0.001,z)
		quad(a,b,b-Y*0.060,a-Y*0.060,Z*signf(z),CARBON)

func _stripe(a: Vector3,b: Vector3,c: Vector3,d: Vector3) -> void:
	var lift = Y*0.005
	for section in [Vector2(0.037,0.178),Vector2(0.201,0.214)]:
		var x = section.x/absf(b.x)
		var y = section.y/absf(b.x)
		var u = section.x/absf(d.x)
		var v = section.y/absf(d.x)
		quad(a.lerp(b,x)+lift,a.lerp(b,y)+lift,c.lerp(d,v)+lift,c.lerp(d,u)+lift,Y,RACING)

# Fascia coordinates run from the centre line (0) to the outside corner (1).
# Each motif follows the plan-view curvature and height of its own model.
func _f(end: float,s: float,x: float,y: float,d: float) -> Vector3:
	var h = (nose-0.154)/0.481 if end < 0.0 else (tail-0.154)/0.688
	return Vector3(s*x*_width(end*length),0.154+(y-0.154)*h,_cut(x,end*length)+end*d)

func _panel(end: float,s: float,p: Array,d: float,tint: Color,finish: int = MATTE) -> void:
	quad(_f(end,s,p[0],p[1],d),_f(end,s,p[2],p[3],d),_f(end,s,p[4],p[5],d),_f(end,s,p[6],p[7],d),end*Z,tint,finish)

func _band(end: float,s: float,x0: float,x1: float,y0: float,y1: float,h: float,d: float,tint: Color,finish: int = MATTE) -> void:
	_panel(end,s,[x0,y0, x1,y1, x1,y1-h, x0,y0-h],d,tint,finish)

func _front(s: float) -> void:
	# Splitter, centre grille, intake shoulders and cooling blades.
	_panel(-1,s,[0,0.446, 0.496,0.404, 0.595,0.208, 0,0.189],0.027,NIGHT)
	_panel(-1,s,[0.588,0.398, 0.924,0.466, 0.967,0.238, 0.649,0.213],0.044,INK)
	if detail:
		for i in range(3):
			var y = 0.249+i*0.053
			_band(-1,s,0.0,0.50-i*0.023,y,y+0.004,0.012,0.034,CARBON)
			_band(-1,s,0.666-i*0.014,0.904,y+0.025,y+0.049,0.013,0.049,GRAPHITE,METAL)
		_panel(-1,s,[0,0.184, 0.47,0.198, 0.51,0.124, 0,0.126],0.060,CARBON)
		_panel(-1,s,[0.47,0.198, 0.98,0.231, 1.035,0.149, 0.51,0.124],0.094,CARBON)
		_band(-1,s,0.59,0.93,0.184,0.214,0.013,0.100,WHITE,COAT)
		quad(_f(-1,s,0,0.126,0.060),_f(-1,s,0.51,0.124,0.060),_f(-1,s,0.51,0.125,-0.118),_f(-1,s,0,0.125,-0.118),-Y,CARBON)
	if id in [2,5]:
		_band(-1,s,0.0,0.80,0.602,0.598,0.151,0.039,INK)
		_band(-1,s,0.80,0.974,0.598,0.544,0.122,0.039,INK)
		_band(-1,s,0.452,0.800,0.560,0.574,0.064,0.049,ICE,HEAD)
		_band(-1,s,0.800,0.926,0.574,0.529,0.049,0.049,ICE,HEAD)
		if detail:
			_band(-1,s,0.451,0.790,0.517,0.532,0.018,0.052,INK)
			_band(-1,s,0.892,0.937,0.490,0.478,0.024,0.055,AMBER,LED)
	elif id == 1:
		_panel(-1,s,[0.351,0.556, 0.857,0.606, 0.949,0.477, 0.418,0.453],0.045,INK)
		_band(-1,s,0.429,0.832,0.550,0.584,0.067,0.054,ICE,HEAD)
		if detail:
			_band(-1,s,0.458,0.840,0.490,0.518,0.023,0.061,NIGHT)
			var p = _f(-1,s,0.799,0.323,0.068)
			ring(p,X,Y,0,0.061,-Z,CARBON,MATTE,12)
			ring(p-Z*0.005,X,Y,0,0.045,-Z,AMBER,HEAD,12)
	else:
		var start = 0.359 if id != 4 else 0.465
		_panel(-1,s,[start,0.535, 0.835,0.602, 0.961,0.485, start+0.083,0.453],0.046,NIGHT)
		_panel(-1,s,[start+0.043,0.528, 0.823,0.581, 0.859,0.542, start+0.094,0.484],0.057,ICE,HEAD)
		_panel(-1,s,[0.824,0.581,0.940,0.510,0.916,0.491,0.814,0.542],0.062,ICE,HEAD)
		if detail:
			_band(-1,s,start+0.076,0.809,0.533,0.577,0.012,0.062,WHITE,LED)
			_band(-1,s,0.570,0.803,0.484,0.514,0.012,0.065,ICE,LED)
			_band(-1,s,0.853,0.909,0.503,0.487,0.014,0.069,AMBER,LED)
			if id == 4:
				_panel(-1,s,[0.732,0.451,0.775,0.462,0.744,0.248,0.726,0.232],0.058,ICE,HEAD)

func _back(s: float) -> void:
	# Dark wraparound lamp pocket. All rear optics sit above the plate recess.
	_band(1,s,0.0,0.45,0.765,0.767,0.195,0.017,NIGHT)
	_panel(1,s,[0.45,0.767,0.80,0.777,0.80,0.572,0.45,0.570],0.017,NIGHT)
	_panel(1,s,[0.80,0.777,0.981,0.749,0.945,0.600,0.80,0.572],0.017,NIGHT)
	match id:
		0:
			_band(1,s,0.0,0.45,0.737,0.737,0.037,0.026,LENS,TAIL)
			_band(1,s,0.45,0.80,0.737,0.750,0.042,0.026,LENS,TAIL)
			_band(1,s,0.80,0.943,0.750,0.724,0.042,0.026,LENS,TAIL)
			for i in range(2):
				var x = 0.491+i*0.223
				_panel(1,s,[x,0.683,x+0.197,0.694,x+0.141,0.640,x+0.052,0.615],0.031,LENS,TAIL)
				if detail:
					_panel(1,s,[x+0.037,0.679,x+0.165,0.687,x+0.129,0.676,x+0.057,0.652],0.037,Color("ff6972"),TAIL)
			if detail:
				_band(1,s,0.0,0.45,0.728,0.728,0.011,0.033,Color("ff9784"),TAIL)
				_band(1,s,0.45,0.8,0.728,0.740,0.011,0.033,Color("ff9784"),TAIL)
		1:
			_panel(1,s,[0.645,0.735,0.825,0.758,0.821,0.612,0.747,0.639],0.032,LENS,TAIL)
			_panel(1,s,[0.841,0.754,0.932,0.733,0.906,0.471,0.841,0.525],0.031,LENS,TAIL)
			_band(1,s,0.507,0.794,0.732,0.755,0.047,0.038,LENS,TAIL)
		2:
			for i in range(3):
				var x = 0.417+0.17*i
				_panel(1,s,[x+0.046,0.739,x+0.164,0.743,x+0.103,0.610,x,0.599],0.043,LENS,TAIL)
		3:
			for x in [0.565,0.803]:
				var p = _f(1,s,x,0.671,0.054)
				ring(p,X,Y,0.0,0.091,Z,INK,MATTE,16 if detail else 8)
				ring(p+Z*0.003,X,Y,0.044,0.078,Z,LENS,TAIL,16 if detail else 8)
				if detail:
					ring(p+Z*0.004,X,Y,0.0,0.034,Z,Color("fc5362"),STOP,12)
		4:
			_panel(1,s,[0.274,0.654,0.801,0.763,0.801,0.715,0.406,0.633],0.034,LENS,TAIL)
			_panel(1,s,[0.801,0.763,0.938,0.723,0.913,0.612,0.801,0.715],0.034,LENS,TAIL)
			_band(1,s,0.615,0.797,0.646,0.689,0.030,0.039,LENS,TAIL)
		_:
			_band(1,s,0.407,0.80,0.733,0.750,0.092,0.038,LENS,TAIL)
			_band(1,s,0.80,0.952,0.750,0.724,0.097,0.038,LENS,TAIL)
			_band(1,s,0.466,0.766,0.725,0.741,0.029,0.043,INK)
	_panel(1,s,[0,0.312,0.516,0.362,0.47,0.117,0,0.125],0.030,CARBON)
	_panel(1,s,[0.516,0.362,0.943,0.402,0.987,0.172,0.47,0.117],0.074,NIGHT)
	if not detail:
		return
	_band(1,s,0.0,0.16,0.812,0.812,0.023,0.018,LENS,STOP)
	_band(1,s,0.536,0.803,0.606,0.612,0.014,0.040,ALLOY,METAL)
	_band(1,s,0.669,0.90,0.446,0.475,0.031,0.043,Color("ad1322"),TAIL)
	_panel(1,s,[0.0,0.336,0.49,0.353,0.573,0.280,0.0,0.242],0.044,INK)
	_panel(1,s,[0,0.152,0.491,0.145,0.991,0.186,0.972,0.161],0.092,GRAPHITE,METAL)
	for x in [0.127,0.291,0.466]:
		var q = _f(1,s,x,0.180,0.074)
		box(q,Vector3(0.024,0.151,0.128),RUBBER,MATTE,Basis(X,-0.25))
	if id == 5:
		_band(1,s,0.253,0.432,0.478,0.479,0.044,0.040,Color("287dff") if s < 0 else LENS,BLUE if s < 0 else RED)
	_exhaust(s)

func _exhaust(s: float) -> void:
	var x = [0.719,0.301,0.771,0.743,0.593,0.746][id]
	var p = _f(1,s,x,0.275 if id != 4 else 0.334,0.138)
	var oval = 1.48 if id in [0,2,4] else 1.0
	var segments = 6 if id == 4 else 16
	var u = X*oval
	ring(p-Z*0.126,u,Y,0.076,0.082,Z*0.15,GRAPHITE,METAL,segments,Z*0.126)
	ring(p,u,Y,0.060,0.082,Z,ALLOY,METAL,segments)
	ring(p-Z*0.002,u,Y,0.0,0.061,Z,NIGHT,MATTE,segments)
	ring(p-Z*0.001,u,Y,0.045,0.051,Z,GRAPHITE,METAL,segments)
	# Boost plumes collapse inside the chassis in the vertex shader when off.
	for i in range(8):
		var a = i*PI/4.0
		var b = a+PI/4.0
		var q = p+(u*cos(a)+Y*sin(a))*0.057
		var r = p+(u*cos(b)+Y*sin(b))*0.057
		tri(q,r,p+Z*(0.59 if i%2 == 0 else 0.54),Z,Color("258eff"),FIRE)
		tri(q+Z*0.02,r+Z*0.02,p+Z*0.269,Z,Color("86ecff"),FIRE)

func _badging() -> void:
	var p = _f(1,1,0.0,0.445,0.044)
	box(p,Vector3(0.511,0.172,0.047),CARBON)
	box(p+Z*0.025,Vector3(0.454,0.131,0.010),ALLOY if id != 5 else WHITE,METAL)
	box(p+Z*0.031-X*0.197,Vector3(0.056,0.128,0.006),Color("185bb2"))
	letters(["AZ-071","AZ-127","AZ-282","AZ-319","AZ-450","PA-018"][id],p+X*0.027+Z*0.036,X,Y,0.326,0.075,INK,MATTE,0.245)
	letters(BADGES[id],_f(1,1,0,0.637,0.041),X,Y,0.457 if id != 4 else 0.417,0.050,ALLOY,METAL,0.137)
	var badge = _f(-1,1,0,0.526 if id not in [2,5] else 0.524,0.052)
	for s in [-1.0,1.0]:
		tri(badge+Y*0.032+X*(s*0.074),badge+Y*0.019+X*(s*0.018),badge-Y*0.041,-Z,ALLOY,METAL)
		tri(badge+Y*0.014+X*s*0.047,badge+X*(s*0.081),badge-Y*0.041,-Z,CARBON)

func _side(s: float,z: float,y: float,d: float = 0.009) -> Vector3:
	var row = _section(s,z)
	for j in range(row.size()-1):
		if row[j].y >= y and row[j+1].y <= y:
			var t = inverse_lerp(row[j].y,row[j+1].y,y)
			return row[j].lerp(row[j+1],t)+s*X*d
	return Vector3(s*(_width(z)+d),y,z)

func _bonnet(s: float,z: float,f: float) -> Vector3:
	var row = _section(s,z)
	var j = 0 if f < 0.45 else (1 if f < 0.62 else 2)
	var t = inverse_lerp(absf(row[j].x),absf(row[j+1].x),f*_width(z))
	return row[j].lerp(row[j+1],t)+Y*0.009

func _trim(s: float) -> void:
	var a = front+radius+0.071
	var b = rear-radius-0.071
	var p = Vector3(s*(width-0.027),0.139,(a+b)*0.5)
	box(p,Vector3(0.139,0.062,b-a),CARBON)
	var x = X*s
	for axle in [front,rear]:
		var dz = -signf(axle)*0.145
		var brake = Vector3((width-0.045)*s,radius,axle+dz)
		box(brake,Vector3(0.023,0.167,0.054),Color("d62420") if id != 4 else AMBER)
		strip(brake+x*0.013-Y*0.048,brake+x*0.013+Y*0.048,0.011,x,ALLOY,METAL)
	quad(_side(s,a,0.256),_side(s,b,0.326),p+x*0.071+Z*(b-a)*0.5,p+x*0.071-Z*(b-a)*0.5,x,WHITE,COAT)
	strip(p+x*0.074-Z*(b-a)*0.476,p+x*0.074+Z*(b-a)*0.486,0.017,x,STEEL,METAL)
	# Fine door shut lines with a recessed handle.
	var door_a = maxf(a+0.122,cowl+0.138)
	var door_b = minf(b-0.189,rail_r+0.086)
	var top = hood-0.102
	for z in [door_a,door_b]:
		var last = _side(s,z,top)
		for t in [0.30,0.64,1.0]:
			var q = _side(s,z-0.058*t,lerpf(top,0.260,t))
			strip(last,q,0.010,x,INK)
			last = q
		strip(_side(s,z,top),_side(s,z-0.017,top+0.065),0.009,x,INK)
	var handle = _side(s,door_b-0.139,top-0.042,0.014)
	box(handle,Vector3(0.021,0.038,0.170),CARBON)
	box(handle+x*0.014+Y*0.006,Vector3(0.006,0.012,0.130),STEEL,METAL)
	if id in [0,3,4]:
		var aft = b-0.035
		var z0 = aft-(0.428 if id == 4 else 0.259)
		var q0 = _side(s,z0,0.362,0.048)
		var q1 = _side(s,aft,0.613,0.037)
		var q2 = _side(s,aft+0.014,0.292,0.059)
		var q3 = _side(s,z0-0.397,0.268,0.052)
		quad(q0,q1,q2,q3,x,INK)
		strip(q0+x*0.002,q1+x*0.002,0.026,x,GRAPHITE,METAL)
		strip(q2+x*0.008,q3+x*0.008,0.045,x,WHITE,COAT)
		for i in range(2):
			var t = 0.39+0.24*i
			strip(q0.lerp(q3,t)+x*0.009,q1.lerp(q2,t)+x*0.009,0.012,x,GRAPHITE)
	# Bonnet seam traced along the shoulder. A matching stripe wraps the Vanta.
	var last = _bonnet(s,-length+0.042,0.444)
	var start = -length+0.042
	for j in range(1,8):
		var z = lerpf(start,cowl-0.036,j/7.0)
		var q = _bonnet(s,z,lerpf(0.444,0.632,j/7.0))
		strip(last,q,0.009,Y,Color("3e303a"))
		if id == 2:
			var prev = lerpf(start,cowl-0.036,(j-1)/7.0)
			_stripe(_bonnet(s,prev,0.0),_bonnet(s,prev,0.44),_bonnet(s,z,0.0),_bonnet(s,z,0.44))
		last = q
	if id in [0,2,3,4]:
		var z0 = -length+0.400
		var z1 = minf(z0+0.451,cowl-0.117)
		var f = 0.252 if id != 2 else 0.325
		var v0 = _bonnet(s,z0,f)
		var v1 = _bonnet(s,z0+0.068,f+0.117)
		var v2 = _bonnet(s,z1,f+0.160)
		var v3 = _bonnet(s,z1-0.025,f+0.028)
		quad(v0,v1,v2,v3,Y,CARBON)
		for i in range(3):
			var t = 0.24+i*0.215
			strip(v0.lerp(v3,t)+Y*0.010,v1.lerp(v2,t)+Y*0.010,0.032,Y,INK)
	if id == 1:
		var q = Vector3(0,_height(front)+0.054,front)
		quad(q,q+x*0.290,q+x*0.308+Z*0.23-Y*0.030,q+Z*0.23-Y*0.030,Y,WHITE,COAT)
		quad(q,q+x*0.290,q+x*0.282-Y*0.048,q-Y*0.048,-Z,NIGHT)
		tri(q+x*0.290,q+x*0.282-Y*0.061,q+x*0.308+Z*0.23-Y*0.030,x,WHITE,COAT)
	_mirror(s)

func _mirror(s: float) -> void:
	var x = X*s
	var p = Vector3(s*(width+0.029),hood+0.154,lerpf(cowl,rail_f,0.328))
	strip(p-x*0.221-Y*0.080,p-x*0.004-Y*0.017,0.052,Z,CARBON)
	strip(p-x*0.220-Y*0.080,p-x*0.004-Y*0.017,0.054,Y,CARBON)
	var a = p-x*0.093
	var b = p+x*0.092
	quad(a+Y*0.041,b+Y*0.044,b-Y*0.048,a-Y*0.045,Z,CARBON)
	quad(a+x*0.013+Y*0.030+Z*0.003,b-x*0.013+Y*0.033+Z*0.003,b-x*0.013-Y*0.035+Z*0.003,a+x*0.013-Y*0.035+Z*0.003,Z,Color("a6c3d4"),GLASS)
	var q = p-Z*0.101
	quad(a+Y*0.041,b+Y*0.044,q+x*0.061+Y*0.030,q-x*0.071+Y*0.018,Y,WHITE,COAT)
	quad(a-Y*0.045,b-Y*0.048,q+x*0.061+Y*0.030,q-x*0.071+Y*0.018,-Z,WHITE,COAT)
	tri(b-Y*0.048,b+Y*0.044,q+x*0.061+Y*0.030,x,WHITE,COAT)
	tri(a-Y*0.045,a+Y*0.041,q-x*0.071+Y*0.018,-x,CARBON)
	strip(b-Y*0.011+x*0.005,q+x*0.064+Y*0.029,0.013,x,ALLOY,METAL)

func _lip() -> void:
	for s in [-1.0,1.0]:
		var a = Vector3(0,tail+0.005,length-0.173)
		var b = Vector3(width*0.882*s,tail-0.009,length-0.241)
		var c = Vector3(width*0.885*s,tail+0.042,length-0.045)
		var d = Vector3(0,tail+0.049,length+0.037)
		quad(a,b,c,d,Y,WHITE,COAT)
		quad(d,c,c-Y*0.037,d-Y*0.042,Z,CARBON)
		tri(b,c,c-Y*0.037,X*s,WHITE,COAT)
		strip(d+Y*0.003,c+Y*0.003,0.022,Y,GRAPHITE,METAL)

func _wing(upgrade: bool) -> void:
	var hatch = id == 1
	var y = roof+0.049 if hatch else tail+(0.290 if upgrade else 0.166)
	var z = rail_r+0.196 if hatch else length-0.221
	var w = width*(0.844 if hatch else 0.975)
	var tint = CARBON if upgrade else WHITE
	var finish = MATTE if upgrade else COAT
	var p = Vector3(0,y,z)
	for s in [-1.0,1.0]:
		var post = p+X*s*w*0.588
		var h = (0.123 if hatch else y-tail+0.023)
		if detail:
			box(post-Y*h*0.48-Z*0.048,Vector3(0.043,h,0.123),CARBON,MATTE,Basis(X,0.286))
			box(p+X*s*w,Vector3(0.025,0.132,0.303),tint,finish,Basis(X,-0.124))
		else:
			quad(post-Z*0.072,post+Z*0.057,post-Y*h,post-Y*h-Z*0.120,X*s,CARBON)
		var edge = p+X*s*w+Y*0.020
		quad(p-Z*0.115,edge-Z*0.106,edge+Z*0.114+Y*0.027,p+Z*0.121+Y*0.036,Y,tint,finish)
		quad(p+Z*0.121+Y*0.036,edge+Z*0.114+Y*0.027,edge+Z*0.114-Y*0.014,p+Z*0.121-Y*0.009,Z,tint,finish)
		if detail:
			strip(p+Y*0.036+Z*0.123,edge+Y*0.026+Z*0.116,0.010,Z,WHITE,COAT)

func _patrol() -> void:
	var p = Vector3(0,roof+0.086,0.129)
	box(p-Y*0.044,Vector3(1.096,0.051,0.212),INK)
	box(p,Vector3(0.214,0.096,0.205),GRAPHITE)
	for s in [-1.0,1.0]:
		var color = Color("227aff") if s < 0.0 else LENS
		var flash = BLUE if s < 0.0 else RED
		box(p+X*s*0.330,Vector3(0.433,0.081,0.196),color,flash)
		_band(-1,s,0.048,0.321,0.399,0.393,0.053,0.062,color,flash)
		var q = Vector3(s*(width-0.021),0.544,0.0)
		quad(q-Z*0.835+Y*0.195,q+Z*0.835+Y*0.195,q+Z*0.832-Y*0.211,q-Z*0.835-Y*0.211,X*s,WHITE)
		if detail:
			letters("POLICE",q+X*s*0.013,-Z*s,Y,1.129,0.176,Color("102343"),MATTE,0.228)
			box(Vector3(s*0.386,0.421,-length-0.103),Vector3(0.068,0.458,0.127),INK)
			box(p+X*s*0.334+Y*0.043,Vector3(0.461,0.014,0.208),CARBON)
	if detail:
		box(Vector3(0,0.369,-length-0.134),Vector3(0.828,0.069,0.066),CARBON)

func _interior() -> void:
	var base = Vector3(0,hood+0.036,cowl+0.188)
	var shelf = Vector3(0,_height(deck)+0.043,deck-0.176)
	var w = X*width*0.716
	quad(base-w,base+w,shelf+w,shelf-w,Y,INK)
	box(base+Z*0.152,Vector3(width*1.251,0.076,0.309),CARBON)
	box(shelf-Z*0.121,Vector3(width*1.290,0.031,0.264),CARBON)
	var seat_z = lerpf(rail_f,rail_r,0.61)
	var top = roof-0.097
	var shoulder = top-0.108
	for s in [-1.0,1.0]:
		var a = Vector3(s*0.337,_height(seat_z)+0.014,seat_z-0.066)
		var b = Vector3(s*0.337,shoulder,seat_z+0.037)
		var h = Vector3(s*0.337,top,seat_z+0.069)
		quad(a-X*0.193,a+X*0.193,b+X*0.167,b-X*0.167,-Z,GRAPHITE)
		quad(b-X*0.167,b+X*0.167,h+X*0.108,h-X*0.108,-Z,CARBON)
		for sign_x in [-1.0,1.0]:
			var u = X*sign_x
			quad(a+u*0.193,a+u*0.219-Z*0.126,b+u*0.206-Z*0.095,b+u*0.167,u,CARBON)
			strip(a+u*0.167-Z*0.010,b+u*0.142-Z*0.008,0.021,-Z,WHITE,COAT)
			strip(b+u*0.142-Z*0.008,h+u*0.101-Z*0.006,0.021,-Z,WHITE,COAT)
			box(b+u*0.071-Y*0.012-Z*0.006,Vector3(0.087,0.037,0.018),INK)
	var p = base+Vector3(-0.322,0.082,0.279)
	var up = Vector3(0,0.95,-0.312)
	ring(p,X,up,0.116,0.137,Z,INK,MATTE,22)
	strip(p-X*0.127,p+X*0.127,0.035,Z,CARBON)
	box(p,Vector3(0.092,0.075,0.045),INK)
