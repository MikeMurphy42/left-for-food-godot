extends Node2D
# GAME: the run. City, player, zombies, main magic, spells (see spells.gd), waves, shop, story stops.

signal run_ended(res)
signal to_menu

const T := 512
const GN := 11
const WW := T * GN
const FONT_SZ := 16

var ui: Node
var cfg: Dictionary = {}
var story := false
var st := "play"            # play | level | shop | story | pause | dying | over
var G := {}                 # run state
var P := {}                 # player
var tiles: Array = []
var objs: Array = []
var zs: Array = []
var gems: Array = []
var decals: Array = []
var corpses: Array = []
var fxs: Array = []
var bombs_fly: Array = []
var texts: Array = []
var cam: Camera2D
var add_layer: Node2D
var hud: Control
var rng := RandomNumberGenerator.new()
var sp: RefCounted                # spells engine
var rig: RefCounted
var gibs: Array = []
var keys_dir := Vector2.ZERO
var stick := {"id": -1, "o": Vector2.ZERO, "p": Vector2.ZERO}
var touch := false
var view := Vector2(1280, 720)
var zoom := 1.0
var shake_v := 0.0
var pending_levels := 0
var anim_t := 0.0
var cardsel := 0
var spawn_acc := 0.0
var nearest_cache: Dictionary = {}
var grid: Dictionary = {}
var bbox: Dictionary = {}
var dead_ids: Dictionary = {}
var hit_stop := 0.0
var hurt_flash := 0.0
var msg := ""
var msg_t := 0.0
var story_stop := 0
var st_prog := 0.0
var note_n := 0

func R(a: float, b: float) -> float:
	return rng.randf_range(a, b)

func clampf2(v: float, a: float, b: float) -> float:
	return a if v < a else (b if v > b else v)

func _ready() -> void:
	rng.randomize()
	touch = DisplayServer.is_touchscreen_available()
	add_layer = Node2D.new()
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	add_layer.material = mat
	add_layer.draw.connect(_draw_add)
	add_child(add_layer)
	cam = Camera2D.new()
	add_child(cam)
	cam.make_current()
	sp = load("res://scripts/spells.gd").new()
	rig = load("res://scripts/rig.gd").new()
	sp.g = self

func start(c: Dictionary, ui_node: Node, hud_node: Control) -> void:
	cfg = c
	ui = ui_node
	hud = hud_node
	story = c.get("mode", "endless") == "story"
	build_world()
	new_run()

# ------------------------------------------------------------------ world
func road_at(i: int, j: int) -> bool:
	return i >= 0 and j >= 0 and i < GN and j < GN and (i % 2 == 0 or j % 2 == 0)

func get_bbox(kind: String) -> Rect2:
	if bbox.has(kind):
		return bbox[kind]
	var t: Texture2D = Core.tex(kind)
	var r := Rect2(0, 0, 512, 512)
	if t:
		var im := t.get_image()
		if im:
			r = Rect2(im.get_used_rect())
	bbox[kind] = r
	return r

func mk_obj(kind: String, cx: float, cy: float, is_b: bool, id: String) -> Dictionary:
	var hp: float = {"house": 260, "store": 300, "garage": 280, "lab": 340, "warehouse": 420, "diner": 320, "sedan": 80, "bus": 210, "dumpster": 70, "barricade": 90}[kind]
	var s: float = .92 if is_b else (.6 if kind in ["sedan", "bus"] else .42)
	var bb := get_bbox(kind)
	var bw := bb.size.x * s
	var bh := bb.size.y * s
	var c := bb.get_center()
	var o := {"id": id, "kind": kind, "b": is_b, "x": cx, "y": cy, "s": s, "hp": hp, "max": hp, "bw": bw, "bh": bh,
		"dx": cx - c.x * s, "dy": cy - c.y * s, "flash": 0.0, "stage": 0, "dead": false, "boom": kind in ["sedan", "bus"], "smoke": R(0, .5)}
	if is_b:
		o.cr = Rect2(cx - bw * .4, cy - bh / 2 + bh * .42, bw * .8, bh * .55)
	else:
		o.cr = Rect2(cx - bw * .46, cy - bh * .42, bw * .92, bh * .84)
	return o

func build_world() -> void:
	tiles = []
	objs = []
	dead_ids = {}
	var kinds := ["house", "store", "garage", "lab", "warehouse", "diner"]
	for j in GN:
		for i in GN:
			var code := 0
			if road_at(i, j):
				code = (1 if road_at(i, j - 1) else 0) | (2 if road_at(i + 1, j) else 0) | (4 if road_at(i, j + 1) else 0) | (8 if road_at(i - 1, j) else 0)
			tiles.append(code)
			var cx := (i + .5) * T
			var cy := (j + .5) * T
			if i % 2 == 1 and j % 2 == 1:
				var id := "L%d_%d" % [i, j]
				if i == 5 and j == 5:
					objs.append(mk_obj("house", cx, cy, true, id))
				elif rng.randf() > .1:
					objs.append(mk_obj(kinds[rng.randi() % kinds.size()], cx, cy, true, id))
			elif not (i == 5 and (j == 6 or j == 4)) and absi(i - 5) + absi(j - 6) > 2:
				var id2 := "P%d_%d" % [i, j]
				if i % 2 == 0 and j % 2 == 1:
					var r := rng.randf()
					if r < .26:
						objs.append(mk_obj("bus" if rng.randf() < .3 else "sedan", cx + (-1 if rng.randf() < .5 else 1) * 62, cy + R(-150, 150), false, id2))
					elif r < .34:
						objs.append(mk_obj("barricade", cx + R(-100, 100), cy + R(-150, 150), false, id2))
				elif i % 2 == 1 and j % 2 == 0:
					if rng.randf() < .2:
						objs.append(mk_obj("dumpster" if rng.randf() < .6 else "barricade", cx + R(-150, 150), cy + (-78 if rng.randf() < .5 else 78), false, id2))

func new_run() -> void:
	var S: Dictionary = Core.save
	var D: Dictionary = Core.diff()
	G = {"t": 0.0, "kills": 0, "gold": 0, "xp": 0, "level": 1, "xpNext": 5, "razed": 0, "wave": 1, "waveT": 0.0, "waveDur": 25.0, "waveEnding": false, "endT": 0.0,
		"nextBoss": 150.0, "bombs": 2, "spent": 0, "crowd": 1.0, "chestT": 22.0, "dist": 0.0, "stopT": 0.0, "bossAlive": false, "evolves": 0, "maxLevel": 1, "rs": 0, "implo": 0.0, "bar": 0}
	P = {"x": 5.5 * T, "y": 6.6 * T, "r": 18.0, "hp": 100.0 * (1 + .1 * S.PK.hp), "max": 100.0 * (1 + .1 * S.PK.hp), "spd": 185.0 * (1 + .05 * S.PK.spd), "dmgM": 1.0 + .05 * S.PK.dmg,
		"mag": 110.0 * (1 + .1 * S.PK.magnet), "flip": 1, "inv": 0.0, "hurt": 0.0, "walk": 0.0, "cast": 0.0, "dashT": 0.0, "dashCd": 0.0, "dx": 1.0, "dy": 0.0, "mmT": .4, "mm": S.mm, "moving": false}
	if not S.mw.has(P.mm):
		P.mm = "bolt"
	zs = []
	gems = []
	decals = []
	corpses = []
	gibs = []
	fxs = []
	bombs_fly = []
	texts = []
	sp.reset()
	sp.AR = {"cd": 1.0 - .02 * S.PK.cd, "size": 1.0 + .03 * S.PK.magic, "num": 0, "dmg": 1.0, "mag": false}
	st = "play"
	story_stop = 0
	if story:
		# Goes on at the area you reached; after the ending it starts over.
		story_stop = int(S.story) if int(S.story) < STOPS().size() else 0
		G.wave = STOPS()[story_stop].wave
		start_stop()
	else:
		G.waveDur = wdur(1)
	cam.position = Vector2(P.x, P.y)
	say("WAVE 1" if not story else "")
	Core.play_music()
	G.D = D

func STOPS() -> Array:
	return Core.STOPS

func wdur(w: int) -> float:
	return minf(60.0, 25.0 + 5.0 * (w - 1))

func say(s: String, t: float = 2.0) -> void:
	msg = s
	msg_t = t

# ------------------------------------------------------------------ story
func start_stop() -> void:
	var S: Dictionary = STOPS()[story_stop]
	G.wave = S.wave
	G.stopT = 0.0
	G.dist = 0.0
	st_prog = 0.0
	G.stopDone = false
	G.bossAlive = false
	G.t = G.t
	if S.ty == "boss":
		G.needBoss = true
	else:
		G.needBoss = false
	st = "story"
	ui.show_story(S.nm.to_upper() + "  -  " + S.tag, S.intro, S.stage, stop_begin)

func stop_begin() -> void:
	var S: Dictionary = STOPS()[story_stop]
	st = "play"
	Core.sfx("level")
	say(S.nm.to_upper(), 2.5)
	if S.ty == "boss":
		spawn_boss(S.get("hp", 1.0))

func story_tick(dt: float) -> void:
	if G.stopDone:
		# Counts only while playing, so a level-up card or pause delays this and never cancels it.
		G.endT += dt
		if G.endT > 1.6:
			stop_outro()
		return
	if story_stop >= STOPS().size():
		return
	var S: Dictionary = STOPS()[story_stop]
	G.stopT += dt
	match S.ty:
		"hold", "horde":
			st_prog = G.stopT / S.t
			if G.stopT >= S.t:
				stop_clear()
		"journey":
			st_prog = G.dist / S.goal
			if G.dist >= S.goal:
				stop_clear()
		"boss":
			var alive := false
			for z in zs:
				if z.type == "boss" and not z.dead:
					alive = true
			if G.get("bossSpawned", false) and not alive:
				stop_clear()

func stop_clear() -> void:
	G.stopDone = true
	G.endT = 0.0
	var S: Dictionary = STOPS()[story_stop]
	for z in zs:
		if not z.dead:
			kill_z(z, true)
	for g in gems:
		g.pull = true
	Core.save.gems += 1
	say("AREA CLEARED  +1 gem", 3.0)
	Core.sfx("level")

func stop_outro() -> void:
	var S: Dictionary = STOPS()[story_stop]
	var note: String = Core.NOTES[(story_stop * 2 + note_n) % Core.NOTES.size()]
	note_n += 1
	st = "story"
	var lines: Array = S.outro.duplicate()
	lines.append("DIARY: " + note)
	ui.show_story(S.nm.to_upper() + " - CLEARED", lines, S.stage, after_outro)

