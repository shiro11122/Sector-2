extends Node3D
var layer=CanvasLayer.new()
var panel=VBoxContainer.new()
var camera=Camera3D.new()
var page=""
var card
var time=0.
var selection="ОГОНЬ"
var controls={}
var editor
var size_slider
const GOLD=Color("f7bb58")

func _ready():
 Game.world(self)
 var man=Game.fighter()
 add_child(man)
 man.position=Vector3(6,0,2)
 man.rotation.y=-.3
 add_child(camera)
 camera.fov=49
 add_child(layer)
 var shade=ColorRect.new()
 shade.color=Color("151e25bc")
 layer.add_child(shade)
 var scroll=ScrollContainer.new()
 layer.add_child(scroll)
 scroll.add_child(panel)
 panel.add_theme_constant_override("separation",8)
 get_viewport().size_changed.connect(resize)
 Net.changed.connect(refresh)
 Net.invitation.connect(invitation)
 show_page("home")

func resize():
 var area=Game.safe()
 var w=minf(area.size.x-40,620 if page=="inventory" else 370)
 var scroll=panel.get_parent()
 scroll.position=area.position+Vector2(24,18)
 scroll.size=Vector2(w,area.size.y-36)
 panel.custom_minimum_size.x=w-16
 layer.get_child(0).size=Vector2(area.position.x+w+36,get_viewport().get_visible_rect().size.y)

func _process(dt):
 time+=dt
 camera.position=Vector3(4.93+.025*sin(time),1.31+.017*sin(time*1.7),4.42)
 camera.look_at(Vector3(4.98,1.05,2))
 camera.rotation.z=.006*sin(time*.8)

func label(value,sz=17,color=Color.WHITE,parent=panel):
 var l=Label.new()
 l.text=value
 l.add_theme_font_size_override("font_size",sz)
 l.add_theme_color_override("font_color",color)
 parent.add_child(l)
 return l

func button(title,action,parent=panel):
 var b=Button.new()
 b.text=title
 b.custom_minimum_size.y=47
 b.add_theme_font_size_override("font_size",18)
 var style=StyleBoxFlat.new()
 style.bg_color=Color("18232cb0")
 style.border_width_left=3
 style.border_color=GOLD
 b.add_theme_stylebox_override("normal",style)
 b.pressed.connect(action)
 parent.add_child(b)
 return b

func row():
 var h=HBoxContainer.new()
 panel.add_child(h)
 return h

func refresh():
 if page=="multi": show_page(page)
 elif is_instance_valid(card): card.text=identity()

func identity():
 return Game.get_user("name","Оператор")+"   /   ID "+str(Net.uid)+("" if Net.permanent else " • врем.")

func show_page(key):
 page=key
 card=null
 for c in panel.get_children():
  panel.remove_child(c)
  c.queue_free()
 panel.get_parent().scroll_vertical=0
 resize()
 if key!="home": button("‹    ГЛАВНОЕ МЕНЮ",show_page.bind("home"))
 match key:
  "home","profile":
   label("SECTOR   /   02",30,GOLD)
   var h=row()
   var avatar=TextureRect.new()
   avatar.custom_minimum_size=Vector2(50,50)
   avatar.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
   avatar.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
   avatar.texture=Game.avatar if Game.avatar else preload("res://ui/avatar.svg")
   h.add_child(avatar)
   card=label(identity(),15,Color.WHITE,h)
   if key=="home":
    var pages={"СТАРТ":"start","МУЛЬТИПЛЕЕР":"multi","ИНВЕНТАРЬ":"inventory","ПРОФИЛЬ":"profile","НАСТРОЙКИ":"settings"}
    for title in pages: button(title,show_page.bind(pages[title]))
   else:
    var nick=input("Никнейм",14)
    nick.text=Game.get_user("name","Оператор")
    button("Сохранить имя",func():
     if nick.text.strip_edges()!="":
      Game.remember("name",nick.text.strip_edges())
      refresh())
    button("Выбрать аватар",choose_avatar)
    button("Скопировать ID",func(): DisplayServer.clipboard_set(str(Net.uid)))
  "start":
   label("DUST 2   /   ТРЕНИРОВКА",21,GOLD)
   if Net.room!="": label("Сначала выйдите из лобби")
   else:
    button("Спецназ",practice.bind(0))
    button("Террористы",practice.bind(1))
  "inventory":
   label("АРСЕНАЛ   /   Вращайте пальцем",20,GOLD)
   var grid=GridContainer.new()
   grid.columns=2
   panel.add_child(grid)
   for i in 3: preview(grid,i)
  "settings":
   slider("Чувствительность","sensitivity",.2,3.,1.)
   slider("Громкость","volume",0.,1.,.7)
   var check=CheckButton.new()
   check.text="Гироскоп"
   check.button_pressed=Game.pref("gyro",false)
   check.toggled.connect(func(on): Game.save("gyro",on))
   panel.add_child(check)
   button("Редактор HUD",edit)
  "multi": lobby()

func practice(side):
 Game.side=side
 get_tree().change_scene_to_file("res://scenes/level.tscn")

