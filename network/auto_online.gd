extends Node
signal changed
signal invitation(sender, token, mode)
signal frame(sender, data)
const PREFIX = "sector2_bodycam_v1/"
const BROKER = "wss://broker.emqx.io:8084/mqtt"
var ws = WebSocketPeer.new()
var uid = 0
var permanent = false
var online = false
var friends = []
var status = {}
var room = ""
var members = []
var mode = 1
var playing = false
var allowed = []
var rtc: WebRTCMultiplayerPeer
var links = {}
var candidates = {}
var buffer = PackedByteArray()
var retry = 0.
var pulse = 0.
var counter = 0
var reserve = -1.
var pending_id = 0
var heard_claim = false
var timeout = 0.
var join_timeout = 0.
var token = Crypto.new().generate_random_bytes(12).hex_encode()
var seq = 0

func _ready():
 uid = Game.get_user("id",0)
 permanent = uid>0
 if not permanent: uid = randi_range(1,999999)
 friends = Game.get_user("friends",[])

func field(s:String):
 var bytes = s.to_utf8_buffer()
 return PackedByteArray([bytes.size()>>8,bytes.size()&255])+bytes

func packet(kind,body:PackedByteArray):
 var bytes = PackedByteArray([kind])
 var left = body.size()
 while true:
  var digit = left%128
  left >>= 7
  bytes.append(digit | (128 if left else 0))
  if not left: break
 ws.put_packet(bytes+body)

func subscribe(topic):
 seq = seq%65535+1
 packet(130,PackedByteArray([seq>>8,seq&255])+field(PREFIX+topic)+PackedByteArray([0]))

func publish(topic,data,retain=false):
 if online:
  packet(49 if retain else 48,field(PREFIX+topic)+JSON.stringify(data).to_utf8_buffer())

func send(id,kind,data):
 publish("in/"+str(id),[uid,kind,room,data])

func presence():
 publish("status/"+str(uid),[Time.get_unix_time_from_system(),not room.is_empty()],true)

func _process(dt):
 if rtc:
  rtc.poll()
  while rtc.get_available_packet_count():
   var sender = rtc.get_packet_peer()
   var data = bytes_to_var(rtc.get_packet())
   if sender in members and data is Array: frame.emit(sender,data)
 if join_timeout>0:
  join_timeout-=dt
  if join_timeout<=0 and not playing: leave()
 retry -= dt
 if ws.get_ready_state()==WebSocketPeer.STATE_CLOSED:
  if online:
   online=false
   changed.emit()
  if retry<=0:
   retry=8
   ws=WebSocketPeer.new()
   ws.supported_protocols=["mqtt"]
   ws.connect_to_url(BROKER)
   buffer.clear()
   pulse=-1
   timeout=15
  return
 timeout-=dt
 if timeout<=0:
  ws.close()
  ws=WebSocketPeer.new()
  return
 ws.poll()
 if ws.get_ready_state()!=WebSocketPeer.STATE_OPEN: return
 if pulse<0:
  packet(16,field("MQTT")+PackedByteArray([4,2,0,45])+field("s2"+token.left(18)))
  pulse=10
 while ws.get_available_packet_count():
  timeout=45
  buffer.append_array(ws.get_packet())
  unpack()
 if not online: return
 pulse-=dt
 if pulse<=0:
  pulse=12
  if permanent: presence()
  packet(192,PackedByteArray())
  changed.emit()
 if not permanent and reserve>=0:
  reserve-=dt
  if reserve<=0 and counter<999999:
   if pending_id!=counter+1:
    pending_id=counter+1
    heard_claim=false
    subscribe("claim/"+str(pending_id))
    reserve=1+randf()
   elif not heard_claim:
    publish("claim/"+str(pending_id),token,true)
    reserve=2
   else:
    uid=pending_id
    permanent=true
    Game.remember("id",uid)
    publish("counter",uid,true)
    connected()

func unpack():
 while buffer.size()>=2:
  var pos=1
  var length=0
  while true:
   if pos>=buffer.size(): return
   var b=buffer[pos]
   length|=(b&127)<<((pos-1)*7)
   pos+=1
   if pos>5 or length>65536:
    ws.close()
    return
   if b<128: break
  if buffer.size()<pos+length: return
  var kind=buffer[0]>>4
  var body=buffer.slice(pos,pos+length)
  buffer=buffer.slice(pos+length)
  if kind==2 and length==2 and body[1]==0:
   online=true
   if permanent: connected()
   else:
    pending_id=0
    subscribe("counter")
    reserve=2+randf()
  elif kind==3 and length>=2:
   var end=2+body[0]*256+body[1]
   if end>length: continue
   var topic=body.slice(2,end).get_string_from_utf8().trim_prefix(PREFIX)
   receive(topic,JSON.parse_string(body.slice(end).get_string_from_utf8()))

func connected():
 subscribe("in/"+str(uid))
 for id in friends: subscribe("status/"+str(id))
 presence()
 changed.emit()

func add_friend(id):
 if id==uid or id<1 or id>999999 or id in friends: return
 friends.append(id)
 Game.remember("friends",friends)
 if online: subscribe("status/"+str(id))
 changed.emit()

