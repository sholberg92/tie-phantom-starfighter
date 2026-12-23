class_name SoundEngine
extends Node

const SAMPLE_RATE: int = 22050
const SFX_POOL_SIZE: int = 16
const ENGINE_MIX_RATE: float = 22050.0
const ENGINE_BUFFER_LENGTH: float = 0.12

var _muted: bool = false
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_next_index: int = 0

var _sfx_laser: AudioStreamWAV
var _sfx_laser_salvo: AudioStreamWAV
var _sfx_cloak_engage: AudioStreamWAV
var _sfx_cloak_disengage: AudioStreamWAV
var _sfx_hit_shield: AudioStreamWAV
var _sfx_hit_hull: AudioStreamWAV
var _sfx_explosion_small: AudioStreamWAV
var _sfx_explosion_large: AudioStreamWAV
var _sfx_lock_acquired: AudioStreamWAV
var _sfx_fire_mode_switch: AudioStreamWAV
var _sfx_shield_pass: AudioStreamWAV
var _sfx_gear_deploy: AudioStreamWAV
var _sfx_gear_retract: AudioStreamWAV
var _sfx_touchdown_maglock: AudioStreamWAV
var _sfx_takeoff_spool: AudioStreamWAV
var _sfx_hatch_open: AudioStreamWAV
var _sfx_hatch_close: AudioStreamWAV
var _sfx_footstep: AudioStreamWAV

var _engine_player: AudioStreamPlayer
var _engine_stream: AudioStreamGenerator
var _engine_playback: AudioStreamGeneratorPlayback

## Real-time TIE twin-ion engine synthesis state
var _eng_phase_a: float = 0.0
var _eng_phase_b: float = 0.0
var _eng_phase_formant: float = 0.0
var _eng_phase_lfo: float = 0.0
var _eng_phase_stealth: float = 0.0
var _eng_noise_lp: float = 0.0
var _eng_smooth_freq: float = 165.0
var _eng_smooth_gain: float = 0.0
var _eng_smooth_bright: float = 0.25
var _eng_smooth_cloak: float = 0.0
var _eng_rng_state: int = 0x51A7F00D

const CANNON_PITCH_OFFSETS: Array[float] = [
	1.00,  # 0: Top Wingtip
	0.96,  # 1: Port Lower Wingtip
	1.04,  # 2: Starboard Lower Wingtip
	1.08,  # 3: Port Chin Cannon
	0.93,  # 4: Starboard Chin Cannon
]


func _ready() -> void:
	_pregenerate_sfx()
	_setup_sfx_pool()
	_setup_engine_generator()


func set_muted(muted: bool) -> void:
	_muted = muted
	if _muted:
		for player: AudioStreamPlayer in _sfx_players:
			if player.playing:
				player.stop()
		if _engine_player != null:
			_engine_player.volume_db = -80.0
	else:
		if _engine_player != null:
			_engine_player.volume_db = -7.0


func is_muted() -> bool:
	return _muted


