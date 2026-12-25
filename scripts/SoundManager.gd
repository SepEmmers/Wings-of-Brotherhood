extends Node

## Autoload audio manager supporting Godot AudioStreamRandomizer banks (.tres),
## multi-variation neural foley WAVs (44.1 kHz 16-bit stereo PCM), smooth crossfading
## across contextual medieval ambience loops, surface-aware footsteps, dialogue voices,
## and pooled polyphonic 2D/3D SFX.

var sfx_streams: Dictionary = {}
var sfx_randomizers: Dictionary = {}
var sfx_pool: Array[AudioStreamPlayer] = []
var sfx_pool_idx: int = 0
var blip_player: AudioStreamPlayer

# Dual players for seamless crossfade between scene ambiences, full soundtrack music, & emotional motifs
var amb_players: Array[AudioStreamPlayer] = []
var music_players: Array[AudioStreamPlayer] = []
var stinger_player: AudioStreamPlayer
var layer_pasture_player: AudioStreamPlayer
var layer_mess_player: AudioStreamPlayer
var layer_wind_player: AudioStreamPlayer
var motif_player: AudioStreamPlayer
var _wind_target_intensity: float = 0.0
var _wind_cur_intensity: float = 0.0
var _wind_target_pitch: float = 1.0
var _wind_cur_pitch: float = 1.0
var _dive_whoosh_cd: float = 0.0
var active_amb_idx: int = 0
var current_amb_name: String = ""
var crossfade_t: float = 1.0
var crossfade_dur: float = 1.4
var active_music_idx: int = 0
var current_music_name: String = ""
var music_crossfade_t: float = 1.0
var music_crossfade_dur: float = 2.4
var _music_duck_db: float = 0.0
var _amb_duck_db: float = 0.0
var _motif_fading: bool = false
var _motif_fade_dur: float = 0.6
const AMB_TARGET_DB: float = -13.0
const MUSIC_TARGET_DB: float = -10.5
const MOTIF_TARGET_DB: float = -7.0
const STINGER_TARGET_DB: float = -6.5

# Dynamic interior acoustic filtering on Ambience bus (muffles outdoor wind/harbor + warm room reverb)
var _amb_lpf_effect: AudioEffectLowPassFilter = null
var _amb_reverb_effect: AudioEffectReverb = null
var _interior_blend_target: float = 0.0
var _interior_blend_cur: float = 0.0
var _interior_room_size_target: float = 0.34
var _interior_muffle_hz: float = 980.0
var _is_inside_interior: bool = false

# Adaptive Dynamic Music Director (Priority: Combat > Flight > Stealth > Interior > Base Region)
var _base_music_theme: String = ""
var _base_ambience_theme: String = ""
var _combat_music_timer: float = 0.0
var _stealth_music_timer: float = 0.0
var _flight_music_active: bool = false
var _flight_release_timer: float = 0.0
var _director_enabled: bool = false
var _director_active_mode: String = "base"

var step_cooldown: float = 0.0
var bird_startle_cooldown: float = 0.0
var current_surface: String = "cobble"

const AMBIENCE_FILES: Array[String] = [
	"amb_harbor.wav",
	"amb_hearth.wav",
	"amb_dawn_tension.wav",
	"amb_sanctuary.wav",
	"amb_wilds.wav",
	"amb_flight.wav",
	"amb_catacombs.wav",
	"amb_stealth.wav",
	"amb_combat.wav",
	"amb_layer_pasture.wav",
	"amb_layer_mess.wav",
	"amb_loop_hearth_3d.wav",
	"amb_loop_forge_3d.wav",
	"amb_loop_watermill_3d.wav",
	"amb_loop_canal_lap_3d.wav",
	"amb_loop_windmill_3d.wav",
]

const MUSIC_FILES: Array[String] = [
	"mus_title_theme.wav",
	"mus_bruges_harbor.wav",
	"mus_heverlee_valley.wav",
	"mus_hearth_tavern.wav",
	"mus_sanctuary_grove.wav",
	"mus_stealth_night.wav",
	"mus_combat_skirmish.wav",
	"mus_dragon_flight.wav",
	"mus_catacombs.wav",
]

const STINGER_FILES: Array[String] = [
	"mus_stinger_discovery.wav",
	"mus_stinger_caper_complete.wav",
	"mus_stinger_dragon_bond.wav",
	"mus_stinger_defeat.wav",
]

const MOTIF_FILES: Array[String] = [
	"mus_hatch_awakening.wav",
]

const SFX_FILES: Array[String] = [
	"sfx_step.wav",
	"sfx_step_cobble_1.wav", "sfx_step_cobble_2.wav", "sfx_step_cobble_3.wav",
	"sfx_step_wood_1.wav", "sfx_step_wood_2.wav", "sfx_step_wood_3.wav",
	"sfx_step_grass_1.wav", "sfx_step_grass_2.wav", "sfx_step_grass_3.wav",
	"sfx_step_dirt.wav", "sfx_horse_hoof.wav",
	"sfx_blip.wav",
	"sfx_voice_boy.wav", "sfx_voice_female.wav", "sfx_voice_gruff.wav",
	"sfx_voice_stern.wav", "sfx_voice_dragon.wav", "sfx_npc_greet.wav",
	"sfx_rope.wav", "sfx_rope_winch.wav",
	"sfx_knot_peg.wav", "sfx_knot_snag.wav", "sfx_knot_fail.wav", "sfx_knot_cinch.wav",
	"sfx_chime.wav", "sfx_splash.wav",
	"sfx_crate_pickup.wav", "sfx_door.wav", "sfx_journal.wav", "sfx_ui_click.wav",
	"sfx_item_acquire.wav", "sfx_map_open.wav",
	"sfx_ship_bell.wav", "sfx_dragon_purr.wav", "sfx_dragon_cry.wav", "sfx_campfire_warm.wav",
	"sfx_slash.wav", "sfx_swing.wav", "sfx_dodge.wav", "sfx_wing_beat.wav",
	"sfx_dragon_wing_heavy.wav", "sfx_dragon_fire.wav", "sfx_dragon_land.wav",
	"sfx_dragon_step.wav", "sfx_dragon_mount.wav", "sfx_gold_sense.wav",
	"sfx_jump.wav", "sfx_land.wav", "sfx_ledge_grab.wav", "sfx_mantle.wav",
	"sfx_swim_stroke.wav", "sfx_water_enter.wav", "sfx_crouch.wav",
	"sfx_throw.wav", "sfx_explosion_keg.wav", "sfx_keg_fuse.wav", "sfx_fire_ignite.wav",
	"sfx_smoke_pellet.wav", "sfx_paper_tear.wav", "sfx_coins.wav", "sfx_harvest.wav",
	"sfx_wood_impact.wav", "sfx_guard_alert.wav",
	"sfx_ballista.wav", "sfx_bolt.wav", "sfx_hit_thud.wav", "sfx_alert_horn.wav",
	"sfx_egg_crack.wav", "sfx_hatch_chirp.wav", "sfx_cage_break.wav",
	"sfx_butcher_chop.wav", "sfx_dragon_chomp.wav",
	"sfx_church_bell.wav", "sfx_oven_crackle.wav",
	"sfx_hatch_rumble.wav", "sfx_hatch_awakening.wav",
]

