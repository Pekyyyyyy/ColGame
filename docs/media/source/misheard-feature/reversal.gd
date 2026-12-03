extends Node2D

var arena := ColGameMatch.new()
var cam := Camera2D.new()
var bodies: Array[Node] = []
var n := 0
var pig: PlayerActor
var rabbit: PlayerActor
var dog: PlayerActor
var monkey: PlayerActor
var playable := false

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	var layout := ArenaLayout.new()
	layout.bounds = Rect2(0,0,1050,740)
	layout.player_spawns.assign([Vector2(305,350),Vector2(378,432),Vector2(525,277),Vector2(224,245)])
	layout.platforms.assign([Rect2(398,175,82,51),Rect2(145,420,75,50)])
	var stone := PackedVector2Array([Vector2(618,255),Vector2(655,250),Vector2(673,274),Vector2(641,285),Vector2(602,277)])
	var hedge := PackedVector2Array([Vector2(286,423),Vector2(317,413),Vector2(330,432),Vector2(299,444),Vector2(274,436)])
	layout.obstacle_polygons.assign([stone,hedge])
	layout.obstacle_flags = PackedByteArray([6,1])
	arena.rules = preload("res://resources/default_rules.tres").duplicate(true)
	arena.rules.zone_enabled = false
	arena.rules.environment_enabled = false
	arena.rules.rear_hit_required = true
	add_child(arena)
	arena.build([1,2,3,4],1,false,layout,{1:{"character":0},2:{"character":2},3:{"character":1},4:{"character":3}})
	arena.world.frame.pickups.assign([{"kind":FieldItemRules.Kind.CAN,"position":Vector2(305,350)}])
	arena.start_tick = 0
	bodies.assign([arena.world])
	bodies.append_array(arena.actors)
	pig=arena.actors[0]
	rabbit=arena.actors[1]
	dog=arena.actors[2]
	monkey=arena.actors[3]
	add_child(cam)
	cam.position=Vector2(385,331)
	cam.zoom=Vector2.ONE*2.5
	cam.make_current()
	if "--pov" in OS.get_cmdline_user_args():
		var eyes := LocalPerception.new()
		arena.add_child(eyes)
		eyes.initialize(arena)
		eyes.camera.make_current()
	playable = true

func move_to(a: PlayerActor, point: Vector2, pace := 1.0) -> void:
	var v: Vector2 = point - a.direct_state.transform.origin
	a.command.movement = v.normalized()*pace if v.length()>2.0 else Vector2.ZERO

func _physics_process(_delta: float) -> void:
	n+=1
	if not playable or n<4: return
	NetworkTime._tick=n
	pig.command.aim=Vector2.RIGHT
	rabbit.command.aim=Vector2.RIGHT
	dog.command.aim=Vector2.RIGHT
	monkey.command.aim=Vector2.LEFT
	if n==57: pig.command.interact_sequence+=1
	if n<125:
		move_to(dog,Vector2(630,235))
		move_to(monkey,Vector2(135,248))
	if n>116 and n<226:
		move_to(rabbit,Vector2(385,350))
	if n>=226:
		rabbit.command.movement=Vector2.ZERO
	if n==254: pig.command.dash_sequence+=1
	arena.bot_acoustics.capture(arena,n)
	ColGamePhysicsDriver.advance_space(bodies,get_world_2d().space,1.0/60,n)
	arena._resolve_contacts(n)
	for a in arena.actors: a._view_position=a.direct_state.transform.origin
	for ev in arena.events.get(n,[]):
		if "--pov" in OS.get_cmdline_user_args(): arena._confirm_event(ev)
		if ev.type in ["item_use","can_step","impact","charge","death","knockout"]:
			print("CUE ",n," ",ev.type," ",ev.get("actor",0)," ",ev.get("target",0))
	if n==225: print("MARKER ",pig._view_position," ",rabbit._view_position)
	if n<55:
		cam.position=Vector2(379,328)
		cam.zoom=Vector2.ONE*2.45
	elif n<175:
		var f:=smoothstep(55.0,160.0,n)
		cam.position=Vector2(379,328).lerp(Vector2(445,332),f)
		cam.zoom=Vector2.ONE*lerpf(2.45,3.3,f)
	else:
		var f:=smoothstep(175.0,245.0,n)
		cam.position=Vector2(445,332).lerp(Vector2(373,333),f)
		cam.zoom=Vector2.ONE*lerpf(3.3,4.2,f)
		if n>287:
			var k:=smoothstep(287.0,324.0,n)
			cam.position.x+=100.0*k
	if n>=390: get_tree().quit()