func after_outro() -> void:
	story_stop += 1
	Core.save.story = maxi(int(Core.save.story), story_stop)
	Core.persist()
	if story_stop >= STOPS().size():
		story_ending()
	else:
		open_shop(true)

func story_ending() -> void:
	st = "story"
	ui.show_endings(end_chosen)

func end_chosen(e: Dictionary) -> void:
	Core.save.ST.wins += 1
	Core.save.hardplus = Core.save.hardplus or e.id == "keep"
	st = "story"
	ui.show_story(e.nm, e.txt, e.img, end_finish)

func end_finish() -> void:
	finish(true)

func spawn_boss(hpm: float) -> void:
	G.bossSpawned = true
	var a := R(0, TAU)
	var z := mk_z("boss", P.x + cos(a) * 700, P.y + sin(a) * 700)
	if z:
		z.hp *= hpm * 1.0
		z.max = z.hp
		zs.append(z)

# ------------------------------------------------------------------ zombies
func zcap() -> int:
	return 110

func pick_type() -> String:
	var w: int = G.wave
	var cands := []
	for k in Core.ZT:
		var d: Dictionary = Core.ZT[k]
		if k == "boss" or d.w > w:
			continue
		var wt := 1.0
		if d.w >= 3:
			wt = .45
		if d.w >= 6:
			wt = .3
		if story:
			var ty: String = STOPS()[story_stop].ty
			if ty == "horde" and k in ["bloater", "runner"]:
				wt *= 6
			if ty == "journey" and k in ["runner", "spitter"]:
				wt *= 3
		if k in ["worker", "scientist"]:
			wt = 2.4
		cands.append([k, wt])
	var tot := 0.0
	for c in cands:
		tot += c[1]
	var r := R(0, tot)
	for c in cands:
		r -= c[1]
		if r <= 0:
			return c[0]
	return "worker"

func mk_z(type: String, x: float, y: float) -> Dictionary:
	var d: Dictionary = Core.ZT[type]
	var D: Dictionary = G.D
	var wv: float = G.wave
	var hp: float = 24.0 * d.hp * (1.0 + G.t / 300.0) * D.hp * (1.0 + .12 * (wv - 1))
	if type == "boss":
		hp = 900.0 * D.hp * (1.0 + .5 * (wv - 1)) * (1.0 + G.t / 400.0)
	return {"x": x, "y": y, "vx": 0.0, "vy": 0.0, "type": type, "d": d, "hp": hp, "max": hp, "spd": 64.0 * d.spd * R(.9, 1.1) * minf(1.5, 1.0 + G.t / 500.0) * D.spd,
		"r": float(d.r), "dmg": (6.0 + G.t / 110.0 + wv) * d.dmg * D.dmg * (1.6 if type == "boss" else 1.0) * .8, "atk": 0.0, "flash": 0.0, "slow": 0.0, "burn": 0.0, "frz": 0.0, "stun": 0.0, "psn": 0.0,
		"ph": R(0, 6.28), "lost": {}, "stain": [], "view": "f", "lastD": 0.0, "dead": false, "hitT": 0.0, "flip": 1, "ouch": 0.0, "born": 0.0, "spitT": R(1, 3), "spawnT": 0.0}

func spawn_z(dt: float) -> void:
	var D: Dictionary = G.D
	var rate: float = (.9 + .45 * G.wave + G.t / 140.0) * D.spawn * .55
	if story:
		var ty: String = STOPS()[story_stop].ty
		if ty == "horde":
			rate *= 1.8
		elif ty == "boss":
			rate *= .45
	spawn_acc += rate * dt
	while spawn_acc >= 1.0:
		spawn_acc -= 1.0
		if zs.size() >= zcap():
			continue
		var type := pick_type()
		if not story and G.t >= G.nextBoss and not G.bossAlive:
			type = "boss"
			G.nextBoss = G.t + 150.0
			say("A BOSS APPROACHES", 3.0)
			Core.sfx("alarm")
		for k in 8:
			var a := R(0, TAU)
			var dist: float = view.length() / zoom * .5 + 140.0
			var x := clampf2(P.x + cos(a) * dist, 60, WW - 60)
			var y := clampf2(P.y + sin(a) * dist, 60, WW - 60)
			if Vector2(x - P.x, y - P.y).length() < min(view.x, view.y) / zoom * .5 + 20.0 or blocked(x, y, 24):
				continue
			var z := mk_z(type, x, y)
			if type == "boss":
				G.bossAlive = true
			if type == "bats":
				for q in 3:
					var zb := mk_z("bats", x + R(-30, 30), y + R(-30, 30))
					zs.append(zb)
			zs.append(z)
			break

func blocked(x: float, y: float, r: float) -> bool:
	for o in objs:
		if o.dead:
			continue
		if o.cr.grow(r).has_point(Vector2(x, y)):
			return true
	return false

func push_out(x: float, y: float, r: float) -> Vector2:
	var p := Vector2(x, y)
	for o in objs:
		if o.dead:
			continue
		var c: Rect2 = o.cr
		if p.x < c.position.x - r - 2 or p.x > c.end.x + r + 2 or p.y < c.position.y - r - 2 or p.y > c.end.y + r + 2:
			continue
		var n := Vector2(clampf2(p.x, c.position.x, c.end.x), clampf2(p.y, c.position.y, c.end.y))
		var d := p - n
		var d2 := d.length_squared()
		if d2 < r * r:
			if d2 > .0001:
				var dl := sqrt(d2)
				p += d / dl * (r - dl)
			else:
				var l := p.x - c.position.x
				var rr := c.end.x - p.x
				var t := p.y - c.position.y
				var b := c.end.y - p.y
				var m := minf(minf(l, rr), minf(t, b))
				if m == l:
					p.x = c.position.x - r
				elif m == rr:
					p.x = c.end.x + r
				elif m == t:
					p.y = c.position.y - r
				else:
					p.y = c.end.y + r
	p.x = clampf2(p.x, 40, WW - 40)
	p.y = clampf2(p.y, 40, WW - 40)
	return p

func nearest_z(x: float, y: float, rng_: float, skip: Dictionary = {}) -> Variant:
	var best: Variant = null
	var bd := rng_ * rng_
	for z in zs:
		if z.dead or skip.has(z):
			continue
		var dx: float = z.x - x
		var dy: float = z.y - y
		var d := dx * dx + dy * dy
		if d < bd:
			bd = d
			best = z
	return best

func apply_st(z: Dictionary, s: Variant) -> void:
	if s == null:
		return
	if s.has("fire"):
		z.burn = maxf(z.burn, 2.2 * s.fire)
	if s.has("psn"):
		z.psn = maxf(z.psn, 2.5 * s.psn)
	if s.has("slow"):
		z.slow = maxf(z.slow, s.slow)
	if s.has("frz"):
		z.frz = maxf(z.frz, s.frz)
	if s.has("stun"):
		z.stun = maxf(z.stun, s.stun)

func hit_z(z: Dictionary, dmg: float, st_: Variant = null, kx: float = 0.0, ky: float = 0.0, quiet: bool = false) -> void:
	if z.dead:
		return
	apply_st(z, st_)
	if z.frz > 0:
		dmg *= 1.3
	if z.cuP != null if z.has("cuP") else false:
		pass
	z.hp -= dmg
	if not quiet:
		z.flash = .1
	z.vx += kx
	z.vy += ky
	z.ouch = .15
	z.lastD = dmg
	if not quiet and dmg >= 1:
		var mc: Color = [Color(.6, .9, 1), Color(.82, .6, 1), Color(1, .86, .55)][rng.randi() % 3]
		spark(z.x, z.y - 40, 4, mc, 230)
		if rng.randf() < .5:
			Core.sfx("hit", .35)
		if Core.save.set.gore:
			if rng.randf() < .6:
				blood(z.x, z.y - 40, 3)
			gore_hit(z, dmg)
	if dmg >= 1 and not quiet:
		texts.append({"x": z.x + R(-8, 8), "y": z.y - z.d.h * 1.05, "s": str(int(dmg)), "c": Color(1, .82, .3) if dmg > 40 else Color.WHITE, "t": 0.0, "big": dmg > 40})
	if z.hp <= 0:
		kill_z(z)

func kill_z(z: Dictionary, pop: bool = false) -> void:
	if z.dead:
		return
	z.dead = true
	G.kills += 1
	Core.sfx("kill" if rng.randf() < .5 else "gib", .7)
	spark(z.x, z.y - 30, 7, Color.WHITE, 300)
	if not pop:
		corpses.append({"type": z.type, "x": z.x, "y": z.y, "flip": z.flip, "t": 0.0, "rot": (1 if rng.randf() < .5 else -1) * R(1.3, 1.7), "view": z.view, "dir": 1 if rng.randf() < .5 else -1, "lost": z.lost, "stain": z.stain})
		if Core.save.set.gore and (z.lastD > z.max * .45 or rng.randf() < .22):
			dismember(z, true)
		elif Core.save.set.gore and not rig.TH.has(z.type):
			meat_gibs(z.x, z.y, 3)
		if corpses.size() > 40:
			corpses.pop_front()
		if Core.save.set.gore:
			var dn: String = ["blood_pool_01", "blood_pool_02", "blood_pool_03", "blood_pool_04", "d_pool"][rng.randi() % 5]
			add_decal(dn, z.x, z.y + 10, R(70, 120) * (1.8 if z.type == "boss" else 1.0), .9)
			blood(z.x, z.y - 30, 9)
		else:
			add_decal("d_goo1", z.x, z.y + 10, R(70, 110), .9)
	var n := 3 if z.type in ["suit", "riot", "brute", "vlord", "werewolf"] else 1
	if z.type == "boss":
		n = 12
	for i in n:
		gems.append({"x": z.x + R(-14, 14), "y": z.y + R(-10, 10), "v": 2 if n > 1 and z.type != "boss" else 1, "k": "xp", "t": R(0, 6), "pull": false})
	var r := rng.randf()
	if r < .22 or z.type == "boss":
		gems.append({"x": z.x, "y": z.y, "v": 1 + int(G.t / 120.0) + (10 if z.type == "boss" else 0), "k": "gold", "t": 0.0, "pull": false})
	elif r < .25:
		gems.append({"x": z.x, "y": z.y, "v": 25, "k": "med", "t": 0.0, "pull": false})
	elif r < .275:
		gems.append({"x": z.x, "y": z.y, "v": 1, "k": "bomb", "t": 0.0, "pull": false})
	if z.type == "bloater":
		boom(z.x, z.y, 120, 30.0, true, false)
		puddle(z.x, z.y)
	if z.type == "boss":
		G.bossAlive = false
		G.bar += 1
		say("BOSS DOWN!", 2.5)
		shake(.9)
		boom(z.x, z.y, 220, 60.0, true, false)
		if not story:
			gems.append({"x": z.x, "y": z.y, "v": 1, "k": "chest", "t": 0.0, "pull": false})
	if z.has("cuP") and z.cuP != null:
		sp.curse_death(z)
	if z.get("pg", 0.0) > 0 and sp.clouds.size() < 14:
		sp.clouds.append({"x": z.x, "y": z.y, "r": 95.0, "t": 0.0, "d": 3.2, "dps": 14.0, "pl": true, "col": "#9bff5a", "tk": 0.0})