const RANDOMIZER_IDS: Array[String] = [
	"sfx_step_cobble", "sfx_step_wood", "sfx_step_grass", "sfx_step_dirt", "sfx_step", "sfx_horse_hoof",
	"sfx_blip", "sfx_voice_boy", "sfx_voice_female", "sfx_voice_gruff",
	"sfx_voice_stern", "sfx_voice_dragon", "sfx_npc_greet",
	"sfx_rope", "sfx_rope_winch",
	"sfx_knot_peg", "sfx_knot_snag", "sfx_knot_fail", "sfx_knot_cinch",
	"sfx_chime", "sfx_splash",
	"sfx_crate_pickup", "sfx_door", "sfx_journal", "sfx_ui_click",
	"sfx_item_acquire", "sfx_map_open",
	"sfx_ship_bell", "sfx_dragon_purr", "sfx_dragon_cry", "sfx_campfire_warm",
	"sfx_slash", "sfx_swing", "sfx_dodge", "sfx_wing_beat",
	"sfx_dragon_wing_heavy", "sfx_dragon_fire", "sfx_dragon_land",
	"sfx_dragon_step", "sfx_dragon_mount", "sfx_gold_sense",
	"sfx_jump", "sfx_land", "sfx_ledge_grab", "sfx_mantle",
	"sfx_swim_stroke", "sfx_water_enter", "sfx_crouch",
	"sfx_throw", "sfx_explosion_keg", "sfx_keg_fuse", "sfx_fire_ignite",
	"sfx_smoke_pellet", "sfx_paper_tear", "sfx_coins", "sfx_harvest",
	"sfx_wood_impact", "sfx_guard_alert",
	"sfx_ballista", "sfx_bolt", "sfx_hit_thud", "sfx_alert_horn",
	"sfx_egg_crack", "sfx_hatch_chirp", "sfx_cage_break",
	"sfx_butcher_chop", "sfx_dragon_chomp",
	"sfx_church_bell", "sfx_oven_crackle",
	"sfx_hatch_rumble", "sfx_hatch_awakening",
]

var _audio_loaded: bool = false
var _pending_wav_queue: Array[Dictionary] = []
var _pending_wav_total: int = 0


func _ready() -> void:
	_ensure_audio_buses()

	for _i in range(12):
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		p.volume_db = -4.0
		add_child(p)
		sfx_pool.append(p)

	blip_player = AudioStreamPlayer.new()
	blip_player.bus = "Voices"
	blip_player.volume_db = -11.0
	add_child(blip_player)

	for _i in range(2):
		var ap := AudioStreamPlayer.new()
		ap.bus = "Ambience"
		ap.volume_db = -80.0
		add_child(ap)
		amb_players.append(ap)

	for _i in range(2):
		var mp := AudioStreamPlayer.new()
		mp.bus = "Music"
		mp.volume_db = -80.0
		add_child(mp)
		music_players.append(mp)

	stinger_player = AudioStreamPlayer.new()
	stinger_player.bus = "Music"
	stinger_player.volume_db = STINGER_TARGET_DB
	add_child(stinger_player)

	layer_pasture_player = AudioStreamPlayer.new()
	layer_pasture_player.bus = "Ambience"
	layer_pasture_player.volume_db = -80.0
	add_child(layer_pasture_player)

	layer_mess_player = AudioStreamPlayer.new()
	layer_mess_player.bus = "Ambience"
	layer_mess_player.volume_db = -80.0
	add_child(layer_mess_player)

	layer_wind_player = AudioStreamPlayer.new()
	layer_wind_player.bus = "Ambience"
	layer_wind_player.volume_db = -80.0
	add_child(layer_wind_player)

	motif_player = AudioStreamPlayer.new()
	motif_player.bus = "Music"
	motif_player.volume_db = MOTIF_TARGET_DB
	add_child(motif_player)

	if GameState != null:
		apply_audio_settings(
			GameState.master_volume,
			GameState.ambience_volume,
			GameState.sfx_volume,
			GameState.voices_volume,
			GameState.audio_muted,
			GameState.music_volume
		)

	if _is_headless() or _is_automated_cli():
		_load_all_wavs()
		start_ambience()


func _exit_tree() -> void:
	for ap in amb_players:
		if is_instance_valid(ap):
			ap.stop()
			ap.stream = null
	for mp in music_players:
		if is_instance_valid(mp):
			mp.stop()
			mp.stream = null
	for lp in [layer_pasture_player, layer_mess_player, layer_wind_player, motif_player, stinger_player]:
		if is_instance_valid(lp):
			lp.stop()
			lp.stream = null
	for sp in sfx_pool:
		if is_instance_valid(sp):
			sp.stop()
			sp.stream = null
	if is_instance_valid(blip_player):
		blip_player.stop()
		blip_player.stream = null
	sfx_streams.clear()
	sfx_randomizers.clear()
	amb_players.clear()
	music_players.clear()
	sfx_pool.clear()


