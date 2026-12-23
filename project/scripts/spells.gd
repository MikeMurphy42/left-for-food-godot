extends RefCounted
# SPELLS: runs the "parts" of every spell (zap, orbit, aura, nova, shot, rain, cloud, trail, pull, minion, mine, curse).

var g: Node2D
var ab: Dictionary = {}
var evo: Dictionary = {}
var AR: Dictionary = {"cd": 1.0, "size": 1.0, "num": 0, "dmg": 1.0, "mag": false}
var abT: Dictionary = {}
var pr: Array = []
var gz: Array = []
var gw: Array = []
var orbs: Array = []
var minions: Array = []
var mines: Array = []
var clouds: Array = []
var meteors: Array = []
var enemy_shots: Array = []
var aura_now := 0.0
var aura_col := Color.WHITE

func reset() -> void:
	ab = {}
	evo = {}
	var S: Dictionary = Core.save
	# start with Chain Lightning (everyone's free starter spell)
	ab["lightning"] = 1
	abT = {}
	pr = []
	gz = []
	gw = []
	orbs = []
	minions = []
	mines = []
	clouds = []
	meteors = []
	enemy_shots = []
	AR = {"cd": 1.0, "size": 1.0, "num": 0, "dmg": 1.0, "mag": false}

func form_of(k: String) -> Dictionary:
	var q: String = evo.get(k, "base")
	var A: Dictionary = Core.abil[k]
	return A.forms[q] if A.forms.has(q) else A.forms.base

func form_name(k: String) -> String:
	var f := form_of(k)
	return f.nm if f.has("nm") and f.nm != null and f.nm != "" else Core.abil[k].nm

func eff_l(k: String) -> int:
	return maxi(1, ab[k] - 2) if evo.has(k) else ab[k]

func mmul(k: String) -> float:
	return 1.35 * g.P.dmgM * AR.dmg * (1.0 + .15 * (Core.save.AL.get(k, 1) - 1))

func pf(p: Dictionary, k: String, d: float = 0.0) -> float:
	return float(p[k]) if p.has(k) and p[k] != null else d

func cd_ok(key: String, c: float, dt: float) -> bool:
	if not abT.has(key):
		abT[key] = minf(c, 1.0)
	abT[key] -= dt
	if abT[key] <= 0:
		abT[key] = c
		return true
	return false

func update(dt: float) -> void:
	orbs.clear()
	aura_now = 0.0
	for k in ab.keys():
		if ab[k] <= 0:
			continue
		var f := form_of(k)
		var L := eff_l(k)
		var A: Dictionary = Core.abil[k]
		for i in f.parts.size():
			run_part(k, i, f.parts[i], L, mmul(k), A, dt)
	update_proj(dt)
	update_minions(dt)
	update_mines(dt)
	update_gz(dt)
	update_gw(dt)
	update_clouds(dt)
	update_meteors(dt)
	update_enemy_shots(dt)

# ---------- helpers
func apply_hit(z: Dictionary, dmg: float, st: Variant, kx: float = 0.0, ky: float = 0.0, quiet: bool = false) -> void:
	g.hit_z(z, dmg, st, kx, ky, quiet)

func shock_arc(z0: Dictionary, dmg: float, chain: int, range_: float) -> void:
	var seen := {z0: true}
	var cur: Variant = z0
	for i in chain:
		var n: Variant = g.nearest_z(cur.x, cur.y, range_, seen)
		if n == null:
			break
		seen[n] = true
		g.bolt_fx(cur.x, cur.y - 30, n.x, n.y - 30, .2, Color(1, .95, .5))
		apply_hit(n, dmg, null, 0, 0, true)
		cur = n

func curse_z(z: Dictionary, c: Dictionary, mm: float, L: int) -> void:
	if z.get("cuP") != null or z.dead:
		return
	z.cu = pf(c, "dur", 3.0)
	z.cuT = 0.0
	z.cuP = {"dps": pf(c, "dps", 10.0) * mm * (1.0 + .22 * (L - 1)), "on": c.get("on"), "spread": c.get("spread"), "doom": c.get("doom"), "heal": c.get("heal"), "c": c, "mm": mm, "L": L}

