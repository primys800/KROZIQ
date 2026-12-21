extends Node
const KEYS=["sound","music","vibration","notifications"]
const RATE=16000
var storage_path: String="user://preferences.cfg"
var values: Dictionary={"sound":false,"music":false,"vibration":false,"notifications":false}
var music: AudioStreamPlayer
var effects: AudioStreamPlayer
var sounds: Dictionary={}
func _ready() -> void:
	music=AudioStreamPlayer.new(); music.volume_db=-18.0; add_child(music)
	effects=AudioStreamPlayer.new(); effects.volume_db=-9.0; add_child(effects)
	load_preferences()
func enabled(id: String) -> bool:
	return bool(values.get(id,false))
func load_preferences() -> void:
	var config:=ConfigFile.new()
	var loaded: bool=config.load(storage_path)==OK
	for id in KEYS: values[id]=bool(config.get_value("settings",id,false)) if loaded else false
	apply_music()
func set_enabled(id: String,value: bool) -> bool:
	if not KEYS.has(id): return false
	var old: bool=enabled(id)
	values[id]=value
	var config:=ConfigFile.new()
	for key in KEYS: config.set_value("settings",key,values[key])
	if config.save(storage_path)!=OK:
		values[id]=old
		return false
	if id=="music": apply_music()
	if id=="sound" and not value: effects.stop()
	if id=="notifications": Network.push_preferences_changed(value)
	return true
func apply_music() -> void:
	if not is_instance_valid(music): return
	if enabled("music"):
		if music.stream==null:
			music.stream=make_stream([523.25,659.25,783.99,659.25,440.0,523.25,659.25,523.25,392.0,493.88,587.33,493.88,440.0,523.25,659.25,523.25],0.48,true)
		if not music.playing: music.play()
	else: music.stop()
func make_stream(notes: Array,length: float,loop: bool=false) -> AudioStreamWAV:
	var count: int=int(RATE*length)
	var bytes:=PackedByteArray(); bytes.resize(count*notes.size()*2)
	for n in range(notes.size()):
		var frequency: float=float(notes[n])
		for i in range(count):
			var t: float=float(i)/RATE
			var envelope: float=minf(1.0,t/0.014)*maxf(0.0,1.0-t/length)
			var sample: float=(sin(TAU*frequency*t)+0.22*sin(TAU*frequency*2*t))*envelope*0.33
			bytes.encode_s16((n*count+i)*2,int(clampf(sample,-1.0,1.0)*32767.0))
	var stream:=AudioStreamWAV.new()
	stream.format=AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate=RATE
	stream.stereo=false
	stream.data=bytes
	if loop:
		stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin=0; stream.loop_end=count*notes.size()
	return stream
func play_effect(id: String="tap") -> void:
	if not enabled("sound") or not is_instance_valid(effects): return
	if not sounds.has(id):
		var notes: Array=[660.0]
		match id:
			"correct": notes=[523.25,783.99]
			"wrong": notes=[246.94,196.0]
			"win": notes=[523.25,659.25,783.99]
			"turn": notes=[440.0,659.25]
		sounds[id]=make_stream(notes,0.09)
	effects.stream=sounds[id]
	effects.play()
func pulse(duration: int=35) -> void:
	if enabled("vibration") and OS.has_feature("android"): Input.vibrate_handheld(duration)
func _notification(what: int) -> void:
	if not is_instance_valid(music): return
	if what==NOTIFICATION_APPLICATION_PAUSED:
		music.stream_paused=true
		if is_instance_valid(effects): effects.stop()
	elif what==NOTIFICATION_APPLICATION_RESUMED:
		music.stream_paused=false