func _process(delta: float) -> void:
	if step_cooldown > 0.0:
		step_cooldown -= delta
	if bird_startle_cooldown > 0.0:
		bird_startle_cooldown -= delta
	if _dive_whoosh_cd > 0.0:
		_dive_whoosh_cd = maxf(0.0, _dive_whoosh_cd - delta)

	if is_instance_valid(layer_wind_player):
		_wind_cur_intensity = move_toward(_wind_cur_intensity, _wind_target_intensity, delta * (2.6 if _wind_target_intensity > _wind_cur_intensity else 1.8))
		_wind_cur_pitch = lerpf(_wind_cur_pitch, _wind_target_pitch, clampf(delta * 5.0, 0.0, 1.0))
		if _wind_cur_intensity > 0.015:
			var wstream: AudioStream = sfx_streams.get("amb_flight.wav")
			if wstream != null:
				if layer_wind_player.stream != wstream:
					layer_wind_player.stream = wstream
				if not layer_wind_player.playing:
					layer_wind_player.play()
				layer_wind_player.volume_db = lerpf(-38.0, -9.5, clampf(_wind_cur_intensity, 0.0, 1.0)) + _amb_duck_db
				layer_wind_player.pitch_scale = clampf(_wind_cur_pitch, 0.72, 1.55)
		elif layer_wind_player.playing:
			layer_wind_player.volume_db = -80.0
			layer_wind_player.stop()

	var motif_active := is_instance_valid(motif_player) and motif_player.playing
	var stinger_active := is_instance_valid(stinger_player) and stinger_player.playing
	if _motif_fading and motif_active:
		motif_player.volume_db -= delta * (48.0 / maxf(0.1, _motif_fade_dur))
		if motif_player.volume_db <= -55.0:
			motif_player.stop()
			_motif_fading = false
			motif_active = false
	_amb_duck_db = move_toward(_amb_duck_db, -6.5 if motif_active else 0.0, delta * 9.0)
	_music_duck_db = move_toward(_music_duck_db, -9.5 if motif_active else (-5.5 if stinger_active else 0.0), delta * 12.0)

	_step_dynamic_music_director(delta)

	# Smoothly blend interior acoustic low-pass filter & warm room reverb on the Ambience bus
	if _amb_lpf_effect != null and _amb_reverb_effect != null:
		_interior_blend_cur = move_toward(_interior_blend_cur, _interior_blend_target, delta * 2.4)
		var b := clampf(_interior_blend_cur, 0.0, 1.0)
		# Exponential frequency glide: 18500 Hz (open outdoor) <-> _interior_muffle_hz (~980 Hz indoor)
		_amb_lpf_effect.cutoff_hz = exp(lerpf(log(18500.0), log(maxf(320.0, _interior_muffle_hz)), b))
		_amb_reverb_effect.room_size = lerpf(0.12, _interior_room_size_target, b)
		_amb_reverb_effect.wet = lerpf(0.0, 0.24, b)
		_amb_reverb_effect.dry = lerpf(1.0, 0.88, b)

	if amb_players.size() == 2:
		var incoming := amb_players[active_amb_idx]
		var outgoing := amb_players[1 - active_amb_idx]
		var interior_amb_atten := lerpf(0.0, -3.5, _interior_blend_cur)
		if crossfade_t < 1.0:
			crossfade_t = minf(1.0, crossfade_t + delta / maxf(0.05, crossfade_dur))
			incoming.volume_db = lerpf(-50.0, AMB_TARGET_DB + _amb_duck_db + interior_amb_atten, crossfade_t)
			outgoing.volume_db = lerpf(AMB_TARGET_DB + _amb_duck_db + interior_amb_atten, -60.0, crossfade_t)
			if crossfade_t >= 1.0 and outgoing.playing:
				outgoing.stop()
		elif incoming.playing:
			incoming.volume_db = AMB_TARGET_DB + _amb_duck_db + interior_amb_atten

	if music_players.size() == 2:
		var m_in := music_players[active_music_idx]
		var m_out := music_players[1 - active_music_idx]
		if music_crossfade_t < 1.0:
			music_crossfade_t = minf(1.0, music_crossfade_t + delta / maxf(0.05, music_crossfade_dur))
			if current_music_name.is_empty():
				m_out.volume_db = lerpf(MUSIC_TARGET_DB + _music_duck_db, -64.0, music_crossfade_t)
				if music_crossfade_t >= 1.0 and m_out.playing:
					m_out.stop()
			else:
				m_in.volume_db = lerpf(-54.0, MUSIC_TARGET_DB + _music_duck_db, music_crossfade_t)
				m_out.volume_db = lerpf(MUSIC_TARGET_DB + _music_duck_db, -64.0, music_crossfade_t)
				if music_crossfade_t >= 1.0 and m_out.playing:
					m_out.stop()
		elif not current_music_name.is_empty() and m_in.playing:
			m_in.volume_db = MUSIC_TARGET_DB + _music_duck_db


func _is_automated_cli() -> bool:
	var user_args := OS.get_cmdline_user_args()
	for arg in user_args:
		var a := str(arg)
		if a in ["--smoke-regions", "--visual-audit", "--canal-audit", "--world-audit"] or a.begins_with("--audit-shots"):
			return true
	return false


func begin_chunked_audio_load() -> void:
	if _audio_loaded:
		_pending_wav_queue.clear()
		_pending_wav_total = 0
		return
	if not _pending_wav_queue.is_empty():
		return
	for fname in AMBIENCE_FILES:
		_pending_wav_queue.append({"kind": "wav", "fname": fname, "dir": "res://assets/audio/", "loop": true})
	for fname in MUSIC_FILES:
		_pending_wav_queue.append({"kind": "wav", "fname": fname, "dir": "res://assets/audio/music/", "loop": true})
	for fname in STINGER_FILES:
		_pending_wav_queue.append({"kind": "wav", "fname": fname, "dir": "res://assets/audio/music/", "loop": false})
	for fname in MOTIF_FILES:
		_pending_wav_queue.append({"kind": "wav", "fname": fname, "dir": "res://assets/audio/", "loop": false})
	for fname in SFX_FILES:
		_pending_wav_queue.append({"kind": "wav", "fname": fname, "dir": "res://assets/audio/", "loop": false})
	for rid in RANDOMIZER_IDS:
		_pending_wav_queue.append({"kind": "rand", "id": rid})
	_pending_wav_total = maxi(1, _pending_wav_queue.size())


func step_chunked_audio_load(batch_size: int = 8) -> float:
	if _audio_loaded:
		return 1.0
	if _pending_wav_queue.is_empty():
		begin_chunked_audio_load()
	var count := 0
	while count < batch_size and not _pending_wav_queue.is_empty():
		var item: Dictionary = _pending_wav_queue.pop_front()
		if str(item.get("kind", "wav")) == "rand":
			var rid := str(item.get("id", ""))
			if not rid.is_empty() and not sfx_randomizers.has(rid):
				var rstream := _load_randomizer_bank(rid)
				if rstream != null:
					sfx_randomizers[rid] = rstream
		else:
			var fname := str(item.get("fname", ""))
			var dir_path := str(item.get("dir", "res://assets/audio/"))
			if not sfx_streams.has(fname):
				var stream := _load_wav_direct(dir_path + fname, bool(item.get("loop", false)))
				if stream != null:
					sfx_streams[fname] = stream
		count += 1
	if _pending_wav_queue.is_empty():
		_audio_loaded = true
		return 1.0
	return clampf(1.0 - float(_pending_wav_queue.size()) / float(_pending_wav_total), 0.0, 1.0)


func ensure_audio_loaded() -> void:
	if _audio_loaded:
		return
	_load_all_wavs()


func _load_all_wavs() -> void:
	if _audio_loaded:
		return
	for fname in AMBIENCE_FILES:
		if not sfx_streams.has(fname):
			var stream := _load_wav_direct("res://assets/audio/" + fname, true)
			if stream != null:
				sfx_streams[fname] = stream
	for fname in MUSIC_FILES:
		if not sfx_streams.has(fname):
			var mus_stream := _load_wav_direct("res://assets/audio/music/" + fname, true)
			if mus_stream != null:
				sfx_streams[fname] = mus_stream
	for fname in STINGER_FILES:
		if not sfx_streams.has(fname):
			var st_stream := _load_wav_direct("res://assets/audio/music/" + fname, false)
			if st_stream != null:
				sfx_streams[fname] = st_stream
	for fname in MOTIF_FILES:
		if not sfx_streams.has(fname):
			var mstream := _load_wav_direct("res://assets/audio/" + fname, false)
			if mstream != null:
				sfx_streams[fname] = mstream
	for fname in SFX_FILES:
		if not sfx_streams.has(fname):
			var stream := _load_wav_direct("res://assets/audio/" + fname, false)
			if stream != null:
				sfx_streams[fname] = stream
	for rid in RANDOMIZER_IDS:
		if not sfx_randomizers.has(rid):
			var rstream := _load_randomizer_bank(rid)
			if rstream != null:
				sfx_randomizers[rid] = rstream
	_pending_wav_queue.clear()
	_audio_loaded = true