func curse_death(z: Dictionary) -> void:
	var c: Dictionary = z.cuP
	z.cuP = null
	if c.on != null:
		g.boom_at(z.x, z.y, c.on.r, c.on.dmg * c.mm)
	if c.spread != null:
		var n := 0
		for o in g.zs:
			if o.dead or o.get("cuP") != null or n >= 2:
				continue
			if Vector2(o.x - z.x, o.y - z.y).length() < c.spread:
				curse_z(o, c.c, c.mm, c.L)
				n += 1
	g.glow(z.x, z.y - 30, 140, .3, Color(1, .35, .65))

func curse_step(z: Dictionary, dt: float) -> void:
	if z.get("cuP") == null:
		return
	z.cu -= dt
	z.cuT -= dt
	if z.cuT <= 0:
		z.cuT = .25
		apply_hit(z, z.cuP.dps * .25, null, 0, 0, true)
		if z.dead:
			return
		if z.cuP != null and z.cuP.heal != null:
			g.heal_p(z.cuP.heal)
		g.glow(z.x, z.y - 60, 46, .3, Color(1, .35, .65))
	if z.cu <= 0 and z.cuP != null:
		var c: Dictionary = z.cuP
		z.cuP = null
		if c.doom != null:
			g.glow(z.x, z.y - 30, 200, .35, Color(1, .25, .45))
			apply_hit(z, c.doom * 1.0, null)