func state(id):
 if not online or not status.has(id) or abs(Time.get_unix_time_from_system()-status[id][0])>35: return "Не в сети"
 return "В лобби" if status[id][1] else "В сети"

func receive(topic,d):
 if topic=="counter" and not permanent and typeof(d)==TYPE_FLOAT and d>=0 and d<=999999:
  counter=maxi(counter,int(d))
 elif topic=="claim/"+str(pending_id) and not permanent and d is String:
  if d==token:
   heard_claim=true
  else:
   counter=maxi(counter,pending_id)
   reserve=1+randf()
 elif topic.begins_with("status/") and d is Array and d.size()==2 and typeof(d[0])==TYPE_FLOAT:
  status[topic.get_file().to_int()]=d
  changed.emit()
 elif topic=="in/"+str(uid) and d is Array and d.size()==4 and typeof(d[0])==TYPE_FLOAT and d[2] is String:
  var sender=int(d[0])
  var payload=d[3]
  if sender<1 or sender>999999 or sender==uid: return
  if not d[1] is String: return
  if d[1]=="invite" and room=="" and d[2].length()==32 and payload in [1.,2.,5.]:
   invitation.emit(sender,d[2],int(payload))
   return
  if room=="" or d[2]!=room: return
  if d[1]=="join" and sender in allowed and members[0]==uid and members.size()<2*mode and not playing:
   allowed.erase(sender)
   members.append(sender)
   broadcast("list",members)
   changed.emit()
  elif sender in members:
   match d[1]:
    "list","start":
     if sender!=members[0] or not payload is Array or payload.size()>2*mode: return
     var ids=[]
     for x in payload:
      if typeof(x)!=TYPE_FLOAT or x<1 or x>999999 or int(x) in ids: return
      ids.append(int(x))
     if uid not in ids or ids[0]!=sender: return
     join_timeout=0
     members=ids
     if d[1]=="start" and not playing: launch()
     changed.emit()
    "leave":
     if sender==members[0]: leave(false)
     elif not playing:
      members.erase(sender)
      changed.emit()
    "rtc":
     if links.has(sender) and payload is Array: signal_peer(sender,payload)
    "frame":
     if playing and payload is Array: frame.emit(sender,payload)

func create():
 room=Crypto.new().generate_random_bytes(16).hex_encode()
 members=[uid]
 presence()
 changed.emit()

func invite(id):
 if id in members: return
 if id not in allowed: allowed.append(id)
 send(id,"invite",mode)

func join(id,key,count):
 if room!="": return
 room=key
 mode=count
 join_timeout=10
 members=[id,uid]
 send(id,"join",null)
 presence()
 changed.emit()

func broadcast(kind,data):
 for id in members:
  if id!=uid: send(id,kind,data)

func leave(notify=true):
 join_timeout=0
 if notify: broadcast("leave",null)
 if rtc: rtc.close()
 rtc=null
 links.clear()
 candidates.clear()
 members=[]
 allowed=[]
 room=""
 playing=false
 presence()
 changed.emit()

func start():
 if members.size()<2 or members[0]!=uid or playing: return
 broadcast("start",members)
 launch()

func launch():
 playing=true
 Game.side=members.find(uid)%2
 rtc=WebRTCMultiplayerPeer.new()
 rtc.create_mesh(uid)
 for id in members:
  if id==uid: continue
  var pc=WebRTCPeerConnection.new()
  if pc.initialize({"iceServers":[{"urls":["stun:stun.l.google.com:19302","stun:stun1.l.google.com:19302"]}]})!=OK: continue
  links[id]=pc
  candidates[id]=[]
  pc.session_description_created.connect(description.bind(id))
  pc.ice_candidate_created.connect(ice.bind(id))
  rtc.add_peer(pc,id)
  if uid<id: pc.create_offer()
 get_tree().change_scene_to_file("res://scenes/level.tscn")

func description(kind,sdp,id):
 if links.has(id):
  links[id].set_local_description(kind,sdp)
  send(id,"rtc",[kind,sdp])

func ice(mid,index,sdp,id):
 send(id,"rtc",[mid,index,sdp])

func signal_peer(id,data):
 var pc=links[id]
 if data.size()==2 and data[0] in ["offer","answer"] and data[1] is String:
  if pc.set_remote_description(data[0],data[1])==OK:
   for c in candidates.get(id,[]): pc.add_ice_candidate(c[0],int(c[1]),c[2])
   candidates.erase(id)
 elif data.size()==3 and data[0] is String and typeof(data[1])==TYPE_FLOAT and data[2] is String:
  if candidates.has(id): candidates[id].append(data)
  else: pc.add_ice_candidate(data[0],int(data[1]),data[2])

func transmit(data):
 for id in members:
  if id==uid: continue
  if rtc and id in rtc.get_peers() and rtc.get_peer(id).get("connected",false):
   rtc.set_target_peer(id)
   rtc.transfer_mode=MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
   rtc.put_packet(var_to_bytes(data))
  else: send(id,"frame",data)
