extends Node
const GUNS = ["ak47","m4a1","deagle"]
const NAMES = ["АК-47","M4A1","Desert Eagle"]
const PROFILE = "user://profile.cfg"
const SETTINGS = "user://settings.cfg"
const HUD = {"ХОД":Vector2(.14,.74),"ОГОНЬ":Vector2(.87,.75),"СМЕНА":Vector2(.72,.86),"МЕНЮ":Vector2(.91,.12)}
var profile = ConfigFile.new()
var settings = ConfigFile.new()
var side = 0
var avatar: Texture2D
var cache = {}

func _ready():
 profile.load(PROFILE)
 settings.load(SETTINGS)
 if FileAccess.file_exists("user://avatar.png"):
  avatar = ImageTexture.create_from_image(Image.load_from_file("user://avatar.png"))
 volume()

func pref(key, fallback):
 return settings.get_value("game",key,fallback)

func save(key,value):
 settings.set_value("game",key,value)
 settings.save(SETTINGS)
 volume()

func volume():
 AudioServer.set_bus_volume_db(0,linear_to_db(maxf(.00001,pref("volume",.7))))

func get_user(key, fallback):
 return profile.get_value("profile",key,fallback)

func remember(key,value):
 profile.set_value("profile",key,value)
 profile.save(PROFILE)

func model(key):
 if not cache.has(key):
  cache[key] = load("res://assets/models/"+key+".glb")
 return cache[key].instantiate()

func gun(i):
 var holder = Node3D.new()
 var obj = model(GUNS[i])
 holder.add_child(obj)
 var center = [Vector3(4.679,.061,.395),Vector3(.028,-2.86,-.011),Vector3(0,.034,.083)][i]
 obj.scale = Vector3.ONE * [.49,.047,1.05][i]
 obj.rotation.y = [0.,PI,-PI/2][i]
 obj.position = -(obj.transform.basis * center)
 return holder

func fighter(i=0):
 var body = Node3D.new()
 var skin = model("player")
 body.add_child(skin)
 skin.scale = Vector3.ONE*.67
 var sk = skin.find_children("*","Skeleton3D",true,false)[0]
 # Shoulder to elbow, then elbow to grip, in the imported rig's axes.
 pose_arm(sk,"RightArm","RightForeArm","RightHand_",Vector3(-.14,-.94,.31),Vector3(-.14,.12,.98))
 pose_arm(sk,"LeftArm","LeftForeArm","LeftHand_",Vector3(.32,-.86,.39),Vector3(-.28,-.12,.95))
 var tint = ShaderMaterial.new()
 tint.shader = preload("res://camo.gdshader")
 for m in skin.find_children("*","MeshInstance3D"):
  m.material_overlay = tint
 var rifle = gun(i)
 body.add_child(rifle)
 rifle.position = Vector3(.01,1.23,.27)
 rifle.rotation.z = -.23
 return body

func world(parent,collision=false):
 var map = model("dust2")
 parent.add_child(map)
 if collision:
  for mesh in map.find_children("*","MeshInstance3D"):
   mesh.create_trimesh_collision()
 var sun = DirectionalLight3D.new()
 parent.add_child(sun)
 sun.rotation_degrees = Vector3(-57,-32,0)
 sun.light_color = Color("ffe4bd")
 sun.light_energy = 1.15
 sun.shadow_enabled = true
 sun.directional_shadow_max_distance = 36
 var sky = WorldEnvironment.new()
 var env = Environment.new()
 sky.environment = env
 env.background_mode = Environment.BG_COLOR
 env.background_color = Color("abc8da")
 env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
 env.ambient_light_color = Color("dce5ff")
 env.ambient_light_energy = .66
 env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
 parent.add_child(sky)

func safe():
 var area = DisplayServer.get_display_safe_area()
 var size = get_viewport().get_visible_rect().size
 if not OS.has_feature("mobile") or area.size.x<=0: return Rect2(Vector2.ZERO,size)
 var ratio = size/Vector2(DisplayServer.window_get_size())
 return Rect2(Vector2(area.position)*ratio,Vector2(area.size)*ratio)

func layout(button,key):
 var area = safe()
 var extent = pref(key+"size",102 if key=="ХОД" else 78)
 button.size = Vector2.ONE*extent
 button.position = (area.position+area.size*pref(key,HUD[key])-button.size*.5).clamp(area.position,area.end-button.size)

func pose_arm(sk:Skeleton3D, upper, lower, hand, a, b):
 var ids = {}
 for i in sk.get_bone_count():
  for part in [upper,lower,hand]:
   if part in sk.get_bone_name(i): ids[part]=i
 for pair in [[upper,lower,a],[lower,hand,b]]:
  var i=ids[pair[0]]
  var pose=sk.get_bone_global_pose(i)
  var axis=sk.get_bone_global_pose(ids[pair[1]]).origin-pose.origin
  var q=Quaternion(axis.normalized(),pair[2].normalized())
  var parent=sk.get_bone_global_pose(sk.get_bone_parent(i)).basis
  var basis=parent.inverse()*Basis(q)*pose.basis
  sk.set_bone_pose_rotation(i,basis.get_rotation_quaternion())
  sk.force_update_all_bone_transforms()
