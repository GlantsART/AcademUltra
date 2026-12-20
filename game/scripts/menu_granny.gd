extends "res://scripts/menu_sculpt.gd"
## Модели крупного плана. У всех трёх свои пропорции и поза, общие детали кроя.
enum { RED, GREEN, BLUE }
const WOOL := ["692034","414847","243b66"]
const TRIM := ["401424","242d2e","142442"]
const SKIN := "b98066"
var variant: int

func make(id: int) -> Dictionary:
	variant = id
	region_start = id*6
	origin = [Vector2(1110,325),Vector2(1297,312),Vector2(1461,349)][id]
	ratio = [1.0,0.74,0.95][id]
	_coat()
	_face()
	_lead_leg()
	_back_leg()
	_left_arm()
	_right_arm()
	return parts

func _coat() -> void:
	begin("torso",Vector3(0,78,42))
	var low := 31 if variant == GREEN else 0
	var color: String = WOOL[variant]
	var trim: String = TRIM[variant]
	# Приталенное пальто, пояс, расклешённый подол и ворот.
	loft([[0,86,38,40,24],[0,94,32,61,36],[0,122,27,60,46],
		[-3,159,14,53,41],[-4,183+low,3,58,46],[-9,208+low,0,72,57]],color,16)
	loft([[-4,163+low,10,55,44],[-4,172+low,8,56,45]],trim,16)
	_hem(low,color,trim)
	loft([[0,80,42,24,21],[0,108,43,37,27]],trim,14,0.0)
	loft([[0,77,42,18,17],[0,83,42,20,18]],"461626",12,0.0)
	if variant == GREEN:
		for i in 15:
			var a := TAU*i/15
			oval(Vector3(48*cos(a),102+20*sin(a),39+37*sin(a)),Vector3(16,18,16),"887773",1.0,false,7)
	else:
		loft([[0,87,29,43,36],[0,96,30,53,40],[0,106,30,48,42]],trim,14,0.0)
	# Задний шов и хлястик с латунными пуговицами.
	tube(Vector3(0,99,-8),Vector3(-5,176+low,-39),2,trim)
	tube(Vector3(-5,176+low,-39),Vector3(-10,258+low,-63),2,trim)
	tube(Vector3(-31,170+low,-31),Vector3(22,170+low,-31),6,trim)
	for x in [-28,18]:
		oval(Vector3(x,170+low,-37),Vector3(4,4,2),"bc8642",0)
	finish()

func _hem(low: int, color: String, trim: String) -> void:
	# Мягкие складки над вынесенным вперёд бедром, кант и тёмная внутренняя сторона.
	var top := 208 + low
	var prev := PackedVector3Array()
	var center := world(Vector3(-9,top,0))
	for band in 5:
		var ring := PackedVector3Array()
		for i in 24:
			var a := TAU*i/24
			var fold := cos(a*8)
			var rise := pow(maxf(0,cos(a-(1.25 if variant==GREEN else 2.03))),8)
			var hem := top + 60 + 5*sin(3*a) - rise*31 + 3*fold
			var amount: float = [0,0.55,0.96,1,0][band]
			var radius := lerpf(72,87+4*fold,amount) - (6 if band>=3 else 0)
			var p := Vector3(-9+cos(a)*radius,lerpf(top-3,hem,amount),sin(a)*radius*0.8)
			ring.append(world(p))
		if band == 3:
			points.append_array(ring)
		if band>0:
			var shade := Color(color if band<3 else trim).srgb_to_linear()
			if band == 4:
				shade *= 0.32
			for i in ring.size():
				var k := (i+1)%ring.size()
				_triangle(prev[i],prev[k],ring[i],center,shade,1.0 if band<3 else 0.0)
				_triangle(ring[i],prev[k],ring[k],center,shade,1.0 if band<3 else 0.0)
		prev = ring
	loft([[-9,top,0,70,55],[-9,top+4,0,69,54]],"1c1221",16,0,false,false)
	for x in [-40,32]:
		oval(Vector3(x,top+10,0),Vector3(26,22,28),"38212b",0)

