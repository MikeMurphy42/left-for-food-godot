extends SceneTree
# Pause, settings, Back and Leave from every screen; leaving keeps the gold.
# godot --headless --path project --script res://tests/basics_test.gd

var fails := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	print("  ok   " if ok else "  FAIL ", what)
	if not ok: fails += 1

func secs(t: float) -> void:
	await create_timer(t).timeout

func press(ui: Node, text: String) -> bool:
	for b: Button in ui.ov.find_children("*", "Button", true, false):
		if text in b.text:
			b.pressed.emit()
			return true
	return false

func run() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await secs(0.3)
	var core: Node = root.get_node("Core")
	var ui: Node = main.ui
	core.save.tut = 1
	check(ui.at_home and not ui.back(), "Back on the main menu leaves")
	for path: Array in [["SETTINGS"], ["SHOP"], ["AWARDS"], ["PLAY"], ["PLAY", "SINGLE"], ["PLAY", "SINGLE", "ENDLESS"], ["SETTINGS", "Saves"], ["HOW TO PLAY"], ["Profile"], ["DEV"]]:
		ui.show_main()
		var found := true
		for p: String in path: found = press(ui, p) and found
		var n := 0
		while not ui.at_home and n < 8:
			ui.back()
			n += 1
		check(found and ui.at_home, "Back gets home from %s in %d" % [path, n])
	for what: String in ["play", "level", "shop", "story"]:
		ui.start_game("story" if what == "story" else "endless")
		await secs(0.3)
		var g: Node = main.game
		if what != "story":
			g.P.hp = 1e9
			g.P.max = 1e9
		if what == "level":
			g.pending_levels = 1
			g.do_level()
		elif what == "shop":
			g.st = "shop"
			ui.show_shop(g, false)
		await process_frame
		await process_frame
		check(g.st == what, "at " + what + " (%s)" % g.st)
		check(ui.hold_btn.visible == (what != "play"), what + ": pause button shown")
		var under: Control = ui.ov
		ui.back()
		check(ui.ov != null and press(ui, "SETTINGS"), what + ": Back pauses")
		check(press(ui, "BACK") and press(ui, "RESUME"), what + ": settings and resume")
		check(ui.ov == under and g.st == what, what + ": resumes where it was")
		ui.back()
		g.G.gold = 500
		var before: int = core.save.gold
		check(press(ui, "LEAVE"), what + ": leave")
		await secs(0.1)
		check(core.save.gold >= before + 400, what + ": gold kept, %d to %d" % [before, core.save.gold])
		check(ui.at_home and main.game == null and ui.held == null, what + ": home again")
	core.save.story = 2
	ui.start_game("story")
	await secs(0.3)
	check(main.game.story_stop == 2 and main.game.st == "story", "story goes on at the area you reached, and waits while you read")
	ui.hold()
	press(ui, "LEAVE")
	core.save.story = 0
	ui.start_game("endless")
	await secs(0.3)
	main.game.finish(false)
	await secs(0.2)
	check(press(ui, "PLAY AGAIN"), "again after dying")
	await secs(0.3)
	main.game.finish(false)
	ui.back()
	await secs(0.1)
	check(ui.at_home and main.game == null, "Back after dying goes home")
	core.save = {}
	core.load_save()
	check(core.save.gold > 400, "gold is still there after loading the save (%d)" % core.save.gold)
	print("BASICS TEST ", "PASS" if fails == 0 else "FAIL %d" % fails)
	quit(fails)
