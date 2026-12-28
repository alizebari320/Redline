extends "res://car_mesh.gd"
## Wheel geometry is shared across vehicle types. Local X is the axle; the
## radial axes are normalized to the individual model's rolling radius.

func wheel(style: int) -> ArrayMesh:
	var spoke = [Color("c5cbd0"),Color("d5a469"),Color("495567"),Color("e4ecf2")][style]
	var n = 32
	var lip = X*0.137
	ring(-X*0.124,Y,Z,0.0,0.936,-X,RUBBER,MATTE,n)
	ring(-X*0.124,Y,Z,0.936,0.997,-X*0.55,RUBBER,MATTE,n,X*0.025)
	ring(-X*0.099,Y,Z,0.997,0.997,Vector3.ZERO,RUBBER,MATTE,n,X*0.198)
	ring(X*0.099,Y,Z,0.997,0.940,X*0.7,RUBBER,MATTE,n,X*0.028)
	ring(X*0.127,Y,Z,0.940,0.829,X*2.0,CARBON,MATTE,n,X*0.007)
	ring(X*0.134,Y,Z,0.755,0.830,X,RUBBER,MATTE,n)
	ring(X*0.135,Y,Z,0.776,0.790,X,GRAPHITE,MATTE,n)
	for j in range(n):
		var t = j*TAU/n
		var r = Y*cos(t)+Z*sin(t)
		var tangent = X.cross(r)
		var p = r*0.996
		for side in [-1.0,1.0]:
			var q = p+X*side*0.100+tangent*0.055
			quad(p-tangent*0.011,p+tangent*0.011,q+tangent*0.010,q-tangent*0.010,r,INK)
	# Deep barrel, brushed rotor, drilled vents and a stepped polished rim.
	ring(X*0.078,Y,Z,0.0,0.758,X,NIGHT_RIM,MATTE,n)
	ring(X*0.078,Y,Z,0.709,0.730,X*0.34,GRAPHITE,MATTE,n,X*0.059)
	ring(X*0.081,Y,Z,0.246,0.590,X,STEEL,METAL,n)
	ring(X*0.082,Y,Z,0.246,0.359,X,GRAPHITE,METAL,n)
	ring(lip,Y,Z,0.695,0.757,X,spoke,METAL,n)
	ring(lip+X*0.002,Y,Z,0.738,0.757,X,ALLOY,METAL,n)
	for j in range(20):
		var t = j*TAU/20.0
		var r = Y*cos(t)+Z*sin(t)
		var u = X.cross(r)
		var p = r*0.535+X*0.084
		quad(p-r*0.025,p+u*0.018,p+r*0.025,p-u*0.018,X,CARBON)
	var count = [5,7,10,6][style]
	for j in range(count):
		var t = j*TAU/count
		var r = Y*cos(t)+Z*sin(t)
		var u = X.cross(r)
		var p = r*0.162+X*0.119
		var q = r*0.401+X*0.131
		var h = 0.092 if style != 2 else 0.057
		quad(p-u*h,p+u*h,q+u*(h*0.71),q-u*(h*0.71),X,spoke,METAL)
		quad(p-u*h-X*0.021,p-u*h,q-u*(h*0.71),q-u*(h*0.71)-X*0.023,-u,GRAPHITE,METAL)
		for side in ([-1.0,1.0] if style in [0,3] else [1.0]):
			var bend = side * [0.265,0.078,0.233,0.351][style]
			var outer = (r*cos(bend)+u*sin(bend))*0.725+X*0.137
			var hub = q + u*(side*0.024 if style in [0,3] else 0.0)
			var w = 0.044 if style != 1 else 0.067
			quad(hub-u*w,hub+u*w,outer+u*w,outer-u*w,X,spoke,METAL)
			quad(hub-u*w-X*0.036,hub-u*w,outer-u*w,outer-u*w-X*0.026,-u,GRAPHITE,METAL)
			quad(hub+u*w,hub+u*w-X*0.036,outer+u*w-X*0.026,outer+u*w,u,GRAPHITE,METAL)
	ring(X*0.123,Y,Z,0.0,0.201,X,spoke,METAL,16)
	ring(X*0.126,Y,Z,0.0,0.109,X,CARBON,MATTE,16)
	ring(X*0.128,Y,Z,0.075,0.096,X,ALLOY,METAL,12)
	for j in range(5):
		var t = j*TAU/5.0
		var r = Y*cos(t)+Z*sin(t)
		ring(r*0.149+X*0.126,Y,Z,0,0.026,X,INK,MATTE,6)
	return mesh()