## Loads a native Godot AudioStreamRandomizer .tres from assets/audio/randomizers/,
## or builds one directly from variation WAVs in assets/audio/sfx/<sound_id>/ if not yet imported.
func _load_randomizer_bank(sound_id: String) -> AudioStreamRandomizer:
	var tres_path := "res://assets/audio/randomizers/%s.tres" % sound_id
	if ResourceLoader.exists(tres_path):
		var loaded := ResourceLoader.load(tres_path)
		if loaded is AudioStreamRandomizer and (loaded as AudioStreamRandomizer).streams_count > 0:
			return loaded as AudioStreamRandomizer

	var var_dir_res := "res://assets/audio/sfx/%s" % sound_id
	var var_dir_abs := ProjectSettings.globalize_path(var_dir_res)
	if not DirAccess.dir_exists_absolute(var_dir_abs):
		return null

	var rand_stream := AudioStreamRandomizer.new()
	rand_stream.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	rand_stream.random_pitch = 1.08
	rand_stream.random_volume_offset_db = 1.5

	var idx := 0
	for v in range(1, 9):
		var v_path := "%s/%s_%02d.wav" % [var_dir_res, sound_id, v]
		var wav := _load_wav_direct(v_path, false)
		if wav != null:
			rand_stream.add_stream(idx, wav, 1.0)
			idx += 1
	return rand_stream if idx > 0 else null


func _resolve_sfx_stream(key: String) -> AudioStream:
	var base_id := key.trim_suffix(".wav")
	if sfx_randomizers.has(base_id):
		return sfx_randomizers[base_id] as AudioStream
	var fname := key if key.ends_with(".wav") else (key + ".wav")
	return sfx_streams.get(fname) as AudioStream


func _load_wav_direct(res_path: String, loop: bool) -> AudioStreamWAV:
	var abs_path := ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_path):
		return null
	var bytes := FileAccess.get_file_as_bytes(abs_path)
	if bytes.size() < 44:
		return null

	var pos := 12
	var sample_rate := 44100
	var channels := 1
	var data_offset := 44
	var data_size := bytes.size() - 44

	while pos + 8 <= bytes.size():
		var chunk_id := bytes.slice(pos, pos + 4).get_string_from_ascii()
		var chunk_len := bytes.decode_u32(pos + 4)
		if chunk_id == "fmt ":
			channels = bytes.decode_u16(pos + 10)
			sample_rate = bytes.decode_u32(pos + 12)
		elif chunk_id == "data":
			data_offset = pos + 8
			data_size = mini(chunk_len, bytes.size() - data_offset)
			break
		pos += 8 + chunk_len
		if chunk_len % 2 == 1:
			pos += 1

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = (channels == 2)
	wav.data = bytes.slice(data_offset, data_offset + data_size)
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(data_size / (2 * channels))
	return wav


func start_ambience() -> void:
	ensure_audio_loaded()
	set_ambience("amb_harbor.wav", 0.2)


func _is_headless() -> bool:
	return OS.has_feature("headless") or DisplayServer.get_name() == "headless"


func set_ambience(track_name: String, fade_sec: float = 1.4) -> void:
	var resolved := track_name
	if not resolved.begins_with("amb_") and not resolved.ends_with(".wav"):
		resolved = "amb_" + resolved
	if not resolved.ends_with(".wav"):
		resolved += ".wav"
	if _is_headless():
		current_amb_name = resolved
		return
	if resolved == current_amb_name and amb_players[active_amb_idx].playing:
		return
	if not _is_headless():
		ensure_audio_loaded()
	var stream: AudioStreamWAV = sfx_streams.get(resolved)
	if stream == null:
		return
	current_amb_name = resolved
	active_amb_idx = 1 - active_amb_idx
	var incoming := amb_players[active_amb_idx]
	incoming.stream = stream
	incoming.volume_db = -50.0
	incoming.play()
	crossfade_dur = maxf(0.1, fade_sec)
	crossfade_t = 0.0


## Crossfade seamlessly to a full dark-medieval soundtrack track on the dedicated Music bus.
func set_music(track_name: String, fade_sec: float = 2.4) -> void:
	var resolved := track_name.strip_edges()
	if resolved.is_empty():
		stop_music(fade_sec)
		return
	if not resolved.begins_with("mus_") and not resolved.ends_with(".wav"):
		resolved = "mus_" + resolved
	if not resolved.ends_with(".wav"):
		resolved += ".wav"
	if resolved == "mus_title_theme.wav":
		_director_enabled = false
		clear_dynamic_music_state()
		_base_music_theme = resolved
	elif resolved in ["mus_heverlee_valley.wav", "mus_bruges_harbor.wav", "mus_sanctuary_grove.wav", "mus_catacombs.wav"]:
		_base_music_theme = resolved
	_apply_music_track(resolved, fade_sec)


func _apply_music_track(resolved: String, fade_sec: float = 2.4) -> void:
	if _is_headless():
		current_music_name = resolved
		return
	if resolved == current_music_name and music_players.size() == 2 and music_players[active_music_idx].playing:
		return
	ensure_audio_loaded()
	var stream: AudioStreamWAV = sfx_streams.get(resolved)
	if stream == null:
		stream = _load_wav_direct("res://assets/audio/music/" + resolved, true)
		if stream != null:
			sfx_streams[resolved] = stream
	if stream == null:
		return
	current_music_name = resolved
	active_music_idx = 1 - active_music_idx
	var incoming := music_players[active_music_idx]
	incoming.stream = stream
	incoming.volume_db = -54.0
	incoming.play()
	music_crossfade_dur = maxf(0.15, fade_sec)
	music_crossfade_t = 0.0


func _normalize_music_name(track_name: String) -> String:
	var resolved := track_name.strip_edges()
	if resolved.is_empty():
		return ""
	if not resolved.begins_with("mus_") and not resolved.ends_with(".wav"):
		resolved = "mus_" + resolved
	if not resolved.ends_with(".wav"):
		resolved += ".wav"
	return resolved


func _normalize_ambience_name(track_name: String) -> String:
	var resolved := track_name.strip_edges()
	if resolved.is_empty():
		return ""
	if not resolved.begins_with("amb_") and not resolved.ends_with(".wav"):
		resolved = "amb_" + resolved
	if not resolved.ends_with(".wav"):
		resolved += ".wav"
	return resolved


## Sets the region's baseline exploration music & ambience and activates the adaptive director
## so combat, dragon flight, stealth tension, and walk-in interiors override and resolve smoothly.
func set_region_music(music_name: String, ambience_name: String = "", fade_sec: float = 2.2) -> void:
	_base_music_theme = _normalize_music_name(music_name)
	if not ambience_name.strip_edges().is_empty():
		_base_ambience_theme = _normalize_ambience_name(ambience_name)
	_director_enabled = not _base_music_theme.is_empty() and _base_music_theme != "mus_title_theme.wav"
	if _director_enabled:
		_evaluate_dynamic_music(fade_sec)
	elif not _base_music_theme.is_empty():
		_apply_music_track(_base_music_theme, fade_sec)
		if not _base_ambience_theme.is_empty():
			set_ambience(_base_ambience_theme, fade_sec)


func clear_dynamic_music_state() -> void:
	_combat_music_timer = 0.0
	_stealth_music_timer = 0.0
	_flight_music_active = false
	_flight_release_timer = 0.0
	_director_active_mode = "base"


func is_music_director_enabled() -> bool:
	return _director_enabled


func get_dynamic_music_mode() -> String:
	return _director_active_mode