func update_engine(
	delta: float,
	throttle: float,
	speed_ratio: float,
	is_boosting: bool,
	cloak_amount: float,
	active: bool
) -> void:
	if _engine_player == null:
		return

	if active and not _engine_player.playing:
		_engine_player.play()
		_engine_playback = _engine_player.get_stream_playback() as AudioStreamGeneratorPlayback

	if _engine_playback == null:
		_engine_playback = _engine_player.get_stream_playback() as AudioStreamGeneratorPlayback
		if _engine_playback == null:
			return

	var frames_available: int = _engine_playback.get_frames_available()
	if frames_available <= 0:
		return

	var clamped_throttle: float = clampf(throttle, 0.0, 1.0)
	var clamped_speed: float = clampf(speed_ratio, 0.0, 1.6)
	var clamped_cloak: float = clampf(cloak_amount, 0.0, 1.0)
	var boost_factor: float = 1.0 if is_boosting else 0.0

	var drive: float = clampf(clamped_throttle * 0.68 + clamped_speed * 0.36 + boost_factor * 0.38, 0.0, 1.45)
	var target_freq: float = 58.0
	var target_bright: float = 0.04
	var target_gain: float = 0.0

	if active:
		target_freq = lerpf(142.0, 345.0, clampf(drive, 0.0, 1.0)) + maxf(0.0, drive - 1.0) * 230.0
		target_freq = lerpf(target_freq, target_freq * 0.62, clamped_cloak)
		target_bright = clampf(0.24 + drive * 0.52 + boost_factor * 0.28, 0.15, 1.0)
		target_bright = lerpf(target_bright, 0.08, clamped_cloak)
		if not _muted:
			var uncloaked_gain: float = lerpf(0.11, 0.32, clampf(drive * 0.8, 0.0, 1.0)) + boost_factor * 0.08
			var cloaked_gain: float = 0.075 + clamped_throttle * 0.025
			target_gain = lerpf(uncloaked_gain, cloaked_gain, clamped_cloak)

	var inv_sr: float = 1.0 / ENGINE_MIX_RATE
	# Smooth turbine wind-down when landed / on foot; fast response in flight or when muting
	var smooth_speed: float = 10.0 if (active or _muted) else 2.2
	var smooth_rate: float = clampf(delta * smooth_speed, 0.002, 0.35)
	var per_sample_alpha: float = clampf(smooth_rate / float(maxi(frames_available, 1)) * 12.0, 0.00025, 0.06)

	var frames := PackedVector2Array()
	frames.resize(frames_available)

	for i: int in range(frames_available):
		_eng_smooth_freq = lerpf(_eng_smooth_freq, target_freq, per_sample_alpha)
		_eng_smooth_gain = lerpf(_eng_smooth_gain, target_gain, per_sample_alpha)
		_eng_smooth_bright = lerpf(_eng_smooth_bright, target_bright, per_sample_alpha)
		_eng_smooth_cloak = lerpf(_eng_smooth_cloak, clamped_cloak, per_sample_alpha)

		if _eng_smooth_gain < 0.0003:
			frames[i] = Vector2.ZERO
			continue

		# Subtle slow howling LFO modulation for authentic twin-ion beating
		_eng_phase_lfo = fmod(_eng_phase_lfo + TAU * (5.2 + _eng_smooth_bright * 6.5) * inv_sr, TAU)
		var lfo: float = sin(_eng_phase_lfo)

		# Twin slightly detuned ion turbine frequencies
		var detune: float = lerpf(1.019, 1.031, _eng_smooth_bright) + lfo * 0.003
		var freq_a: float = _eng_smooth_freq * (1.0 + lfo * 0.008)
		var freq_b: float = _eng_smooth_freq * detune
		var freq_formant: float = _eng_smooth_freq * lerpf(2.78, 3.18, _eng_smooth_bright)

		_eng_phase_a = fmod(_eng_phase_a + TAU * freq_a * inv_sr, TAU)
		_eng_phase_b = fmod(_eng_phase_b + TAU * freq_b * inv_sr, TAU)
		_eng_phase_formant = fmod(_eng_phase_formant + TAU * freq_formant * inv_sr, TAU)
		_eng_phase_stealth = fmod(_eng_phase_stealth + TAU * (freq_a * 0.5) * inv_sr, TAU)

		# Band-limited harmonic sawtooth/formant stacks (zero aliasing, iconic TIE snarl)
		var b: float = _eng_smooth_bright
		var voice_a: float = (
			sin(_eng_phase_a) * 0.52
			+ sin(_eng_phase_a * 2.0) * (0.34 * b + 0.10)
			+ sin(_eng_phase_a * 3.0) * (0.24 * b)
			+ sin(_eng_phase_a * 4.0) * (0.14 * b * b)
		)
		var voice_b: float = (
			sin(_eng_phase_b) * 0.48
			+ sin(_eng_phase_b * 2.0) * (0.30 * b + 0.08)
			+ sin(_eng_phase_b * 3.0) * (0.21 * b)
			+ sin(_eng_phase_b * 4.0) * (0.12 * b * b)
		)

		# Resonant metallic formant howl
		var formant_env: float = 0.5 + 0.5 * sin(_eng_phase_a - _eng_phase_b)
		var formant: float = sin(_eng_phase_formant + voice_a * 0.55) * (0.16 + 0.24 * b) * (0.65 + 0.35 * formant_env)

		# Subtle airy ion exhaust noise
		var white: float = _fast_engine_noise()
		var lp_coeff: float = lerpf(0.08, 0.34, b)
		_eng_noise_lp = lerpf(_eng_noise_lp, white, lp_coeff)
		var air_noise: float = _eng_noise_lp * (0.12 + 0.16 * b) * (1.0 - _eng_smooth_cloak * 0.85)

		# Eerie stealth harmonic hum when cloaked
		var stealth_hum: float = (
			sin(_eng_phase_stealth) * 0.55
			+ sin(_eng_phase_a * 1.5 + lfo * 0.6) * 0.25
		) * _eng_smooth_cloak

		var raw_l: float = (voice_a * 0.58 + voice_b * 0.36 + formant + air_noise) * (1.0 - _eng_smooth_cloak * 0.72) + stealth_hum
		var raw_r: float = (voice_b * 0.58 + voice_a * 0.36 + formant + air_noise) * (1.0 - _eng_smooth_cloak * 0.72) + stealth_hum

		# Soft saturation for warm analog scream
		var sample_l: float = tanh(raw_l * 1.25) * _eng_smooth_gain
		var sample_r: float = tanh(raw_r * 1.25) * _eng_smooth_gain
		frames[i] = Vector2(sample_l, sample_r)

	_engine_playback.push_buffer(frames)


func play_laser(cannon_index: int, is_salvo: bool) -> void:
	if _muted:
		return
	var idx: int = posmod(cannon_index, CANNON_PITCH_OFFSETS.size())
	var base_pitch: float = CANNON_PITCH_OFFSETS[idx]
	var jitter: float = randf_range(-0.022, 0.022)
	if is_salvo:
		_play_sfx(_sfx_laser_salvo, -5.5, base_pitch * 0.96 + jitter)
	else:
		_play_sfx(_sfx_laser, -7.0, base_pitch + jitter)


func play_cloak_engage() -> void:
	if _muted:
		return
	_play_sfx(_sfx_cloak_engage, -4.5, 1.0)


func play_cloak_disengage() -> void:
	if _muted:
		return
	_play_sfx(_sfx_cloak_disengage, -4.5, 1.0)


func play_hit(shield_hit: bool) -> void:
	if _muted:
		return
	if shield_hit:
		_play_sfx(_sfx_hit_shield, -7.5, randf_range(0.95, 1.08))
	else:
		_play_sfx(_sfx_hit_hull, -6.5, randf_range(0.93, 1.07))


func play_explosion(large: bool) -> void:
	if _muted:
		return
	if large:
		_play_sfx(_sfx_explosion_large, -3.0, randf_range(0.92, 1.04))
	else:
		_play_sfx(_sfx_explosion_small, -5.5, randf_range(0.94, 1.08))


func play_lock_acquired() -> void:
	if _muted:
		return
	_play_sfx(_sfx_lock_acquired, -9.5, 1.0)


func play_fire_mode_switch() -> void:
	if _muted:
		return
	_play_sfx(_sfx_fire_mode_switch, -8.5, randf_range(0.98, 1.03))


func play_shield_pass() -> void:
	if _muted:
		return
	_play_sfx(_sfx_shield_pass, -4.5, randf_range(0.97, 1.03))


func play_landing_gear(deploying: bool) -> void:
	if _muted:
		return
	if deploying:
		_play_sfx(_sfx_gear_deploy, -5.5, randf_range(0.98, 1.02))
	else:
		_play_sfx(_sfx_gear_retract, -5.5, randf_range(0.98, 1.02))


func play_touchdown_maglock() -> void:
	if _muted:
		return
	_play_sfx(_sfx_touchdown_maglock, -4.0, randf_range(0.98, 1.02))


func play_takeoff_spool() -> void:
	if _muted:
		return
	_play_sfx(_sfx_takeoff_spool, -4.5, randf_range(0.98, 1.02))


func play_elevator_hatch(opening: bool) -> void:
	if _muted:
		return
	if opening:
		_play_sfx(_sfx_hatch_open, -5.5, randf_range(0.98, 1.02))
	else:
		_play_sfx(_sfx_hatch_close, -5.5, randf_range(0.98, 1.02))


func play_footstep() -> void:
	if _muted:
		return
	_play_sfx(_sfx_footstep, randf_range(-13.2, -11.4), randf_range(0.88, 1.14))