func _face() -> void:
	var dy := [0,10,7][variant] as int
	begin("head",Vector3(0,99+dy,69))
	loft([[0,82+dy,68,18,16],[0,101+dy,67,18,17]],SKIN,12,0.0)
	loft([[-4,20+dy,77,27,28],[-4,37+dy,80,37,39],[-3,63+dy,84,36,38],
		[-2,86+dy,90,29,30],[0,106+dy,94,19,22],[1,113+dy,96,10,14]],SKIN,16)
	# Скулы, надбровные дуги, нос, уши и выбившиеся из-под шапки седые волосы.
	for s in [-1,1]:
		oval(Vector3(-3+37*s,64+dy,82),Vector3(6,12,9),SKIN)
		oval(Vector3(-2+21*s,74+dy,111),Vector3(12,10,7),"ad6c56")
		oval(Vector3(-2+17*s,62+dy,118),Vector3(12,10,7),"ceb595")
		oval(Vector3(-3+34*s,46+dy,77),Vector3(6,14,15),"81767a")
	loft([[-2,54+dy,118,3,3],[-3,73+dy,126,6,8],[-3,79+dy,127,8,7],
		[-3,83+dy,122,6,5]],"b86d53",8,1,false,false)
	oval(Vector3(-3,95+dy,114),Vector3(16,12,6),"37161d")
	oval(Vector3(-4,53+dy,60),Vector3(39,41,35),"90868a",0.0,true,14)
	match variant:
		RED:
			loft([[-9,1,73,10,11],[-8,8,73,28,31],[-6,23,74,38,43],
				[-6,36,74,42,46],[-6,44,74,40,43]],"892132",16)
			loft([[-6,29,74,42,46],[-6,41,74,43,47]],"621424",16)
			oval(Vector3(-6,49,41),Vector3(39,42,33),"731a2c",0,true)
			for i in 8:
				var a := PI + PI*(i+0.5)/8
				oval(Vector3(-6+43*cos(a),35,74+47*sin(a)),Vector3(4,5,4),"cc8644",0,false,5)
			for s in [-1,1]:
				oval(Vector3(16*s,81,16),Vector3(15,12,12),"982036",0)
				tube(Vector3(3*s,83,20),Vector3(20*s,119,14),7,"7d1929")
		GREEN:
			oval(Vector3(0,65,35),Vector3(29,26,25),"827478",0,true)
			loft([[7,2,77,12,18],[5,8,77,34,36],[4,23,76,47,48],
				[3,33,77,47,45],[0,43,78,37,40]],"39223c",16)
			loft([[0,39,78,39,41],[0,45,78,38,40]],"221524",16)
			for s in [-1,1]:
				tube(Vector3(34*s,65,122),Vector3(38*s,58,78),2,"483633")
				for i in 12:
					var p := Vector3(18*s,71,127)
					var a := TAU*i/12
					var b := TAU*(i+1)/12
					tube(p+Vector3(cos(a),sin(a),0)*14,p+Vector3(cos(b),sin(b),0)*14,1.8,"433337",1)
		BLUE:
			oval(Vector3(0,54,34),Vector3(32,26,26),"988887",0,true)
			oval(Vector3(-2,30,73),Vector3(39,22,39),"928280",0)
			for i in 9:
				var a := TAU*i/9
				var p := Vector3(35*cos(a),24+6*cos(a*3),77+39*sin(a))
				oval(p,Vector3(16,14,15),"a82b37",1,true,8)
				loft([[p.x-4,p.y-12,p.z,13,13],[p.x+4,p.y+12,p.z,13,13]],"b73539",8,1,false,false)
	finish()

func _lead_leg() -> void:
	var back := variant == GREEN
	var x := 15 if back else -46
	var y := [230,270,236][variant] as int
	var knee := -1 if back else -67
	var ankle := [-91,-11,-76][variant] as int
	var sole := [434,441,427][variant] as int
	var boot := "413139" if not back else "302633"
	var edge := ["67424a","413444","96425e"][variant] as String
	begin("leg_l",Vector3(x+3,y-18,8))
	loft([[x+3,y-18,8,23,24],[x,y+16,38,22,23],[knee,sole-120,90,20,21],
		[knee,sole-102,93,20,21]],"a57c68" if not back else "503d42")
	loft([[knee,sole-122,86,25,26],[knee,sole-108,90,27,26]],edge)
	loft([[knee,sole-108,90,24,24],[ankle+2,sole-51,99,21,22],
		[ankle,sole-25,100,25,25]],boot)
	loft([[ankle,sole-64,96,24,25],[ankle,sole-51,97,26,27]],edge)
	loft([[ankle,sole-50,106,22,27],[ankle-2,sole-36,121,27,46],
		[ankle-2,sole-12,121,24,48]],"332431",14)
	loft([[ankle-2,sole-16,121,25,49],[ankle-2,sole-4,121,23,48],
		[ankle-2,sole,121,19,43]],"161420",14)
	for z in range(86,162,14):
		tube(Vector3(ankle-18,sole,z),Vector3(ankle+15,sole,z),3,"231f2b")
	finish()

