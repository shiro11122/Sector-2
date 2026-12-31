extends CharacterBody3D
var hp=100
var weapon=0
var skin
var spawn=Vector3.ZERO
var cooldown=0.
var team=0
var kills=0

func _ready():
 var collider=CollisionShape3D.new()
 var capsule=CapsuleShape3D.new()
 capsule.radius=.31
 capsule.height=1.8
 collider.shape=capsule
 collider.position.y=.9
 add_child(collider)
 floor_snap_length=.32

func equip(i):
 if skin: skin.queue_free()
 weapon=i
 skin=Game.fighter(i)
 skin.rotation.y=PI
 add_child(skin)

func walk(direction,dt):
 velocity.x=direction.x
 velocity.z=direction.z
 velocity.y-=18*dt
 move_and_slide()
 if position.y < -6: position=spawn

func hit(amount):
 hp-=amount
 if hp>0: return false
 hp=100
 position=spawn
 return true

func trace(origin,dir):
 var query=PhysicsRayQueryParameters3D.create(origin,origin+dir*110,1,[get_rid()])
 var result=get_world_3d().direct_space_state.intersect_ray(query)
 return result.get("collider")
