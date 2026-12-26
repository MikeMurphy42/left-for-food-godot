extends CanvasLayer
# UI: HUD drawing + every menu, built in code.

signal play(cfg)
signal quit_run
signal resume

var game: Node2D
var hud: Control
var root: Control
var ov: Control            # current overlay
var FONT := ThemeDB.fallback_font
var theme_: Theme
var pause_ov: Control
var kp_code := ""
var tut_i := 0
var at_home := false       # the main menu is showing
var held: Control          # cards, shop or story waiting under the pause menu
var hold_btn: Button

func _ready() -> void:
	layer = 10
	theme_ = Theme.new()
	theme_.default_font_size = 22
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(.16, .12, .24, .95)
	sb.border_color = Color(.65, .5, 1.0)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	var sbh := sb.duplicate()
	sbh.bg_color = Color(.3, .2, .5, .98)
	var sbp := sb.duplicate()
	sbp.bg_color = Color(.5, .3, .8, 1)
	var sbd := sb.duplicate()
	sbd.bg_color = Color(.1, .1, .12, .8)
	sbd.border_color = Color(.3, .3, .35)
	theme_.set_stylebox("normal", "Button", sb)
	theme_.set_stylebox("hover", "Button", sbh)
	theme_.set_stylebox("pressed", "Button", sbp)
	theme_.set_stylebox("disabled", "Button", sbd)
	theme_.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	theme_.set_color("font_disabled_color", "Button", Color(.5, .5, .55))
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = theme_
	add_child(root)
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.draw.connect(draw_hud)
	hud.visible = false
	root.add_child(hud)
	hold_btn = Button.new()
	hold_btn.text = "II"
	hold_btn.add_theme_font_size_override("font_size", 30)
	hold_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	hold_btn.position = Vector2(-96, 86)
	hold_btn.custom_minimum_size = Vector2(80, 80)
	hold_btn.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hold_btn.pressed.connect(hold)
	hold_btn.z_index = 5
	hold_btn.hide()
	root.add_child(hold_btn)

func _process(_dt: float) -> void:
	hold_btn.visible = can_hold()

# ------------------------------------------------------------ pause and leave from anywhere
func can_hold() -> bool:
	return is_instance_valid(game) and held == null and ov != null and game.st in ["level", "shop", "story"]

func hold() -> void:
	if can_hold():
		held = ov
		held.hide()
		ov = null
		show_pause(game)

func unhold() -> void:
	clear_ov()
	ov = held
	held = null
	ov.show()

# Closes the top screen. False if there is nothing left to close.
func back() -> bool:
	if held:
		unhold()
		return true
	if can_hold():
		hold()
		return true
	if is_instance_valid(game) and game.st in ["play", "pause"]:
		game.toggle_pause()
		return true
	if ov and not at_home:
		var list := ov.find_children("*", "Button", true, false)
		for t: String in ["BACK", "SKIP", "MAIN MENU", "CLOSE", "CANCEL", "GOT IT", "OK", "TAP TO CONTINUE"]:
			for b: Button in list:
				if b.text == t:
					b.pressed.emit()
					return true
	return not at_home

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		if held or not (is_instance_valid(game) and game.st in ["play", "pause"]):
			back()
			get_viewport().set_input_as_handled()

# The phone was turned: fit the open screen to the new shape.
func refit() -> void:
	var vs := get_viewport().get_visible_rect().size
	for o: Control in [ov, held]:
		if o:
			(o.get_meta("cc") as Control).custom_minimum_size = vs - Vector2(8, 8)
			(o.get_meta("vb") as Control).custom_minimum_size.x = minf(vs.x - 24, 760)

# ------------------------------------------------------------ helpers
func clear_ov() -> void:
	if ov:
		ov.queue_free()
		ov = null

