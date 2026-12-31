extends Node3D
const ACTOR=preload("res://scenes/player.tscn")
var me=ACTOR.instantiate()
var camera=Camera3D.new()
var flash=OmniLight3D.new()
var sound=AudioStreamPlayer.new()
var hud=CanvasLayer.new()
var stats=Label.new()
var bots=[]
var peers={}
var gun
var look=Vector2.ZERO
var angle=Vector2.ZERO
var drift=Vector2.ZERO
var motion=Vector2.ZERO
var contacts={}
var origin=Vector2.ZERO
var firing=false
var bob=0.
var kick=0.
var send_time=0.
var shot=0
var victim=0
var last={}
var hurt=0.
var fx=ShaderMaterial.new()

func spawn_actor(actor,index):
 add_child(actor)
 actor.team=index%2
 actor.spawn=Vector3(-7 if actor.team==0 else 5,.16,-7.65+floori(index*.5)*.62)
 actor.position=actor.spawn
 actor.rotation.y=PI/2 if actor.team else -PI/2

func _ready():
 Game.world(self,true)
 spawn_actor(me,Net.members.find(Net.uid) if Net.playing else Game.side)
 angle.x=me.rotation.y
 look=angle
 me.add_child(camera)
 camera.fov=100
 camera.near=.025
 camera.position.y=1.43
 camera.add_child(flash)
 flash.position=Vector3(.15,-.08,-.84)
 flash.light_color=Color("ffb556")
 flash.omni_range=3
 flash.light_energy=0
 camera.add_child(sound)
 var wav=AudioStreamWAV.new()
 wav.format=AudioStreamWAV.FORMAT_8_BITS
 wav.mix_rate=22050
 var noise=PackedByteArray()
 for i in 5500: noise.append(int(randf_range(-120,120)*exp(-i/850.))&255)
 wav.data=noise
 sound.stream=wav
 equip(Game.side)
 if Net.playing:
  for id in Net.members:
   if id==Net.uid: continue
   var actor=ACTOR.instantiate()
   spawn_actor(actor,Net.members.find(id))
   actor.equip(actor.team)
   peers[id]=actor
  Net.frame.connect(receive)
  Net.changed.connect(check_room)
 else:
  for i in 3:
   var bot=ACTOR.instantiate()
   spawn_actor(bot,1-Game.side+2*i)
   bot.equip(bot.team)
   bot.cooldown=2+i
   bots.append(bot)
 add_child(hud)
 var overlay=ColorRect.new()
 hud.add_child(overlay)
 overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE
 fx.shader=preload("res://scenes/bodycam.gdshader")
 overlay.material=fx
 hud.add_child(stats)
 stats.position=Game.safe().position+Vector2(22,16)
 stats.add_theme_font_size_override("font_size",19)
 stats.add_theme_constant_override("outline_size",6)
 for key in Game.HUD:
  var b=Button.new()
  hud.add_child(b)
  b.mouse_filter=Control.MOUSE_FILTER_IGNORE
  b.modulate.a=.73
  b.text=key
  Game.layout(b,key)
  contacts[key]=b
 var dot=ColorRect.new()
 hud.add_child(dot)
 dot.size=Vector2(4,4)
 dot.position=get_viewport().get_visible_rect().size*.5-Vector2(2,2)
 dot.mouse_filter=Control.MOUSE_FILTER_IGNORE

func check_room():
 if not Net.playing: exit()

func exit():
 if Net.playing:
  Net.changed.disconnect(check_room)
  Net.leave()
 Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
 get_tree().change_scene_to_file("res://ui/main_menu.tscn")

func equip(i):
 me.weapon=i
 if gun: gun.queue_free()
 gun=Game.gun(i)
 camera.add_child(gun)
 gun.rotation.y=PI/2