func gore_hit(z: Dictionary, dmg: float) -> void:
	if z.type == "boss" and rng.randf() < .5:
		return
	var parts := ["torso", "torso", "head", "hips"]
	z.stain.append({"p": parts[rng.randi() % 4], "ox": R(-.25, .25), "oy": R(-.25, .25), "s": R(.3, .55), "k": ["d_splat1", "d_splat2", "g_spray"][rng.randi() % 3]})
	if z.stain.size() > 7:
		z.stain.pop_front()
	if rig.TH.has(z.type) and dmg > z.max * .3 and z.hp > 0 and z.type != "boss" and rng.randf() < .5:
		dismember(z, false)

func meat_gibs(x: float, y: float, n: int) -> void:
	for i in n:
		var a := R(0, TAU)
		var v := R(70, 220)
		var nm: String = ["g_meat1", "g_meat2", "g_bone", "g_eye", "g_hand"][rng.randi() % 5]
		gibs.append({"img": nm, "w": 20.0 + R(0, 10), "hh": 20.0 + R(0, 10), "x": x, "y": y, "h": R(20, 60), "vx": cos(a) * v, "vy": sin(a) * v * .6, "vh": R(160, 340), "r": R(0, TAU), "vr": R(-10, 10), "t": 0.0, "landed": false})
	while gibs.size() > 70:
		gibs.pop_front()

func dismember(z: Dictionary, kill: bool) -> void:
	if not rig.TH.has(z.type):
		return
	var opts := []
	for l in ["armR", "armL", "legR", "legL"]:
		if not z.lost.has(l):
			opts.append(l)
	if opts.is_empty():
		return
	var pick := [opts[rng.randi() % opts.size()]]
	if kill and opts.size() > 1 and rng.randf() < .5:
		pick.append(opts[rng.randi() % opts.size()])
	var sc: float = rig.scale_of(z.type)
	for l in pick:
		if z.lost.has(l):
			continue
		z.lost[l] = 1
		if l.begins_with("leg") and not kill:
			z.spd *= .7
		var pcs := ["armU", "armF"] if l.begins_with("arm") else ["legU", "legL"]
		for p in pcs:
			var tx: Texture2D = rig.img(z.type, "f", p)
			if tx == null:
				continue
			var a := R(0, TAU)
			var v := R(80, 240)
			gibs.append({"tex": tx, "w": tx.get_size().x * sc, "hh": tx.get_size().y * sc, "x": z.x, "y": z.y, "h": R(30, 70), "vx": cos(a) * v, "vy": sin(a) * v * .6, "vh": R(180, 380), "r": R(0, TAU), "vr": R(-9, 9), "t": 0.0, "landed": false})
		for i in 6:
			fxs.append({"k": "deb", "x": z.x, "y": z.y, "h": R(30, 70), "vx": R(-120, 120), "vy": R(-80, 80), "vh": R(100, 260), "t": 0.0, "d": R(.4, .8), "sz": R(2, 5), "col": Color("a3121c")})
		Core.sfx("gib", .6)
	if kill:
		meat_gibs(z.x, z.y, 3)
	while gibs.size() > 70:
		gibs.pop_front()

func update_gibs(dt: float) -> void:
	for i in range(gibs.size() - 1, -1, -1):
		var q: Dictionary = gibs[i]
		q.t += dt
		if q.t > 13:
			gibs.remove_at(i)
			continue
		if q.landed:
			continue
		q.vh -= 900.0 * dt
		q.h += q.vh * dt
		q.x += q.vx * dt
		q.y += q.vy * dt
		q.r += q.vr * dt
		if q.h <= 0:
			q.h = 0.0
			if q.vh < -140:
				q.vh = -q.vh * .3
				q.vx *= .5
				q.vy *= .5
				q.vr *= .4
			else:
				q.landed = true
			if Core.save.set.gore:
				add_decal(["d_splat1", "d_splat2"][rng.randi() % 2], q.x, q.y, R(30, 55), .85)

func puddle(x: float, y: float) -> void:
	sp.gz.append({"x": x, "y": y, "r": 60.0, "t": 0.0, "d": 3.0, "dps": 8.0, "st": {"slow": .5}, "col": "#9bff5a", "tk": 0.0, "bad": true})

func hurt_player(d: float) -> void:
	if P.inv > 0 or st != "play":
		return
	d *= 1.0 - .05 * Core.save.PK.res
	P.hp -= d
	P.hurt = .4
	P.inv = .12
	hurt_flash = 1.0
	Core.sfx("hurt", .8)
	shake(.35)
	texts.append({"x": P.x, "y": P.y - 110, "s": "-" + str(int(d)), "c": Color(1, .35, .4), "t": 0.0, "big": true})
	if P.hp <= 0:
		P.hp = 0.0
		st = "dying"
		G.dieT = 0.0

func heal_p(a: float) -> void:
	P.hp = minf(P.max, P.hp + a)

# ------------------------------------------------------------------ fx helpers
func shake(a: float) -> void:
	shake_v = minf(1.3, maxf(shake_v, a))

func spark(x: float, y: float, n: int, col: Color, spd: float = 260.0) -> void:
	if fxs.size() > 320:
		return
	for i in n:
		var a := R(0, TAU)
		var v := R(.4, 1.0) * spd
		fxs.append({"k": "spk", "x": x, "y": y, "vx": cos(a) * v, "vy": sin(a) * v, "t": 0.0, "d": R(.18, .4), "col": col})

func blood(x: float, y: float, n: int) -> void:
	if fxs.size() > 320:
		return
	for i in n:
		var a := R(0, TAU)
		var v := R(60, 260)
		fxs.append({"k": "deb", "x": x, "y": y, "h": R(10, 50), "vx": cos(a) * v, "vy": sin(a) * v * .6, "vh": R(100, 300), "t": 0.0, "d": R(.5, .9), "sz": R(2.5, 6), "col": Color(.64, .07, .11)})

func debris(x: float, y: float, n: int, big: bool) -> void:
	for i in n:
		var a := R(0, TAU)
		var v := R(80, 420 if big else 240)
		var cols := [Color("4a3a30"), Color("352a24"), Color("6a5a4c"), Color("241c18")]
		fxs.append({"k": "deb", "x": x, "y": y, "h": R(10, 40), "vx": cos(a) * v, "vy": sin(a) * v * .6, "vh": R(120, 360), "t": 0.0, "d": R(.6, 1.1), "sz": R(4, 15 if big else 9), "col": cols[rng.randi() % 4]})

func glow(x: float, y: float, s: float, d: float, col: Color) -> void:
	fxs.append({"k": "glow", "x": x, "y": y, "s": s, "t": 0.0, "d": d, "col": col})

func ring(x: float, y: float, r0: float, r1: float, d: float, col: Color, w: float = 5.0) -> void:
	fxs.append({"k": "ring", "x": x, "y": y, "r0": r0, "r1": r1, "t": 0.0, "d": d, "col": col, "w": w})

func bolt_fx(x1: float, y1: float, x2: float, y2: float, d: float, col: Color = Color(1, .95, .5)) -> void:
	fxs.append({"k": "bolt", "x": x1, "y": y1, "x2": x2, "y2": y2, "t": 0.0, "d": d, "col": col, "seed": rng.randi()})

func smoke(x: float, y: float, s0: float, s1: float, d: float, a: float, dark: bool = false, img: String = "smoke_puff_a") -> void:
	if fxs.size() > 320:
		return
	fxs.append({"k": "smoke", "x": x, "y": y, "vx": R(-12, 12), "vy": R(-38, -18), "s0": s0, "s1": s1, "t": 0.0, "d": d, "a": a, "dark": dark, "img": img, "rot": R(0, TAU)})

func sprk(x: float, y: float, d: float, img: String, s: float, rot: float = 0.0, add: bool = true, frames: int = 1, grid_w: int = 1) -> void:
	fxs.append({"k": "sprk", "x": x, "y": y, "t": 0.0, "d": d, "img": img, "s": s, "rot": rot, "add": add, "fr": frames, "gw": grid_w})

func add_decal(img: String, x: float, y: float, s: float, a: float) -> void:
	decals.append({"img": img, "x": x, "y": y, "s": s, "a": a, "rot": R(0, TAU)})
	if decals.size() > 150:
		decals.pop_front()

# ------------------------------------------------------------------ damage / destruction
func obj_hit(o: Dictionary, amt: float, x: float = -1.0, y: float = -1.0) -> void:
	if o.dead or amt <= 0:
		return
	o.hp -= amt
	o.flash = .12
	Core.sfx("ping", .25)
	if x >= 0:
		spark(x, y, 4, Color(1, .75, .35), 200)
	if o.hp <= 0:
		obj_destroy(o)
		return
	var f: float = o.hp / o.max
	if f <= .6 and o.stage < 1:
		o.stage = 1
		smoke(o.x, o.y - o.bh * .2, 30, 90, 1.5, .4, true)
		debris(o.x, o.y, 6, false)
	if f <= .25 and o.stage < 2:
		o.stage = 2
		smoke(o.x, o.y - o.bh * .2, 40, 120, 2.0, .5, true)
		Core.sfx("boom", .35)
		shake(.4)
		debris(o.x, o.y, 10, true)