const NIGHT_RIM = Color("0a0d14")
const STITCH = [Color("ff4335"),Color("4cb8ff"),Color("ff9824"),Color("db73fc"),Color("2df2ce"),Color("96caff")]

func cockpit(id: int) -> ArrayMesh:
	var accent = STITCH[id]
	var back = Vector3(0,-0.414,-0.823)
	var gauge = Vector3(0,-0.412,-0.664)
	var wheel_p = Vector3(0,-0.375,-0.434)
	var upper = Vector3(0,0.973,-0.231)
	var forward = X.cross(upper)
	for s in [-1.0,1.0]:
		var x = s*X
		var outer = back+x*1.37-Y*0.022+Z*0.093
		quad(back,outer,outer+Z*0.199-Y*0.050,back+Z*0.204-Y*0.035,Y,GRAPHITE)
		quad(back+Z*0.204-Y*0.035,outer+Z*0.199-Y*0.050,outer+Z*0.199-Y*0.431,back+Z*0.204-Y*0.431,Z,CARBON)
		strip(back+Z*0.209-Y*0.041,outer+Z*0.205-Y*0.057,0.006,Z,accent,LED)
		var q = gauge+x*0.159
		var end = q+x*0.179-Y*0.067
		quad(q+Y*0.062,q+Y*0.062-Z*0.151,end-Z*0.093,end,Y,GRAPHITE)
		quad(q+Y*0.062,end,end-Y*0.178,q-Y*0.208,Z,CARBON)
		quad(q+Y*0.062,gauge+Y*0.101,gauge+Y*0.101-Z*0.12,q+Y*0.062-Z*0.151,Y,CARBON)
		quad(q+Y*0.062,gauge+Y*0.101,gauge-Y*0.193,q-Y*0.208,Z,INK)
		strip(gauge+Y*0.099+Z*0.004,q+Y*0.061+Z*0.004,0.005,Z,STEEL,METAL)
		for j in range(3):
			var p = q+Z*0.007-Y*(0.023+j*0.015)
			strip(p+x*0.016,p+x*0.127-Y*0.011,0.009,Z,INK)
		# Paddles, grip inserts and the two brushed-metal wheel spokes.
		box(wheel_p+x*0.131-Z*0.053+Y*0.015,Vector3(0.042,0.146,0.016),STEEL,METAL,Basis(Z,-s*0.18))
		var arm = wheel_p+x*0.152-Y*0.001
		quad(wheel_p+Y*0.016,arm+Y*0.038,arm-Y*0.010,wheel_p-Y*0.054,Z,CARBON)
		strip(wheel_p+Z*0.009+Y*0.015,arm+Y*0.036+Z*0.009,0.009,Z,STEEL,METAL)
	var face = gauge+Z*0.009
	ring(face,X,Y,0.0,0.092,Z,NIGHT_RIM,MATTE,40)
	ring(face+Z*0.003,X,Y,0.084,0.088,Z,GRAPHITE,METAL,40)
	for j in range(33):
		var t = lerpf(-2.18,2.18,j/32.0)
		var r = Y*cos(t)+X*sin(t)
		var p = face+Z*0.006
		var color = accent if j >= 25 else ICE
		strip(p+r*(0.064 if j%4 == 0 else 0.072),p+r*0.080,0.0037 if j%4 == 0 else 0.002,Z,color,LED)
	for j in range(7):
		var q = face+X*(j-3)*0.011+Y*0.033+Z*0.007
		strip(q-Y*0.003,q+Y*0.003,0.007,Z,accent if j < 4 else STEEL,LED)
	letters(["S1","RS","GT","X","R","PA"][id],face+Z*0.008,X,Y,0.042,0.020,ICE,LED)
	# Sculpted rim and twelve-o'clock marker. The feet stay below the frustum.
	ring(wheel_p,X,upper,0.153,0.184,forward,INK,MATTE,48)
	ring(wheel_p+forward*0.001,X,upper,0.157,0.181,forward,CARBON,MATTE,48)
	ring(wheel_p+forward*0.002,X,upper,0.158,0.160,forward,accent,LED,48)
	ring(wheel_p+Z*0.016,X,upper,0,0.078,forward,INK,MATTE,24)
	strip(wheel_p+upper*0.153+forward*0.004,wheel_p+upper*0.185+forward*0.004,0.019,forward,accent,LED)
	return mesh()