func _input(e):
 if e is InputEventScreenTouch:
  if e.pressed:
   contacts[e.index]="look"
   for key in Game.HUD:
    if contacts[key].get_rect().has_point(e.position):
     contacts[e.index]=key
     match key:
      "ХОД": origin=e.position
      "ОГОНЬ": firing=true
      "СМЕНА": equip((me.weapon+1)%3)
      "МЕНЮ": exit()
     break
  else:
   match contacts.get(e.index):
    "ХОД": motion=Vector2.ZERO
    "ОГОНЬ": firing=false
   contacts.erase(e.index)
 elif e is InputEventScreenDrag:
  match contacts.get(e.index):
   "ХОД": motion=((e.position-origin)/49).limit_length()
   "look","ОГОНЬ": turn(e.relative)
 elif not OS.has_feature("mobile"):
  if e is InputEventMouseButton and e.button_index==1:
   firing=e.pressed
   Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
  if e is InputEventMouseMotion and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED: turn(e.relative)
  if e is InputEventKey and e.pressed:
   if e.keycode==KEY_ESCAPE: exit()
   if e.keycode==KEY_Q: equip((me.weapon+1)%3)

func turn(delta):
 var d=-delta*.003*Game.pref("sensitivity",1.)
 var next=(drift+d).clamp(Vector2(-.045,-.035),Vector2(.045,.035))
 look+=drift+d-next
 drift=next

func _physics_process(dt):
 if Game.pref("gyro",false):
  var g=Input.get_gyroscope()
  look+=Vector2(g.y,g.x)*dt
 look.y=clampf(look.y,-1.4,1.4)
 angle=angle.lerp(look,1-exp(-19*dt))
 me.rotation.y=angle.x
 var stick=motion+Vector2(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W)))
 me.walk(me.basis*Vector3(stick.x,0,stick.y).limit_length()*4.6,dt)
 bob+=dt*13
 var speed=minf(1,stick.length())
 camera.position.y=1.43+.036*sin(bob)*speed
 camera.rotation=Vector3(angle.y+kick,0,.014*sin(bob*.5)*speed)
 gun.position=Vector3(.155+drift.x*-.55,-.155+drift.y*.55,-.52+kick*1.6)
 gun.rotation.z=kick
 kick=move_toward(kick,0,dt*.35)
 flash.light_energy=maxf(0,flash.light_energy-dt*130)
 me.cooldown-=dt
 if firing and me.cooldown<=0: shoot()
 for bot in bots: think(bot,dt)
 if Net.playing:
  send_time-=dt
  if send_time<=0:
   send_time=.1
   Net.transmit([me.position.x,me.position.y,me.position.z,me.rotation.y,me.weapon,shot,victim,me.hp])
 hurt=maxf(0,hurt-dt)
 fx.set_shader_parameter("exposure",1.-hurt)
 stats.text="● REC    /    %d HP    /    %s    /    %d"%[me.hp,Game.NAMES[me.weapon],me.kills]

func shoot():
 var i=me.weapon
 me.cooldown=[.115,.1,.38][i]
 kick=[.035,.025,.075][i]
 flash.light_energy=7
 sound.pitch_scale=[.9,1.16,.68][i]
 sound.play()
 shot+=1
 victim=0
 var target=me.trace(camera.global_position,-camera.global_basis.z)
 if target in bots:
  if target.hit([36,32,63][i]): me.kills+=1
 elif target and target in peers.values() and target.team!=me.team:
  victim=peers.find_key(target)

func think(bot,dt):
 bot.cooldown-=dt
 var diff=me.position-bot.position
 diff.y=0
 if diff.length()<.05: return
 bot.look_at(bot.position+diff)
 var visible=bot.trace(bot.position+Vector3.UP*1.43,diff.normalized())==me
 bot.walk(diff.normalized()*(1.45 if diff.length()>5 or not visible else 0.),dt)
 if visible and bot.cooldown<=0:
  bot.cooldown=randf_range(.85,1.65)
  if randf()<.56:
   hurt=.3
   me.hit(9)

func receive(id,data):
 if not peers.has(id) or data.size()!=8: return
 for x in data:
  if typeof(x) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(float(x)) or abs(x)>10000000: return
 var p=peers[id]
 var pos=Vector3(data[0],data[1],data[2])
 var i=int(data[4])
 if pos.length()>120 or i<0 or i>2: return
 p.position=pos
 p.rotation.y=data[3]
 if i!=p.weapon: p.equip(i)
 if data[5]>last.get(id,0):
  last[id]=data[5]
  if int(data[6])==Net.uid and p.team!=me.team:
   hurt=.3
   me.hit([36,32,63][i])