func obj_destroy(o: Dictionary) -> void:
	o.dead = true
	dead_ids[o.id] = true
	if o.b:
		G.razed += 1
		Core.save.ST.razed += 1
		G.xp += 2
		say(o.kind.to_upper() + " DESTROYED", 1.5)
	var r: float = o.bw * .75 if o.b else (170.0 if o.boom else o.bw * 1.3)
	boom(o.x, o.y + (o.bh * .1 if o.b else 0.0), clampf2(r, 110, 260), 55.0 if o.b else 28.0, true, false, o)
	if o.boom:
		boom(o.x, o.y, 230.0 if o.kind == "bus" else 170.0, 120.0 if o.kind == "bus" else 85.0, true, false, o)
	debris(o.x, o.y, 40 if o.b else 20, o.b)
	add_decal("scorch_mark_01", o.x, o.y + o.bh * .08, o.bw * 1.5, .95)
	if o.b:
		add_decal("cracks_01", o.x + R(-60, 60), o.y + o.bh * .2, o.bw * 1.1, .8)
	for i in (7 if o.b else 3):
		smoke(o.x + R(-o.bw * .3, o.bw * .3), o.y + R(-o.bh * .2, o.bh * .2), 50, R(150, 230), R(2.2, 3.4), .5, true, "smoke_puff_" + "abc"[i % 3])

func boom(x: float, y: float, r: float, dmg: float, big: bool, hurt_p: bool = false, src: Variant = null) -> void:
	var small := r < 110 and not big
	sprk(x, y, .8 if not small else .5, "explosion_sheet", r * 2.6, 0.0, true, 16, 4)
	ring(x, y, r * .2, r * 1.25, .45, Color(1, .75, .45, .8))
	glow(x, y, r * 4.0, .35, Color(1, .67, .27))
	spark(x, y, 6 if small else 16, Color(1, .67, .25), 420)
	if not small:
		debris(x, y, 6, true)
		smoke(x, y, 40, 130, 1.6, .5, true)
		if r >= 90:
			add_decal("scorch_mark_0%d" % (1 + rng.randi() % 2), x, y, r * 2.0, .85)
	var dp := Vector2(P.x - x, P.y - y).length()
	if not small:
		shake(clampf2(1.1 - dp / 900.0, .1, 1.0))
		hit_stop = maxf(hit_stop, .03)
		Core.sfx("boom", clampf2(1.2 - dp / 1000.0, .25, 1.0))
	var kb := 120.0 if small else 380.0
	for z in zs:
		if z.dead:
			continue
		var d := Vector2(z.x - x, z.y - y).length()
		if d < r + z.r:
			var f: float = 1.0 - d / (r + z.r) * .55
			hit_z(z, dmg * f * P.dmgM, null, (z.x - x) / maxf(d, 1.0) * kb, (z.y - y) / maxf(d, 1.0) * kb)
	for o in objs:
		if o.dead or o == src:
			continue
		var c: Rect2 = o.cr
		var n := Vector2(clampf2(x, c.position.x, c.end.x), clampf2(y, c.position.y, c.end.y))
		var d2 := n.distance_to(Vector2(x, y))
		if d2 < r:
			obj_hit(o, dmg * (1.0 - d2 / r * .5) * (1.0 if small else 1.2))
	if hurt_p and not small and dp < r * .55 and P.inv <= 0:
		hurt_player(roundf(dmg * .28))

func boom_at(x: float, y: float, r: float, dmg: float, st_: Variant = null) -> void:
	boom(x, y, r, dmg, r >= 150, false)
	if st_ != null:
		for z in zs:
			if not z.dead and Vector2(z.x - x, z.y - y).length() < r:
				apply_st(z, st_)

# ------------------------------------------------------------------ main magic
func mm_mult(k: String) -> float:
	return 1.35 * P.dmgM * sp.AR.dmg * (1.0 + .15 * (Core.save.MWL.get(k, 1) - 1))

func mm_level(k: String) -> int:
	return int(Core.save.MWL.get(k, 1))

func pick_target() -> Variant:
	var z: Variant = nearest_z(P.x, P.y, 520.0)
	if z != null and absf(z.x - P.x) < view.x / zoom * .5 + 60 and absf(z.y - P.y) < view.y / zoom * .5 + 60:
		return Vector2(z.x, z.y - 26)
	var bd := 330.0 * 330.0
	var best: Variant = null
	for o in objs:
		if o.dead:
			continue
		var c: Rect2 = o.cr
		var t := c.get_center()
		var d := (t - Vector2(P.x, P.y)).length_squared()
		if o.boom and d < pow(230.0, 2):
			continue
		if d < bd:
			bd = d
			best = t
	return best

func crowd_spot() -> Variant:
	var best: Variant = null
	var bn := 0
	for z in zs:
		if z.dead or Vector2(z.x - P.x, z.y - P.y).length() > 520:
			continue
		var n := 0
		for o in zs:
			if not o.dead and absf(o.x - z.x) < 120 and absf(o.y - z.y) < 120:
				n += 1
		if n > bn:
			bn = n
			best = Vector2(z.x, z.y)
	return best

func cast_main(dt: float) -> void:
	P.mmT -= dt
	if P.mmT > 0:
		return
	var k: String = P.mm
	var M: Dictionary = Core.MM[k]
	var tg: Variant = pick_target()
	if k == "explosion" or k == "implosion":
		tg = crowd_spot()
		if tg == null:
			P.mmT = .2
			return
	if tg == null:
		P.mmT = .15
		return
	P.mmT = M.cd * (1.0 - .02 * Core.save.PK.cd) * sp.AR.cd
	var L := mm_level(k)
	var dm: float = M.dmg * mm_mult(k)
	var o := Vector2(P.x, P.y - 70)
	var a := atan2(tg.y - o.y, tg.x - o.x)
	P.flip = -1 if cos(a) < 0 else 1
	P.cast = .28
	var col := Core.hexc(M.col)
	match k:
		"bolt":
			var n := 1 + (1 if L >= 3 else 0) + (1 if L >= 5 else 0)
			for i in n:
				var aa := a + (float(i) - (n - 1) / 2.0) * .22
				sp.pr.append({"x": o.x, "y": o.y, "vx": cos(aa) * 700, "vy": sin(aa) * 700, "sp": 700.0, "t": 0.0, "life": .9, "dmg": dm, "pierce": 0, "hit": {}, "boom": 0.0, "home": 3.0, "st": null, "col": M.col, "size": .8, "mm": 1.0, "ls": 1.0, "k": "bolt", "rev": false, "ret": false, "orb": null, "trail": null, "tt": 0.0, "ot": .1, "main": true})
			Core.sfx("shot", .4)
		"voltage":
			var dirv := Vector2(cos(a), sin(a))
			var len := 620.0
			for z in zs:
				if z.dead:
					continue
				var rel := Vector2(z.x - o.x, z.y - 26 - o.y)
				var tt := rel.dot(dirv)
				if tt < 0 or tt > len:
					continue
				if absf(rel.cross(dirv)) < z.r + 14:
					hit_z(z, dm * (1.0 + .2 * (L - 1)), null, dirv.x * 40, dirv.y * 40)
			for ob in objs:
				if not ob.dead and ob.cr.intersects(Rect2(o.x + dirv.x * 200 - 40, o.y + dirv.y * 200 - 40, 80, 80)):
					obj_hit(ob, dm)
			fxs.append({"k": "beam", "x": o.x, "y": o.y, "a": a, "len": len, "t": 0.0, "d": .18, "col": col})
			glow(o.x, o.y, 90, .12, col)
			shake(.06)
			Core.sfx("plasma", .5)
		"lightning":
			var seen := {}
			var z0: Variant = nearest_z(P.x, P.y, 560.0)
			var px := o.x
			var py := o.y
			for c in (3 + L):
				if z0 == null:
					break
				seen[z0] = true
				bolt_fx(px, py, z0.x, z0.y - 30, .25, col)
				hit_z(z0, dm * (1.0 + .2 * (L - 1)), null)
				spark(z0.x, z0.y - 30, 5, col, 220)
				px = z0.x
				py = z0.y - 30
				z0 = nearest_z(px, py, 260.0, seen)
			Core.sfx("zap", .7)
		"fireball":
			var n2 := 1 + (1 if L >= 4 else 0)
			for i in n2:
				var aa2 := a + (float(i) - (n2 - 1) / 2.0) * .3
				sp.pr.append({"x": o.x, "y": o.y, "vx": cos(aa2) * 420, "vy": sin(aa2) * 420, "sp": 420.0, "t": 0.0, "life": 1.3, "dmg": dm * .8, "pierce": 0, "hit": {}, "boom": 110.0 + 8 * L, "home": 0.0, "st": {"fire": 1}, "col": M.col, "size": 1.5, "mm": 1.0, "ls": 1.0, "k": "fireball", "rev": false, "ret": false, "orb": null, "trail": null, "tt": 0.0, "ot": .1, "main": true})
			Core.sfx("spit", .6)
		"implosion":
			sp.gw.append({"x": tg.x, "y": tg.y, "r": 230.0 + 15 * L, "t": 0.0, "dur": 1.6, "pull": 260.0, "dps": dm, "st": null, "end": null, "curse": null, "mm": 1.0, "L": 1, "col": M.col, "tk": 0.0})
			G.implo = 3.0
			Core.sfx("alarm", .5)
		"explosion":
			var bonus := 1.5 if G.implo > 0 else 1.0
			boom(tg.x, tg.y, 150.0 + 10 * L, dm * (1.0 + .2 * (L - 1)) * bonus, true, false)
			Core.sfx("boom", .8)
	glow(o.x, o.y, 70, .15, col)

# ------------------------------------------------------------------ pickups
func spawn_chest() -> void:
	var a := R(0, TAU)
	gems.append({"x": clampf2(P.x + cos(a) * 520, 80, WW - 80), "y": clampf2(P.y + sin(a) * 520, 80, WW - 80), "v": 1, "k": "chest", "t": 0.0, "pull": false})
	say("A TREASURE CHEST appeared!", 2.0)

func update_gems(dt: float) -> void:
	var mag: float = P.mag * (1.4 if sp.AR.mag else 1.0)
	for i in range(gems.size() - 1, -1, -1):
		var g: Dictionary = gems[i]
		g.t += dt
		var dx: float = P.x - g.x
		var dy: float = P.y - g.y
		var d := sqrt(dx * dx + dy * dy)
		var chest: bool = g.k == "chest"
		if (d < mag and not chest) or g.pull:
			var v := minf(d, (430.0 if not g.pull else 900.0) * dt * (1.0 + 400.0 / (d + 80.0)))
			if d > 1:
				g.x += dx / d * v
				g.y += dy / d * v
		if d < 30 or (chest and d < 70):
			match g.k:
				"xp":
					G.xp += g.v * (1.0 + .03 * Core.save.PK.xp) * 1.28
					while G.xp >= G.xpNext:
						G.xp -= G.xpNext
						G.level += 1
						G.maxLevel = maxi(G.maxLevel, G.level)
						G.xpNext = int(5 + 4.2 * pow(G.level, 1.2))
						pending_levels += 1
				"gold":
					G.gold += g.v
					Core.sfx("gold", .5)
				"med":
					heal_p(g.v)
					Core.sfx("level", .4)
				"bomb":
					G.bombs += 1
					Core.sfx("beep", .6)
				"chest":
					open_chest()
			gems.remove_at(i)

