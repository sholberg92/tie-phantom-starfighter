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
	var target_freq: float = lerpf(142.0, 345.0, clampf(drive, 0.0, 1.0)) + maxf(0.0, drive - 1.0) * 230.0
	target_freq = lerpf(target_freq, target_freq * 0.62, clamped_cloak)

	var target_bright: float = clampf(0.24 + drive * 0.52 + boost_factor * 0.28, 0.15, 1.0)
	target_bright = lerpf(target_bright, 0.08, clamped_cloak)

	var target_gain: float = 0.0
	if active and not _muted:
		var uncloaked_gain: float = lerpf(0.11, 0.32, clampf(drive * 0.8, 0.0, 1.0)) + boost_factor * 0.08
		var cloaked_gain: float = 0.075 + clamped_throttle * 0.025
		target_gain = lerpf(uncloaked_gain, cloaked_gain, clamped_cloak)

	var inv_sr: float = 1.0 / ENGINE_MIX_RATE
	var smooth_rate: float = clampf(delta * 10.0, 0.005, 0.35)
	var per_sample_alpha: float = clampf(smooth_rate / float(maxi(frames_available, 1)) * 12.0, 0.0005, 0.06)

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