func new_ov(dim: float = .82, bg_img: String = "") -> VBoxContainer:
	clear_ov()
	at_home = false
	ov = Control.new()
	ov.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(ov)
	if bg_img != "":
		var tr := TextureRect.new()
		tr.texture = Core.tex(bg_img)
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		ov.add_child(tr)
	var cr := ColorRect.new()
	cr.color = Color(.03, .02, .06, dim)
	cr.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov.add_child(cr)
	var sc := ScrollContainer.new()
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ov.add_child(sc)
	var cc := CenterContainer.new()
	cc.custom_minimum_size = Vector2(1, 1)
	cc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.add_child(cc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	vb.custom_minimum_size = Vector2(min(get_viewport().get_visible_rect().size.x - 24, 760), 0)
	cc.add_child(vb)
	# make the center container fill the viewport so content centres vertically
	cc.custom_minimum_size = get_viewport().get_visible_rect().size - Vector2(8, 8)
	ov.set_meta("cc", cc)
	ov.set_meta("vb", vb)
	root.move_child(hold_btn, -1)
	return vb

func lbl(vb: Control, t: String, sz: int = 22, col: Color = Color.WHITE, center: bool = true, minw: float = 300.0) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT
	l.custom_minimum_size = Vector2(minw, 0)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(l)
	return l

func btn(vb: Control, t: String, cb: Callable, sz: int = 24, h: int = 58) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_size_override("font_size", sz)
	b.custom_minimum_size = Vector2(0, h)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(func():
		Core.sfx("select", .6)
		cb.call())
	vb.add_child(b)
	return b

func icon_row(vb: Control, icon: String, title: String, desc: String, col: Color = Color.WHITE) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var t := Core.tex(icon)
	if t:
		var tr := TextureRect.new()
		tr.texture = t
		tr.custom_minimum_size = Vector2(56, 56)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		h.add_child(tr)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl(v, title, 22, col, false)
	if desc != "":
		lbl(v, desc, 16, Color(.8, .8, .9), false)
	h.add_child(v)
	vb.add_child(h)
	return h

func hrow(vb: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	vb.add_child(h)
	return h

func fmt_t(t: float) -> String:
	return "%d:%02d" % [int(t) / 60, int(t) % 60]

# ------------------------------------------------------------ HUD
func draw_hud() -> void:
	if game == null or game.G.is_empty() or game.st in ["over"]:
		return
	var G: Dictionary = game.G
	var P: Dictionary = game.P
	var vs: Vector2 = game.view
	var f := FONT
	# hurt flash
	if game.hurt_flash > 0:
		hud.draw_rect(Rect2(Vector2.ZERO, vs), Color(.8, 0, 0, game.hurt_flash * .22))
	# top bar
	hud.draw_rect(Rect2(0, 0, vs.x, 74), Color(0, 0, 0, .45))
	# hp
	var hw: float = minf(300.0, vs.x * .34)
	hud.draw_rect(Rect2(12, 10, hw, 22), Color(0, 0, 0, .7))
	hud.draw_rect(Rect2(14, 12, (hw - 4) * P.hp / P.max, 18), Color(.9, .2, .3))
	hud.draw_string(f, Vector2(20, 28), "HP %d/%d" % [int(P.hp), int(P.max)], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
	# xp
	hud.draw_rect(Rect2(12, 38, hw, 14), Color(0, 0, 0, .7))
	hud.draw_rect(Rect2(14, 40, (hw - 4) * clampf(G.xp / G.xpNext, 0, 1), 10), Color(.4, .8, 1))
	hud.draw_string(f, Vector2(20, 51), "LV %d" % G.level, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
	# stats
	var tx := vs.x * .5
	var tt := fmt_t(G.t)
	hud.draw_string_outline(f, Vector2(tx - 40, 30), tt, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, 5, Color.BLACK)
	hud.draw_string(f, Vector2(tx - 40, 30), tt, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color.WHITE)
	if game.story:
		var S: Dictionary = Core.STOPS[mini(game.story_stop, Core.STOPS.size() - 1)]
		hud.draw_string(f, Vector2(tx - 90, 52), S.nm.to_upper() + "  " + S.tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, .85, .5))
		hud.draw_rect(Rect2(tx - 110, 58, 220, 8), Color(0, 0, 0, .7))
		hud.draw_rect(Rect2(tx - 108, 60, 216 * clampf(game.st_prog, 0, 1), 4), Color(1, .75, .3))
	else:
		hud.draw_string(f, Vector2(tx - 60, 52), "WAVE %d" % G.wave, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, .85, .5))
		var wl: float = maxf(0.0, G.waveDur - G.waveT)
		hud.draw_rect(Rect2(tx + 10, 40, 100, 8), Color(0, 0, 0, .7))
		hud.draw_rect(Rect2(tx + 12, 42, 96 * clampf(G.waveT / G.waveDur, 0, 1), 4), Color(1, .75, .3))
		hud.draw_string(f, Vector2(tx + 10, 66), "%ds" % int(wl), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(.9, .9, .9))
	var rx := vs.x - 12
	var gtxt := "gold %d   kills %d   bombs %d" % [G.gold, G.kills, G.bombs]
	hud.draw_string(f, Vector2(rx - 330, 28), gtxt, HORIZONTAL_ALIGNMENT_RIGHT, 318, 17, Color(1, .88, .4))
	hud.draw_string(f, Vector2(rx - 330, 50), "Main: " + Core.MM[P.mm].nm, HORIZONTAL_ALIGNMENT_RIGHT, 318, 16, Core.hexc(Core.MM[P.mm].col))
	# spells bar (bottom left)
	var sx := 12.0
	var sy := vs.y - 56.0
	for k in game.sp.ab:
		if game.sp.ab[k] <= 0:
			continue
		var a: Dictionary = Core.abil[k]
		hud.draw_rect(Rect2(sx, sy, 48, 48), Color(0, 0, 0, .6))
		hud.draw_rect(Rect2(sx, sy, 48, 48), Core.hexc(a.c, .8), false, 2.0)
		var it := Core.tex(a.ic)
		if it:
			hud.draw_texture_rect(it, Rect2(sx + 4, sy + 4, 40, 40), false)
		hud.draw_string_outline(f, Vector2(sx + 30, sy + 46), str(game.sp.ab[k]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 4, Color.BLACK)
		hud.draw_string(f, Vector2(sx + 30, sy + 46), str(game.sp.ab[k]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
		sx += 52
	# message
	if game.msg_t > 0 and game.msg != "":
		var al := minf(1.0, game.msg_t * 2.0)
		hud.draw_string_outline(f, Vector2(0, vs.y * .28), game.msg, HORIZONTAL_ALIGNMENT_CENTER, vs.x, 40, 8, Color(0, 0, 0, al))
		hud.draw_string(f, Vector2(0, vs.y * .28), game.msg, HORIZONTAL_ALIGNMENT_CENTER, vs.x, 40, Color(1, .92, .6, al))
	# boss bar
	for z in game.zs:
		if z.type == "boss" and not z.dead:
			hud.draw_rect(Rect2(vs.x * .25, 82, vs.x * .5, 16), Color(0, 0, 0, .7))
			hud.draw_rect(Rect2(vs.x * .25 + 2, 84, (vs.x * .5 - 4) * clampf(z.hp / z.max, 0, 1), 12), Color(1, .25, .3))
			hud.draw_string(f, Vector2(0, 112), "BOSS", HORIZONTAL_ALIGNMENT_CENTER, vs.x, 16, Color.WHITE)
			# arrow to boss
			var a2 := atan2(z.y - P.y, z.x - P.x)
			var c := vs / 2.0
			var e := c + Vector2(cos(a2), sin(a2)) * minf(vs.y * .4, 230.0)
			if Vector2(z.x - P.x, z.y - P.y).length() > min(vs.x, vs.y) / game.zoom * .5:
				hud.draw_line(e, e - Vector2(cos(a2), sin(a2)) * 20, Color(1, .3, .3), 5.0)
				hud.draw_circle(e, 8, Color(1, .3, .3))
			break
	# touch controls
	if game.touch or game.stick.id >= 0:
		var b: Dictionary = game.btn_pos()
		if game.stick.id >= 0:
			hud.draw_arc(game.stick.o, 60, 0, TAU, 32, Color(1, 1, 1, .3), 3.0)
			hud.draw_circle(game.stick.p, 26, Color(1, 1, 1, .25))
		hud.draw_circle(b.dash, 84, Color(.5, .3, 1, .4 if game.P.dashCd <= 0 else .14))
		hud.draw_string(f, Vector2(b.dash.x - 84, b.dash.y + 10), "DASH", HORIZONTAL_ALIGNMENT_CENTER, 168, 28, Color.WHITE)
		hud.draw_circle(b.bomb, 66, Color(1, .5, .2, .4 if G.bombs > 0 else .14))
		hud.draw_string(f, Vector2(b.bomb.x - 66, b.bomb.y + 10), "BOMB", HORIZONTAL_ALIGNMENT_CENTER, 132, 26, Color.WHITE)
		hud.draw_circle(b.swap, 66, Color(.3, .8, 1, .38))
		hud.draw_string(f, Vector2(b.swap.x - 66, b.swap.y + 10), "SWAP", HORIZONTAL_ALIGNMENT_CENTER, 132, 26, Color.WHITE)
		hud.draw_circle(b.pause, 44, Color(0, 0, 0, .55))
		hud.draw_string(f, Vector2(b.pause.x - 44, b.pause.y + 10), "II", HORIZONTAL_ALIGNMENT_CENTER, 88, 30, Color.WHITE)
	else:
		hud.draw_string(f, Vector2(0, vs.y - 10), "WASD move   Shift dash   Space bomb   Q swap magic   Esc pause", HORIZONTAL_ALIGNMENT_RIGHT, vs.x - 12, 13, Color(1, 1, 1, .35))

# ------------------------------------------------------------ main menu
func today_str() -> String:
	return Time.get_date_string_from_system()

func daily_gift() -> int:
	var d: Dictionary = Core.save.get("daily", {})
	if d.get("d", "") == today_str():
		return 0
	var yd := Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_system()) - 86400)
	var st: int = int(d.get("s", 0)) if d.get("d", "") == yd else 0
	return 100 + 25 * mini(st, 6)

func show_main() -> void:
	hud.visible = false
	Core.stop_music()
	Core.play_music(0)
	if held:
		held.queue_free()
		held = null
	var vb := new_ov(.35, "menu_background")
	at_home = true
	var lg := TextureRect.new()
	lg.texture = Core.tex("logo_left_for_food")
	lg.custom_minimum_size = Vector2(0, 170)
	lg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	vb.add_child(lg)
	lbl(vb, "GODOT EDITION   by MAJIK GAMES", 20, Color(.85, .75, 1))
	var chips := hrow(vb)
	chips.alignment = BoxContainer.ALIGNMENT_CENTER
	lbl(chips, "Gold " + str(Core.save.gold), 24, Color(1, .85, .3), true, 120)
	lbl(chips, "Gems " + str(Core.save.gems), 24, Color(.5, .9, 1), true, 120)
	lbl(chips, "Best " + fmt_t(Core.save.best), 24, Color.WHITE, true, 120)
	var ch2 := hrow(vb)
	btn(ch2, "Profile: " + Core.prof_name(), show_profiles, 22, 52)
	btn(ch2, "Difficulty: " + str(Core.save.diff).capitalize(), func():
		var ks: Array = ["easy", "normal", "hard", "nightmare"]
		Core.save.diff = ks[(ks.find(Core.save.diff) + 1) % ks.size()]
		Core.persist()
		show_main(), 22, 52)
	btn(vb, "PLAY", pick_mode, 36, 84)
	var g := daily_gift()
	if g > 0:
		btn(vb, "DAILY GIFT  +%d gold" % g, func():
			var d: Dictionary = Core.save.get("daily", {})
			var yd := Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_system()) - 86400)
			var st: int = int(d.get("s", 0)) if d.get("d", "") == yd else 0
			Core.save.gold += g
			Core.save.daily = {"d": today_str(), "s": st + 1}
			Core.persist()
			Core.sfx("gold", .8)
			show_main(), 28, 64)
	var h := hrow(vb)
	btn(h, "SHOP", show_shop_menu, 28, 66)
	btn(h, "AWARDS", show_awards, 28, 66)
	var h2 := hrow(vb)
	btn(h2, "SETTINGS", show_settings, 28, 66)
	btn(h2, "EXIT", func():
		if OS.has_feature("web"):
			JavaScriptBridge.eval("location.href='https://majikhub.github.io/'")
		else:
			get_tree().quit(), 28, 66)
	var h3 := hrow(vb)
	btn(h3, "HOW TO PLAY", func(): show_tut(0, show_main), 20, 48)
	btn(h3, "DEV", show_dev, 20, 48)

func pick_mode() -> void:
	var vb := new_ov(.8)
	lbl(vb, "CHOOSE MODE", 44, Color(1, .85, .5))
	btn(vb, "SINGLE PLAYER", show_single, 32, 78)
	btn(vb, "MULTIPLAYER   (soon)", func():
		show_note("MULTIPLAYER", "We are working on multiplayer.\nFor now, play Single Player.", pick_mode), 32, 78)
	btn(vb, "BACK", show_main, 26, 60)

func show_single() -> void:
	var vb := new_ov(.8)
	lbl(vb, "SINGLE PLAYER", 44, Color(1, .85, .5))
	btn(vb, "STORY MODE  (stop %d of %d)" % [mini(int(Core.save.story) + 1, Core.STOPS.size()), Core.STOPS.size()], func(): pick_diff("story"), 30, 78)
	btn(vb, "ENDLESS SURVIVAL", func(): pick_diff("endless"), 30, 78)
	btn(vb, "BACK", pick_mode, 26, 60)

func show_note(t: String, msg: String, back: Callable) -> void:
	var vb := new_ov(.85)
	lbl(vb, t, 42, Color(1, .85, .5))
	lbl(vb, msg, 26)
	btn(vb, "OK", back, 30, 70)

func pick_diff(mode: String) -> void:
	var vb := new_ov(.8)
	lbl(vb, "CHOOSE DIFFICULTY", 40, Color(1, .85, .5))
	for k in ["easy", "normal", "hard", "nightmare"]:
		var d: Dictionary = Core.DIFFS[k]
		var b := btn(vb, k.to_upper() + "   (gold x" + str(d.gold) + ")", func():
			Core.save.diff = k
			Core.persist()
			start_game(mode), 26, 60)
		if k == Core.save.diff:
			b.text = "> " + b.text
	if Core.save.hardplus:
		btn(vb, "HARD+  (unlocked ending reward)", func():
			Core.save.diff = "nightmare"
			Core.persist()
			start_game(mode))
	btn(vb, "BACK", show_main)

func start_game(mode: String) -> void:
	if int(Core.save.tut) == 0:
		Core.save.tut = 1
		Core.persist()
		show_tut(0, func(): start_game(mode))
		return
	clear_ov()
	hud.visible = true
	play.emit({"mode": mode})

# ------------------------------------------------------------ tutorial
const TUT := [
	["MOVE", "Use WASD or the arrow keys. On a phone, drag on the left side of the screen."],
	["MAGIC", "Your Main Magic casts by itself at the nearest zombie. Swap it with Q, or the SWAP button."],
	["LEVEL UP", "Collect blue gems. Each level offers spell cards. At spell level 3 you can EVOLVE a spell. Two level-3 spells can FUSE."],
	["WAVES", "Survive each wave. When it ends the zombies pop, loot flies in, and the shop opens: buy spells and artifacts."],
	["BUILDINGS", "Magic breaks buildings and cars. Cars explode and hurt zombies. Break buildings for bonus XP."],
	["DASH & BOMBS", "Shift (or DASH) dodges through danger. Space (or BOMB) throws a bomb. Good luck."],
]

func show_tut(i: int, done: Callable) -> void:
	var vb := new_ov(.85)
	lbl(vb, TUT[i][0], 44, Color(1, .85, .5))
	lbl(vb, TUT[i][1], 26)
	lbl(vb, "%d / %d" % [i + 1, TUT.size()], 18, Color(1, 1, 1, .5))
	var h := hrow(vb)
	btn(h, "SKIP", done)
	if i < TUT.size() - 1:
		btn(h, "NEXT", func(): show_tut(i + 1, done))
	else:
		btn(h, "GOT IT", done)

# ------------------------------------------------------------ settings / profiles / dev
const SONGS := ["dusk-caravan", "black-glass-city-night", "gathering-storm", "urgent-marimba-beat", "quiet-strain-dread"]
const SONG_NAMES := ["1 Dusk", "2 Black Glass", "3 Storm", "4 Marimba", "5 Dread"]

func vol_slider(vb: Control, nm: String, key: String, tick: Callable) -> void:
	var S: Dictionary = Core.save.set
	var vl := lbl(vb, "%s: %d%%" % [nm, int(float(S.get(key, 1.0)) * 100)], 24)
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = .05
	sl.value = float(S.get(key, 1.0))
	sl.custom_minimum_size = Vector2(0, 52)
	sl.value_changed.connect(func(v):
		S[key] = v
		vl.text = "%s: %d%%" % [nm, int(v * 100)]
		tick.call()
		Core.persist())
	vb.add_child(sl)

func show_settings() -> void:
	var vb := new_ov(.85)
	lbl(vb, "SETTINGS", 44, Color(1, .85, .5))
	var S: Dictionary = Core.save.set
	var tog := func(key: String, nm: String):
		var b := btn(vb, "", func(): pass, 26, 60)
		b.text = nm + ": " + ("ON" if S[key] else "OFF")
		b.pressed.connect(func():
			S[key] = not S[key]
			b.text = nm + ": " + ("ON" if S[key] else "OFF")
			if key == "music":
				if S[key]:
					Core.play_music()
				else:
					Core.stop_music()
			Core.persist())
	tog.call("music", "Music")
	tog.call("sfx", "Sound")
	tog.call("gore", "Gore")
	tog.call("shake", "Screen shake")
	var ti := maxi(0, SONGS.find(S.get("track", SONGS[0])))
	var tb := btn(vb, "", func(): pass, 26, 60)
	tb.text = "Song: " + SONG_NAMES[ti] + "  (tap for next)"
	tb.pressed.connect(func():
		ti = (ti + 1) % SONGS.size()
		S.track = SONGS[ti]
		tb.text = "Song: " + SONG_NAMES[ti] + "  (tap for next)"
		Core.cur_track = ""
		Core.stop_music()
		Core.play_music(ti)
		Core.persist())
	vol_slider(vb, "Music volume", "mv", func(): Core.music.volume_db = linear_to_db(maxf(.001, .35 * float(Core.save.set.get("mv", 1.0)))))
	vol_slider(vb, "Sound volume", "sv", func(): Core.sfx("pickup", 1.0))
	var h := hrow(vb)
	btn(h, "Story", show_comic, 24, 60)
	btn(h, "Tutorial", func(): show_tut(0, show_settings), 24, 60)
	btn(h, "Saves", show_saves, 24, 60)
	btn(vb, "BACK", show_main, 28, 66)

func show_comic(i: int = 1) -> void:
	if i > 5:
		show_settings()
		return
	var vb := new_ov(.0, "panel_0%d" % i)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 520)
	vb.add_child(sp)
	btn(vb, "TAP TO CONTINUE", func(): show_comic(i + 1), 26, 64)