func open_chest() -> void:
	Core.sfx("level")
	var pool := Core.ARTS.duplicate()
	pool.shuffle()
	var cards := []
	for a in pool.slice(0, 3):
		cards.append({"t": "art", "id": a.id, "nm": a.nm, "ds": a.ds, "ic": a.ic, "c": a.c, "tag": "ARTIFACT"})
	st = "level"
	ui.show_cards("TREASURE CHEST", "Pick one artifact", cards, func(c): apply_card(c); st = "play")

func apply_art(id: String) -> void:
	match id:
		"cd": sp.AR.cd *= .9
		"num": sp.AR.num += 1
		"size": sp.AR.size *= 1.12
		"dmg": P.dmgM *= 1.2
		"hp":
			P.max += 40
			heal_p(40)
		"spd": P.spd *= 1.1
		"mag": sp.AR.mag = true
		"heal": heal_p(P.max * .6)

# ------------------------------------------------------------------ level up cards
func make_cards(n: int = 3) -> Array:
	var cards := []
	var owned := []
	for k in sp.ab:
		if sp.ab[k] > 0:
			owned.append(k)
	var A: Dictionary = Core.abil
	# fusions first
	for k in A:
		var a: Dictionary = A[k]
		if a.fus != null and sp.ab.get(k, 0) == 0 and sp.ab.get(a.fus[0], 0) >= 3 and sp.ab.get(a.fus[1], 0) >= 3 and Core.save.AB.has(k) or (a.fus != null and sp.ab.get(k, 0) == 0 and sp.ab.get(a.fus[0], 0) >= 3 and sp.ab.get(a.fus[1], 0) >= 3):
			cards.append({"t": "fuse", "k": k, "nm": "FUSION: " + a.nm, "ds": a.forms.base.d, "ic": a.ic, "c": a.c, "tag": "FUSE " + A[a.fus[0]].nm + " + " + A[a.fus[1]].nm})
	var pool := []
	for k in A:
		var a2: Dictionary = A[k]
		if a2.fus != null:
			if sp.ab.get(k, 0) > 0:
				var lv: int = sp.ab[k]
				if lv < 7:
					if lv == 3 and not sp.evo.has(k):
						pool.append({"t": "evo", "k": k, "q": "F", "nm": "EVOLVE: " + a2.forms.F.nm, "ds": a2.forms.F.d, "ic": a2.ic, "c": a2.c, "tag": "EVOLVE"})
					elif lv != 3 or sp.evo.has(k):
						pool.append({"t": "up", "k": k, "nm": sp.form_name(k) + " Lv" + str(lv + 1), "ds": "Stronger and faster.", "ic": a2.ic, "c": a2.c, "tag": "LEVEL UP"})
			continue
		if sp.ab.get(k, 0) > 0:
			var lv2: int = sp.ab[k]
			if lv2 == 3 and not sp.evo.has(k):
				for q in ["A", "B", "C"]:
					pool.append({"t": "evo", "k": k, "q": q, "nm": "EVOLVE: " + a2.forms[q].nm, "ds": a2.forms[q].d, "ic": a2.ic, "c": a2.c, "tag": "EVOLVE"})
			elif lv2 < 7:
				pool.append({"t": "up", "k": k, "nm": sp.form_name(k) + " Lv" + str(lv2 + 1), "ds": "Stronger and faster.", "ic": a2.ic, "c": a2.c, "tag": "LEVEL UP"})
		elif owned.size() < 6 and Core.save.AB.has(k):
			pool.append({"t": "new", "k": k, "nm": a2.nm, "ds": a2.forms.base.d, "ic": a2.ic, "c": a2.c, "tag": "NEW SPELL"})
	pool.shuffle()
	for c in pool:
		if cards.size() >= n:
			break
		if c.t == "evo":
			var dup := false
			for e in cards:
				if e.t == "evo" and e.k == c.k and false:
					dup = true
			if dup:
				continue
		cards.append(c)
	var fill := [
		{"t": "gen", "id": "heal", "nm": "Mana Spring", "ds": "Heal 40% of your HP.", "ic": "i_medkit", "c": "#7dff9b", "tag": "BOOST"},
		{"t": "gen", "id": "dmg", "nm": "Sharper Magic", "ds": "+8% spell damage.", "ic": "i_perk_damage", "c": "#ff6a6a", "tag": "BOOST"},
		{"t": "gen", "id": "spd", "nm": "Quick Feet", "ds": "+6% move speed.", "ic": "i_perk_speed", "c": "#59b8ff", "tag": "BOOST"},
		{"t": "gen", "id": "gold", "nm": "Pocket Change", "ds": "+25 gold.", "ic": "i_gold_coin", "c": "#ffd24a", "tag": "BOOST"},
		{"t": "gen", "id": "bomb", "nm": "Pipe Bombs", "ds": "+3 bombs.", "ic": "i_pipe_bomb", "c": "#ff8a3d", "tag": "BOOST"},
	]
	fill.shuffle()
	while cards.size() < n and fill.size() > 0:
		cards.append(fill.pop_back())
	cards.shuffle()
	if cards.size() > n:
		# keep fusion + evolutions visible, trim the rest
		var keep := []
		for c in cards:
			if c.t == "fuse":
				keep.append(c)
		for c in cards:
			if keep.size() >= n:
				break
			if not keep.has(c):
				keep.append(c)
		cards = keep
	return cards

func apply_card(c: Dictionary) -> void:
	match c.t:
		"new":
			sp.ab[c.k] = 1
		"up":
			sp.ab[c.k] += 1
		"evo":
			sp.evo[c.k] = c.q
			sp.ab[c.k] += 1 if c.q != "F" else 0
			if c.q != "F":
				sp.ab[c.k] = 3 + 1
			G.evolves += 1
			Core.save.ST.evolves += 1
			say("EVOLVED: " + Core.abil[c.k].forms[c.q].nm, 2.5)
			sprk(P.x, P.y - 40, .7, "level_up_burst", 360.0)
		"fuse":
			var a: Dictionary = Core.abil[c.k]
			sp.ab[a.fus[0]] = 0
			sp.ab[a.fus[1]] = 0
			sp.evo.erase(a.fus[0])
			sp.evo.erase(a.fus[1])
			sp.ab[c.k] = 1
			say("FUSION: " + a.nm, 2.5)
			sprk(P.x, P.y - 40, .8, "level_up_burst", 420.0)
		"art":
			apply_art(c.id)
		"gen":
			match c.id:
				"heal": heal_p(P.max * .4)
				"dmg": P.dmgM *= 1.08
				"spd": P.spd *= 1.06
				"gold": G.gold += 25
				"bomb": G.bombs += 3
	Core.sfx("level")

func do_level() -> void:
	pending_levels -= 1
	st = "level"
	var cards := make_cards(3)
	ui.show_cards("LEVEL " + str(G.level), "Pick one", cards, func(c):
		apply_card(c)
		st = "play")

# ------------------------------------------------------------------ waves + shop
func end_wave() -> void:
	G.waveEnding = true
	G.endT = 0.0
	var bonus: int = 10 + 4 * G.wave
	G.gold += bonus
	texts.append({"x": P.x, "y": P.y - 110, "s": "+%d gold" % bonus, "c": Color(1, .82, .3), "t": 0.0, "big": true})
	say("WAVE %d CLEARED!" % G.wave, 2.5)
	Core.sfx("level")
	ring(P.x, P.y, 20, 520, .7, Color(1, .9, .55, .9))

func shop_offers() -> Array:
	var offers := []
	var spells := make_cards(8).filter(func(c): return c.t in ["new", "up", "evo", "fuse"])
	spells.shuffle()
	for c in spells.slice(0, 2):
		c.price = int(12 + sp.ab.get(c.get("k", ""), 0) * 8 + G.wave * 3)
		offers.append(c)
	var arts := Core.ARTS.duplicate()
	arts.shuffle()
	while offers.size() < 4 and arts.size() > 0:
		var a: Dictionary = arts.pop_back()
		offers.append({"t": "art", "id": a.id, "nm": a.nm, "ds": a.ds, "ic": a.ic, "c": a.c, "price": int((14 + G.wave * 4) * R(.9, 1.15)), "tag": "ARTIFACT"})
	return offers

func open_shop(from_story: bool = false) -> void:
	st = "shop"
	P.hp = minf(P.max, P.hp + P.max * .25)
	for z in zs:
		if not z.dead:
			kill_z(z, true)
	zs = []
	ui.show_shop(self, from_story)

func next_wave() -> void:
	if story:
		start_stop()
	else:
		G.wave += 1
		G.waveT = 0.0
		G.waveDur = wdur(G.wave)
		G.waveEnding = false
		st = "play"
		say("WAVE %d" % G.wave, 2.0)
		Core.sfx("alarm", .6)
		shake(.25)
	spawn_acc = 0.0
	st = "play" if not story else st

# ------------------------------------------------------------------ finish
func finish(win: bool = false) -> void:
	var S: Dictionary = Core.save
	var D: Dictionary = G.D
	var t: float = G.t
	var gold := int(float(G.gold + G.spent) * D.gold * (1.0 + .08 * S.PK.luck))
	if win:
		gold += 300
	var gems_got: int = int(t / 120.0) + G.bar * 2 + (3 if win else 0)
	S.gold += gold
	S.gems += gems_got
	S.ST.runs += 1
	S.ST.kills += G.kills
	S.ST.time += t
	S.ST.gold += gold
	S.ST.maxLevel = maxi(S.ST.maxLevel, G.maxLevel)
	S.best = maxf(S.best, t)
	var ach := Core.check_ach()
	Core.persist()
	st = "over"
	run_ended.emit({"time": t, "kills": G.kills, "gold": gold, "gems": gems_got, "level": G.maxLevel, "razed": G.razed, "ach": ach, "win": win, "story": story})

func quit_run() -> void:
	# leaving a run keeps what you earned (like dying)
	if st != "over":
		var S: Dictionary = Core.save
		S.gold += int(float(G.gold + G.spent) * G.D.gold * (1.0 + .08 * S.PK.luck))
		S.ST.kills += G.kills
		S.best = maxf(S.best, G.t)
		Core.check_ach()
		Core.persist()
	to_menu.emit()