func _setup_sfx_pool() -> void:
	for i: int in range(SFX_POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "SfxPlayer_%d" % i
		player.max_polyphony = 1
		add_child(player)
		_sfx_players.append(player)


func _setup_engine_generator() -> void:
	_engine_stream = AudioStreamGenerator.new()
	_engine_stream.mix_rate = ENGINE_MIX_RATE
	_engine_stream.buffer_length = ENGINE_BUFFER_LENGTH

	_engine_player = AudioStreamPlayer.new()
	_engine_player.name = "TieIonEnginePlayer"
	_engine_player.stream = _engine_stream
	_engine_player.volume_db = -80.0 if _muted else -7.0
	add_child(_engine_player)

	_engine_player.play()
	_engine_playback = _engine_player.get_stream_playback() as AudioStreamGeneratorPlayback


func _play_sfx(stream: AudioStreamWAV, volume_db: float, pitch_scale: float) -> void:
	if stream == null or _sfx_players.is_empty():
		return

	var chosen: AudioStreamPlayer = null
	for i: int in range(_sfx_players.size()):
		var idx: int = (_sfx_next_index + i) % _sfx_players.size()
		var candidate: AudioStreamPlayer = _sfx_players[idx]
		if not candidate.playing:
			chosen = candidate
			_sfx_next_index = (idx + 1) % _sfx_players.size()
			break

	if chosen == null:
		chosen = _sfx_players[_sfx_next_index]
		_sfx_next_index = (_sfx_next_index + 1) % _sfx_players.size()

	chosen.stream = stream
	chosen.volume_db = volume_db
	chosen.pitch_scale = clampf(pitch_scale, 0.5, 2.0)
	chosen.play()


func _pregenerate_sfx() -> void:
	_sfx_laser = _gen_laser(false)
	_sfx_laser_salvo = _gen_laser(true)
	_sfx_cloak_engage = _gen_cloak_engage()
	_sfx_cloak_disengage = _gen_cloak_disengage()
	_sfx_hit_shield = _gen_hit_shield()
	_sfx_hit_hull = _gen_hit_hull()
	_sfx_explosion_small = _gen_explosion(false)
	_sfx_explosion_large = _gen_explosion(true)
	_sfx_lock_acquired = _gen_lock_acquired()
	_sfx_fire_mode_switch = _gen_fire_mode_switch()
	_sfx_shield_pass = _gen_shield_pass()
	_sfx_gear_deploy = _gen_landing_gear(true)
	_sfx_gear_retract = _gen_landing_gear(false)
	_sfx_touchdown_maglock = _gen_touchdown_maglock()
	_sfx_takeoff_spool = _gen_takeoff_spool()
	_sfx_hatch_open = _gen_elevator_hatch(true)
	_sfx_hatch_close = _gen_elevator_hatch(false)
	_sfx_footstep = _gen_footstep()


func _gen_laser(is_salvo: bool) -> AudioStreamWAV:
	var duration: float = 0.34 if is_salvo else 0.26
	var count: int = int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)

	var rng := RandomNumberGenerator.new()
	rng.seed = 104729 if not is_salvo else 224737

	var phase_main: float = 0.0
	var phase_sub: float = 0.0
	var phase_mod: float = 0.0
	var hp_prev: float = 0.0
	var hp_out: float = 0.0
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)

	var start_freq: float = 2100.0 if not is_salvo else 2250.0
	var end_freq: float = 220.0 if not is_salvo else 185.0
	var drop_rate: float = 22.0 if not is_salvo else 17.5

	for i: int in range(count):
		var t: float = float(i) * inv_sr
		var freq: float = end_freq + (start_freq - end_freq) * exp(-t * drop_rate)

		phase_main += TAU * freq * inv_sr
		phase_sub += TAU * (freq * (0.503 if is_salvo else 1.014)) * inv_sr
		phase_mod += TAU * (freq * 2.57) * inv_sr

		# Harmonic FM buzz gives iconic Star Wars tension-cable PEW-KSHHH twang
		var mod_index: float = (2.85 if is_salvo else 2.45) * exp(-t * 10.5)
		var carrier: float = sin(phase_main + sin(phase_mod) * mod_index)
		var harmonic: float = sin(phase_sub + sin(phase_mod * 0.5) * (mod_index * 0.4))

		# High-passed transient crackle snap
		var n: float = rng.randf_range(-1.0, 1.0)
		hp_out = 0.76 * (hp_out + n - hp_prev)
		hp_prev = n
		var crackle_env: float = exp(-t * 48.0) * 0.65 + exp(-t * 17.0) * 0.20

		var attack: float = minf(t / 0.002, 1.0)
		var decay: float = exp(-t * (11.5 if is_salvo else 14.5))
		var tail_fade: float = clampf((duration - t) / 0.025, 0.0, 1.0)

		var body: float = carrier * 0.64 + harmonic * (0.42 if is_salvo else 0.24) + hp_out * crackle_env
		samples[i] = tanh(body * 1.55) * attack * decay * tail_fade * 0.88

	return _build_wav(samples)


func _gen_cloak_engage() -> AudioStreamWAV:
	var duration: float = 0.85
	var count: int = int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)

	var rng := RandomNumberGenerator.new()
	rng.seed = 339911

	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var phase_a: float = 0.0
	var phase_b: float = 0.0
	var phase_c: float = 0.0
	var phase_sub: float = 0.0
	var phase_warble: float = 0.0
	var noise_lp: float = 0.0

	for i: int in range(count):
		var t: float = float(i) * inv_sr
		var u: float = t / duration

		# Downward crystalline phase-shimmer 1400 Hz -> 140 Hz
		var freq: float = 140.0 * pow(1400.0 / 140.0, pow(1.0 - u, 1.35))
		var warble_rate: float = lerpf(21.0, 5.5, u)
		phase_warble += TAU * warble_rate * inv_sr
		var warble: float = sin(phase_warble)

		var mod_freq: float = freq * (1.0 + warble * 0.045)
		phase_a += TAU * mod_freq * inv_sr
		phase_b += TAU * (mod_freq * 1.498) * inv_sr
		phase_c += TAU * (mod_freq * 2.012) * inv_sr

		var sub_freq: float = lerpf(118.0, 38.0, u)
		phase_sub += TAU * sub_freq * inv_sr

		var shimmer: float = (
			sin(phase_a + warble * 0.8) * 0.44
			+ sin(phase_b) * 0.28 * (0.55 + 0.45 * warble)
			+ sin(phase_c) * 0.16 * (1.0 - u * 0.65)
		)

		var n: float = rng.randf_range(-1.0, 1.0)
		noise_lp = lerpf(noise_lp, n, lerpf(0.22, 0.04, u))
		var whoosh: float = noise_lp * 0.42 * sin(u * PI) + sin(phase_sub) * 0.38 * exp(-u * 1.9)

		var attack: float = minf(t / 0.03, 1.0)
		var release: float = clampf((duration - t) / 0.14, 0.0, 1.0)
		samples[i] = tanh((shimmer + whoosh) * 1.15) * attack * release * 0.85

	return _build_wav(samples)


