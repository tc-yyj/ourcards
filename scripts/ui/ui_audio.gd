extends Node
## Presentation-only audio. No gameplay RNG or unbounded playback queue.
const POOL_SIZE:=6
const PER_KIND_LIMIT:=2
const FILES={"ui_click":["ui_click_01"],"ui_error":["ui_error_01"],"card_play":["card_play_01"],"card_draw":["card_draw_01"],"attack_hit":["attack_hit_01","attack_hit_02"],"block_gain":["block_gain_01"],"block_absorb":["block_absorb_01"],"heal":["heal_01"],"energy_gain":["energy_gain_01"],"bond_link":["bond_link_01"],"turn_end":["turn_end_01"],"player_hurt":["player_hurt_01"],"reward":["reward_01"]}
const INTERVAL_MS={"ui_click":45,"ui_error":220,"card_play":35,"card_draw":85,"attack_hit":80,"block_gain":100,"block_absorb":90,"heal":180,"energy_gain":140,"bond_link":350,"turn_end":120,"player_hurt":90,"reward":200}
const PRIORITY={"ui_click":0,"card_draw":10,"card_play":20,"ui_error":30,"turn_end":35,"energy_gain":45,"block_gain":50,"block_absorb":55,"attack_hit":60,"heal":65,"player_hurt":75,"bond_link":85,"reward":90}
const GAIN_DB={"ui_click":-7.0,"card_draw":-6.0,"card_play":-6.0,"ui_error":-3.0,"turn_end":-2.0,"energy_gain":-2.0,"block_gain":-1.0,"block_absorb":-2.0,"attack_hit":0.0,"heal":-2.0,"player_hurt":0.0,"bond_link":-3.0,"reward":-1.0}
var volume:=.45
var muted:=false
var settings_path:="user://settings.cfg"
var voices: Array[AudioStreamPlayer]=[]
var _slots: Array[Dictionary]=[]
var _streams: Dictionary={}
var _variants: Dictionary={}
var _last_request: Dictionary={}
var _requests: Dictionary={}
var _started: Dictionary={}
var _suppressed: Dictionary={}
var _accepted: Dictionary={}
var _recent: Array[Dictionary]=[]

func _ready() -> void:
	load_settings()
	for i in range(POOL_SIZE):
		var player:=AudioStreamPlayer.new()
		player.name="SFXVoice%d"%i
		add_child(player);voices.append(player)
		_slots.append({"kind":"","pending":false,"due_msec":0,"started_msec":0,"gain_db":0.0,"context":{}})
	for kind in FILES:
		for file in FILES[kind]:_streams[file]=load("res://assets/audio/"+str(file)+".wav")
	_apply_volume()
	set_process(true)

func _exit_tree() -> void:
	for voice in voices:
		if is_instance_valid(voice):voice.stop();voice.stream=null
	voices.clear();_slots.clear();_streams.clear()

func configure_settings(path: String) -> void:
	settings_path=path;load_settings()

func load_settings() -> void:
	var config:=ConfigFile.new()
	volume=.45;muted=false
	if config.load(settings_path)==OK:
		volume=clampf(float(config.get_value("audio","volume",.45)),0,1)
		muted=bool(config.get_value("audio","muted",false))
	_apply_volume()

func _save_settings() -> void:
	var config:=ConfigFile.new()
	config.load(settings_path)
	config.set_value("audio","volume",volume);config.set_value("audio","muted",muted)
	config.save(settings_path)

func set_volume(value: float) -> void:
	volume=clampf(value,0,1);_apply_volume();_save_settings()

func set_muted(value: bool) -> void:
	muted=value;_apply_volume();_save_settings()

func _apply_volume() -> void:
	for i in range(voices.size()):
		voices[i].volume_db=-80.0 if muted or volume<.001 else linear_to_db(volume)+float(_slots[i].gain_db)
		if muted or volume<.001:voices[i].stop();_slots[i].pending=false

func _process(_delta: float) -> void:
	var now:=Time.get_ticks_msec()
	for i in range(voices.size()):
		if bool(_slots[i].pending) and int(_slots[i].due_msec)<=now:
			_slots[i].pending=false
			if not muted and volume>=.001:_start_voice(i)

func _active(index: int) -> bool:
	return bool(_slots[index].pending) or voices[index].playing