func show_saves() -> void:
	var vb := new_ov(.88)
	lbl(vb, "SAVES AND BACKUPS", 40, Color(1, .85, .5))
	var msg := lbl(vb, "Export makes a code. To import, paste a code below and press IMPORT.", 18)
	var te := TextEdit.new()
	te.custom_minimum_size = Vector2(0, 130)
	te.add_theme_font_size_override("font_size", 16)
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	vb.add_child(te)
	var h := hrow(vb)
	btn(h, "EXPORT CODE", func():
		te.text = Marshalls.utf8_to_base64(JSON.stringify(Core.save))
		DisplayServer.clipboard_set(te.text)
		msg.text = "Code made and copied.", 22, 60)
	btn(h, "IMPORT CODE", func():
		var raw := Marshalls.base64_to_utf8(te.text.strip_edges())
		var d = JSON.parse_string(raw)
		if d is Dictionary and d.has("gold"):
			Core.save = Core.def_save()
			Core._merge(Core.save, d)
			Core.persist()
			msg.text = "Imported!"
		else:
			msg.text = "That code did not work.", 22, 60)
	btn(vb, "Restore a backup", show_backups, 24, 60)
	btn(vb, "BACK", show_settings, 28, 66)

func show_backups() -> void:
	var vb := new_ov(.85)
	lbl(vb, "SAVE BACKUPS", 40, Color(1, .85, .5))
	lbl(vb, "A backup is written every time you save. Pick one to restore.", 18)
	var any := false
	for i in 3:
		var p := "user://backup_%s_%d.json" % [Core.prof.cur, i]
		if FileAccess.file_exists(p):
			any = true
			var d = JSON.parse_string(FileAccess.get_file_as_string(p))
			if d is Dictionary:
				btn(vb, "Backup %d: gold %d, best %s" % [i + 1, d.get("gold", 0), fmt_t(d.get("best", 0))], func():
					Core.save = Core.def_save()
					Core._merge(Core.save, d)
					Core.persist()
					show_main())
	if not any:
		lbl(vb, "No backups yet.", 20)
	btn(vb, "BACK", show_saves)