func _gen_cloak_disengage() -> AudioStreamWAV:
	var duration: float = 0.65
	var count: int = int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)

	var rng := RandomNumberGenerator.new()
	rng.seed = 447722

	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var phase_a: float = 0.0
	var phase_b: float = 0.0
	var phase_warble: float = 0.0
	var phase_chime_1: float = 0.0
	var phase_chime_2: float = 0.0
	var phase_chime_3: float = 0.0
	var noise_lp: float = 0.0

	for i: int in range(count):
		var t: float = float(i) * inv_sr

		# Upward energetic re-materialization sweep 180 Hz -> 1250 Hz
		var sweep_u: float = clampf(t / 0.44, 0.0, 1.0)
		var freq: float = 180.0 * pow(1250.0 / 180.0, pow(sweep_u, 1.15))
		phase_warble += TAU * lerpf(8.0, 24.0, sweep_u) * inv_sr
		var warble: float = sin(phase_warble)

		phase_a += TAU * (freq * (1.0 + warble * 0.035)) * inv_sr
		phase_b += TAU * (freq * 1.505) * inv_sr

		var sweep_env: float = minf(t / 0.025, 1.0) * (1.0 if t < 0.42 else exp(-(t - 0.42) * 14.0))
		var sweep: float = (sin(phase_a + warble * 0.6) * 0.46 + sin(phase_b) * 0.26) * sweep_env

		var n: float = rng.randf_range(-1.0, 1.0)
		noise_lp = lerpf(noise_lp, n, lerpf(0.06, 0.32, sweep_u))
		var air: float = noise_lp * 0.30 * sweep_env

		# Crystalline chime snap on re-materialization crest
		var chime: float = 0.0
		if t >= 0.39:
			var ct: float = t - 0.39
			phase_chime_1 += TAU * 1250.0 * inv_sr
			phase_chime_2 += TAU * 1875.0 * inv_sr
			phase_chime_3 += TAU * 2505.0 * inv_sr
			var c_env: float = minf(ct / 0.004, 1.0) * exp(-ct * 15.0)
			chime = (
				sin(phase_chime_1) * 0.48
				+ sin(phase_chime_2) * 0.30
				+ sin(phase_chime_3) * 0.22
			) * c_env

		var tail_fade: float = clampf((duration - t) / 0.04, 0.0, 1.0)
		samples[i] = tanh((sweep + air + chime) * 1.2) * tail_fade * 0.86

	return _build_wav(samples)


func _gen_hit_shield() -> AudioStreamWAV:
	var duration: float = 0.22
	var count: int = int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)

	var rng := RandomNumberGenerator.new()
	rng.seed = 551199

	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var p1: float = 0.0
	var p2: float = 0.0
	var p3: float = 0.0
	var hp_prev: float = 0.0
	var hp_out: float = 0.0

	for i: int in range(count):
		var t: float = float(i) * inv_sr
		var f_base: float = 1120.0 + 1480.0 * exp(-t * 36.0) + 280.0 * sin(t * 95.0) * exp(-t * 16.0)
		p1 += TAU * f_base * inv_sr
		p2 += TAU * (f_base * 2.13) * inv_sr
		p3 += TAU * (f_base * 3.41) * inv_sr

		var n: float = rng.randf_range(-1.0, 1.0)
		hp_out = 0.82 * (hp_out + n - hp_prev)
		hp_prev = n

		var ping: float = sin(p1 + sin(p2) * 1.1) * 0.55 + sin(p2) * 0.26 + sin(p3) * 0.16
		var crack: float = hp_out * exp(-t * 58.0) * 0.55
		var env: float = minf(t / 0.0015, 1.0) * exp(-t * 18.0) * clampf((duration - t) / 0.02, 0.0, 1.0)
		samples[i] = tanh((ping + crack) * 1.3) * env * 0.85

	return _build_wav(samples)


func _gen_hit_hull() -> AudioStreamWAV:
	var duration: float = 0.16
	var count: int = int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)

	var rng := RandomNumberGenerator.new()
	rng.seed = 662288

	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var p_thump: float = 0.0
	var p_ring: float = 0.0
	var lp: float = 0.0

	for i: int in range(count):
		var t: float = float(i) * inv_sr
		var f_thump: float = 78.0 + 290.0 * exp(-t * 42.0)
		p_thump += TAU * f_thump * inv_sr
		p_ring += TAU * 860.0 * inv_sr

		var n: float = rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.45)

		var thump: float = sin(p_thump) * exp(-t * 28.0) * 0.65
		var crunch: float = lp * exp(-t * 36.0) * 0.80 + sin(p_ring) * exp(-t * 55.0) * 0.25
		var env: float = minf(t / 0.001, 1.0) * clampf((duration - t) / 0.015, 0.0, 1.0)
		samples[i] = tanh((thump + crunch) * 1.6) * env * 0.88

	return _build_wav(samples)