func play(requested_kind: String="click",context: Dictionary={}) -> bool:
	var kind: String={"click":"ui_click","error":"ui_error","card":"card_play","draw":"card_draw","end":"turn_end","hit":"attack_hit","bond":"bond_link"}.get(requested_kind,requested_kind)
	_requests[kind]=int(_requests.get(kind,0))+1
	var record: Dictionary={"kind":kind,"time_msec":Time.get_ticks_msec(),"accepted":false,"reason":"","context":context.duplicate(true)}
	if not FILES.has(kind):return _reject(record,"unknown_kind")
	if muted or volume<.001:return _reject(record,"muted")
	var now:=Time.get_ticks_msec()
	if _last_request.has(kind) and now-int(_last_request[kind])<int(INTERVAL_MS.get(kind,80)):return _reject(record,"interval")
	var active:=0
	var same:=0
	var available:=-1
	var weakest:=-1
	for i in range(voices.size()):
		if not _active(i):
			if available<0:available=i
			continue
		active+=1
		if str(_slots[i].kind)==kind:same+=1
		if weakest<0 or int(PRIORITY.get(str(_slots[i].kind),0))<int(PRIORITY.get(str(_slots[weakest].kind),0)):weakest=i
	if same>=PER_KIND_LIMIT:return _reject(record,"per_kind_limit")
	if available<0:
		if weakest<0 or int(PRIORITY.get(kind,0))<=int(PRIORITY.get(str(_slots[weakest].kind),0)):return _reject(record,"pool_limit")
		available=weakest;voices[available].stop();_slots[available].pending=false;active-=1
	if available<0:return _reject(record,"not_ready")
	var files: Array=FILES[kind]
	var variant:=int(_variants.get(kind,0))%files.size()
	var stream=_streams.get(files[variant])
	if stream==null:return _reject(record,"missing_sample")
	_variants[kind]=variant+1;_last_request[kind]=now
	var delay:=clampi(int(context.get("delay_ms",0)),0,250)
	var gain:=float(GAIN_DB.get(kind,0.0))-minf(float(active)*2.0,10.0)
	_slots[available]={"kind":kind,"pending":delay>0,"due_msec":now+delay,"started_msec":now,"gain_db":gain,"context":context.duplicate(true)}
	voices[available].stream=stream;voices[available].pitch_scale=1.0
	voices[available].volume_db=linear_to_db(volume)+gain
	_accepted[kind]=int(_accepted.get(kind,0))+1
	record.accepted=true;record.reason="accepted";record["voice"]=available;record["delay_ms"]=delay;record["stream_path"]=stream.resource_path;record["gain_db"]=gain
	_remember(record)
	if delay==0:_start_voice(available)
	return true

func _start_voice(index: int) -> void:
	voices[index].play()
	var kind:=str(_slots[index].kind)
	_started[kind]=int(_started.get(kind,0))+1

func _reject(record: Dictionary,reason: String) -> bool:
	record.reason=reason
	var kind:=str(record.kind)
	_suppressed[kind]=int(_suppressed.get(kind,0))+1;_remember(record)
	return false

func _remember(record: Dictionary) -> void:
	_recent.append(record)
	if _recent.size()>256:_recent.pop_front()

func cancel_pending(combat_only: bool=true) -> void:
	for i in range(_slots.size()):
		if bool(_slots[i].pending) and (not combat_only or bool(_slots[i].context.get("presentation",false))):_slots[i].pending=false

func debug_reset() -> void:
	_requests.clear();_started.clear();_suppressed.clear();_accepted.clear();_recent.clear()

func debug_snapshot() -> Dictionary:
	var players: Array=[]
	for i in range(voices.size()):
		var row: Dictionary=_slots[i].duplicate(true)
		row["index"]=i;row["playing"]=voices[i].playing;row["volume_db"]=voices[i].volume_db
		row["stream_path"]=voices[i].stream.resource_path if voices[i].stream!=null else ""
		players.append(row)
	return {"volume":volume,"muted":muted,"settings_path":settings_path,"pool_size":voices.size(),"players":players,"requests_by_kind":_requests.duplicate(),"accepted_by_kind":_accepted.duplicate(),"started_by_kind":_started.duplicate(),"suppressed_by_kind":_suppressed.duplicate(),"recent_requests":_recent.duplicate(true),"variant_indices":_variants.duplicate(),"pending_limit_ms":250}
