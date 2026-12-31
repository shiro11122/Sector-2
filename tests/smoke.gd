# Run after --import with godot --headless -s tests/smoke.gd
extends SceneTree

func _initialize():
 call_deferred("run")

func run():
 root.get_node("Net").set_process(false)
 change_scene_to_file("res://ui/main_menu.tscn")
 for i in 4: await process_frame
 var menu=current_scene
 for page in ["home","inventory","profile","start","multi","settings"]:
  menu.show_page(page)
  await process_frame
 menu.edit()
 await process_frame
 menu.practice(0)
 for i in 4: await process_frame
 for i in 35: await physics_frame
 var level=current_scene
 if abs(level.me.position.y)>.05:
  quit(1)
  return
 for i in 3:
  level.equip(i)
  level.shoot()
 await create_timer(.4).timeout
 if level.me.kills!=1:
  quit(1)
  return
 print("Sector2 smoke OK")
 quit()