func _gen_explosion(large: bool) -> AudioStreamWAV:
	var duration: float = 1.25 if large else 0.68
	var count: int = int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)

	var rng := RandomNumberGenerator.new()
	rng.seed = 889977 if large else 778866

	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var phase_sub: float = 0.0
	var phase_rumble: float = 0.0
	var lp1: float = 0.0
	var lp2: float = 0.0
	var debris_env: float = 0.0
	var debris_phase: float = 0.0

	for i: int in range(count):
		var t: float = float(i) * inv_sr
		var u: float = t / duration

		# Deep sub-bass drop 110 Hz -> 28 Hz
		var sub_freq: float = 28.0 + (110.0 - 28.0) * exp(-t * (4.2 if large else 7.2))
		phase_sub += TAU * sub_freq * inv_sr
		phase_rumble += TAU * (sub_freq * 1.61) * inv_sr

		var sub_env: float = minf(t / 0.005, 1.0) * exp(-t * (2.6 if large else 4.8))
		var sub: float = (sin(phase_sub) * 0.72 + sin(phase_rumble) * 0.24) * sub_env

		# Sweeping 2-pole low-pass filtered noise boom
		var white: float = rng.randf_range(-1.0, 1.0)
		var cutoff_alpha: float = lerpf(0.68 if large else 0.75, 0.045, pow(u, 0.7))
		lp1 = lerpf(lp1, white, cutoff_alpha)
		lp2 = lerpf(lp2, lp1, cutoff_alpha)
		var boom_env: float = minf(t / 0.004, 1.0) * exp(-t * (2.2 if large else 4.2))
		var shock: float = white * exp(-t * 48.0) * 0.55

		# Crackling debris tail
		var crackle_chance: float = (0.0045 if large else 0.003) * clampf(1.0 - u * 0.9, 0.0, 1.0)
		if t > 0.04 and rng.randf() < crackle_chance:
			debris_env = rng.randf_range(0.35, 0.85)
		debris_env *= 0.985
		debris_phase += TAU * (920.0 + u * 450.0) * inv_sr
		var debris: float = (white * 0.65 + sin(debris_phase) * 0.35) * debris_env * (0.42 if large else 0.30)

		var tail_fade: float = clampf((duration - t) / 0.08, 0.0, 1.0)
		var mix: float = sub * (0.85 if large else 0.70) + lp2 * 1.15 * boom_env + shock + debris
		samples[i] = tanh(mix * 1.45) * tail_fade * 0.92

	return _build_wav(samples)


func _gen_lock_acquired() -> AudioStreamWAV:
	var duration: float = 0.19
	var count: int = int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)

	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var phase: float = 0.0

	for i: int in range(count):
		var t: float = float(i) * inv_sr
		var env: float = 0.0
		var freq: float = 1320.0

		if t < 0.055:
			freq = 1320.0
			env = minf(t / 0.004, 1.0) * clampf((0.055 - t) / 0.008, 0.0, 1.0)
		elif t >= 0.082 and t < 0.175:
			var bt: float = t - 0.082
			freq = 1760.0
			env = minf(bt / 0.004, 1.0) * clampf((0.175 - t) / 0.014, 0.0, 1.0)

		phase += TAU * freq * inv_sr
		var tone: float = sin(phase) * 0.78 + sin(phase * 3.0) * 0.14
		samples[i] = tone * env * 0.72

	return _build_wav(samples)


func _gen_fire_mode_switch() -> AudioStreamWAV:
	var duration: float = 0.075
	var count: int = int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)

	var rng := RandomNumberGenerator.new()
	rng.seed = 918273

	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var p_click: float = 0.0
	var p_settle: float = 0.0

	for i: int in range(count):
		var t: float = float(i) * inv_sr
		p_click += TAU * 2350.0 * inv_sr
		p_settle += TAU * 740.0 * inv_sr

		var snap: float = (sin(p_click) * 0.55 + rng.randf_range(-1.0, 1.0) * 0.45) * exp(-t * 160.0)
		var settle: float = 0.0
		if t >= 0.018:
			var st: float = t - 0.018
			settle = sin(p_settle) * exp(-st * 85.0) * 0.52

		var tail_fade: float = clampf((duration - t) / 0.008, 0.0, 1.0)
		samples[i] = tanh((snap + settle) * 1.4) * tail_fade * 0.78

	return _build_wav(samples)


func _gen_shield_pass() -> AudioStreamWAV:
	# Iconic Star Wars Magcon hangar containment shield pass-through:
	# resonant electric cyan plasma whoosh + shimmering 180Hz/540Hz harmonic hum + crackle tail
	var duration: float = 0.78
	var count: int = int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)

	var rng := RandomNumberGenerator.new()
	rng.seed = 415926

	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var p_180: float = 0.0
	var p_360: float = 0.0
	var p_540: float = 0.0
	var p_900: float = 0.0
	var p_sub: float = 0.0
	var p_lfo: float = 0.0
	var lp_whoosh: float = 0.0
	var hp_prev: float = 0.0
	var hp_out: float = 0.0
	var arc_env: float = 0.0

	for i: int in range(count):
		var t: float = float(i) * inv_sr
		var u: float = t / duration

		# Pass-through dome swell peaking near u = 0.34
		var dome: float = sin(clampf(u / 0.82, 0.0, 1.0) * PI)
		var doppler: float = 0.94 + 0.16 * exp(-pow((u - 0.32) / 0.22, 2.0)) - 0.08 * u

		p_lfo += TAU * lerpf(15.5, 6.5, u) * inv_sr
		var lfo: float = sin(p_lfo)

		var f_base: float = 180.0 * doppler * (1.0 + lfo * 0.022)
		p_180 += TAU * f_base * inv_sr
		p_360 += TAU * (f_base * 2.005) * inv_sr
		p_540 += TAU * (f_base * 3.0) * inv_sr
		p_900 += TAU * (f_base * 5.015) * inv_sr
		p_sub += TAU * lerpf(72.0, 44.0, u) * inv_sr

		var hum: float = (
			sin(p_180 + lfo * 0.55) * 0.44
			+ sin(p_360) * 0.18
			+ sin(p_540 + sin(p_180) * 0.65) * (0.34 + 0.14 * lfo)
			+ sin(p_900) * 0.14 * dome
		) * (0.28 + 0.72 * dome)

		var sub_thrum: float = sin(p_sub) * 0.34 * exp(-pow((u - 0.28) / 0.24, 2.0))

		# Electric plasma whoosh
		var white: float = rng.randf_range(-1.0, 1.0)
		var cutoff: float = lerpf(0.06, 0.38, dome)
		lp_whoosh = lerpf(lp_whoosh, white, cutoff)
		var whoosh: float = lp_whoosh * 0.58 * dome

		# Shimmering static crackle tail
		hp_out = 0.84 * (hp_out + white - hp_prev)
		hp_prev = white
		if t > 0.14 and rng.randf() < 0.0085 * (1.0 - u * 0.7):
			arc_env = rng.randf_range(0.32, 0.85)
		arc_env *= 0.972
		var crackle: float = hp_out * (arc_env * 0.52 + dome * 0.14)

		var attack: float = minf(t / 0.025, 1.0)
		var release: float = clampf((duration - t) / 0.10, 0.0, 1.0)
		samples[i] = tanh((hum + sub_thrum + whoosh + crackle) * 1.28) * attack * release * 0.86

	return _build_wav(samples)