func show_profiles() -> void:
	var vb := new_ov(.85)
	lbl(vb, "PROFILES", 42, Color(1, .85, .5))
	for p in Core.prof.list:
		var h := hrow(vb)
		var b := btn(h, ("> " if p.id == Core.prof.cur else "") + p.name, func():
			Core.pick_profile(p.id)
			show_profiles())
		if Core.prof.list.size() > 1:
			var d := btn(h, "DELETE", func():
				Core.del_profile(p.id)
				show_profiles())
			d.size_flags_horizontal = Control.SIZE_SHRINK_END
	var le := LineEdit.new()
	le.placeholder_text = "New profile name"
	le.custom_minimum_size = Vector2(0, 56)
	le.add_theme_font_size_override("font_size", 24)
	vb.add_child(le)
	btn(vb, "ADD PROFILE", func():
		var nm := le.text.strip_edges()
		if nm == "":
			nm = "Player %d" % (Core.prof.list.size() + 1)
		Core.new_profile(nm)
		show_profiles())
	btn(vb, "BACK", show_main)

func show_dev() -> void:
	kp_code = ""
	var vb := new_ov(.9)
	lbl(vb, "DEV MENU", 40, Color(1, .5, .5))
	lbl(vb, "Enter the code", 20)
	var disp := lbl(vb, "----", 40, Color(1, 1, 1))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	vb.add_child(grid)
	for n in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "CLR", "0", "OK"]:
		var b := Button.new()
		b.text = n
		b.add_theme_font_size_override("font_size", 30)
		b.custom_minimum_size = Vector2(120, 64)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			Core.sfx("beep", .6)
			if n == "CLR":
				kp_code = ""
			elif n == "OK":
				if kp_code == "1313":
					show_dev_tools()
				else:
					kp_code = ""
					disp.text = "WRONG"
				return
			elif kp_code.length() < 8:
				kp_code += n
			disp.text = "*".repeat(kp_code.length()) if kp_code != "" else "----")
		grid.add_child(b)
	btn(vb, "BACK", show_main)