# ---------- the part runner
func run_part(k: String, i: int, p: Dictionary, L: int, mm: float, A: Dictionary, dt: float) -> void:
	var key := k + str(i)
	var ls := 1.0 + .22 * (L - 1)
	var dm: float = pf(p, "dmg") * mm * ls
	var cd: float = pf(p, "cd", 1.0) * (1.0 - .06 * (L - 1)) * AR.cd
	var rr: float = pf(p, "r") * (1.0 + .05 * (L - 1)) * AR.size
	var n: int = int(pf(p, "n", 1.0)) + int(AR.num) + int(floorf((L - 1) * pf(p, "grow") / (1.0 if p.k == "orbit" else 2.0)))
	var col := Core.hexc(A.c)
	var P: Dictionary = g.P
	match p.k:
		"zap":
			if not cd_ok(key, cd, dt):
				return
			var seen := {}
			var ch: int = int(pf(p, "chain", 2.0) + (L - 1) * pf(p, "cg"))
			var any := false
			var quiet: bool = p.get("quiet", false)
			for s in n:
				var z: Variant = g.nearest_z(P.x, P.y, pf(p, "range", 480.0), seen)
				var px: float = P.x
				var py: float = P.y - 70
				for c in ch:
					if z == null:
						break
					seen[z] = true
					any = true
					g.bolt_fx(px, py, z.x, z.y - 30, .14 if quiet else .28, col)
					apply_hit(z, dm, p.get("st"), 0, 0, quiet)
					g.spark(z.x, z.y - 30, 2 if quiet else 6, Color(1, .95, .5), 220)
					if p.has("nova"):
						for o in g.zs:
							if not o.dead and o != z and Vector2(o.x - z.x, o.y - z.y).length() < p.nova:
								apply_hit(o, dm * .4, p.get("st"), 0, 0, true)
					px = z.x
					py = z.y - 30
					z = g.nearest_z(px, py, 260.0, seen)
			if any and not quiet:
				Core.sfx("zap", .6)
		"orbit":
			abT[key + "a"] = abT.get(key + "a", 0.0) + dt * pf(p, "spd", 2.0)
			var wob: float = 1.0 + pf(p, "wob") * sin(g.G.t * 2.2) if p.has("wob") else 1.0
			var rad: float = pf(p, "rad", 90.0) * 1.4 * (1.0 + .05 * (L - 1)) * wob
			var os := []
			for q in n:
				var a: float = abT[key + "a"] + float(q) / n * TAU
				var o := {"x": P.x + cos(a) * rad, "y": P.y - 30 + sin(a) * rad * .8, "a": a, "kind": p.get("kind", "blade"), "c": A.c}
				os.append(o)
				orbs.append(o)
			if dm > 0:
				for o in os:
					for z in g.zs:
						if z.dead or z.hitT > 0:
							continue
						if Vector2(z.x - o.x, z.y - 26 - o.y).length() < z.r + 16:
							apply_hit(z, dm, p.get("st"), cos(o.a + 1.57) * 140, sin(o.a + 1.57) * 100)
							z.hitT = pf(p, "hit", .35)
							g.spark(o.x, o.y, 3, col, 180)
							Core.sfx("ping", .3)
			var sh: Variant = p.get("shoot", p.get("zap"))
			if sh != null and cd_ok(key + "s", sh.cd * (1.0 - .06 * (L - 1)), dt):
				var sd: float = sh.dmg * mm * ls
				var used := {}
				var shots := 0
				for o in os:
					if shots >= int(sh.get("n", 6)):
						break
					var z2: Variant = g.nearest_z(o.x, o.y, 440.0, used)
					if z2 == null:
						continue
					used[z2] = true
					shots += 1
					g.bolt_fx(o.x, o.y, z2.x, z2.y - 30, .16, col)
					apply_hit(z2, sd, p.get("st"), 0, 0, true)
					if sh.has("chain"):
						shock_arc(z2, sd * .6, int(sh.chain), 200.0)
					if sh.has("boom"):
						g.boom_at(z2.x, z2.y, sh.boom, sd * .8)
				if shots > 0:
					Core.sfx("ping", .25)
		"aura":
			aura_now = maxf(aura_now, rr)
			aura_col = col
			var tk: float = pf(p, "tick", .25)
			if cd_ok(key + "vis", 1.6, dt):
				g.ring(P.x, P.y, rr * .96, rr, .9, Color(col.r, col.g, col.b, .28), 2.0)
			if not cd_ok(key, tk, dt):
				return
			for z in g.zs:
				if not z.dead and Vector2(z.x - P.x, z.y - P.y).length() < rr:
					apply_hit(z, pf(p, "dps") * tk * mm * ls, p.get("st"), 0, 0, true)
					if p.has("curse"):
						curse_z(z, p.curse, mm, L)
					if p.has("heal"):
						g.heal_p(p.heal * tk)
		"nova":
			if not cd_ok(key, cd, dt):
				return
			g.ring(P.x, P.y, 20, rr, .6, Color(col.r, col.g, col.b, .9), 6.0)
			g.glow(P.x, P.y - 20, rr * 2.4, .5, col)
			g.sprk(P.x, P.y, .6, "magic_circle_b", rr * 2.0, 0.0, true)
			Core.sfx("plasma", .5)
			var kb: float = pf(p, "kb", .8)
			for z in g.zs:
				if not z.dead and Vector2(z.x - P.x, z.y - P.y).length() < rr:
					apply_hit(z, dm, p.get("st"), (z.x - P.x) * kb, (z.y - P.y) * kb)
			if p.has("shards"):
				for q in int(p.shards):
					var a2: float = float(q) / p.shards * TAU
					pr.append(mk_pr(P.x, P.y - 38, cos(a2) * 620, sin(a2) * 620, 620.0, .55, pf(p, "sdmg") * mm * ls, 2, A.c, 1.0, mm, ls, k, null))
		"shot":
			if not cd_ok(key, cd, dt):
				return
			var tz: Variant = g.nearest_z(P.x, P.y, 520.0)
			var base: float = atan2(tz.y - 26 - (P.y - 38), tz.x - P.x) if tz != null else g.R(0, TAU)
			for q in n:
				if pr.size() >= 240:
					break
				var aim: String = p.get("aim", "")
				var a3: float = base + float(q) / n * TAU if aim == "around" else (base + (float(q) / (n - 1) - .5) * pf(p, "spread", .4) if n > 1 else base)
				var spd: float = pf(p, "spd", 500.0) * g.R(.97, 1.03)
				var b := mk_pr(P.x, P.y - 38, cos(a3) * spd, sin(a3) * spd, spd, pf(p, "life", 1.6), dm, int(pf(p, "pierce")), p.get("col", A.c), pf(p, "size", 1.0), mm, ls, k, p.get("st"))
				b.boom = pf(p, "boom")
				b.home = pf(p, "home")
				var rv: Variant = p.get("ret", false)
				b.ret = rv if rv is bool else (rv != null and rv != 0)
				b.orb = p.get("orb")
				b.trail = p.get("trail")
				pr.append(b)
			Core.sfx("ping" if p.has("ret") else "shot", .3)
		"rain":
			if not cd_ok(key, cd, dt):
				return
			var sc: float = pf(p, "scatter")
			for q in n:
				var x: float
				var y: float
				if sc > 0:
					x = P.x + g.R(-sc, sc)
					y = P.y + g.R(-sc * .7, sc * .7)
				else:
					var z3: Variant = g.zs[g.rng.randi() % g.zs.size()] if g.zs.size() > 0 else null
					x = z3.x if z3 != null else P.x + g.R(-300, 300)
					y = z3.y if z3 != null else P.y + g.R(-200, 200)
				x = clampf(x, 50, g.WW - 50)
				y = clampf(y, 50, g.WW - 50)
				meteors.append({"x": x, "y": y, "t": -q * .12, "d": pf(p, "delay", .75), "r": rr, "dm": dm, "st": p.get("st"), "col": A.c})
				if p.has("ring"):
					var rg: Dictionary = p.ring
					for j in int(rg.n):
						var a4: float = float(j) / rg.n * TAU + .3
						meteors.append({"x": clampf(x + cos(a4) * rg.rad, 50, g.WW - 50), "y": clampf(y + sin(a4) * rg.rad * .8, 50, g.WW - 50), "t": -.15 - j * .1, "d": .8, "r": rg.r, "dm": rg.dmg * mm, "st": null, "col": A.c})
			Core.sfx("alarm", .3)
		"cloud":
			if not cd_ok(key, cd, dt):
				return
			var used2 := {}
			for q in n:
				if clouds.size() >= 16:
					break
				var x2: float
				var y2: float
				if p.has("scatter"):
					x2 = P.x + g.R(-p.scatter, p.scatter)
					y2 = P.y + g.R(-p.scatter * .7, p.scatter * .7)
				else:
					var z4: Variant = g.nearest_z(P.x, P.y, 380.0, used2)
					if z4 != null:
						used2[z4] = true
					x2 = z4.x if z4 != null else P.x + P.flip * 120 * (q + 1)
					y2 = z4.y if z4 != null else P.y
				clouds.append({"x": x2, "y": y2, "r": rr, "t": 0.0, "d": pf(p, "dur", 4.0), "dps": pf(p, "dps") * mm * ls, "st": p.get("st"), "pl": p.get("pl", false), "col": A.c, "tk": 0.0})
			Core.sfx("spit", .5)
		"trail":
			var lx: Variant = abT.get(key + "x")
			var ly: Variant = abT.get(key + "y")
			if lx == null or Vector2(lx - P.x, ly - P.y).length() > 20.0:
				abT[key + "x"] = P.x
				abT[key + "y"] = P.y
				if lx != null and gz.size() < 150:
					gz.append({"x": P.x, "y": P.y + 10, "r": rr, "t": 0.0, "d": pf(p, "dur", 3.0), "dps": pf(p, "dps") * mm * ls * .62, "st": p.get("st"), "col": A.c, "tk": 0.0})
		"pull":
			if not cd_ok(key, cd, dt):
				return
			var x3: float = P.x
			var y3: float = P.y
			if p.get("at", "") != "player":
				var z5: Variant = g.nearest_z(P.x, P.y, 420.0)
				if z5 != null:
					x3 = z5.x
					y3 = z5.y
				else:
					x3 = P.x + P.flip * 160
			if gw.size() < 8:
				var en: Variant = null
				if p.has("end"):
					en = {"r": p.end.r, "dmg": p.end.dmg * mm * ls}
				gw.append({"x": x3, "y": y3, "r": rr, "t": 0.0, "dur": pf(p, "dur", 3.0), "pull": pf(p, "pull", 200.0), "dps": pf(p, "dps") * mm * ls, "st": p.get("st"), "end": en, "curse": p.get("curse"), "mm": mm, "L": L, "col": A.c, "tk": 0.0})
			Core.sfx("alarm", .3)
		"minion":
			var have0 := 0
			for m in minions:
				if m.key == key:
					have0 += 1
			if have0 < n and minions.size() < 14 and cd_ok(key + "sm", 1.8, dt):
				minions.append({"key": key, "k": k, "q": have0, "x": P.x, "y": P.y - 40, "t": g.R(0, 3), "cd": .8, "born": 0.0, "chg": 0.0})
				g.ring(P.x, P.y - 50, 10, 70, .45, Color(col.r, col.g, col.b, .8), 4.0)
				Core.sfx("level", .2)
			for m in minions:
				if m.key == key:
					m.p = p
					m.dm = dm
					m.mm = mm
					m.col = A.c
					m.n = n
					m.cdv = cd
		"mine":
			if not cd_ok(key, cd, dt):
				return
			if mines.size() < int(pf(p, "max", 6.0)):
				mines.append({"x": P.x + g.R(-24, 24), "y": P.y + g.R(4, 20), "t": 0.0, "r": rr, "dm": dm, "st": p.get("st"), "col": A.c, "chain": int(pf(p, "chain"))})
				Core.sfx("beep", .25)
		"curse":
			if not cd_ok(key, cd, dt):
				return
			var c2 := 0
			for z in g.zs:
				if c2 >= n:
					break
				if z.dead or z.get("cuP") != null or Vector2(z.x - P.x, z.y - P.y).length() > 460:
					continue
				curse_z(z, p, mm, L)
				c2 += 1
				g.glow(z.x, z.y - 40, 110, .35, Color(1, .35, .65))
			if c2 > 0:
				Core.sfx("spit", .4)