## Triggers or extends active combat skirmish music (melee hits, guard chase, taking damage, alarms).
func notify_combat_activity(hold_sec: float = 9.0) -> void:
	if not _director_enabled and not _base_music_theme.is_empty() and _base_music_theme != "mus_title_theme.wav":
		_director_enabled = true
	if not _director_enabled:
		return
	var was_combat := _combat_music_timer > 0.0
	_combat_music_timer = maxf(_combat_music_timer, clampf(hold_sec, 1.5, 30.0))
	if not was_combat:
		_evaluate_dynamic_music(0.75)


## Triggers or extends stealth/suspicion tension music (guard curious/searching, moderate heat, night sneak).
func notify_stealth_tension(hold_sec: float = 4.5) -> void:
	if not _director_enabled:
		return
	var was_stealth := _stealth_music_timer > 0.0
	_stealth_music_timer = maxf(_stealth_music_timer, clampf(hold_sec, 1.0, 20.0))
	if not was_stealth and _combat_music_timer <= 0.0:
		_evaluate_dynamic_music(1.25)


## Toggles soaring dragon flight music with a brief landing hysteresis so ground skims don't flicker.
func set_flight_music_active(active: bool) -> void:
	if not _director_enabled:
		_flight_music_active = false
		_flight_release_timer = 0.0
		return
	if active:
		var was_active := _flight_music_active or _flight_release_timer > 0.0
		_flight_music_active = true
		_flight_release_timer = 0.0
		if not was_active and _combat_music_timer <= 0.0:
			_evaluate_dynamic_music(1.35)
	elif _flight_music_active:
		_flight_music_active = false
		_flight_release_timer = 1.2


func _step_dynamic_music_director(delta: float) -> void:
	if not _director_enabled:
		return
	var needs_eval := false
	if _combat_music_timer > 0.0:
		_combat_music_timer = maxf(0.0, _combat_music_timer - delta)
		if _combat_music_timer <= 0.0:
			needs_eval = true
	if _stealth_music_timer > 0.0:
		_stealth_music_timer = maxf(0.0, _stealth_music_timer - delta)
		if _stealth_music_timer <= 0.0:
			needs_eval = true
	if _flight_release_timer > 0.0:
		_flight_release_timer = maxf(0.0, _flight_release_timer - delta)
		if _flight_release_timer <= 0.0:
			needs_eval = true
	if needs_eval:
		_evaluate_dynamic_music(2.4)


func _evaluate_dynamic_music(override_fade: float = -1.0) -> void:
	if not _director_enabled:
		return
	var target_mode := "base"
	var target_music := _base_music_theme
	var target_amb := _base_ambience_theme
	var fade := 2.4

	if _combat_music_timer > 0.0:
		target_mode = "combat"
		target_music = "mus_combat_skirmish.wav"
		target_amb = "amb_hearth.wav" if _is_inside_interior else "amb_combat.wav"
		fade = 0.75
	elif _flight_music_active or _flight_release_timer > 0.0:
		target_mode = "flight"
		target_music = "mus_dragon_flight.wav"
		target_amb = _base_ambience_theme if not _base_ambience_theme.is_empty() else "amb_wilds.wav"
		fade = 1.35
	elif _stealth_music_timer > 0.0:
		target_mode = "stealth"
		target_music = "mus_stealth_night.wav"
		target_amb = "amb_hearth.wav" if _is_inside_interior else "amb_stealth.wav"
		fade = 1.3
	elif _is_inside_interior and _base_music_theme != "mus_catacombs.wav":
		target_mode = "interior"
		target_music = "mus_hearth_tavern.wav"
		target_amb = "amb_hearth.wav"
		fade = 1.65

	if override_fade > 0.0:
		fade = override_fade
	_director_active_mode = target_mode
	if not target_music.is_empty():
		_apply_music_track(target_music, fade)
	if not target_amb.is_empty():
		set_ambience(target_amb, minf(fade, 1.8))


func stop_music(fade_sec: float = 1.6) -> void:
	_director_enabled = false
	clear_dynamic_music_state()
	if current_music_name.is_empty():
		return
	current_music_name = ""
	if _is_headless() or music_players.size() != 2:
		return
	active_music_idx = 1 - active_music_idx
	music_crossfade_dur = maxf(0.15, fade_sec)
	music_crossfade_t = 0.0


## Plays a short non-looping musical stinger (discovery, caper_complete, dragon_bond, defeat) while gently ducking the score.
func play_stinger(stinger_name: String) -> void:
	if _is_headless() or not is_instance_valid(stinger_player):
		return
	ensure_audio_loaded()
	var resolved := stinger_name.strip_edges()
	if not resolved.begins_with("mus_stinger_") and not resolved.ends_with(".wav"):
		resolved = "mus_stinger_" + resolved
	if not resolved.ends_with(".wav"):
		resolved += ".wav"
	var stream: AudioStreamWAV = sfx_streams.get(resolved)
	if stream == null:
		stream = _load_wav_direct("res://assets/audio/music/" + resolved, false)
		if stream != null:
			sfx_streams[resolved] = stream
	if stream == null:
		return
	stinger_player.stream = stream
	stinger_player.volume_db = STINGER_TARGET_DB
	stinger_player.play()


## Smoothly applies low-pass muffling & warm room reverb on the Ambience bus when walking indoors/outdoors.
func set_interior_acoustics(inside: bool, room_size: float = 0.34, muffle_hz: float = 980.0) -> void:
	var changed := (_is_inside_interior != inside)
	_is_inside_interior = inside
	_interior_blend_target = 1.0 if inside else 0.0
	_interior_room_size_target = clampf(room_size, 0.15, 0.85)
	_interior_muffle_hz = clampf(muffle_hz, 380.0, 4000.0)
	if changed and _director_enabled:
		_evaluate_dynamic_music(1.65)


func is_inside_interior_acoustics() -> bool:
	return _is_inside_interior


func set_surface(surface_name: String) -> void:
	current_surface = surface_name


func update_spatial_layers(pasture_weight: float, mess_weight: float) -> void:
	if _is_headless():
		return
	_apply_spatial_layer(layer_pasture_player, "amb_layer_pasture.wav", pasture_weight)
	_apply_spatial_layer(layer_mess_player, "amb_layer_mess.wav", mess_weight)


func stop_spatial_layers() -> void:
	for lp in [layer_pasture_player, layer_mess_player]:
		if is_instance_valid(lp):
			if lp.playing:
				lp.stop()
			lp.volume_db = -80.0


func _apply_spatial_layer(player_node: AudioStreamPlayer, wav_key: String, weight: float) -> void:
	if not is_instance_valid(player_node):
		return
	var w := clampf(weight, 0.0, 1.0)
	if w <= 0.02:
		if player_node.playing:
			player_node.stop()
		player_node.volume_db = -80.0
		return
	if player_node.stream == null:
		player_node.stream = sfx_streams.get(wav_key)
	if player_node.stream != null and not player_node.playing:
		player_node.play()
	player_node.volume_db = linear_to_db(clampf(w * 0.25, 0.0001, 1.0))