# ------------------------------------------------------------------ input
func _unhandled_input(e: InputEvent) -> void:
	if st == "level" or st == "shop" or st == "over" or st == "story":
		return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE, KEY_P:
				toggle_pause()
			KEY_SHIFT:
				do_dash()
			KEY_SPACE:
				throw_bomb()
			KEY_Q, KEY_E:
				swap_main(1)
	elif e is InputEventScreenTouch:
		_touch(e)
	elif e is InputEventScreenDrag:
		_drag(e)

func toggle_pause() -> void:
	if st == "play":
		st = "pause"
		ui.show_pause(self)
	elif st == "pause":
		st = "play"
		ui.hide_pause()

func btn_pos() -> Dictionary:
	return {"dash": Vector2(view.x - 120, view.y - 140), "bomb": Vector2(view.x - 270, view.y - 90), "swap": Vector2(view.x - 120, view.y - 310), "pause": Vector2(view.x - 56, 126)}

func _touch(e: InputEventScreenTouch) -> void:
	if e.pressed:
		var b := btn_pos()
		var p: Vector2 = e.position
		if p.distance_to(b.dash) < 90:
			do_dash()
		elif p.distance_to(b.bomb) < 72:
			throw_bomb()
		elif p.distance_to(b.swap) < 72:
			swap_main(1)
		elif p.distance_to(b.pause) < 52:
			toggle_pause()
		elif stick.id < 0 and p.x < view.x * .62:
			stick.id = e.index
			stick.o = p
			stick.p = p
	elif e.index == stick.id:
		stick.id = -1

func _drag(e: InputEventScreenDrag) -> void:
	if e.index == stick.id:
		stick.p = e.position
		var d: Vector2 = stick.p - stick.o
		if d.length() > 60:
			stick.o = stick.p - d.normalized() * 60

func move_vec() -> Vector2:
	var v := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down"))
	if Input.is_key_pressed(KEY_A):
		v.x -= 1
	if Input.is_key_pressed(KEY_D):
		v.x += 1
	if Input.is_key_pressed(KEY_W):
		v.y -= 1
	if Input.is_key_pressed(KEY_S):
		v.y += 1
	if stick.id >= 0:
		var d: Vector2 = stick.p - stick.o
		if d.length() > 6:
			v += d / 60.0
	var js := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if js.length() > .2:
		v += js
	if Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_LEFT):
		v.x -= 1
	if Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_RIGHT):
		v.x += 1
	if Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_UP):
		v.y -= 1
	if Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_DOWN):
		v.y += 1
	return v.limit_length(1.0)

var joy_prev := {}
func poll_pad() -> void:
	for b in [JOY_BUTTON_B, JOY_BUTTON_Y, JOY_BUTTON_A, JOY_BUTTON_START]:
		var now := Input.is_joy_button_pressed(0, b)
		if now and not joy_prev.get(b, false):
			match b:
				JOY_BUTTON_B: do_dash()
				JOY_BUTTON_Y: swap_main(1)
				JOY_BUTTON_A: throw_bomb()
				JOY_BUTTON_START: toggle_pause()
		joy_prev[b] = now

func do_dash() -> void:
	if st != "play" or P.dashCd > 0:
		return
	var v := move_vec()
	if v.length() < .1:
		v = Vector2(P.flip, 0)
	v = v.normalized()
	P.dx = v.x
	P.dy = v.y
	P.dashT = .22
	P.dashCd = 1.1
	P.inv = maxf(P.inv, .3)
	Core.sfx("dash", .6)
	ring(P.x, P.y - 30, 10, 60, .25, Color(.7, .55, 1, .8))

func throw_bomb() -> void:
	if st != "play" or G.bombs <= 0:
		return
	var t: Variant = nearest_z(P.x, P.y, 600)
	var tx: float = P.x + P.flip * 200
	var ty: float = P.y
	if t != null:
		tx = t.x
		ty = t.y
	G.bombs -= 1
	bombs_fly.append({"x": P.x, "y": P.y - 60, "sx": P.x, "sy": P.y - 60, "tx": tx, "ty": ty, "t": 0.0, "d": .7})
	Core.sfx("beep", .6)

func swap_main(dir: int) -> void:
	var unl := []
	for k in Core.MM_ORDER:
		if Core.save.mw.has(k):
			unl.append(k)
	if unl.size() < 2:
		say("Only one Main Magic unlocked. Buy more in the Shop!", 1.6)
		return
	var i := unl.find(P.mm)
	P.mm = unl[(i + dir + unl.size()) % unl.size()]
	Core.save.mm = P.mm
	P.mmT = minf(P.mmT, .2)
	Core.sfx("beep", .6)
	say(Core.MM[P.mm].nm.to_upper(), 1.0)

# ------------------------------------------------------------------ update
func _process(dt: float) -> void:
	if G.is_empty():
		return
	anim_t += dt
	view = get_viewport_rect().size
	zoom = clampf2(minf(view.x, view.y) / 640.0, .62, 1.3)
	cam.zoom = Vector2(zoom, zoom)
	if st == "play" and pending_levels > 0 and not G.waveEnding:
		do_level()
	if st == "play":
		poll_pad()
		if hit_stop > 0:
			hit_stop -= dt
		else:
			update_play(dt)
	elif st == "dying":
		G.dieT += dt
		update_fx(dt)
		if G.dieT > 1.6:
			finish(false)
	else:
		update_fx(dt * .2)
	# camera
	var shk := Vector2.ZERO
	if shake_v > 0:
		shake_v = maxf(0.0, shake_v - dt * 2.4)
		if Core.save.set.shake:
			shk = Vector2(R(-1, 1), R(-1, 1)) * shake_v * 14.0
	cam.position = cam.position.lerp(Vector2(P.x, P.y - 40), minf(1.0, dt * 9.0)) + Vector2.ZERO
	cam.offset = shk
	hurt_flash = maxf(0.0, hurt_flash - dt * 1.8)
	msg_t = maxf(0.0, msg_t - dt)
	queue_redraw()
	add_layer.queue_redraw()
	hud.queue_redraw()

func update_play(dt: float) -> void:
	G.t += dt
	G.implo = maxf(0.0, G.implo - dt)
	P.inv = maxf(0.0, P.inv - dt)
	P.hurt = maxf(0.0, P.hurt - dt)
	P.cast = maxf(0.0, P.cast - dt)
	P.dashCd = maxf(0.0, P.dashCd - dt)
	var mv := move_vec()
	P.moving = mv.length() > .1
	var sp_: float = P.spd
	if P.dashT > 0:
		P.dashT -= dt
		P.x += P.dx * 640.0 * dt
		P.y += P.dy * 640.0 * dt
	else:
		P.x += mv.x * sp_ * dt
		P.y += mv.y * sp_ * dt
		if mv.x != 0 and P.cast <= 0:
			P.flip = -1 if mv.x < 0 else 1
	if P.moving:
		P.walk += dt * 11.0
		G.dist += sp_ * dt * mv.length()
	var pp := push_out(P.x, P.y, P.r)
	P.x = pp.x
	P.y = pp.y
	# wave timer (endless)
	if not story:
		if not G.waveEnding:
			G.waveT += dt
			if G.waveT >= G.waveDur:
				end_wave()
		else:
			G.endT += dt
			for z in zs:
				if not z.dead:
					kill_z(z, true)
			for g in gems:
				if g.k != "chest":
					g.pull = true
			if G.endT > 1.4:
				open_shop()
				return
		G.chestT -= dt
		if G.chestT <= 0:
			G.chestT = 40.0
			spawn_chest()
	else:
		story_tick(dt)
		if st != "play":
			return
	if not G.waveEnding and not G.get("stopDone", false):
		spawn_z(dt)
	cast_main(dt)
	sp.update(dt)
	update_zombies(dt)
	update_gems(dt)
	update_fx(dt)
	update_gibs(dt)
	for i in range(bombs_fly.size() - 1, -1, -1):
		var b: Dictionary = bombs_fly[i]
		b.t += dt
		var u: float = minf(1.0, b.t / b.d)
		b.x = lerpf(b.sx, b.tx, u)
		b.y = lerpf(b.sy, b.ty, u) - sin(u * PI) * 120.0
		if b.t >= b.d:
			boom(b.tx, b.ty, 175, 130.0 * P.dmgM, true, false)
			bombs_fly.remove_at(i)
	for o in objs:
		if o.flash > 0:
			o.flash -= dt
		if not o.dead and o.stage >= 1 and rng.randf() < dt * (2.0 if o.stage == 1 else 5.0):
			smoke(o.x + R(-o.bw * .2, o.bw * .2), o.y - o.bh * .1, 20, 60, 1.2, .35, true)
	if P.hp <= 0 and st == "play":
		st = "dying"
		G.dieT = 0.0

func build_grid() -> void:
	grid.clear()
	for z in zs:
		if z.dead:
			continue
		var key := Vector2i(int(z.x / 64), int(z.y / 64))
		if grid.has(key):
			grid[key].append(z)
		else:
			grid[key] = [z]