func mk_pr(x: float, y: float, vx: float, vy: float, spd: float, life: float, dmg: float, pierce: int, col: String, size: float, mm: float, ls: float, k: String, st: Variant) -> Dictionary:
	return {"x": x, "y": y, "vx": vx, "vy": vy, "sp": spd, "t": 0.0, "life": life, "dmg": dmg, "pierce": pierce, "hit": {}, "boom": 0.0, "home": 0.0, "st": st, "col": col, "size": size, "mm": mm, "ls": ls, "k": k, "rev": false, "ret": false, "orb": null, "trail": null, "tt": 0.0, "ot": .1}

# ---------- updates
func update_proj(dt: float) -> void:
	var P: Dictionary = g.P
	for i in range(pr.size() - 1, -1, -1):
		var b: Dictionary = pr[i]
		b.t += dt
		var dead := false
		if b.home > 0:
			var t: Variant = g.nearest_z(b.x, b.y, 420.0)
			if t != null:
				var ta := atan2(t.y - 26 - b.y, t.x - b.x)
				var ca := atan2(b.vy, b.vx)
				var d := wrapf(ta - ca, -PI, PI)
				var na := ca + clampf(d, -b.home * dt, b.home * dt)
				b.vx = cos(na) * b.sp
				b.vy = sin(na) * b.sp
		if b.ret and b.t > b.life * .5:
			if not b.rev:
				b.rev = true
				b.hit.clear()
			var dx: float = P.x - b.x
			var dy: float = P.y - 38 - b.y
			var dd := maxf(sqrt(dx * dx + dy * dy), 1.0)
			b.vx = dx / dd * b.sp * 1.1
			b.vy = dy / dd * b.sp * 1.1
			if dd < 36:
				dead = true
		b.x += b.vx * dt
		b.y += b.vy * dt
		for z in g.zs:
			if z.dead or b.hit.has(z):
				continue
			var rr: float = z.r + 12.0 * b.size
			if Vector2(z.x - b.x, z.y - 26 - b.y).length() < rr:
				apply_hit(z, b.dmg, b.st, b.vx * .12, b.vy * .12)
				b.hit[z] = true
				g.spark(b.x, b.y, 3, Core.hexc(b.col), 160)
				if b.boom > 0:
					g.boom_at(b.x, b.y, b.boom, b.dmg * .6, b.st)
				if b.pierce > 0:
					b.pierce -= 1
				else:
					dead = true
					break
		# buildings stop projectiles that are not piercing
		if not dead and b.get("main", false):
			for o in g.objs:
				if not o.dead and o.cr.has_point(Vector2(b.x, b.y)):
					g.obj_hit(o, b.dmg, b.x, b.y)
					if b.boom > 0:
						g.boom_at(b.x, b.y, b.boom, b.dmg * .6, b.st)
					dead = true
					break
		if b.orb != null:
			b.ot -= dt
			if b.ot <= 0:
				b.ot = b.orb.cd
				var o: Dictionary = b.orb
				var md: float = o.dmg * b.mm * b.ls
				var first: Variant = g.nearest_z(b.x, b.y, o.r)
				if first != null and o.has("chain"):
					g.bolt_fx(b.x, b.y, first.x, first.y - 30, .16, Core.hexc(b.col))
					apply_hit(first, md, o.get("st"), 0, 0, true)
					shock_arc(first, md * .7, int(o.chain), 180.0)
				else:
					var cnt := 0
					for z in g.zs:
						if not z.dead and Vector2(z.x - b.x, z.y - 26 - b.y).length() < o.r:
							apply_hit(z, md, o.get("st"), 0, 0, true)
							cnt += 1
							if cnt > 14:
								break
				g.ring(b.x, b.y + 20, 20, o.r * .8, .25, Color(1, 1, 1, .5), 2.0)
		if b.trail != null:
			b.tt -= dt
			if b.tt <= 0 and gz.size() < 90:
				b.tt = .09
				gz.append({"x": b.x, "y": b.y + 38, "r": b.trail.r, "t": 0.0, "d": b.trail.dur, "dps": b.trail.dps * b.mm, "st": b.trail.get("st"), "col": b.col, "tk": 0.0})
		if b.t > b.life or b.x < 0 or b.y < 0 or b.x > g.WW or b.y > g.WW:
			dead = true
			if b.boom > 0 and not b.ret and b.t > b.life:
				g.boom_at(b.x, b.y, b.boom, b.dmg * .6, b.st)
		if dead:
			pr.remove_at(i)