func _play_sfx(fname: String, volume_db: float = -4.0, pitch_min: float = 1.0, pitch_max: float = 1.0) -> void:
	if _is_headless():
		return
	ensure_audio_loaded()
	var stream: AudioStream = _resolve_sfx_stream(fname)
	if stream == null:
		return
	var p := sfx_pool[sfx_pool_idx]
	sfx_pool_idx = (sfx_pool_idx + 1) % sfx_pool.size()
	p.stream = stream
	p.volume_db = volume_db
	if stream is AudioStreamRandomizer:
		# Let AudioStreamRandomizer handle natural pitch/volume jitter; preserve intentional pitch shifts (e.g. dive whoosh/thunder)
		p.pitch_scale = 0.5 * (pitch_min + pitch_max)
	else:
		p.pitch_scale = randf_range(pitch_min, pitch_max) if not is_equal_approx(pitch_min, pitch_max) else pitch_min
	p.play()


func play_step(sprinting: bool = false, surface_override: String = "", crouching: bool = false) -> void:
	if _is_headless() or step_cooldown > 0.0:
		return
	ensure_audio_loaded()
	var surf := current_surface if surface_override.is_empty() else surface_override
	var bank_id := "sfx_step_%s" % surf
	var vol := -10.5 if sprinting else (-17.5 if crouching else -13.5)
	if surf == "grass":
		vol -= 2.5
	elif surf == "dirt":
		vol -= 1.0
	if sfx_randomizers.has(bank_id):
		_play_sfx(bank_id, vol, 1.0, 1.0)
	else:
		var variant := randi_range(1, 3)
		var fname := "sfx_step_%s_%d.wav" % [surf, variant]
		if not sfx_streams.has(fname):
			fname = "sfx_step_%s.wav" % surf
		if not sfx_streams.has(fname):
			fname = "sfx_step.wav"
		_play_sfx(fname, vol, 0.94, 1.08)
	step_cooldown = 0.25 if sprinting else (0.46 if crouching else 0.36)


func play_voice_blip(voice_kind: String = "default", pitch: float = 1.0) -> void:
	if _is_headless():
		return
	ensure_audio_loaded()
	var fname := "sfx_blip.wav"
	match voice_kind:
		"boy": fname = "sfx_voice_boy.wav"
		"female": fname = "sfx_voice_female.wav"
		"gruff": fname = "sfx_voice_gruff.wav"
		"stern": fname = "sfx_voice_stern.wav"
		"dragon": fname = "sfx_voice_dragon.wav"
	var stream: AudioStream = _resolve_sfx_stream(fname)
	if stream == null:
		stream = _resolve_sfx_stream("sfx_blip.wav")
	if stream != null:
		blip_player.stream = stream
		blip_player.pitch_scale = pitch if (stream is AudioStreamRandomizer) else (pitch * randf_range(0.95, 1.05))
		blip_player.volume_db = -8.0 if voice_kind == "dragon" else -11.0
		blip_player.play()


func play_blip(pitch: float = 1.0) -> void:
	play_voice_blip("default", pitch)


func play_rope() -> void:
	_play_sfx("sfx_rope.wav", -4.0, 0.96, 1.05)


func play_rope_winch() -> void:
	_play_sfx("sfx_rope_winch.wav", -3.5, 0.98, 1.04)


func play_knot_peg(step_idx: int = 1) -> void:
	var p := 0.92 + float(step_idx) * 0.06
	_play_sfx("sfx_knot_peg.wav", -5.0, p, p + 0.03)


func play_knot_snag() -> void:
	_play_sfx("sfx_knot_snag.wav", -3.0, 0.94, 1.04)


func play_knot_fail() -> void:
	_play_sfx("sfx_knot_fail.wav", -3.5, 0.98, 1.02)


func play_knot_cinch() -> void:
	_play_sfx("sfx_knot_cinch.wav", -3.0, 1.0, 1.0)


func play_chime() -> void:
	_play_sfx("sfx_chime.wav", -4.5, 1.0, 1.0)


func play_splash() -> void:
	_play_sfx("sfx_splash.wav", -5.5, 0.95, 1.07)


func play_crate_pickup() -> void:
	_play_sfx("sfx_crate_pickup.wav", -5.0, 0.95, 1.05)


func play_door() -> void:
	_play_sfx("sfx_door.wav", -4.5, 0.97, 1.03)


func play_journal() -> void:
	_play_sfx("sfx_journal.wav", -6.0, 0.96, 1.05)


func play_ui_click() -> void:
	_play_sfx("sfx_ui_click.wav", -8.0, 0.96, 1.05)


func play_ship_bell() -> void:
	_play_sfx("sfx_ship_bell.wav", -4.0, 1.0, 1.0)


func play_dragon_purr() -> void:
	_play_sfx("sfx_dragon_purr.wav", -3.0, 0.98, 1.03)


func play_dragon_cry() -> void:
	_play_sfx("sfx_dragon_cry.wav", -4.0, 0.98, 1.02)


func play_campfire_warm() -> void:
	_play_sfx("sfx_campfire_warm.wav", -5.0, 0.98, 1.02)


func play_slash(pitch_scale: float = -1.0) -> void:
	if pitch_scale > 0.0:
		_play_sfx("sfx_slash.wav", -3.5, pitch_scale - 0.02, pitch_scale + 0.02)
	else:
		_play_sfx("sfx_slash.wav", -3.5, 0.94, 1.08)


func play_swing() -> void:
	if _resolve_sfx_stream("sfx_swing") != null:
		_play_sfx("sfx_swing", -4.0, 0.95, 1.05)
	else:
		_play_sfx("sfx_rope.wav", -4.0, 0.92, 1.04)


func play_dodge() -> void:
	_play_sfx("sfx_dodge.wav", -4.5, 0.94, 1.06)


func play_wing_beat(heavy: bool = false, stage: int = 2) -> void:
	var pitch := 1.18 if stage <= 1 else (1.0 if stage == 2 else (0.88 if stage == 3 else 0.78))
	if heavy and _resolve_sfx_stream("sfx_dragon_wing_heavy") != null:
		_play_sfx("sfx_dragon_wing_heavy", -2.0, pitch - 0.04, pitch + 0.04)
	else:
		_play_sfx("sfx_wing_beat", -3.0 if stage >= 2 else -5.5, pitch - 0.04, pitch + 0.04)


func play_dragon_fire(stage: int = 2) -> void:
	var pitch := 1.18 if stage <= 1 else (1.02 if stage == 2 else (0.90 if stage == 3 else 0.80))
	var vol := -3.0 if stage <= 1 else (-1.0 if stage == 2 else 0.5)
	if _resolve_sfx_stream("sfx_dragon_fire") != null:
		_play_sfx("sfx_dragon_fire", vol, pitch - 0.04, pitch + 0.04)
	else:
		_play_sfx("sfx_oven_crackle.wav", -2.0, 0.72, 0.84)


func play_dragon_land(stage: int = 2) -> void:
	var pitch := 1.15 if stage <= 1 else (1.0 if stage == 2 else 0.85)
	if _resolve_sfx_stream("sfx_dragon_land") != null:
		_play_sfx("sfx_dragon_land", -2.5, pitch - 0.04, pitch + 0.04)
	else:
		play_perch_land()


func play_dragon_step(stage: int = 2, running: bool = false) -> void:
	var pitch := 1.18 if stage <= 1 else (1.0 if stage == 2 else 0.86)
	var vol := (-7.5 if running else -10.5) + (1.5 if stage >= 3 else 0.0)
	if _resolve_sfx_stream("sfx_dragon_step") != null:
		_play_sfx("sfx_dragon_step", vol, pitch - 0.05, pitch + 0.05)