func _gen_landing_gear(deploying: bool) -> AudioStreamWAV:
	# Heavy Imperial hydraulic servo whirr (rising or falling pitch) + metallic lock clunk
	var duration: float = 0.82
	var count: int = int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)

	var rng := RandomNumberGenerator.new()
	rng.seed = 515253 if deploying else 616263

	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var p_servo: float = 0.0
	var p_whine: float = 0.0
	var p_flutter: float = 0.0
	var p_thud: float = 0.0
	var p_ring_a: float = 0.0
	var p_ring_b: float = 0.0
	var p_ring_c: float = 0.0
	var lp_hiss: float = 0.0
	var hp_prev: float = 0.0
	var hp_out: float = 0.0

	var servo_end: float = 0.62

	for i: int in range(count):
		var t: float = float(i) * inv_sr
		var white: float = rng.randf_range(-1.0, 1.0)
		hp_out = 0.80 * (hp_out + white - hp_prev)
		hp_prev = white

		var mix: float = 0.0

		# Phase 1: Heavy hydraulic servo actuator
		if t < servo_end:
			var su: float = t / servo_end
			var f_servo: float = lerpf(330.0, 178.0, su) if deploying else lerpf(188.0, 365.0, su)
			var flutter_hz: float = 26.0 if deploying else 33.0
			p_flutter += TAU * flutter_hz * inv_sr
			var flutter: float = 0.85 + 0.15 * sin(p_flutter)

			p_servo += TAU * f_servo * inv_sr
			p_whine += TAU * (f_servo * (3.12 if deploying else 3.28)) * inv_sr

			var servo_env: float = minf(t / 0.04, 1.0) * clampf((servo_end - t) / 0.05, 0.0, 1.0)
			var motor: float = (
				sin(p_servo) * 0.42
				+ sin(p_servo * 2.0) * 0.24
				+ sin(p_whine + sin(p_servo) * 0.5) * 0.22
			) * flutter

			lp_hiss = lerpf(lp_hiss, white, 0.24)
			var hydraulic_hiss: float = (lp_hiss * 0.26 + hp_out * 0.10)
			mix += (motor + hydraulic_hiss) * servo_env * 0.78

		# Phase 2: Crisp heavy metallic mechanical lock clunk
		var lock_t0: float = 0.57
		if t >= lock_t0:
			var lt: float = t - lock_t0
			var f_thud: float = 52.0 + 95.0 * exp(-lt * 44.0)
			p_thud += TAU * f_thud * inv_sr
			p_ring_a += TAU * 685.0 * inv_sr
			p_ring_b += TAU * 1190.0 * inv_sr
			p_ring_c += TAU * 1940.0 * inv_sr

			var thud: float = sin(p_thud) * exp(-lt * 24.0) * 0.76
			var clang: float = (
				sin(p_ring_a) * 0.36 * exp(-lt * 32.0)
				+ sin(p_ring_b) * 0.28 * exp(-lt * 46.0)
				+ sin(p_ring_c) * 0.18 * exp(-lt * 64.0)
			)
			var snap: float = hp_out * exp(-lt * 115.0) * 0.58

			# Secondary mechanical latch pin click 48ms later
			var pin_click: float = 0.0
			if lt >= 0.048:
				var pt: float = lt - 0.048
				pin_click = (sin(p_ring_c * 1.25) * 0.35 + hp_out * 0.40) * exp(-pt * 140.0)

			mix += (thud + clang + snap + pin_click) * 0.95

		var tail_fade: float = clampf((duration - t) / 0.035, 0.0, 1.0)
		samples[i] = tanh(mix * 1.35) * tail_fade * 0.88

	return _build_wav(samples)


func _gen_touchdown_maglock() -> AudioStreamWAV:
	# Deep skid compression thump + dual metallic magnetic deck-clamp latches + ion power-down drop
	var duration: float = 1.05
	var count: int = int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)

	var rng := RandomNumberGenerator.new()
	rng.seed = 717273

	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var p_skid: float = 0.0
	var p_groan: float = 0.0
	var p_c1_a: float = 0.0
	var p_c1_b: float = 0.0
	var p_c2_a: float = 0.0
	var p_c2_b: float = 0.0
	var p_mag: float = 0.0
	var p_ion_a: float = 0.0
	var p_ion_b: float = 0.0
	var p_ion_f: float = 0.0
	var lp_n: float = 0.0
	var hp_prev: float = 0.0
	var hp_out: float = 0.0

	for i: int in range(count):
		var t: float = float(i) * inv_sr
		var white: float = rng.randf_range(-1.0, 1.0)
		lp_n = lerpf(lp_n, white, 0.16)
		hp_out = 0.82 * (hp_out + white - hp_prev)
		hp_prev = white

		# 1. Deep landing skid compression thump
		var f_skid: float = 31.0 + 74.0 * exp(-t * 22.0)
		p_skid += TAU * f_skid * inv_sr
		p_groan += TAU * lerpf(155.0, 88.0, clampf(t / 0.26, 0.0, 1.0)) * inv_sr
		var skid: float = (
			sin(p_skid) * 0.82 * exp(-t * 9.5)
			+ (sin(p_groan) * 0.25 + lp_n * 0.45) * exp(-t * 14.0)
		) * minf(t / 0.004, 1.0)

		# 2. Sharp dual metallic magnetic deck-clamp latches (t = 0.105s and t = 0.205s)
		var clamps: float = 0.0
		if t >= 0.105:
			var ct1: float = t - 0.105
			p_c1_a += TAU * 920.0 * inv_sr
			p_c1_b += TAU * 2080.0 * inv_sr
			clamps += (
				sin(p_c1_a + sin(p_c1_b) * 0.7) * 0.46 * exp(-ct1 * 42.0)
				+ hp_out * 0.55 * exp(-ct1 * 125.0)
			)
		if t >= 0.205:
			var ct2: float = t - 0.205
			p_c2_a += TAU * 1090.0 * inv_sr
			p_c2_b += TAU * 2380.0 * inv_sr
			p_mag += TAU * 120.0 * inv_sr
			clamps += (
				sin(p_c2_a + sin(p_c2_b) * 0.8) * 0.50 * exp(-ct2 * 38.0)
				+ hp_out * 0.58 * exp(-ct2 * 130.0)
				+ sin(p_mag) * 0.26 * exp(-ct2 * 9.0)
			)

		# 3. Brief twin-ion engine power-down drop
		var ion_drop: float = 0.0
		if t >= 0.14:
			var it: float = t - 0.14
			var iu: float = clampf(it / 0.86, 0.0, 1.0)
			var f_ion: float = 62.0 + 188.0 * pow(1.0 - iu, 1.55)
			p_ion_a += TAU * f_ion * inv_sr
			p_ion_b += TAU * (f_ion * 1.024) * inv_sr
			p_ion_f += TAU * (f_ion * 2.86) * inv_sr
			var ion_env: float = minf(it / 0.04, 1.0) * pow(1.0 - iu, 1.25)
			var bright: float = lerpf(0.65, 0.08, iu)
			var va: float = sin(p_ion_a) * 0.50 + sin(p_ion_a * 2.0) * (0.28 * bright)
			var vb: float = sin(p_ion_b) * 0.42 + sin(p_ion_f + va * 0.45) * (0.22 * bright)
			ion_drop = (va + vb) * ion_env * 0.48

		var tail_fade: float = clampf((duration - t) / 0.07, 0.0, 1.0)
		samples[i] = tanh((skid + clamps + ion_drop) * 1.35) * tail_fade * 0.90

	return _build_wav(samples)


