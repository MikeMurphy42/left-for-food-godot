extends Node
# MAIN: switches between the menu and the game.

var game: Node2D
var ui: CanvasLayer
var night: CanvasModulate

func _ready() -> void:
	night = CanvasModulate.new()
	night.color = Color(.78, .78, .92)
	add_child(night)
	ui = load("res://scripts/ui.gd").new()
	add_child(ui)
	ui.play.connect(_on_play)
	ui.quit_run.connect(_on_quit)
	ui.show_main()
	var ua := OS.get_cmdline_user_args()
	if OS.has_feature("web"):
		var go = JavaScriptBridge.eval("new URLSearchParams(location.search).get('go') || ''")
		if str(go) != "":
			Core.save.tut = 1
			Core.save.gold += 3000
			for k in Core.abil:
				Core.save.AB[k] = 1
			for k in Core.MM_ORDER:
				Core.save.mw[k] = 1
			var bt = JavaScriptBridge.eval("new URLSearchParams(location.search).get('bot') || ''")
			if str(bt) != "":
				bot_mode = str(go)
				call_deferred("_start_bot_web")
			else:
				call_deferred("_go_web", str(go))
	if "--autotest" in ua:
		bot_mode = "story" if "story" in ua else "endless"
		call_deferred("_start_bot")

func _go_web(m: String) -> void:
	if not bot_on:
		ui.start_game(m)

func _start_bot_web() -> void:
	bot_on = true
	ui.start_game(bot_mode)

func _on_play(cfg: Dictionary) -> void:
	if game:
		game.queue_free()
		game = null
	game = load("res://scripts/game.gd").new()
	add_child(game)
	ui.game = game
	game.run_ended.connect(func(res): ui.show_over(res))
	game.to_menu.connect(_on_quit)
	game.start(cfg, ui, ui.hud)

func _on_quit() -> void:
	if game:
		game.queue_free()
		game = null
		ui.game = null
	ui.show_main()

# ---- autotest bot (only with: -- --autotest [story])
var bot_t := 0.0
var bot_on := false
var bot_mode := "endless"
var bot_log_t := 0.0

func _start_bot() -> void:
	bot_on = true
	Core.save.tut = 1
	Core.save.gold += 5000
	for k in Core.abil:
		Core.save.AB[k] = 1
	for k in Core.MM_ORDER:
		Core.save.mw[k] = 1
	Engine.time_scale = 3.0
	ui.start_game(bot_mode)

func _process(dt: float) -> void:
	if not bot_on:
		return
	bot_t += dt
	if game == null:
		return
	var g := game
	# click through overlays
	if g.st in ["level", "shop", "story", "pause"] and ui.ov:
		_bot_click(ui.ov)
	if g.st == "play":
		# wander in a circle, keep alive by healing
		var a := bot_t * .6
		Input.action_press("ui_right") if cos(a) > .3 else Input.action_release("ui_right")
		Input.action_press("ui_left") if cos(a) < -.3 else Input.action_release("ui_left")
		Input.action_press("ui_down") if sin(a) > .3 else Input.action_release("ui_down")
		Input.action_press("ui_up") if sin(a) < -.3 else Input.action_release("ui_up")
		g.P.hp = maxf(g.P.hp, 30.0) if bot_mode == "story" or bot_t < 120 else g.P.hp
		if int(bot_t * 10) % 40 == 0:
			g.do_dash()
		if int(bot_t * 10) % 77 == 0:
			g.throw_bomb()
	bot_log_t += dt
	if bot_log_t > 5.0:
		bot_log_t = 0.0
		print("[bot] t=%.0f st=%s t_run=%.0f wave=%d lvl=%d kills=%d zs=%d fps=%d hp=%d stop=%d" % [bot_t, g.st, g.G.t, g.G.wave, g.G.level, g.G.kills, g.zs.size(), Engine.get_frames_per_second(), g.P.hp, g.story_stop])
	if g.st == "over" or bot_t > float(_arg("--bottime", "120")):
		print("[bot] END st=", g.st, " kills=", g.G.kills, " level=", g.G.level, " wave=", g.G.wave, " razed=", g.G.razed)
		get_tree().quit()

func _arg(k: String, d: String) -> String:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i] == k and i + 1 < a.size():
			return a[i + 1]
	return d

var _clk := 0.0
func _bot_click(n: Node) -> void:
	_clk += get_process_delta_time()
	if _clk < .15:
		return
	_clk = 0.0
	var btns := []
	_find_btns(n, btns)
	btns = btns.filter(func(b): return not b.disabled and b.visible)
	if btns.size() == 0:
		return
	# prefer cards / continue / next wave: pick random of non-LEAVE buttons
	var pick = null
	for b in btns:
		if "NEXT WAVE" in b.text or "CONTINUE" in b.text or "RESUME" in b.text:
			pick = b
	if pick == null:
		pick = btns[randi() % btns.size()]
		if "LEAVE" in pick.text or "SETTINGS" in pick.text:
			return
	pick.pressed.emit()

func _find_btns(n: Node, out: Array) -> void:
	if n is Button:
		out.append(n)
	for c in n.get_children():
		_find_btns(c, out)
