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