func update_gz(dt: float) -> void:
	for i in range(gz.size() - 1, -1, -1):
		var z0: Dictionary = gz[i]
		z0.t += dt
		z0.tk -= dt
		if z0.tk <= 0:
			z0.tk = .3
			for z in g.zs:
				if not z.dead and Vector2(z.x - z0.x, z.y - z0.y).length() < z0.r:
					apply_hit(z, z0.dps * .3, z0.get("st"), 0, 0, true)
		if z0.t > z0.d:
			gz.remove_at(i)

func update_gw(dt: float) -> void:
	for i in range(gw.size() - 1, -1, -1):
		var w: Dictionary = gw[i]
		w.t += dt
		w.tk -= dt
		var tick: bool = w.tk <= 0
		if tick:
			w.tk = .25
		for z in g.zs:
			if z.dead:
				continue
			var dx: float = w.x - z.x
			var dy: float = w.y - z.y
			var d := sqrt(dx * dx + dy * dy)
			if d > w.r:
				continue
			if d > 24 and d > 1:
				z.x += dx / d * w.pull * dt
				z.y += dy / d * w.pull * dt
			if tick:
				apply_hit(z, w.dps * .25, w.st, 0, 0, true)
				if w.curse != null:
					curse_z(z, w.curse, w.mm, w.L)
		if tick:
			g.ring(w.x, w.y, w.r, 30, .5, Color(.6, .35, 1, .6), 3.0)
		if w.t > w.dur:
			if w.end != null:
				g.boom_at(w.x, w.y, w.end.r, w.end.dmg)
			gw.remove_at(i)

