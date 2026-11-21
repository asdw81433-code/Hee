class_name Radio
extends Node
## In-car radio. Every station is synthesized in code (no recorded music): a looping
## 8-bar track per station (drums, bass, chords, lead) rendered once in a worker
## thread the first time you tune in. R / RADIO changes station; it plays only while
## you're in a vehicle. Track and DJ names are original.

const RATE := 22050
const STATIONS := [
	{"name": "Westbridge Pop 98.1", "style": "pop", "bpm": 112.0, "key": 0, "tracks": ["Summer on Main St - The Daylights", "Paper Planes Over Calder - Mira Vale"]},
	{"name": "Neon FM 104.5", "style": "synth", "bpm": 100.0, "key": -3, "tracks": ["Night Drive Westbound - LUMEN", "Chrome Hearts - Vector Kids"]},
	{"name": "Harbor Lo-Fi 88.9", "style": "lofi", "bpm": 78.0, "key": 2, "tracks": ["Rain on the Pier - slowtide", "4am Ferry - dock.wav"]},
	{"name": "Calder Rock 101", "style": "rock", "bpm": 128.0, "key": -5, "tracks": ["Gasoline Sky - The Overpass", "Route 9 Forever - Iron Lanterns"]},
	{"name": "Radio OFF", "style": "off", "bpm": 0.0, "key": 0, "tracks": []},
]

var station: int = 0
var player: AudioStreamPlayer
var _streams: Dictionary = {}         ## station index -> AudioStreamWAV
var _task: int = -1
var _task_station: int = -1
var _pending: PackedByteArray
var world: Node


func setup(p_world: Node) -> void:
	world = p_world
	name = "Radio"
	player = AudioStreamPlayer.new()
	player.bus = "Music" if AudioServer.get_bus_index("Music") >= 0 else "Master"
	player.volume_db = -8.0
	add_child(player)
	station = int(Settings.get_value("radio_station", 0))


func next_station() -> void:
	station = (station + 1) % STATIONS.size()
	Settings.set_value("radio_station", station)
	_tune()


func _process(_delta: float) -> void:
	var in_car: bool = world != null and world.player != null and world.player.vehicle != null and VehicleDB.category(String(world.player.vehicle.get("vid"))) != "air"
	if not in_car:
		if player.playing:
			player.stop()
		return
	if not player.playing and STATIONS[station].style != "off" and _streams.has(station):
		player.stream = _streams[station]
		player.play()
	elif not _streams.has(station) and STATIONS[station].style != "off" and _task < 0:
		_tune()
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		var s := AudioStreamWAV.new()
		s.format = AudioStreamWAV.FORMAT_16_BITS
		s.mix_rate = RATE
		s.data = _pending
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = _pending.size() / 2
		_streams[_task_station] = s
		if _task_station == station:
			player.stream = s
			player.play()


func _tune() -> void:
	player.stop()
	var st: Dictionary = STATIONS[station]
	if st.style == "off":
		EventBus.toast.emit("Radio off")
		return
	var tracks: Array = st.tracks
	EventBus.toast.emit("%s  -  %s" % [st.name, tracks[randi() % tracks.size()]])
	if _streams.has(station):
		player.stream = _streams[station]
		player.play()
	elif _task < 0:
		_task_station = station
		var cfg: Dictionary = st.duplicate()
		_task = WorkerThreadPool.add_task(func() -> void: _pending = render(cfg))


## Renders 8 bars of the station's style to 16-bit mono PCM.
static func render(st: Dictionary) -> PackedByteArray:
	var bpm: float = st.bpm
	var beat := 60.0 / bpm
	var bars := 8
	var n := int(RATE * beat * 4.0 * bars)
	var out := PackedFloat32Array()
	out.resize(n)
	var style: String = st.style
	var root := 45 + int(st.key)                     # A2 + key offset (MIDI)
	var prog: Array = {"pop": [0, 7, 9, 5], "synth": [0, 8, 3, 10], "lofi": [0, 5, 3, 10], "rock": [0, 10, 5, 7]}[style]
	var minor := style in ["synth", "lofi"]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(st.name)
	var lead_notes: Array = []
	for k in bars * 8:
		lead_notes.append([0, 3 if minor else 4, 7, 10 if minor else 11, 12, 7][rng.randi() % 6] + (12 if rng.randf() < 0.3 else 0))
	for i in n:
		var t := float(i) / RATE
		var beat_pos := t / beat
		var bar := int(beat_pos / 4.0)
		var chord_root: int = root + int(prog[bar % 4])
		var in_beat := fmod(beat_pos, 1.0)
		var s := 0.0
		# drums
		var kick_t := in_beat * beat
		var kick_on := true if style != "lofi" else (int(beat_pos) % 2 == 0)
		if kick_on:
			s += sin(TAU * (50.0 + 90.0 * exp(-kick_t * 30.0)) * kick_t) * exp(-kick_t * 9.0) * 0.55
		var snare := int(beat_pos) % 2 == 1
		if snare:
			s += (rng.randf() * 2.0 - 1.0) * exp(-kick_t * (18.0 if style != "lofi" else 10.0)) * (0.28 if style == "rock" else 0.2)
		var hat_t := fmod(beat_pos * 2.0, 1.0) * beat * 0.5
		s += (rng.randf() * 2.0 - 1.0) * exp(-hat_t * 70.0) * (0.06 if style != "lofi" else 0.03)
		# bass: root on 8ths
		var bf := 440.0 * pow(2.0, (chord_root - 12 - 69) / 12.0)
		var eighth := fmod(beat_pos * 2.0, 1.0)
		var bass_env := exp(-eighth * 3.0)
		var bph := fmod(t * bf, 1.0)
		s += ((bph * 2.0 - 1.0) * 0.6 + sin(TAU * bph) * 0.4) * 0.22 * bass_env if style != "lofi" else sin(TAU * bph) * 0.25
		# chords: three voices, soft pad / power chords
		for iv in ([0, 3 if minor else 4, 7] if style != "rock" else [0, 7, 12]):
			var f := 440.0 * pow(2.0, (chord_root + int(iv) - 69) / 12.0)
			var ph := fmod(t * f, 1.0)
			var wave := (ph * 2.0 - 1.0) if style in ["synth", "rock"] else sin(TAU * ph)
			if style == "rock":
				wave = clampf(wave * 3.0, -1.0, 1.0)
			s += wave * (0.05 if style != "lofi" else 0.07) * (0.6 + 0.4 * exp(-in_beat * 2.0))
		# lead: 8th-note melody / arpeggio
		var step := int(beat_pos * 2.0) % lead_notes.size()
		var lf := 440.0 * pow(2.0, (chord_root + 12 + int(lead_notes[step]) - 69) / 12.0)
		var lph := fmod(t * lf, 1.0)
		var lenv := exp(-eighth * (4.0 if style != "lofi" else 2.0))
		var lead := (absf(lph * 4.0 - 2.0) - 1.0) if style in ["pop", "lofi"] else (1.0 if lph < 0.5 else -1.0) * 0.6
		s += lead * 0.09 * lenv
		out[i] = s
	# lo-fi: crackle + gentle low-pass
	var data := PackedByteArray()
	data.resize(n * 2)
	var lp := 0.0
	var a := 0.35 if style == "lofi" else 0.8
	for i in n:
		lp += (out[i] - lp) * a
		var v := lp
		if style == "lofi" and rng.randf() < 0.0006:
			v += rng.randf_range(-0.3, 0.3)
		data.encode_s16(i * 2, int(clampf(v * 0.8, -1.0, 1.0) * 30000.0))
	return data