func play_dragon_mount() -> void:
	if _resolve_sfx_stream("sfx_dragon_mount") != null:
		_play_sfx("sfx_dragon_mount", -4.0, 0.96, 1.05)
	else:
		play_dodge()


func play_gold_sense() -> void:
	if _resolve_sfx_stream("sfx_gold_sense") != null:
		_play_sfx("sfx_gold_sense", -3.5, 0.98, 1.03)
	else:
		play_chime()


func play_jump() -> void:
	if _resolve_sfx_stream("sfx_jump") != null:
		_play_sfx("sfx_jump", -8.0, 0.96, 1.06)


func play_land(heavy: bool = false) -> void:
	if _resolve_sfx_stream("sfx_land") != null:
		_play_sfx("sfx_land", -5.5 if heavy else -9.5, 0.90 if heavy else 0.98, 0.98 if heavy else 1.06)


func play_ledge_grab() -> void:
	if _resolve_sfx_stream("sfx_ledge_grab") != null:
		_play_sfx("sfx_ledge_grab", -6.0, 0.95, 1.06)


func play_mantle() -> void:
	if _resolve_sfx_stream("sfx_mantle") != null:
		_play_sfx("sfx_mantle", -6.5, 0.95, 1.05)


func play_swim_stroke(sprinting: bool = false) -> void:
	if _resolve_sfx_stream("sfx_swim_stroke") != null:
		_play_sfx("sfx_swim_stroke", -7.5 if sprinting else -10.5, 1.02 if sprinting else 0.94, 1.10 if sprinting else 1.02)
	else:
		play_splash()


func play_water_enter() -> void:
	if _resolve_sfx_stream("sfx_water_enter") != null:
		_play_sfx("sfx_water_enter", -3.5, 0.95, 1.05)
	else:
		play_splash()


func play_crouch() -> void:
	if _resolve_sfx_stream("sfx_crouch") != null:
		_play_sfx("sfx_crouch", -11.0, 0.94, 1.06)


func play_throw() -> void:
	if _resolve_sfx_stream("sfx_throw") != null:
		_play_sfx("sfx_throw", -4.5, 0.94, 1.06)
	else:
		play_dodge()


func play_explosion_keg() -> void:
	if _resolve_sfx_stream("sfx_explosion_keg") != null:
		_play_sfx("sfx_explosion_keg", 0.5, 0.94, 1.05)
	else:
		play_hatch_rumble()


func play_keg_fuse() -> void:
	if _resolve_sfx_stream("sfx_keg_fuse") != null:
		_play_sfx("sfx_keg_fuse", -5.0, 0.96, 1.05)


func play_fire_ignite() -> void:
	if _resolve_sfx_stream("sfx_fire_ignite") != null:
		_play_sfx("sfx_fire_ignite", -4.5, 0.95, 1.06)


func play_smoke_pellet() -> void:
	if _resolve_sfx_stream("sfx_smoke_pellet") != null:
		_play_sfx("sfx_smoke_pellet", -3.5, 0.95, 1.06)
	else:
		play_dodge()


func play_paper_tear() -> void:
	if _resolve_sfx_stream("sfx_paper_tear") != null:
		_play_sfx("sfx_paper_tear", -4.5, 0.95, 1.06)
	else:
		play_journal()


func play_coins() -> void:
	if _resolve_sfx_stream("sfx_coins") != null:
		_play_sfx("sfx_coins", -4.5, 0.96, 1.06)
	else:
		play_chime()


func play_harvest() -> void:
	if _resolve_sfx_stream("sfx_harvest") != null:
		_play_sfx("sfx_harvest", -5.5, 0.95, 1.06)
	else:
		play_chime()


func play_wood_impact() -> void:
	if _resolve_sfx_stream("sfx_wood_impact") != null:
		_play_sfx("sfx_wood_impact", -4.0, 0.93, 1.08)
	else:
		play_hit()


func play_guard_alert() -> void:
	if _resolve_sfx_stream("sfx_guard_alert") != null:
		_play_sfx("sfx_guard_alert", -4.5, 0.96, 1.05)
	else:
		play_alert_horn()


func play_npc_greet(pitch: float = 1.0) -> void:
	if _resolve_sfx_stream("sfx_npc_greet") != null:
		_play_sfx("sfx_npc_greet", -8.0, pitch - 0.04, pitch + 0.04)


func play_horse_hoof(sprinting: bool = false) -> void:
	if _resolve_sfx_stream("sfx_horse_hoof") != null:
		_play_sfx("sfx_horse_hoof", -7.5 if sprinting else -10.0, 0.96, 1.06)


func play_item_acquire() -> void:
	if _resolve_sfx_stream("sfx_item_acquire") != null:
		_play_sfx("sfx_item_acquire", -4.0, 0.98, 1.03)
	else:
		play_chime()


func play_map_open() -> void:
	if _resolve_sfx_stream("sfx_map_open") != null:
		_play_sfx("sfx_map_open", -6.0, 0.96, 1.05)
	else:
		play_journal()


func set_flight_wind_intensity(intensity: float, speed_ratio: float = 0.0, diving: bool = false) -> void:
	_wind_target_intensity = clampf(intensity, 0.0, 1.0)
	if diving:
		_wind_target_pitch = 1.44
	else:
		_wind_target_pitch = lerpf(0.88, 1.24, clampf(speed_ratio, 0.0, 1.0))


func play_sonic_dive_whoosh(heavy: bool = true) -> void:
	if _dive_whoosh_cd > 0.0:
		return
	_dive_whoosh_cd = 0.28
	if heavy:
		_play_sfx("sfx_dodge.wav", -1.5, 0.58, 0.66)
		_play_sfx("sfx_wing_beat.wav", -2.0, 1.24, 1.36)
		_play_sfx("sfx_hatch_rumble.wav", -7.0, 1.28, 1.40)
	else:
		_play_sfx("sfx_dodge.wav", -5.5, 0.78, 0.88)
		_play_sfx("sfx_wing_beat.wav", -5.0, 1.15, 1.24)


func play_perch_land() -> void:
	_play_sfx("sfx_wing_beat.wav", -4.5, 0.76, 0.84)
	_play_sfx("sfx_step_cobble_1.wav", -4.0, 0.72, 0.82)


func play_ballista() -> void:
	_play_sfx("sfx_ballista.wav", -2.5, 0.94, 1.06)


func play_bolt() -> void:
	_play_sfx("sfx_bolt.wav", -4.0, 0.95, 1.08)


func play_hit() -> void:
	_play_sfx("sfx_hit_thud.wav", -2.5, 0.92, 1.05)


func play_alert_horn() -> void:
	_play_sfx("sfx_alert_horn.wav", -3.5, 0.98, 1.02)


func play_egg_crack() -> void:
	_play_sfx("sfx_egg_crack.wav", -2.5, 0.95, 1.06)


func play_hatch_chirp() -> void:
	_play_sfx("sfx_hatch_chirp.wav", -2.0, 0.96, 1.06)


func play_cage_break() -> void:
	_play_sfx("sfx_cage_break.wav", -2.5, 0.95, 1.05)


func play_butcher_chop() -> void:
	_play_sfx("sfx_butcher_chop.wav", -2.5, 0.93, 1.07)