func _back_leg() -> void:
	var x := [41,-54,27][variant] as int
	var y := [277,310,270][variant] as int
	var end := [346,361,312][variant] as int
	var dx := 9 if variant == RED else -4
	begin("leg_r",Vector3(x-4,y-49,-22))
	loft([[x-4,y-49,-22,23],[x,y,-67,21],[x+dx,y+19,-92,19]],
		"926a5a" if variant != GREEN else "473640")
	loft([[x+dx,y+10,-90,23],[x+dx,end-21,-183,18],[x+dx,end-9,-215,19]],"382939")
	loft([[x+dx,y+10,-90,24],[x+dx,y+18,-106,24]],"563946")
	oval(Vector3(x+dx,end-17,-225),Vector3(19,18,37),"241b25",1,true)
	loft([[x+dx,end-12,-224,18,37],[x+dx,end,-224,16,34]],"191522")
	finish()

func _sleeve(a: Vector3, elbow: Vector3, wrist: Vector3) -> void:
	loft([[a.x,a.y,a.z,25],[elbow.x,elbow.y,elbow.z,21],
		[wrist.x,wrist.y,wrist.z,15]],WOOL[variant],12,1,true)
	var cuff := wrist.lerp(elbow,0.19)
	loft([[cuff.x,cuff.y,cuff.z,18],[wrist.x,wrist.y,wrist.z,17]],TRIM[variant],12,1,true)
	oval(elbow,Vector3(19,19,18),WOOL[variant])
	oval(wrist,Vector3(14,15,17),SKIN)

func _hand(p: Vector3, grip := false) -> void:
	oval(p,Vector3(16,17,13),SKIN,1,true)
	for i in 4:
		var finger := p+Vector3(-10+7*i,2,7)
		tube(finger, finger+Vector3(-2,12 if grip else 20-i,3),4,SKIN,1)
	oval(p+Vector3(-12,6,7),Vector3(6,10,6),SKIN)

func _left_arm() -> void:
	var shoulder := Vector3(-54,106 if variant == GREEN else 96,30)
	begin("arm_l",shoulder)
	match variant:
		RED:
			_sleeve(shoulder,Vector3(-99,82,65),Vector3(-93,38,108))
			_hand(Vector3(-92,25,119),true)
			collider()
			tube(Vector3(-110,42,122),Vector3(-5,-57,136),6,"915227",1,true)
			loft([[-79,12,126,13],[-73,7,127,19],[-31,-33,132,19],
				[-22,-41,134,15]],"a2602d",12,1,true)
		GREEN:
			_sleeve(shoulder,Vector3(-108,87,70),Vector3(-94,42,106))
			_hand(Vector3(-95,27,119),true)
			collider()
			tube(Vector3(-128,82,119),Vector3(-22,-89,126),5,"563c2d",1,true)
			for i in 8:
				var a := -PI*0.83+i*PI/8
				var b := a+PI/8
				var p := Vector3(-12,-79,126)
				tube(p+Vector3(cos(a),sin(a),0)*14,p+Vector3(cos(b),sin(b),0)*14,4.6,"583c30",1,true)
		BLUE:
			_sleeve(shoulder,Vector3(-79,91,6),Vector3(-94,120,-22))
			_hand(Vector3(-96,135,-31))
	finish()

func _right_arm() -> void:
	var shoulder := Vector3(55,117 if variant == GREEN else 103,30)
	begin("arm_r",shoulder)
	match variant:
		RED:
			_sleeve(shoulder,Vector3(84,102,5),Vector3(104,142,-30))
			_hand(Vector3(116,160,-40))
		GREEN:
			_sleeve(shoulder,Vector3(93,125,2),Vector3(122,152,-36))
			oval(Vector3(133,163,-47),Vector3(15,18,12),SKIN,0,true)
		BLUE:
			_sleeve(shoulder,Vector3(96,103,76),Vector3(125,130,113))
			_hand(Vector3(135,149,122),true)
			collider()
			_bag()
	finish()

func _bag() -> void:
	# Корзина с авоськой. Верёвки обхватывают содержимое со всех сторон.
	var center := Vector3(154,252,128)
	oval(center,Vector3(49,48,44),"834323",1,true,12)
	for s in [-1,1]:
		tube(Vector3(138,156,127),Vector3(152+s*42,221,125),2.1,"704124")
	for i in 10:
		var a := TAU*i/10
		for s in [-1,1]:
			var last := Vector3.ZERO
			for j in 5:
				var t := (j-2)*0.61
				var angle: float = a+s*t*0.94
				var p := center+Vector3(54*cos(t)*sin(angle),52*sin(t),50*cos(t)*cos(angle))
				if j > 0:
					tube(last,p,1.65,"794728")
				last = p
