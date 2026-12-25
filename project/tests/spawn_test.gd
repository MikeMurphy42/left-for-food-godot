extends SceneTree
# Clears a story area with another screen open, and checks that the game goes on and enemies come back.
# godot --headless --path project --script res://tests/spawn_test.gd

var fails := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	print("  ok   " if ok else "  FAIL ", what)
	if not ok: fails += 1

func secs(t: float) -> void:
	await create_timer(t).timeout

func run() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await secs(0.3)
	root.get_node("Core").save.tut = 1
	for how in ["nothing open", "level-up open", "pause open"]:
		main.ui.start_game("story")
		await secs(0.2)
		var g: Node = main.game
		g.stop_begin()
		g.P.max = 1e9
		g.P.hp = 1e9
		await secs(1.0)
		g.stop_clear()
		await secs(0.2)
		if how != "nothing open": g.st = "level" if how == "level-up open" else "pause"
		await secs(2.5)
		if how != "nothing open": g.st = "play"
		for i in 25:
			await secs(0.1)
			if g.st == "level": g.st = "play"  # A real level-up card: pick at once.
		check(g.st == "story", how + ": goes on after the area is cleared (state %s)" % g.st)
	for size in [Vector2i(1280, 720), Vector2i(1600, 720), Vector2i(720, 1600)]:
		root.size = size
		await secs(0.2)
		main.ui.start_game("endless")
		await secs(0.3)
		var g: Node = main.game
		g.P.max = 1e9
		g.P.hp = 1e9
		g.G.wave = 6
		await secs(3.0)
		check(g.zs.size() + g.G.kills > 2, "enemies come at %s: %d there, %d killed, view %s zoom %.2f" % [size, g.zs.size(), g.G.kills, g.view, g.zoom])
	root.size = Vector2i(1280, 720)
	main.bot_on = true
	Engine.time_scale = 4.0
	for mode: String in ["story", "endless"]:
		main.bot_mode = "story"
		main.bot_on = true
		main.ui.start_game(mode)
		await process_frame
		var g: Node = main.game
		var empty := 0.0
		var worst := 0.0
		var last: float = g.G.t
		var end := Time.get_ticks_msec() + 100000
		while g.G.t < 420.0 and Time.get_ticks_msec() < end and is_instance_valid(main.game) and g.st != "over":
			if g.st in ["dying"] or g.story_stop >= 5: main.bot_on = g.story_stop < 6
			g.P.hp = g.P.max
			await process_frame
			if g.st == "play": empty = 0.0 if not g.zs.is_empty() else empty + g.G.t - last
			last = g.G.t
			worst = maxf(worst, empty)
			if worst > 20.0: break
		check(worst < 12.0, "%s: %d s played, wave %d, area %d, %d killed, longest time with no enemies %.1f s" % [mode, g.G.t, g.G.wave, g.story_stop, g.G.kills, worst])
	print("SPAWN TEST ", "PASS" if fails == 0 else "FAIL %d" % fails)
	quit(fails)