func play_dragon_chomp() -> void:
	_play_sfx("sfx_dragon_chomp.wav", -2.0, 0.96, 1.04)


func play_church_bell() -> void:
	_play_sfx("sfx_church_bell.wav", -1.5, 0.98, 1.02)


func play_distant_bell(is_harbor: bool = false) -> void:
	if is_harbor:
		_play_sfx("sfx_ship_bell.wav", -13.5, 0.94, 1.02)
	else:
		_play_sfx("sfx_church_bell.wav", -12.5, 0.94, 1.01)


func play_distant_thunder() -> void:
	_play_sfx("sfx_hatch_rumble.wav", -11.5, 0.56, 0.72)


func play_bird_startle() -> void:
	if bird_startle_cooldown > 0.0:
		return
	bird_startle_cooldown = 0.55
	_play_sfx("sfx_wing_beat.wav", -14.0, 1.55, 1.85)


func _ensure_audio_buses() -> void:
	for bus_name in ["Ambience", "AmbienceIndoor", "Music", "SFX", "Voices"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			var idx := AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")

	# Attach dynamic interior low-pass + warm room reverb filters on the Ambience bus
	var amb_idx := AudioServer.get_bus_index("Ambience")
	if amb_idx >= 0 and _amb_lpf_effect == null:
		for ei in range(AudioServer.get_bus_effect_count(amb_idx)):
			var eff := AudioServer.get_bus_effect(amb_idx, ei)
			if eff is AudioEffectLowPassFilter and _amb_lpf_effect == null:
				_amb_lpf_effect = eff as AudioEffectLowPassFilter
			elif eff is AudioEffectReverb and _amb_reverb_effect == null:
				_amb_reverb_effect = eff as AudioEffectReverb
		if _amb_lpf_effect == null:
			_amb_lpf_effect = AudioEffectLowPassFilter.new()
			_amb_lpf_effect.cutoff_hz = 18500.0
			_amb_lpf_effect.resonance = 0.55
			AudioServer.add_bus_effect(amb_idx, _amb_lpf_effect)
		if _amb_reverb_effect == null:
			_amb_reverb_effect = AudioEffectReverb.new()
			_amb_reverb_effect.room_size = 0.12
			_amb_reverb_effect.damping = 0.62
			_amb_reverb_effect.spread = 0.72
			_amb_reverb_effect.wet = 0.0
			_amb_reverb_effect.dry = 1.0
			AudioServer.add_bus_effect(amb_idx, _amb_reverb_effect)


func apply_audio_settings(master_vol: float, ambience_vol: float, sfx_vol: float, voices_vol: float, mute_all: bool, music_vol: float = -1.0) -> void:
	_ensure_audio_buses()
	var effective_music := ambience_vol if music_vol < 0.0 else music_vol
	_set_bus_linear("Master", master_vol, mute_all)
	_set_bus_linear("Ambience", ambience_vol, mute_all)
	_set_bus_linear("AmbienceIndoor", ambience_vol, mute_all)
	_set_bus_linear("Music", effective_music, mute_all)
	_set_bus_linear("SFX", sfx_vol, mute_all)
	_set_bus_linear("Voices", voices_vol, mute_all)


func _set_bus_linear(bus_name: String, linear_val: float, force_mute: bool = false) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	var clamped := clampf(linear_val, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, force_mute or clamped <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(clamped, 0.0001)))



func play_oven_crackle() -> void:
	_play_sfx("sfx_oven_crackle.wav", -8.0, 0.92, 1.08)


func play_hatch_rumble() -> void:
	_play_sfx("sfx_hatch_rumble.wav", -3.0, 0.96, 1.04)


func play_hatch_awakening() -> void:
	_play_sfx("sfx_hatch_awakening.wav", -2.5, 0.98, 1.03)


func play_cutscene_motif(fname: String = "mus_hatch_awakening.wav") -> void:
	if _is_headless() or not is_instance_valid(motif_player):
		return
	var stream: AudioStreamWAV = sfx_streams.get(fname)
	if stream == null:
		return
	_motif_fading = false
	motif_player.stream = stream
	motif_player.volume_db = MOTIF_TARGET_DB
	motif_player.play()


func stop_cutscene_motif(fade_sec: float = 0.5) -> void:
	if not is_instance_valid(motif_player) or not motif_player.playing:
		return
	if fade_sec <= 0.05:
		motif_player.stop()
		_motif_fading = false
		return
	_motif_fade_dur = fade_sec
	_motif_fading = true


## Plays any loaded AudioStreamRandomizer bank or .wav stream at a 3D world position using an auto-freeing AudioStreamPlayer3D.
func play_sfx_3d(key: String, world_pos: Vector3, parent: Node3D, volume_db: float = -4.0, max_distance: float = 28.0, pitch_scale: float = 1.0) -> void:
	if _is_headless() or parent == null or not is_instance_valid(parent):
		return
	ensure_audio_loaded()
	var stream: AudioStream = _resolve_sfx_stream(key)
	if stream == null:
		return
	var p3d := AudioStreamPlayer3D.new()
	p3d.stream = stream
	p3d.bus = "SFX"
	p3d.volume_db = volume_db
	p3d.max_distance = max_distance
	p3d.unit_size = 6.0
	p3d.pitch_scale = pitch_scale
	parent.add_child(p3d)
	p3d.global_position = world_pos
	p3d.finished.connect(p3d.queue_free)
	p3d.play()


## Spawns a distance-attenuated looping AudioStreamPlayer3D (hearth crackle, watermill wheel,
## canal lapping, blacksmith forge, windmill sails). Uses "Ambience" for outdoor emitters (so they
## automatically muffle when walking indoors) and "AmbienceIndoor" for dry indoor hearth emitters.
func spawn_spatial_loop_3d(
	wav_name: String,
	parent: Node3D,
	local_pos: Vector3 = Vector3.ZERO,
	volume_db: float = -6.0,
	max_distance: float = 18.0,
	unit_size: float = 3.2,
	bus_name: String = "Ambience"
) -> AudioStreamPlayer3D:
	if parent == null or not is_instance_valid(parent):
		return null
	_ensure_audio_buses()
	var fname := wav_name if wav_name.ends_with(".wav") else (wav_name + ".wav")
	var stream: AudioStreamWAV = sfx_streams.get(fname)
	if stream == null:
		stream = _load_wav_direct("res://assets/audio/" + fname, true)
		if stream != null:
			sfx_streams[fname] = stream
	if stream == null:
		return null

	var p3d := AudioStreamPlayer3D.new()
	p3d.name = "SpatialLoop_%s" % fname.get_basename()
	p3d.stream = stream
	p3d.bus = bus_name
	p3d.volume_db = volume_db
	p3d.max_db = maxf(0.0, volume_db + 3.0)
	p3d.unit_size = unit_size
	p3d.max_distance = max_distance
	p3d.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p3d.attenuation_filter_cutoff_hz = 6800.0
	p3d.panning_strength = 1.0
	p3d.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	p3d.position = local_pos
	parent.add_child(p3d)
	p3d.tree_exiting.connect(p3d.stop)
	if not _is_headless():
		var loop_len := stream.get_length()
		var start_offset := randf() * maxf(loop_len - 0.5, 0.05) if loop_len > 1.0 else 0.0
		p3d.play(start_offset)
	return p3d
