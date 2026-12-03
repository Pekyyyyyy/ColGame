extends Node2D
var game := ColGameMatch.new()
var n:=0
var runner: PlayerActor
var pack: Array[Node]=[]
func _ready() -> void:
	var layout: ArenaLayout = preload("res://resources/maps/map_library_generator.tres").layout_at(0).duplicate(true)
	var foot:=layout.ladder_position(0,1,false)
	layout.player_spawns.assign([foot+Vector2(0,44), foot+Vector2(112,12),foot+Vector2(-115,31),foot+Vector2(75,73)])
	game.rules=preload("res://resources/default_rules.tres").duplicate(true)
	game.rules.environment_enabled=false
	game.rules.zone_enabled=false
	add_child(game)
	game.build([1,2,3,4],1,false,layout,{1:{"character":1},2:{"character":0},3:{"character":2},4:{"character":3}})
	game.start_tick=0
	runner=game.actors[0]
	var view:=LocalPerception.new()
	game.add_child(view)
	view.initialize(game)
	view.camera.make_current()
	pack.assign([game.world])
	pack.append_array(game.actors)
func _physics_process(_dt:float) -> void:
	n+=1
	if n<4:return
	NetworkTime._tick=n
	runner.command.aim=Vector2.from_angle(lerpf(-.6,-PI*.5,smoothstep(6.,43.,n)))
	runner.command.movement=Vector2.UP if n<52 else Vector2.ZERO
	if n==54:runner.command.interact_sequence=1
	for i in range(1,4):
		game.actors[i].command.movement=Vector2.from_angle(i*1.8+n*.014)*.8
		game.actors[i].command.aim=game.actors[i].command.movement.normalized()
	game.bot_acoustics.capture(game,n)
	ColGamePhysicsDriver.advance_space(pack,get_world_2d().space,1.0/60,n)
	game._resolve_contacts(n)
	for a in game.actors:a._view_position=a.direct_state.transform.origin
	for ev in game.events.get(n,[]):game._confirm_event(ev)
	if n==165:print("LOOKOUT height=", runner.height_layer," elevated=",runner.has_elevated_vision(n))
	if n>=292:get_tree().quit()