func update_clouds(dt: float) -> void:
	for i in range(clouds.size() - 1, -1, -1):
		var c: Dictionary = clouds[i]
		c.t += dt
		c.tk -= dt
		if c.tk <= 0:
			c.tk = .4
			for z in g.zs:
				if not z.dead and Vector2(z.x - c.x, z.y - c.y).length() < c.r:
					apply_hit(z, c.dps * .4, c.get("st"), 0, 0, true)
					z.slow = maxf(z.slow, .6)
					if c.get("pl", false):
						z.pg = 3.0
			g.smoke(c.x + g.R(-c.r * .6, c.r * .6), c.y + g.R(-c.r * .4, c.r * .4), 40, 90, 1.0, .5, false, "poison_cloud")
		if c.t > c.d:
			clouds.remove_at(i)

func update_meteors(dt: float) -> void:
	for i in range(meteors.size() - 1, -1, -1):
		var m: Dictionary = meteors[i]
		m.t += dt
		if m.t >= m.d:
			var r: float = m.r if m.r > 0 else 125.0
			g.boom(m.x, m.y, r, m.dm if m.dm > 0 else 100.0, r >= 110, false)
			if m.st != null:
				for z in g.zs:
					if not z.dead and Vector2(z.x - m.x, z.y - m.y).length() < r:
						g.apply_st(z, m.st)
			meteors.remove_at(i)