var search=""
func lobby():
 label("DUST 2   /   "+("В сети" if Net.online else "Нет подключения"),20,GOLD)
 label(identity(),15)
 label("Публичный MQTT • ID и трафик видны другим",13,GOLD)
 if not Net.permanent: return
 var id=input("ID друга",6)
 id.text=search
 id.text_changed.connect(func(t): search=t)
 button("Найти и добавить",func():
  if search.is_valid_int(): Net.add_friend(search.to_int()))
 if Net.room=="":
  var h=row()
  for count in [1,2,5]:
   button("  %d на %d  "%[count,count],func():
    Net.mode=count
    Net.create(),h).disabled=not Net.online
  label("Выберите формат для создания лобби",14)
 else:
  label("Лобби %d × %d   •   %d/%d"%[Net.mode,Net.mode,Net.members.size(),Net.mode*2],19,GOLD)
  label(str(Net.members),14).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
  if Net.members[0]==Net.uid:
   button("Начать катку",Net.start).disabled=Net.members.size()<2 or not Net.online
  button("Выйти из лобби",Net.leave)
 for f in Net.friends:
  var can=Net.room!="" and Net.members[0]==Net.uid and f not in Net.members and Net.state(f)=="В сети" and Net.members.size()<Net.mode*2
  button("%d • %s "%[f,Net.state(f)]+("• Пригласить" if can else ""),Net.invite.bind(f)).disabled=not can

func invitation(id,key,count):
 var dialog=ConfirmationDialog.new()
 dialog.dialog_text="ID %d приглашает в Dust 2 • %d × %d"%[id,count,count]
 layer.add_child(dialog)
 dialog.confirmed.connect(func():
  Net.join(id,key,count)
  show_page("multi"))
 dialog.visibility_changed.connect(func():
  if not dialog.visible: dialog.queue_free())
 dialog.popup_centered()

func input(hint,limit):
 var line=LineEdit.new()
 line.placeholder_text=hint
 line.max_length=limit
 line.custom_minimum_size.y=45
 panel.add_child(line)
 return line

func slider(title,key,low,high,value):
 label(title)
 var s=HSlider.new()
 s.min_value=low
 s.max_value=high
 s.step=.05
 s.custom_minimum_size.y=36
 s.value=Game.pref(key,value)
 s.value_changed.connect(func(v): Game.save(key,v))
 panel.add_child(s)

func choose_avatar():
 var filters=PackedStringArray(["*.jpg,*.jpeg,*.png ; Фото"])
 if DisplayServer.file_dialog_show("Аватар","","",false,DisplayServer.FILE_DIALOG_MODE_OPEN_FILE,filters,photo)!=OK:
  var dialog=FileDialog.new()
  dialog.access=FileDialog.ACCESS_FILESYSTEM
  dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE
  dialog.filters=filters
  layer.add_child(dialog)
  dialog.file_selected.connect(func(path): photo(true,[path],0))
  dialog.popup_centered_ratio(.85)

func photo(ok,paths,_filter):
 if not ok or paths.is_empty(): return
 var img=Image.load_from_file(paths[0])
 if not img or img.is_empty(): return
 var edge=mini(img.get_width(),img.get_height())
 img.crop(edge,edge)
 img.resize(256,256,Image.INTERPOLATE_LANCZOS)
 img.save_png("user://avatar.png")
 Game.avatar=ImageTexture.create_from_image(img)
 show_page("profile")

func preview(grid,i):
 var box=VBoxContainer.new()
 grid.add_child(box)
 var holder=SubViewportContainer.new()
 holder.stretch=true
 holder.custom_minimum_size=Vector2(282,126)
 box.add_child(holder)
 var view=SubViewport.new()
 view.own_world_3d=true
 holder.add_child(view)
 var cam=Camera3D.new()
 view.add_child(cam)
 cam.position.z=.86
 cam.fov=35
 var light=DirectionalLight3D.new()
 view.add_child(light)
 light.rotation_degrees=Vector3(-25,-20,0)
 var obj=Game.gun(i)
 view.add_child(obj)
 if i==2: obj.scale*=2
 holder.gui_input.connect(func(e):
  if e is InputEventScreenDrag or (e is InputEventMouseMotion and e.button_mask==1):
   obj.rotation.y+=e.relative.x*.015
   obj.rotation.x+=e.relative.y*.015)
 label(Game.NAMES[i]+"     ◇   ◇   ◇",16,GOLD,box)

func edit():
 panel.get_parent().hide()
 editor=Control.new()
 layer.add_child(editor)
 editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 var h=HBoxContainer.new()
 editor.add_child(h)
 h.position=Game.safe().get_center()-Vector2(165,24)
 size_slider=HSlider.new()
 size_slider.min_value=62
 size_slider.max_value=145
 size_slider.custom_minimum_size.x=195
 size_slider.value=Game.pref(selection+"size",78)
 h.add_child(size_slider)
 size_slider.value_changed.connect(func(v):
  Game.save(selection+"size",v)
  Game.layout(controls[selection],selection))
 button("  Готово  ",func():
  editor.queue_free()
  panel.get_parent().show(),h)
 for key in Game.HUD:
  var b=Button.new()
  editor.add_child(b)
  b.text=key
  controls[key]=b
  Game.layout(b,key)
  b.gui_input.connect(func(e):
   if e is InputEventScreenTouch or e is InputEventMouseButton:
    selection=key
    size_slider.set_value_no_signal(b.size.x)
   if e is InputEventScreenDrag or (e is InputEventMouseMotion and e.button_mask==1):
    var area=Game.safe()
    Game.save(key,(b.position+b.size*.5+e.relative-area.position)/area.size)
    Game.layout(b,key))
 h.move_to_front()