func _gen_takeoff_spool() -> AudioStreamWAV:
	# Magnetic clamp release click + iconic rising twin-ion turbine startup whine
	var duration: float = 1.00
	var count: int = int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)

	var rng := RandomNumberGenerator.new()
	rng.seed = 818283

	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var p_click_a: float = 0.0
	var p_click_b: float = 0.0
	var p_ion_a: float = 0.0
	var p_ion_b: float = 0.0
	var p_ion_f: float = 0.0
	var p_rep: float = 0.0
	var lp_air: float = 0.0
	var hp_prev: float = 0.0
	var hp_out: float = 0.0

	for i: int in range(count):
		var t: float = float(i) * inv_sr
		var white: float = rng.randf_range(-1.0, 1.0)
		hp_out = 0.82 * (hp_out + white - hp_prev)
		hp_prev = white

		# 1. Magnetic clamp release snap at t = 0.0s & 0.042s
		p_click_a += TAU * 1420.0 * inv_sr
		p_click_b += TAU * 780.0 * inv_sr
		var rel: float = (sin(p_click_a) * 0.44 + hp_out * 0.56) * exp(-t * 110.0)
		if t >= 0.042:
			var rt: float = t - 0.042
			rel += (sin(p_click_b) * 0.48 + hp_out * 0.42) * exp(-rt * 85.0)

		# 2. Rising twin-ion turbine startup whine + repulsor lift swell
		var spool: float = 0.0
		if t >= 0.04:
			var st: float = t - 0.04
			var su: float = clampf(st / (duration - 0.04), 0.0, 1.0)
			var f_ion: float = 74.0 * pow(340.0 / 74.0, pow(su, 0.88))
			var bright: float = lerpf(0.14, 0.88, su)

			p_ion_a += TAU * f_ion * inv_sr
			p_ion_b += TAU * (f_ion * lerpf(1.018, 1.029, su)) * inv_sr
			p_ion_f += TAU * (f_ion * lerpf(2.75, 3.12, su)) * inv_sr
			p_rep += TAU * lerpf(108.0, 195.0, su) * inv_sr

			var va: float = (
				sin(p_ion_a) * 0.50
				+ sin(p_ion_a * 2.0) * (0.30 * bright + 0.08)
				+ sin(p_ion_a * 3.0) * (0.20 * bright)
			)
			var vb: float = (
				sin(p_ion_b) * 0.46
				+ sin(p_ion_b * 2.0) * (0.26 * bright + 0.06)
			)
			var formant: float = sin(p_ion_f + va * 0.52) * (0.16 + 0.24 * bright)
			var repulsor: float = sin(p_rep) * 0.26 * sin(su * PI)

			lp_air = lerpf(lp_air, white, lerpf(0.08, 0.30, su))
			var exhaust: float = lp_air * (0.10 + 0.22 * su)

			var swell: float = minf(st / 0.14, 1.0) * clampf((duration - t) / 0.12, 0.0, 1.0)
			spool = (va * 0.55 + vb * 0.35 + formant + repulsor + exhaust) * swell * 0.78

		samples[i] = tanh((rel + spool) * 1.32) * 0.88

	return _build_wav(samples)