func update_minions(dt: float) -> void:
	var P: Dictionary = g.P
	for i in range(minions.size() - 1, -1, -1):
		var m: Dictionary = minions[i]
		if ab.get(m.k, 0) <= 0 or not m.has("p") or m.q >= m.n:
			minions.remove_at(i)
			continue
		m.t += dt
		var slot: float = float(m.q) / maxf(1.0, m.n) * TAU + m.t * .8
		var rad: float = pf(m.p, "rad", 80.0) * 1.3
		var tx: float = P.x + cos(slot) * rad
		var ty: float = P.y - 50 + sin(slot) * rad * .6 - 10.0 * sin(m.t * 3.0)
		m.x += (tx - m.x) * minf(1.0, dt * 5.0)
		m.y += (ty - m.y) * minf(1.0, dt * 5.0)
		m.born += dt
		m.cd -= dt
		if m.chg > 0:
			m.chg -= dt
			if m.chg <= 0:
				m.cd = m.cdv
				var z: Variant = g.nearest_z(m.x, m.y, 520.0)
				if z != null:
					var a := atan2(z.y - 26 - m.y, z.x - m.x)
					var b := mk_pr(m.x, m.y, cos(a) * 560, sin(a) * 560, 560.0, 1.1, m.dm, int(pf(m.p, "pierce")), m.col, .9, m.mm, 1.0, m.k, m.p.get("st"))
					b.boom = pf(m.p, "boom")
					b.home = pf(m.p, "home")
					if pr.size() < 240:
						pr.append(b)
					Core.sfx("ping", .15)
			continue
		if m.cd <= 0 and m.born > .7:
			if g.nearest_z(m.x, m.y, 460.0) != null:
				m.chg = .45
			else:
				m.cd = .2

func update_mines(dt: float) -> void:
	for i in range(mines.size() - 1, -1, -1):
		var m: Dictionary = mines[i]
		m.t += dt
		var trig := false
		if m.t > .6:
			for z in g.zs:
				if not z.dead and Vector2(z.x - m.x, z.y - m.y).length() < 50:
					trig = true
					break
		if trig:
			g.boom_at(m.x, m.y, m.r, m.dm, m.st)
			for j in m.chain:
				var z2: Variant = g.nearest_z(m.x, m.y, 300.0)
				if z2 != null:
					g.bolt_fx(m.x, m.y, z2.x, z2.y - 30, .2, Color(.6, .9, 1))
					apply_hit(z2, m.dm * .7, null, 0, 0, true)
			mines.remove_at(i)
		elif m.t > 25:
			mines.remove_at(i)

func update_enemy_shots(dt: float) -> void:
	var P: Dictionary = g.P
	for i in range(enemy_shots.size() - 1, -1, -1):
		var s: Dictionary = enemy_shots[i]
		s.t += dt
		s.x += s.vx * dt
		s.y += s.vy * dt
		if Vector2(s.x - P.x, s.y - (P.y - 40)).length() < 30:
			g.hurt_player(s.dmg)
			g.puddle(s.x, s.y + 40)
			enemy_shots.remove_at(i)
		elif s.t > 2.2:
			g.puddle(s.x, s.y + 40)
			enemy_shots.remove_at(i)