func show_dev_tools() -> void:
	var vb := new_ov(.9)
	lbl(vb, "DEV TOOLS", 40, Color(1, .5, .5))
	btn(vb, "+10000 gold, +50 gems", func():
		Core.save.gold += 10000
		Core.save.gems += 50
		Core.persist()
		show_dev_tools())
	btn(vb, "Unlock every Main Magic", func():
		for k in Core.MM_ORDER:
			Core.save.mw[k] = 1
			Core.save.MWL[k] = maxi(1, int(Core.save.MWL.get(k, 1)))
		Core.persist()
		show_dev_tools())
	btn(vb, "Unlock every spell", func():
		for k in Core.abil:
			Core.save.AB[k] = 1
		Core.persist()
		show_dev_tools())
	btn(vb, "Max all perks", func():
		for k in Core.PERKS:
			Core.save.PK[k] = Core.PERKS[k].max
		Core.persist()
		show_dev_tools())
	btn(vb, "Reset this profile", func():
		Core.save = Core.def_save()
		Core.persist()
		show_main())
	btn(vb, "BACK", show_main)

# ------------------------------------------------------------ shop (menu)
var shop_tab := "magic"

func show_shop_menu() -> void:
	var vb := new_ov(.88)
	lbl(vb, "SHOP", 42, Color(1, .85, .5))
	lbl(vb, "Gold %d     Gems %d" % [Core.save.gold, Core.save.gems], 24, Color(1, .9, .5))
	var tabs := hrow(vb)
	for t in [["magic", "MAGIC"], ["spells", "SPELLS"], ["perks", "PERKS"], ["crates", "CRATES"]]:
		var b := btn(tabs, t[1], func():
			shop_tab = t[0]
			show_shop_menu(), 20, 48)
		if shop_tab == t[0]:
			b.disabled = true
	match shop_tab:
		"magic":
			for k in Core.MM_ORDER:
				var M: Dictionary = Core.MM[k]
				var owned: bool = Core.save.mw.has(k)
				var lv: int = int(Core.save.MWL.get(k, 1))
				icon_row(vb, M.ic, M.nm + ("   Lv %d" % lv if owned else ""), M.ds, Core.hexc(M.col))
				var h := hrow(vb)
				if not owned:
					var b2 := btn(h, "BUY  %d gold" % M.price, func():
						if Core.save.gold >= M.price:
							Core.save.gold -= M.price
							Core.save.mw[k] = 1
							Core.save.MWL[k] = 1
							Core.persist()
							Core.sfx("gold")
							show_shop_menu(), 20, 48)
					b2.disabled = Core.save.gold < M.price
				else:
					var cost: int = 100 * lv
					var b3 := btn(h, "UPGRADE  %d" % cost, func():
						if Core.save.gold >= cost and lv < 8:
							Core.save.gold -= cost
							Core.save.MWL[k] = lv + 1
							Core.persist()
							Core.sfx("gold")
							show_shop_menu(), 20, 48)
					b3.disabled = Core.save.gold < cost or lv >= 8
					var b4 := btn(h, "EQUIPPED" if Core.save.mm == k else "EQUIP", func():
						Core.save.mm = k
						Core.persist()
						show_shop_menu(), 20, 48)
					b4.disabled = Core.save.mm == k
		"spells":
			lbl(vb, "Spells you own can show up in level-up cards.", 18, Color(.8, .8, .9))
			for k in Core.abil:
				var a: Dictionary = Core.abil[k]
				if a.fus != null:
					continue
				var owned2: bool = Core.save.AB.has(k)
				icon_row(vb, a.ic, a.nm + ("   (owned)" if owned2 else ""), a.forms.base.d, Core.hexc(a.c))
				if not owned2:
					var pr: int = a.price
					var b5 := btn(vb, "BUY  %d gold" % pr, func():
						if Core.save.gold >= pr:
							Core.save.gold -= pr
							Core.save.AB[k] = 1
							Core.persist()
							Core.sfx("gold")
							show_shop_menu(), 20, 48)
					b5.disabled = Core.save.gold < pr
			lbl(vb, "Fusions unlock when you own both parents and fuse them in a run.", 16, Color(.7, .7, .8))
		"perks":
			for k in Core.PERKS:
				var p: Dictionary = Core.PERKS[k]
				var lv2: int = int(Core.save.PK[k])
				icon_row(vb, p.ic, "%s   %d/%d" % [p.nm, lv2, p.max], p.ds)
				var cost2: int = int(p.base * (lv2 + 1))
				var b6 := btn(vb, "MAXED" if lv2 >= p.max else "UPGRADE  %d gold" % cost2, func():
					if Core.save.gold >= cost2 and lv2 < p.max:
						Core.save.gold -= cost2
						Core.save.PK[k] = lv2 + 1
						Core.persist()
						Core.sfx("gold")
						show_shop_menu(), 20, 48)
				b6.disabled = lv2 >= p.max or Core.save.gold < cost2
		"crates":
			lbl(vb, "Open a crate for a random spell you do not own yet. Duplicates give gold back.", 20)
			var b7 := btn(vb, "CRATE   250 gold", func(): open_crate(250, 0), 24, 60)
			b7.disabled = Core.save.gold < 250
			var b8 := btn(vb, "GEM CRATE   3 gems  (always a new spell)", func(): open_crate(0, 3), 22, 60)
			b8.disabled = Core.save.gems < 3
	btn(vb, "BACK", show_main)