func _gen_elevator_hatch(opening: bool) -> AudioStreamWAV:
	# Crisp pneumatic air-hiss depressurization + smooth resonant hydraulic elevator lift hum
	var duration: float = 0.95
	var count: int = int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)

	var rng := RandomNumberGenerator.new()
	rng.seed = 919293 if opening else 949596

	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var p_lift: float = 0.0
	var p_harm: float = 0.0
	var p_latch: float = 0.0
	var p_thump: float = 0.0
	var lp_hiss: float = 0.0
	var hp_prev: float = 0.0
	var hp_out: float = 0.0

	for i: int in range(count):
		var t: float = float(i) * inv_sr
		var white: float = rng.randf_range(-1.0, 1.0)
		hp_out = 0.86 * (hp_out + white - hp_prev)
		hp_prev = white

		var mix: float = 0.0

		if opening:
			# Initial seal pop + pneumatic depressurization air-hiss (0.0s -> 0.36s)
			p_latch += TAU * 1680.0 * inv_sr
			p_thump += TAU * (65.0 + 115.0 * exp(-t * 36.0)) * inv_sr
			var pop: float = (sin(p_thump) * 0.42 * exp(-t * 28.0) + sin(p_latch) * 0.28 * exp(-t * 95.0))
			if t < 0.38:
				var hu: float = t / 0.38
				lp_hiss = lerpf(lp_hiss, white, lerpf(0.62, 0.16, hu))
				var hiss_env: float = minf(t / 0.014, 1.0) * exp(-t * 7.8)
				mix += (hp_out * 0.48 + lp_hiss * 0.38) * hiss_env
			mix += pop

			# Smooth resonant hydraulic elevator descent hum (0.14s -> 0.90s)
			if t >= 0.14 and t < 0.90:
				var lt: float = t - 0.14
				var lu: float = lt / 0.76
				var f_lift: float = lerpf(178.0, 122.0, lu)
				p_lift += TAU * f_lift * inv_sr
				p_harm += TAU * (f_lift * 2.505) * inv_sr
				var l_env: float = minf(lt / 0.07, 1.0) * clampf((0.90 - t) / 0.08, 0.0, 1.0)
				var hum: float = (
					sin(p_lift) * 0.46
					+ sin(p_lift * 2.0) * 0.22
					+ sin(p_harm) * 0.15
				)
				mix += hum * l_env * 0.68

			# Soft bottom stop settle thud at t = 0.83s
			if t >= 0.83:
				var bt: float = t - 0.83
				mix += sin(bt * TAU * 86.0) * exp(-bt * 34.0) * 0.44
		else:
			# Smooth resonant hydraulic elevator ascent hum (0.0s -> 0.68s)
			if t < 0.68:
				var lu: float = t / 0.68
				var f_lift: float = lerpf(124.0, 184.0, lu)
				p_lift += TAU * f_lift * inv_sr
				p_harm += TAU * (f_lift * 2.505) * inv_sr
				var l_env: float = minf(t / 0.06, 1.0) * clampf((0.68 - t) / 0.06, 0.0, 1.0)
				var hum: float = (
					sin(p_lift) * 0.46
					+ sin(p_lift * 2.0) * 0.22
					+ sin(p_harm) * 0.15
				)
				mix += hum * l_env * 0.68

			# Metallic hatch seal clunk + cabin pressurization hiss (0.62s -> 0.94s)
			if t >= 0.62:
				var ct: float = t - 0.62
				p_thump += TAU * (62.0 + 95.0 * exp(-ct * 40.0)) * inv_sr
				p_latch += TAU * 1340.0 * inv_sr
				var clunk: float = (
					sin(p_thump) * 0.56 * exp(-ct * 26.0)
					+ sin(p_latch) * 0.34 * exp(-ct * 62.0)
					+ hp_out * 0.42 * exp(-ct * 110.0)
				)
				var hiss_env: float = minf(maxf(0.0, ct - 0.03) / 0.02, 1.0) * exp(-maxf(0.0, ct - 0.03) * 10.5)
				lp_hiss = lerpf(lp_hiss, white, 0.35)
				mix += clunk + (hp_out * 0.40 + lp_hiss * 0.30) * hiss_env

		var tail_fade: float = clampf((duration - t) / 0.03, 0.0, 1.0)
		samples[i] = tanh(mix * 1.28) * tail_fade * 0.84

	return _build_wav(samples)


func _gen_footstep() -> AudioStreamWAV:
	# Realistic Imperial boot clack on hollow metal hangar deck plating
	var duration: float = 0.13
	var count: int = int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)

	var rng := RandomNumberGenerator.new()
	rng.seed = 271828

	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var p_deck_lo: float = 0.0
	var p_deck_mid: float = 0.0
	var p_deck_hi: float = 0.0
	var p_clack: float = 0.0
	var lp: float = 0.0
	var hp_prev: float = 0.0
	var hp_out: float = 0.0

	for i: int in range(count):
		var t: float = float(i) * inv_sr
		var white: float = rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, white, 0.30)
		hp_out = 0.78 * (hp_out + white - hp_prev)
		hp_prev = white

		# Hollow metal plate modal resonance
		p_deck_lo += TAU * 158.0 * inv_sr
		p_deck_mid += TAU * 388.0 * inv_sr
		p_deck_hi += TAU * 695.0 * inv_sr
		p_clack += TAU * 1340.0 * inv_sr

		# Heel impact at t = 0.0s
		var heel_metal: float = (
			sin(p_deck_lo) * 0.52 * exp(-t * 38.0)
			+ sin(p_deck_mid) * 0.28 * exp(-t * 58.0)
			+ sin(p_deck_hi) * 0.16 * exp(-t * 82.0)
			+ sin(p_clack) * 0.18 * exp(-t * 145.0)
		)
		var heel_tap: float = (hp_out * 0.52 + lp * 0.36) * exp(-t * 120.0)

		# Subtle forefoot sole settle 22ms later
		var toe: float = 0.0
		if t >= 0.022:
			var tt: float = t - 0.022
			toe = (sin(p_deck_lo * 1.08) * 0.30 * exp(-tt * 55.0) + lp * 0.32 * exp(-tt * 95.0))

		var env: float = minf(t / 0.0012, 1.0) * clampf((duration - t) / 0.015, 0.0, 1.0)
		samples[i] = tanh((heel_metal + heel_tap + toe) * 1.45) * env * 0.85

	return _build_wav(samples)


func _build_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var byte_data := PackedByteArray()
	byte_data.resize(samples.size() * 2)

	for i: int in range(samples.size()):
		var clamped: float = clampf(samples[i], -1.0, 1.0)
		var pcm: int = clampi(int(roundf(clamped * 32767.0)), -32768, 32767)
		byte_data.encode_s16(i * 2, pcm)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = byte_data
	return wav


func _fast_engine_noise() -> float:
	# Fast deterministic xorshift32 PRNG for zero-allocation real-time audio synthesis
	_eng_rng_state = (_eng_rng_state ^ ((_eng_rng_state << 13) & 0x7FFFFFFF)) & 0x7FFFFFFF
	_eng_rng_state = (_eng_rng_state ^ (_eng_rng_state >> 17)) & 0x7FFFFFFF
	_eng_rng_state = (_eng_rng_state ^ ((_eng_rng_state << 5) & 0x7FFFFFFF)) & 0x7FFFFFFF
	return (float(_eng_rng_state & 0xFFFF) / 32767.5) - 1.0
