extends SceneTree

var failures := 0
const TEST_SETTINGS_PATH := "user://test_audio_settings.json"
const TEST_CORRUPT_DIR := "user://test_audio_corrupt"


func _initialize() -> void:
	_cleanup_temp()
	await process_frame

	var audio := root.get_node_or_null("AudioService")
	_check(audio != null, "AudioService autoload registered")
	if audio == null:
		_finish()
		return

	# 1. Headless mode safety
	_check(audio.get_mode() == audio.MODE_HEADLESS, "AudioService runs in MODE_HEADLESS")
	_check(audio.get_mode_name() == "headless", "mode name reports headless")

	# 2. Manifest schema & on-disk assets verification (7 BGM + 34 SFX)
	var manifest: Dictionary = audio.get_audio_manifest()
	_check(int(manifest.get("version", 0)) == 1, "audio.json version == 1")
	var bgm_map: Dictionary = manifest.get("bgm", {})
	var sfx_map: Dictionary = manifest.get("sfx", {})
	_check(bgm_map.size() == 7, "manifest contains 7 BGM/stinger entries (got %d)" % bgm_map.size())
	_check(sfx_map.size() == 34, "manifest contains 34 SFX entries (got %d)" % sfx_map.size())

	var missing_bgm := 0
	for id in bgm_map:
		var entry: Dictionary = bgm_map[id]
		var path := String(entry.get("path", ""))
		if not FileAccess.file_exists(path):
			printerr("MISSING BGM: ", id, " -> ", path)
			missing_bgm += 1
		if String(entry.get("source", "")) == "":
			printerr("MISSING source field for BGM: ", id)
			missing_bgm += 1
	_check(missing_bgm == 0, "all 7 BGM OGG files exist on disk with source tag")

	var missing_sfx := 0
	var total_wavs := 0
	for id in sfx_map:
		var entry: Dictionary = sfx_map[id]
		var paths: Array = entry.get("paths", [])
		if paths.is_empty():
			missing_sfx += 1
		for p in paths:
			total_wavs += 1
			if not FileAccess.file_exists(String(p)):
				printerr("MISSING SFX: ", id, " -> ", p)
				missing_sfx += 1
	_check(missing_sfx == 0 and total_wavs >= 39, "all 34 SFX IDs (%d WAV files incl. layered_v2 variants) exist on disk" % total_wavs)

	# 2b. Ambience beds verification (seamless OGG loops)
	var amb_map: Dictionary = manifest.get("ambience", {})
	_check(amb_map.size() >= 3, "manifest contains >=3 Ambience entries (got %d)" % amb_map.size())
	var missing_amb := 0
	for aid in amb_map:
		var aentry: Dictionary = amb_map[aid]
		var apath := String(aentry.get("path", ""))
		if not FileAccess.file_exists(apath):
			printerr("MISSING AMBIENCE: ", aid, " -> ", apath)
			missing_amb += 1
	_check(missing_amb == 0, "all %d Ambience OGG files exist on disk" % amb_map.size())

	# 3. SettingsService audio volume/mute persistence + clamping
	var settings_script: Script = load("res://autoload/settings_service.gd")
	var s: Node = settings_script.new()
	s.configure_paths(TEST_SETTINGS_PATH, TEST_CORRUPT_DIR)
	root.add_child(s)
	s.configure_paths(TEST_SETTINGS_PATH, TEST_CORRUPT_DIR)
	s.load_settings()
	var sig_count := {"n": 0}
	s.audio_settings_changed.connect(func() -> void: sig_count["n"] = int(sig_count["n"]) + 1)
	s.set_master_volume(1.8)
	s.set_bgm_volume(-0.5)
	s.set_sfx_volume(0.42)
	s.set_muted(true)
	_check(is_equal_approx(s.get_master_volume(), 1.0), "master_volume clamps high to 1.0")
	_check(is_equal_approx(s.get_bgm_volume(), 0.0), "bgm_volume clamps low to 0.0")
	_check(is_equal_approx(s.get_sfx_volume(), 0.42), "sfx_volume stores 0.42")
	_check(s.is_muted(), "muted persists in memory")
	_check(int(sig_count["n"]) >= 4, "audio_settings_changed signal emitted on edits")

	var s2: Node = settings_script.new()
	s2.configure_paths(TEST_SETTINGS_PATH, TEST_CORRUPT_DIR)
	root.add_child(s2)
	s2.configure_paths(TEST_SETTINGS_PATH, TEST_CORRUPT_DIR)
	s2.load_settings()
	_check(is_equal_approx(s2.get_sfx_volume(), 0.42) and s2.is_muted(), "audio settings reload cleanly from JSON")
	s.queue_free()
	s2.queue_free()
	await process_frame

	# 4. Event routing tests
	audio.reset_telemetry()
	audio.reset_battle_state()
	audio.set_test_time_ms(1000)
	_check(audio.get_current_bgm() == "bgm_battle_calm", "reset_battle_state starts calm battle BGM")

	var snap1 := {
		"tick": 1,
		"elapsed": 1.0,
		"base_hp": [18, 20],
		"base_hp_max": 20,
		"wave_index": 1,
		"wave_count": 3,
		"mode": "defense",
		"finished": false,
		"units": [{"id": 1, "team": 0}, {"id": 2, "team": 1}],
		"events": [
			{"type": "unit_killed", "pos": [400.0, 450.0], "payload": {"team": 1, "is_target": true, "is_elite": false}},
			{"type": "guild_upgraded", "pos": [0.0, 0.0], "payload": {"guild_id": "iron", "tier": 3, "is_contact": false}},
			{"type": "ambush_triggered", "pos": [410.0, 450.0], "payload": {}},
			{"type": "base_hit", "pos": [120.0, 450.0], "payload": {"team": 0, "hp": 6, "damage": 1}},
			{"type": "promoted", "pos": [0.0, 0.0], "payload": {"rank": 1}},
		],
	}
	audio.consume_battle_snapshot(snap1, Rect2(0, 0, 800, 600))
	var counts: Dictionary = audio.get_played_sfx_counts()
	_check(int(counts.get("bounty_kill", 0)) == 1, "target kill routes to bounty_kill")
	_check(int(counts.get("guild_t3_max", 0)) == 1, "guild tier 3 routes to guild_t3_max")
	_check(int(counts.get("ambush_trigger", 0)) == 1, "ambush_triggered routes to ambush_trigger")
	_check(int(counts.get("base_hit", 0)) == 1, "base_hit routes to base_hit")
	_check(int(counts.get("base_critical", 0)) == 1, "low base HP (<35%) triggers base_critical once")
	_check(int(counts.get("rank_promote", 0)) == 1, "promoted routes to rank_promote")

	# Duplicate tick should not double-fire events
	audio.consume_battle_snapshot(snap1, Rect2(0, 0, 800, 600))
	_check(int(audio.get_played_sfx_counts().get("bounty_kill", 0)) == 1, "same tick snapshot is deduplicated")

	# base_critical must NOT fire a second time in same battle
	audio.set_test_time_ms(5000)
	var snap2 := snap1.duplicate(true)
	snap2["tick"] = 2
	snap2["elapsed"] = 5.0
	snap2["events"] = [
		{"type": "base_hit", "pos": [120.0, 450.0], "payload": {"team": 0, "hp": 5, "damage": 1}},
	]
	audio.consume_battle_snapshot(snap2, Rect2(0, 0, 800, 600))
	_check(int(audio.get_played_sfx_counts().get("base_hit", 0)) == 2, "subsequent base_hit still plays")
	_check(int(audio.get_played_sfx_counts().get("base_critical", 0)) == 1, "base_critical plays only once per battle")

	# 5. Per-ID cooldown throttling & per-tick budget (<= 3 NORMAL/LOW)
	audio.reset_telemetry()
	audio.reset_battle_state()
	audio.set_test_time_ms(10000)
	_check(audio.play_sfx("atk_sword"), "first atk_sword plays")
	_check(not audio.play_sfx("atk_sword"), "immediate repeat atk_sword is throttled by cooldown")
	audio.set_test_time_ms(10200)
	_check(audio.play_sfx("atk_sword"), "atk_sword plays after cooldown elapses")

	# Tick budget test: send 6 NORMAL combat attacks in a single tick
	audio.reset_telemetry()
	audio.set_test_time_ms(20000)
	var budget_snap := {
		"tick": 10,
		"elapsed": 20.0,
		"base_hp": [20, 20],
		"base_hp_max": 20,
		"wave_index": 1,
		"wave_count": 3,
		"mode": "defense",
		"finished": false,
		"units": [{"id": 1, "team": 1}],
		"events": [
			{"type": "unit_attacked", "pos": [100, 100], "payload": {"source_def_id": "swordsman", "attack_type": "melee"}},
			{"type": "unit_attacked", "pos": [100, 100], "payload": {"source_def_id": "spearman", "attack_type": "melee"}},
			{"type": "unit_attacked", "pos": [100, 100], "payload": {"source_def_id": "archer", "attack_type": "ranged"}},
			{"type": "unit_attacked", "pos": [100, 100], "payload": {"source_def_id": "rogue", "attack_type": "melee"}},
			{"type": "unit_attacked", "pos": [100, 100], "payload": {"source_def_id": "mage", "attack_type": "ranged"}},
			{"type": "unit_spawned", "pos": [100, 100], "payload": {"team": 0}},
		],
	}
	audio.consume_battle_snapshot(budget_snap, Rect2(0, 0, 800, 600))
	_check(audio.get_last_tick_sfx_count() <= 3, "per-tick NORMAL/LOW SFX budget capped at <= 3 (got %d)" % audio.get_last_tick_sfx_count())

	# 6. BGM tension state machine + 10s hysteresis + pause ducking + victory stinger
	audio.reset_battle_state()
	_check(audio.get_current_tension() == "calm", "tension starts calm")
	_check(audio.set_tension("battle", false, 2.0), "tension escalates calm -> battle")
	_check(audio.get_current_bgm() == "bgm_battle_standard", "battle tension selects bgm_battle_standard")
	_check(not audio.set_tension("climax", false, 5.0), "tension hysteresis blocks switch within 10s")
	_check(audio.set_tension("climax", false, 15.0), "tension switches after 10s hold")
	_check(audio.get_current_bgm() == "bgm_battle_intense", "climax tension selects bgm_battle_intense")

	audio.set_paused(true)
	_check(audio.is_paused() and audio.get_active_bgm_bus_lowpass_enabled() and audio.get_active_ambience_bus_lowpass_enabled(), "pause enables BGM+Ambience low-pass ducking state")
	audio.set_paused(false)
	_check(not audio.is_paused() and not audio.get_active_bgm_bus_lowpass_enabled() and not audio.get_active_ambience_bus_lowpass_enabled(), "resume disables BGM+Ambience low-pass ducking state")

	_check(audio.play_ambience_for_atmosphere("harbor_dusk") and audio.get_current_ambience() == "amb_tavern_hearth", "harbor_dusk maps to amb_tavern_hearth")
	_check(audio.play_ambience_for_atmosphere("mist_dusk") and audio.get_current_ambience() == "amb_mist_rain", "mist_dusk maps to amb_mist_rain")
	_check(audio.play_ambience_for_atmosphere("altar_storm") and audio.get_current_ambience() == "amb_marsh_tide", "altar_storm maps to amb_marsh_tide")

	var end_snap := {
		"tick": 99,
		"elapsed": 60.0,
		"finished": true,
		"winner": 0,
		"events": [],
	}
	audio.consume_battle_snapshot(end_snap)
	_check(audio.get_current_bgm() == "stinger_victory", "victory snapshot plays stinger_victory")

	# 7. Settings panel Audio tab (index 3) check
	var sp = load("res://ui/settings_panel.gd").new()
	root.add_child(sp)
	await process_frame
	sp.open(3)
	_check(sp.tab == 3 and sp._tabs.get_tab_count() == 4, "SettingsPanel exposes 4th Audio tab at index 3")
	_check(sp._tabs.get_tab_title(3) == "音频", "4th tab is titled 音频")
	sp.close()
	sp.queue_free()
	await process_frame

	audio.set_test_time_ms(-1)
	_finish()


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _finish() -> void:
	_cleanup_temp()
	if failures == 0:
		print("AUDIO TESTS PASS")
		quit(0)
	else:
		printerr("AUDIO TESTS FAIL: %d" % failures)
		quit(1)


func _cleanup_temp() -> void:
	if FileAccess.file_exists(TEST_SETTINGS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS_PATH))
	var abs_dir := ProjectSettings.globalize_path(TEST_CORRUPT_DIR)
	if DirAccess.dir_exists_absolute(abs_dir):
		for f in DirAccess.get_files_at(TEST_CORRUPT_DIR):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CORRUPT_DIR + "/" + String(f)))
		DirAccess.remove_absolute(abs_dir)