func open_crate(gold: int, gems: int) -> void:
	var S: Dictionary = Core.save
	S.gold -= gold
	S.gems -= gems
	var pool := []
	for k in Core.abil:
		if Core.abil[k].fus == null and not S.AB.has(k):
			pool.append(k)
	S.ST.crates += 1
	var vb := new_ov(.9)
	Core.sfx("level")
	if pool.size() == 0 or (gems == 0 and randf() < .3):
		var g := 120 if gems == 0 else 300
		S.gold += g
		lbl(vb, "CRATE OPENED", 40, Color(1, .85, .5))
		lbl(vb, "Only gold this time: +%d" % g, 28)
	else:
		var k: String = pool[randi() % pool.size()]
		S.AB[k] = 1
		var a: Dictionary = Core.abil[k]
		lbl(vb, "NEW SPELL!", 44, Color(1, .85, .5))
		icon_row(vb, a.ic, a.nm, a.forms.base.d, Core.hexc(a.c))
	Core.check_ach()
	Core.persist()
	btn(vb, "OK", show_shop_menu)

func show_awards() -> void:
	var vb := new_ov(.88)
	lbl(vb, "AWARDS", 42, Color(1, .85, .5))
	for a in Core.ACH:
		var done: bool = Core.save.ACH.has(a.id)
		var v: float = float(Core.save.ST.get(a.s, 0)) if a.s != "best" else float(Core.save.best)
		var rew := ("+%d gold" % a["gold"]) if a.has("gold") else ("+%d gems" % a["gems"])
		lbl(vb, ("[x] " if done else "[ ] ") + a.nm + " - " + a.ds + "  (" + (rew if done else "%d/%d  %s" % [int(minf(v, a.goal)), a.goal, rew]) + ")", 19, Color(.5, 1, .6) if done else Color(.85, .85, .9), false)
	lbl(vb, "Total kills %d     Runs %d     Buildings razed %d" % [Core.save.ST.kills, Core.save.ST.runs, Core.save.ST.razed], 18, Color(1, .9, .5))
	if Core.save.notes.size() > 0:
		lbl(vb, "DIARY: " + str(Core.save.notes.size()) + " notes found", 18)
	btn(vb, "BACK", show_main)