func update_zombies(dt: float) -> void:
	build_grid()
	var pv := Vector2(P.x, P.y)
	var touching := 0
	for z in zs:
		if z.dead:
			continue
		z.born += dt
		z.flash = maxf(0.0, z.flash - dt)
		z.hitT = maxf(0.0, z.hitT - dt)
		z.ouch = maxf(0.0, z.ouch - dt)
		z.atk = maxf(0.0, z.atk - dt)
		z.ph += dt * 8.0
		if z.burn > 0:
			z.burn -= dt
			z.hp -= (6.0 + G.wave * 1.2) * dt
			if rng.randf() < dt * 10:
				glow(z.x, z.y - 30, 40, .25, Color(1, .5, .15))
			if z.hp <= 0:
				kill_z(z)
				continue
		if z.psn > 0:
			z.psn -= dt
			z.hp -= (5.0 + G.wave) * dt
			if z.hp <= 0:
				kill_z(z)
				continue
		if z.get("pg", 0.0) > 0:
			z.pg -= dt
		if z.slow > 0:
			z.slow -= dt
		if z.frz > 0:
			z.frz -= dt
		if z.stun > 0:
			z.stun -= dt
		sp.curse_step(z, dt)
		if z.dead:
			continue
		var d := Vector2(P.x - z.x, P.y - z.y)
		var dl := maxf(d.length(), 1.0)
		var sm := 1.0
		if z.slow > 0:
			sm = .5
		if z.frz > 0 or z.stun > 0:
			sm = 0.0
		if z.born < .4:
			sm *= z.born / .4
		var dir := d / dl
		if z.type == "bats":
			dir = dir.rotated(sin(anim_t * 4 + z.ph) * .8)
		z.x += (dir.x * z.spd * sm + z.vx) * dt
		z.y += (dir.y * z.spd * sm + z.vy) * dt
		z.vx *= pow(.02, dt)
		z.vy *= pow(.02, dt)
		if absf(dir.x) > .2:
			z.flip = -1 if dir.x < 0 else 1
		# soft separation
		var key := Vector2i(int(z.x / 64), int(z.y / 64))
		for gx in range(key.x - 1, key.x + 2):
			for gy in range(key.y - 1, key.y + 2):
				var c: Variant = grid.get(Vector2i(gx, gy))
				if c == null:
					continue
				for o in c:
					if o == z:
						continue
					var dx: float = z.x - o.x
					var dy: float = z.y - o.y
					var dd := dx * dx + dy * dy
					var mr: float = z.r + o.r
					if dd < mr * mr * .6 and dd > .01:
						var dsq := sqrt(dd)
						var push := (mr * .8 - dsq) * .5 * minf(1.0, dt * 8.0)
						z.x += dx / dsq * push
						z.y += dy / dsq * push
		var pp := push_out(z.x, z.y, z.r)
		z.x = pp.x
		z.y = pp.y
		# attack
		var reach: float = z.r + P.r + 8.0
		if dl < reach and sm > 0:
			if z.atk <= 0:
				z.atk = .8
				hurt_player(z.dmg)
				if z.type == "bats":
					z.atk = .5
		if z.type == "spitter" and dl < 420 and dl > 160 and sm > 0:
			z.spitT -= dt
			if z.spitT <= 0:
				z.spitT = R(2.2, 3.4)
				sp.enemy_shots.append({"x": z.x, "y": z.y - 50, "vx": dir.x * 260, "vy": dir.y * 260, "t": 0.0, "dmg": z.dmg * .8})
		if dl > 1500 and z.type != "boss":
			z.dead = true
	zs = zs.filter(func(q): return not q.dead)

func update_fx(dt: float) -> void:
	for i in range(fxs.size() - 1, -1, -1):
		var f: Dictionary = fxs[i]
		f.t += dt
		if f.k == "spk" or f.k == "deb":
			f.x += f.vx * dt
			f.y += f.vy * dt
			if f.k == "deb":
				f.h += f.vh * dt
				f.vh -= 700.0 * dt
		elif f.k == "smoke":
			f.x += f.vx * dt
			f.y += f.vy * dt
		if f.t >= f.d:
			fxs.remove_at(i)
	for i in range(texts.size() - 1, -1, -1):
		texts[i].t += dt
		texts[i].y -= 55.0 * dt
		if texts[i].t > .75:
			texts.remove_at(i)
	for c in corpses:
		c.t += dt

# ------------------------------------------------------------------ drawing: world
func vis_rect() -> Rect2:
	var c := cam.get_screen_center_position()
	var sz := view / zoom
	return Rect2(c - sz / 2 - Vector2(300, 300), sz + Vector2(600, 600))