# ---------- drawing
func draw_ground(c: Node2D) -> void:
	for z in gz:
		var u: float = z.t / z.d
		var col := Core.hexc(z.col, clampf(1.0 - u, 0, 1) * .35)
		c.draw_set_transform(Vector2(z.x, z.y), 0.0, Vector2(1, .5))
		c.draw_circle(Vector2.ZERO, z.r, col)
		if z.get("st") != null and z.st.has("fire"):
			c.draw_circle(Vector2.ZERO, z.r * .6, Color(1, .5, .1, clampf(1.0 - u, 0, 1) * .5))
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for cl in clouds:
		var u2: float = cl.t / cl.d
		c.draw_set_transform(Vector2(cl.x, cl.y), 0.0, Vector2(1, .55))
		c.draw_circle(Vector2.ZERO, cl.r, Core.hexc(cl.col, clampf(1.0 - u2 * u2, 0, 1) * .28))
		c.draw_arc(Vector2.ZERO, cl.r, 0, TAU, 40, Core.hexc(cl.col, clampf(1.0 - u2, 0, 1) * .6), 3.0)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for m in meteors:
		if m.t < 0:
			continue
		var u3: float = m.t / m.d
		c.draw_set_transform(Vector2(m.x, m.y), 0.0, Vector2(1, .6))
		c.draw_arc(Vector2.ZERO, m.r * (1.0 - u3 * .3), 0, TAU, 40, Color(1, .35, .2, .5 + u3 * .4), 3.0)
		c.draw_circle(Vector2.ZERO, m.r * u3, Color(1, .3, .1, .18))
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for mi in mines:
		var pl := .6 + .4 * sin(mi.t * 6.0)
		c.draw_set_transform(Vector2(mi.x, mi.y), 0.0, Vector2(1, .55))
		c.draw_circle(Vector2.ZERO, 15, Core.hexc(mi.col, .35 * pl))
		c.draw_circle(Vector2.ZERO, 4, Color.WHITE)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if aura_now > 0:
		c.draw_set_transform(Vector2(g.P.x, g.P.y), 0.0, Vector2(1, .6))
		c.draw_circle(Vector2.ZERO, aura_now, Color(aura_col.r, aura_col.g, aura_col.b, .08))
		c.draw_arc(Vector2.ZERO, aura_now, 0, TAU, 56, Color(aura_col.r, aura_col.g, aura_col.b, .5), 3.0)
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func draw_top(c: Node2D) -> void:
	for o in orbs:
		var col := Core.hexc(o.c)
		if o.kind == "drone":
			var t: Texture2D = Core.tex("i_drone")
			c.draw_texture_rect(t, Rect2(o.x - 20, o.y - 24, 40, 40), false)
			continue
		c.draw_set_transform(Vector2(o.x, o.y), o.a + 1.57, Vector2.ONE)
		var poly := PackedVector2Array([Vector2(0, -20), Vector2(7, 4), Vector2(0, 12), Vector2(-7, 4)])
		if o.kind == "staff":
			poly = PackedVector2Array([Vector2(0, -26), Vector2(5, 0), Vector2(0, 22), Vector2(-5, 0)])
		c.draw_colored_polygon(poly, Color(.87, .96, 1))
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for b in pr:
		if b.ret:
			c.draw_set_transform(Vector2(b.x, b.y), b.t * 18.0, Vector2.ONE)
			var s2: float = 38.0 * b.size
			c.draw_texture_rect(Core.tex("i_boomerang_blade"), Rect2(-s2 / 2, -s2 / 2, s2, s2), false)
			c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			c.draw_circle(Vector2(b.x, b.y), 4.5 * b.size, Color.WHITE)
	for m in minions:
		var ch: float = 1.0 - m.chg / .45 if m.chg > 0 else 0.0
		var bob := sin(m.t * 4.0) * 2.0
		var bn := minf(1.0, m.born / .5)
		var rs := (6.0 + 4.0 * ch) * (.4 + .6 * bn)
		c.draw_circle(Vector2(m.x, m.y + bob), rs, Color(1, 1, 1))
		c.draw_circle(Vector2(m.x, m.y + bob), rs * .58, Core.hexc(m.col))
	for w in gw:
		var pulse := 1.0 + .1 * sin(w.t * 10.0)
		c.draw_circle(Vector2(w.x, w.y - 10), 34 * pulse, Color(0, 0, 0, .85))
		c.draw_circle(Vector2(w.x, w.y - 10), 44 * pulse, Color(.25, 0, .5, .3))

func draw_add(a: Node2D) -> void:
	for b in pr:
		var sz: float = 36.0 * b.size
		var col := Core.hexc(b.col, .75)
		a.draw_texture_rect(g.glow_tex(), Rect2(b.x - sz, b.y - sz, sz * 2, sz * 2), false, col)
	for o in orbs:
		a.draw_texture_rect(g.glow_tex(), Rect2(o.x - 30, o.y - 30, 60, 60), false, Core.hexc(o.c, .8))
	for m in minions:
		var ch: float = 1.0 - m.chg / .45 if m.chg > 0 else 0.0
		var gs := 56.0 + 70.0 * ch
		a.draw_texture_rect(g.glow_tex(), Rect2(m.x - gs / 2, m.y - gs / 2, gs, gs), false, Core.hexc(m.col, .6 + .3 * ch))
	for mi in mines:
		a.draw_texture_rect(g.glow_tex(), Rect2(mi.x - 26, mi.y - 14, 52, 28), false, Core.hexc(mi.col, .5))
	for z in gz:
		if z.get("st") != null and z.st.has("fire"):
			var u: float = z.t / z.d
			var n := clampi(int(z.r / 7.0), 4, 11)
			for q in n:
				var sd: float = z.x * .071 + q * 12.9898
				var ox: float = sin(sd) * z.r * .8
				var oy: float = cos(sd * 1.7) * z.r * .22
				var fl := .75 + .25 * sin(g.anim_t * (9.0 + q % 4) + sd)
				var h: float = (44.0 + (q % 3) * 14.0) * fl * (1.0 - u * .5)
				a.draw_texture_rect(g.glow_tex(), Rect2(z.x + ox - h * .35, z.y + oy - h, h * .7, h), false, Color(1, .55, .15, (1.0 - u) * .8))