# ------------------------------------------------------------ in-run overlays
func show_cards(title: String, sub: String, cards: Array, cb: Callable) -> void:
	var vb := new_ov(.7)
	lbl(vb, title, 44, Color(1, .85, .5))
	lbl(vb, sub, 20, Color(.85, .85, .95))
	var vs := get_viewport().get_visible_rect().size
	var wide := vs.x > 900
	var row: BoxContainer = HBoxContainer.new() if wide else VBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)
	vb.custom_minimum_size.x = min(vs.x - 24, 1000.0)
	for c in cards:
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 150 if wide else 112)
		b.clip_contents = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var hb := HBoxContainer.new()
		hb.set_anchors_preset(Control.PRESET_FULL_RECT)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_theme_constant_override("separation", 10)
		b.add_child(hb)
		var tr := TextureRect.new()
		tr.texture = Core.tex(c.ic)
		tr.custom_minimum_size = Vector2(64, 64)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(tr)
		var v := VBoxContainer.new()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		hb.add_child(v)
		var l1 := lbl(v, c.tag, 14, Core.hexc(c.c), true, 10.0)
		var l2 := lbl(v, c.nm, 21, Color.WHITE, true, 10.0)
		var l3 := lbl(v, c.ds, 15, Color(.85, .85, .9), true, 10.0)
		l1.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l3.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.pressed.connect(func():
			clear_ov()
			cb.call(c))
		row.add_child(b)