func ztex_draw(z: Dictionary, pos: Vector2, flash: bool, alpha: float = 1.0) -> void:
	var d: Dictionary = z.d
	var h: float = d.h
	var col := Color(1, 1, 1, alpha)
	if flash:
		col = Color(2.4, 2.4, 2.4, alpha)
	elif z.frz > 0:
		col = Color(.6, .8, 1.3, alpha)
	elif z.stun > 0:
		col = Color(.8, .8, 1.4, alpha)
	elif z.burn > 0:
		col = Color(1.4, .8, .6, alpha)
	elif z.psn > 0:
		col = Color(.7, 1.2, .6, alpha)
	var fl: float = float(z.flip)
	var t: Texture2D
	var src := Rect2()
	var w: float
	var hh: float = h
	var bob := absf(sin(z.ph)) * 3.0
	if d.has("sheet"):
		t = Core.tex(d.sheet)
		var fr: int = int(z.ph / 8.0 * 8.0 * .6) % 8
		src = Rect2(fr * 256, 0, 256, 256)
		hh = h * 1.3
		w = hh
		pos.y += hh * .12
	elif d.has("anim"):
		var nm := "LFF_Anim_%s_" % d.anim
		var near: bool = Vector2(z.x - P.x, z.y - P.y).length() < z.r + P.r + 40
		var key: String = nm + ("a1" if near and int(z.ph) % 2 == 0 else ("a2" if near else "w%d" % (1 + int(z.ph * .6) % 4))) + "_v1"
		t = Core.tex(key)
		var ts := t.get_size()
		hh = h
		w = ts.x / ts.y * hh
		src = Rect2(Vector2.ZERO, ts)
	else:
		t = Core.tex("LFF_Zombie_%s_v2" % d.gem)
		var ts2 := t.get_size()
		hh = h
		w = ts2.x / ts2.y * hh
		src = Rect2(Vector2.ZERO, ts2)
		pos.y -= bob
	var rect := Rect2(-w / 2, -hh, w, hh)
	draw_set_transform(pos, 0.0 if d.has("anim") or d.has("sheet") else sin(z.ph) * .05, Vector2(fl, 1.0 - (.04 if z.ouch > 0 else 0.0)))
	draw_texture_rect_region(t, rect, src, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw() -> void:
	if G.is_empty():
		return
	var vr := vis_rect()
	var gtex: Texture2D = null
	var gk := "street_00"
	# ground + streets
	var i0 := maxi(0, int(vr.position.x / T))
	var i1 := mini(GN - 1, int(vr.end.x / T))
	var j0 := maxi(0, int(vr.position.y / T))
	var j1 := mini(GN - 1, int(vr.end.y / T))
	var tint := Color(1, 1, 1)
	if story:
		var sg: String = STOPS()[mini(story_stop, STOPS().size() - 1)].ground
		var gt := Core.tex(sg)
		tint = Color(.8, .8, .9)
		draw_rect(Rect2(-200, -200, WW + 400, WW + 400), Color(.12, .11, .15))
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var code: int = tiles[j * GN + i]
			var t := Core.tex("street_%02d" % code)
			if t:
				draw_texture_rect(t, Rect2(i * T, j * T, T, T), false, tint)
	# border
	draw_rect(Rect2(-600, -600, WW + 1200, 600), Color(.04, .03, .06))
	draw_rect(Rect2(-600, WW, WW + 1200, 600), Color(.04, .03, .06))
	draw_rect(Rect2(-600, 0, 600, WW), Color(.04, .03, .06))
	draw_rect(Rect2(WW, 0, 600, WW), Color(.04, .03, .06))
	# decals
	for d in decals:
		if not vr.has_point(Vector2(d.x, d.y)):
			continue
		var dt: Texture2D = Core.tex(d.img)
		if dt:
			draw_set_transform(Vector2(d.x, d.y), d.rot, Vector2.ONE)
			draw_texture_rect(dt, Rect2(-d.s / 2, -d.s / 2, d.s, d.s), false, Color(1, 1, 1, d.a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# ground effects (under everything)
	sp.draw_ground(self)
	# corpses
	for c in corpses:
		if not vr.has_point(Vector2(c.x, c.y)):
			continue
		var a := 1.0 - maxf(0.0, c.t - 8.0) / 3.0
		if a <= 0:
			continue
		if rig.TH.has(c.type):
			rig.draw(self, c.x, c.y, c.type, c.view, c.flip, "idle", 0.0, 0.0, {"fall": minf(1.0, c.t * 3.2), "dir": c.dir, "lost": c.lost, "stain": c.stain, "alpha": a * .95})
			continue
		var fake := {"d": Core.ZT[c.type], "flip": c.flip, "ph": 0.0, "frz": 0.0, "stun": 0.0, "burn": 0.0, "psn": 0.0, "ouch": 0.0, "x": c.x, "y": c.y}
		var u := minf(1.0, c.t / .3)
		draw_set_transform(Vector2(c.x, c.y + 4), c.rot * u * .5, Vector2.ONE)
		ztex_draw_flat(fake, a * .85)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# flying limbs and gibs
	for q in gibs:
		if not vr.has_point(Vector2(q.x, q.y)):
			continue
		var ga: float = 1.0 - maxf(0.0, q.t - 10.0) / 3.0
		if ga <= 0:
			continue
		var gt: Texture2D = q.tex if q.has("tex") else Core.tex(q.img)
		if gt == null:
			continue
		if q.h > 2:
			draw_set_transform(Vector2(q.x, q.y), 0.0, Vector2(1, .4))
			draw_circle(Vector2.ZERO, q.w * .3, Color(0, 0, 0, .3 * ga))
		draw_set_transform(Vector2(q.x, q.y - q.h - q.hh * .25), q.r, Vector2.ONE)
		draw_texture_rect(gt, Rect2(-q.w / 2, -q.hh / 2, q.w, q.hh), false, Color(1, 1, 1, ga))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# sorted things
	var items := []
	for o in objs:
		if not o.dead and vr.has_point(Vector2(o.x, o.y)):
			items.append([o.y + o.bh * .5, 0, o])
	for z in zs:
		if not z.dead and vr.has_point(Vector2(z.x, z.y)):
			items.append([z.y, 1, z])
	items.append([P.y, 2, P])
	for g in gems:
		items.append([g.y - 1000.0, 3, g])
	items.sort_custom(func(a, b): return a[0] < b[0])
	for it in items:
		match it[1]:
			0: draw_obj(it[2])
			1: draw_zombie(it[2])
			2: draw_player()
			3: draw_gem(it[2])
	# bombs in flight
	for b in bombs_fly:
		draw_circle(Vector2(b.x, b.y), 8, Color(.2, .2, .2))
		draw_circle(Vector2(b.x, b.y - 4), 3, Color(1, .6, .2))
	sp.draw_top(self)
	for f in fxs:
		draw_fx(f)
	var font := ThemeDB.fallback_font
	for t in texts:
		var al := clampf2(1.0 - (t.t - .4) / .35, 0, 1)
		var sz := 30 if t.big else 20
		draw_string_outline(font, Vector2(t.x - 20, t.y), t.s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 5, Color(0, 0, 0, al))
		draw_string(font, Vector2(t.x - 20, t.y), t.s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(t.c.r, t.c.g, t.c.b, al))
	# night darkness handled by CanvasModulate in main

func ztex_draw_flat(z: Dictionary, a: float) -> void:
	var d: Dictionary = z.d
	var t: Texture2D
	var src := Rect2()
	var w: float
	var hh: float = d.h
	if d.has("sheet"):
		t = Core.tex(d.sheet)
		src = Rect2(0, 0, 256, 256)
		hh = d.h * 1.3
		w = hh
	elif d.has("anim"):
		t = Core.tex("LFF_Anim_%s_w1_v1" % d.anim)
		var ts := t.get_size()
		w = ts.x / ts.y * hh
		src = Rect2(Vector2.ZERO, ts)
	else:
		t = Core.tex("LFF_Zombie_%s_v2" % d.gem)
		var ts2 := t.get_size()
		w = ts2.x / ts2.y * hh
		src = Rect2(Vector2.ZERO, ts2)
	draw_texture_rect_region(t, Rect2(-w / 2, -hh, w * z.flip, hh), src, Color(.8, .8, .8, a))

func draw_obj(o: Dictionary) -> void:
	var t: Texture2D = Core.tex(o.kind)
	var col := Color.WHITE
	if o.flash > 0:
		col = Color(2.2, 2.2, 2.2)
	elif o.stage == 1:
		col = Color(.85, .8, .78)
	elif o.stage == 2:
		col = Color(.6, .5, .45)
	draw_texture_rect(t, Rect2(o.dx, o.dy, 512 * o.s, 512 * o.s), false, col)

func draw_gem(g: Dictionary) -> void:
	var y: float = g.y - 8 + sin(g.t * 5.0) * 3
	match g.k:
		"xp":
			draw_texture_rect(Core.tex("i_xp_gem"), Rect2(g.x - 12, y - 12, 24, 24), false)
		"gold":
			draw_texture_rect(Core.tex("i_gold_coin"), Rect2(g.x - 12, y - 12, 24, 24), false)
		"med":
			draw_texture_rect(Core.tex("i_medkit"), Rect2(g.x - 15, y - 15, 30, 30), false)
		"bomb":
			draw_texture_rect(Core.tex("i_pipe_bomb"), Rect2(g.x - 15, y - 15, 30, 30), false)
		"chest":
			draw_rect(Rect2(g.x - 22, y - 14, 44, 28), Color("8a5a1a"))
			draw_rect(Rect2(g.x - 22, y - 14, 44, 10), Color("c8962a"))
			draw_rect(Rect2(g.x - 4, y - 8, 8, 12), Color("ffe08a"))
			draw_circle(Vector2(g.x, y - 4), 40 + sin(g.t * 4) * 4, Color(1, .85, .3, .12))

func draw_zombie(z: Dictionary) -> void:
	var T_: Dictionary = Core.ZT[z.type]
	draw_set_transform(Vector2(z.x, z.y + 3), 0.0, Vector2(T_.r / 14.0, .35))
	var sh := Core.tex("pickup_sparkle")
	draw_circle(Vector2.ZERO, 14, Color(0, 0, 0, .35))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var born := minf(1.0, z.born / .35)
	var a := born
	if z.type == "wraith":
		a *= .65 + sin(anim_t * 6 + z.ph) * .25
	if rig.TH.has(z.type):
		var sa := sin(atan2(P.y - z.y, P.x - z.x))
		z.view = "f" if sa > .72 else ("b" if sa < -.72 else "s")
		var still: bool = z.frz > 0 or z.stun > 0
		var kk := clampf(z.spd / 90.0, .6, 2.2)
		var tt := fmod(z.ph * kk / TAU, 1.0)
		var atkA: float = 1.0 - (z.atk - .4) / .3 if z.atk > .4 else 0.0
		var o := {"hit": maxf(0.0, z.ouch / .15), "bright": z.flash > 0, "lost": z.lost, "stain": z.stain, "alpha": a}
		if z.frz > 0:
			o.tint = Color(.6, .8, 1.3)
		elif z.burn > 0:
			o.tint = Color(1.4, .8, .6)
		elif z.psn > 0:
			o.tint = Color(.7, 1.2, .6)
		rig.draw(self, z.x, z.y, z.type, z.view, z.flip, "idle" if still else "walk", tt, atkA, o)
	else:
		ztex_draw(z, Vector2(z.x, z.y + 4), z.flash > 0, a)
	if (z.type == "boss" or z.max > 400) and z.hp < z.max:
		var w := 60.0 if z.type != "boss" else 120.0
		var y: float = z.y - z.d.h - 14
		draw_rect(Rect2(z.x - w / 2 - 1, y - 1, w + 2, 8), Color(0, 0, 0, .75))
		draw_rect(Rect2(z.x - w / 2, y, w * clampf2(z.hp / z.max, 0, 1), 6), Color(1, .2, .3) if z.type == "boss" else Color(.85, .85, .85))

func draw_player() -> void:
	var dashing: bool = P.dashT > 0
	var key := "LFF_Hero_cast1_v1"
	if dashing:
		key = "LFF_Hero_dash%d_v1" % (1 + int(anim_t * 20) % 4)
	elif P.cast > 0:
		key = "LFF_Hero_cast%d_v1" % (2 + int(anim_t * 16) % 5)
	var t := Core.tex(key)
	var ts := t.get_size()
	var h := 150.0
	var w := ts.x / ts.y * h
	var bob := 0.0
	var rot := 0.0
	var sy := 1.0
	if P.moving and not dashing:
		bob = -absf(sin(P.walk)) * 7.0
		rot = sin(P.walk) * .05
		sy = 1.0 + sin(P.walk * 2.0) * .035
		if P.cast <= 0:
			key = "LFF_Hero_cast6_v1" if int(P.walk / 3.14) % 2 == 0 else "LFF_Hero_cast1_v1"
			t = Core.tex(key)
	else:
		sy = 1.0 + sin(anim_t * 2.5) * .012
	draw_circle(Vector2(P.x, P.y + 2), 18, Color(0, 0, 0, .35))
	var col := Color.WHITE
	if P.hurt > 0:
		col = Color(1.6, .5, .5)
	if P.inv > 0 and int(anim_t * 20) % 2 == 0 and not dashing:
		col.a = .7
	draw_set_transform(Vector2(P.x, P.y + 8 + bob), rot, Vector2(P.flip * 1.0, sy))
	draw_texture_rect(t, Rect2(-w / 2, -h, w, h), false, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if dashing:
		for i in 3:
			draw_circle(Vector2(P.x - P.dx * 24 * i, P.y - 40 - P.dy * 24 * i), 16 - i * 4, Color(.7, .5, 1, .25))

func draw_fx(f: Dictionary) -> void:
	var u: float = f.t / f.d
	match f.k:
		"spk":
			draw_line(Vector2(f.x, f.y), Vector2(f.x - f.vx * .03, f.y - f.vy * .03), Color(f.col.r, f.col.g, f.col.b, 1.0 - u), 2.5)
		"deb":
			draw_rect(Rect2(f.x - f.sz / 2, f.y - f.h - f.sz / 2, f.sz, f.sz), Color(f.col.r, f.col.g, f.col.b, 1.0 - maxf(0.0, u - .6) * 2.5))
		"smoke":
			var t := Core.tex(f.img)
			var s: float = lerpf(f.s0, f.s1, u)
			var c := Color(.1, .1, .1, f.a * (1.0 - u)) if f.dark else Color(1, 1, 1, f.a * (1.0 - u))
			draw_set_transform(Vector2(f.x, f.y), f.rot + u, Vector2.ONE)
			draw_texture_rect(t, Rect2(-s / 2, -s / 2, s, s), false, c)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_add() -> void:
	if G.is_empty():
		return
	var a := add_layer
	var vr := vis_rect()
	for f in fxs:
		var u: float = f.t / f.d
		match f.k:
			"glow":
				var t := Core.tex("pickup_sparkle")
				var s: float = f.s * (1.0 + u * .4)
				var c: Color = f.col
				c.a = (1.0 - u) * .9
				a.draw_texture_rect(glow_tex(), Rect2(f.x - s / 2, f.y - s / 2, s, s), false, c)
			"ring":
				var r: float = lerpf(f.r0, f.r1, 1.0 - pow(1.0 - u, 2))
				var c2: Color = f.col
				c2.a *= (1.0 - u)
				a.draw_arc(Vector2(f.x, f.y), r, 0, TAU, 48, c2, f.w * (1.0 - u * .6))
			"bolt":
				var c3: Color = f.col
				c3.a = 1.0 - u
				var pts := bolt_pts(Vector2(f.x, f.y), Vector2(f.x2, f.y2), f.seed)
				a.draw_polyline(pts, Color(c3.r, c3.g, c3.b, c3.a * .35), 9.0)
				a.draw_polyline(pts, Color(1, 1, 1, c3.a), 2.5)
			"beam":
				var c4: Color = f.col
				var e := Vector2(f.x + cos(f.a) * f.len, f.y + sin(f.a) * f.len)
				a.draw_line(Vector2(f.x, f.y), e, Color(c4.r, c4.g, c4.b, (1.0 - u) * .4), 26.0 * (1.0 - u * .5))
				a.draw_line(Vector2(f.x, f.y), e, Color(1, 1, 1, 1.0 - u), 7.0 * (1.0 - u))
			"sprk":
				var t2 := Core.tex(f.img)
				if t2:
					var s2: float = f.s
					var src := Rect2(Vector2.ZERO, t2.get_size())
					if f.fr > 1:
						var gw: int = f.gw
						var fr := mini(f.fr - 1, int(u * f.fr))
						var cw := t2.get_size().x / gw
						var ch := t2.get_size().y / ceili(float(f.fr) / gw)
						src = Rect2((fr % gw) * cw, (fr / gw) * ch, cw, ch)
					a.draw_set_transform(Vector2(f.x, f.y), f.rot, Vector2.ONE)
					a.draw_texture_rect_region(t2, Rect2(-s2 / 2, -s2 / 2, s2, s2), src, Color(1, 1, 1, 1.0 - u * u))
					a.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			"spk":
				pass
	sp.draw_add(a)
	# shots from spitters (acid)
	for s in sp.enemy_shots:
		a.draw_texture_rect(glow_tex(), Rect2(s.x - 24, s.y - 24, 48, 48), false, Color(.5, 1, .35, .9))

var _glow: Texture2D
func glow_tex() -> Texture2D:
	if _glow:
		return _glow
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(.5, .5)
	gt.fill_to = Vector2(.5, 0.0)
	gt.width = 128
	gt.height = 128
	_glow = gt
	return gt

func bolt_pts(a: Vector2, b: Vector2, seed_: int) -> PackedVector2Array:
	var r := RandomNumberGenerator.new()
	r.seed = seed_ + int(anim_t * 30)
	var pts := PackedVector2Array()
	var n := 7
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		if i > 0 and i < n:
			p += Vector2(r.randf_range(-14, 14), r.randf_range(-14, 14))
		pts.append(p)
	return pts