func show_story(title: String, lines: Array, img: String, cb: Callable) -> void:
	var vb := new_ov(.55, img)
	lbl(vb, title, 38, Color(1, .85, .5))
	for l in lines:
		lbl(vb, l, 24)
	btn(vb, "CONTINUE", func():
		clear_ov()
		cb.call(), 28, 62)

func show_endings(cb: Callable) -> void:
	var vb := new_ov(.8, "LFF_Story_RouteMap_v1")
	lbl(vb, "THE LAST CHOICE", 44, Color(1, .85, .5))
	lbl(vb, "The lab is quiet. What do you do?", 24)
	for e in Core.ENDINGS:
		btn(vb, e.nm + " - " + e.ds, func():
			clear_ov()
			cb.call(e), 20, 72)

func show_pause(g: Node2D) -> void:
	var vb := new_ov(.7)
	lbl(vb, "PAUSED", 56, Color(1, .85, .5))
	btn(vb, "RESUME", func():
		if held:
			unhold()
		else:
			clear_ov()
			g.toggle_pause(), 34, 84)
	btn(vb, "SETTINGS", func(): show_settings_pause(g), 30, 78)
	btn(vb, "LEAVE", func():
		clear_ov()
		quit_run.emit(), 30, 78)
	lbl(vb, "You keep the gold you earned.", 20, Color(1, .9, .6))

func show_settings_pause(g: Node2D) -> void:
	var vb := new_ov(.8)
	lbl(vb, "SETTINGS", 40, Color(1, .85, .5))
	var S: Dictionary = Core.save.set
	for key in ["music", "sfx", "gore", "shake"]:
		var b := btn(vb, "", func(): pass)
		b.text = key.capitalize() + ": " + ("ON" if S[key] else "OFF")
		b.pressed.connect(func():
			S[key] = not S[key]
			b.text = key.capitalize() + ": " + ("ON" if S[key] else "OFF")
			if key == "music":
				if S[key]: Core.play_music()
				else: Core.stop_music()
			Core.persist())
	btn(vb, "BACK", func(): show_pause(g))

func hide_pause() -> void:
	clear_ov()

func show_over(res: Dictionary) -> void:
	hud.visible = false
	var vb := new_ov(.8, "LFF_Story_EndBurn_v1" if res.win else "")
	lbl(vb, "YOU WON!" if res.win else "YOU FELL", 64, Color(.6, 1, .6) if res.win else Color(1, .4, .4))
	lbl(vb, "Time %s     Level %d     Kills %d     Buildings razed %d" % [fmt_t(res.time), res.level, res.kills, res.razed], 24)
	lbl(vb, "+%d gold     +%d gems" % [res.gold, res.gems], 32, Color(1, .88, .4))
	for a in res.ach:
		lbl(vb, "AWARD: " + a.nm + " - " + a.ds, 22, Color(.6, 1, .8))
	btn(vb, "PLAY AGAIN", func(): start_game("story" if res.story else "endless"), 28, 64)
	btn(vb, "MAIN MENU", func(): quit_run.emit(), 28, 64)

# ------------------------------------------------------------ between-wave shop
func show_shop(g: Node2D, from_story: bool) -> void:
	var offers: Array = g.shop_offers()
	var rr := 0
	var build := func(self_ref: Callable):
		var vb := new_ov(.78)
		lbl(vb, "SUPPLY SHOP", 42, Color(1, .85, .5))
		lbl(vb, "Gold %d      HP %d/%d" % [g.G.gold, int(g.P.hp), int(g.P.max)], 24, Color(1, .9, .5))
		for i in offers.size():
			var o: Dictionary = offers[i]
			if o.get("sold", false):
				continue
			icon_row(vb, o.ic, o.nm + "   [" + o.tag + "]", o.ds, Core.hexc(o.c))
			var b := btn(vb, "BUY  %d gold" % o.price, func():
				if g.G.gold >= o.price:
					g.G.gold -= o.price
					g.G.spent += o.price
					o.sold = true
					g.apply_card(o)
					self_ref.call(self_ref), 22, 50)
			b.disabled = g.G.gold < o.price
		var h := hrow(vb)
		var rc: int = 2 + g.G.wave + rr * 2
		var b2 := btn(h, "REROLL  %d" % rc, func():
			if g.G.gold >= rc:
				g.G.gold -= rc
				g.G.spent += rc
				rr += 1
				offers = g.shop_offers()
				self_ref.call(self_ref), 20, 54)
		b2.disabled = g.G.gold < rc
		var b3 := btn(h, "HEAL  15", func():
			if g.G.gold >= 15:
				g.G.gold -= 15
				g.G.spent += 15
				g.heal_p(g.P.max * .5)
				self_ref.call(self_ref), 20, 54)
		b3.disabled = g.G.gold < 15 or g.P.hp >= g.P.max
		btn(vb, "NEXT WAVE", func():
			clear_ov()
			g.next_wave(), 28, 62)
	build.call(build)
