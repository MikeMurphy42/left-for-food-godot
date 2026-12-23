extends RefCounted
# RIG: paper-doll zombies (ported from zrig.js). 6 types, 3 views, walk / attack / fall poses, lost limbs, blood stains.

const CH := ["worker", "scientist", "suit", "runner", "brute", "boss"]
const TH := {"worker": 104.0, "scientist": 108.0, "suit": 116.0, "runner": 108.0, "brute": 150.0, "boss": 210.0}
var GR := {}
var TREES := {}

func _init() -> void:
	var fb := tree_fb()
	TREES["f"] = fb
	TREES["b"] = tree_fb()
	TREES["s"] = {"n": "hips", "pv": [.5, .5], "kids": [
		{"n": "legU_d", "at": [.5, .85], "pv": [.5, .06], "j": "hpL", "back": 1, "lim": "legL", "kids": [{"n": "legL_d", "at": [.5, .92], "pv": [.5, .05], "j": "knL"}]},
		{"n": "legU", "at": [.5, .85], "pv": [.5, .06], "j": "hpR", "back": 1, "lim": "legR", "kids": [{"n": "legL", "at": [.5, .92], "pv": [.5, .05], "j": "knR"}]},
		{"n": "torso", "at": [.5, .12], "pv": [.5, .95], "j": "lean", "kids": [
			{"n": "armU_d", "at": [.5, .13], "pv": [.5, .08], "j": "shL", "back": 1, "lim": "armL", "kids": [{"n": "armF_d", "at": [.5, .92], "pv": [.5, .06], "j": "elL"}]},
			{"n": "head", "at": [.55, .04], "pv": [.45, .93], "j": "headR"},
			{"n": "armU", "at": [.5, .13], "pv": [.5, .08], "j": "shR", "lim": "armR", "kids": [{"n": "armF", "at": [.5, .92], "pv": [.5, .06], "j": "elR"}]},
		]},
	]}
	for c in CH:
		GR[c] = {}
		for v in ["f", "s", "b"]:
			var bb := bounds(c, v)
			GR[c][v] = {"top": bb.position.y, "bot": bb.end.y}

func tree_fb() -> Dictionary:
	return {"n": "hips", "pv": [.5, .5], "kids": [
		{"n": "legU", "at": [.3, .85], "pv": [.5, .06], "j": "hpR", "back": 1, "lim": "legR", "kids": [{"n": "legL", "at": [.5, .92], "pv": [.5, .05], "j": "knR"}]},
		{"n": "legU", "at": [.7, .85], "pv": [.5, .06], "j": "hpL", "back": 1, "mir": 1, "lim": "legL", "kids": [{"n": "legL", "at": [.5, .92], "pv": [.5, .05], "j": "knL", "mir": 1}]},
		{"n": "torso", "at": [.5, .12], "pv": [.5, .95], "j": "lean", "kids": [
			{"n": "head", "at": [.5, .04], "pv": [.5, .93], "j": "headR"},
			{"n": "armU", "at": [.1, .13], "pv": [.5, .08], "j": "shR", "lim": "armR", "kids": [{"n": "armF", "at": [.5, .92], "pv": [.5, .06], "j": "elR"}]},
			{"n": "armU", "at": [.9, .13], "pv": [.5, .08], "j": "shL", "mir": 1, "lim": "armL", "kids": [{"n": "armF", "at": [.5, .92], "pv": [.5, .06], "j": "elL", "mir": 1}]},
		]},
	]}

func img(ch: String, v: String, n: String) -> Texture2D:
	return Core.tex("zr/%s_%s_%s" % [ch, v, n])

# bounding box of the idle pose at scale 1, relative to the hips pivot
func bounds(ch: String, v: String) -> Rect2:
	var acc := {"x0": 1e9, "y0": 1e9, "x1": -1e9, "y1": -1e9}
	box_walk(ch, v, TREES[v], pose_of(v, "idle", 0.0, 0.0), Transform2D.IDENTITY, acc)
	return Rect2(acc.x0, acc.y0, acc.x1 - acc.x0, acc.y1 - acc.y0)

func box_walk(ch: String, v: String, nd: Dictionary, P: Dictionary, xf: Transform2D, acc: Dictionary) -> void:
	var t := img(ch, v, nd.n)
	if t == null:
		return
	var sz := t.get_size()
	var xn := xf
	if nd.has("mir"):
		xn = xf * Transform2D(Vector2(-1, 0), Vector2(0, 1), Vector2.ZERO)
	for c in [Vector2(0, 0), Vector2(sz.x, 0), Vector2(0, sz.y), sz]:
		var p: Vector2 = xn * (c - Vector2(nd.pv[0] * sz.x, nd.pv[1] * sz.y))
		acc.x0 = minf(acc.x0, p.x)
		acc.x1 = maxf(acc.x1, p.x)
		acc.y0 = minf(acc.y0, p.y)
		acc.y1 = maxf(acc.y1, p.y)
	for k in nd.get("kids", []):
		var kt := img(ch, v, k.n)
		if kt == null:
			continue
		var a: float = P.get(k.j, 0.0) if k.has("j") else 0.0
		var kx := xf * Transform2D(deg_to_rad(a), Vector2((-nd.pv[0] + k.at[0]) * sz.x, (-nd.pv[1] + k.at[1]) * sz.y))
		box_walk(ch, v, k, P, kx, acc)

func pose_of(v: String, anim: String, t: float, a: float) -> Dictionary:
	var ph := t * TAU
	var s := sin(ph)
	var c := cos(ph)
	var P := {"lean": 0.0, "headR": 0.0, "shR": 0.0, "elR": 0.0, "shL": 0.0, "elL": 0.0, "hpR": 0.0, "knR": 0.0, "hpL": 0.0, "knL": 0.0, "bob": 0.0}
	if anim == "idle":
		P.lean = 5.0 if v == "s" else 0.0
		P.shR = -70.0 if v == "s" else 12.0
		P.shL = -64.0 if v == "s" else -12.0
		P.elR = -14.0 if v == "s" else 6.0
		P.elL = -14.0 if v == "s" else -6.0
		P.bob = s * .8
		return P
	var q := sin(minf(1.0, a) * 3.14) if a > 0 else 0.0
	if v == "s":
		P.hpR = s * 26
		P.hpL = -s * 26
		P.knR = maxf(0.0, 14 + 20 * c)
		P.knL = maxf(0.0, 14 - 20 * c)
		P.lean = 7 + s * 1.5
		P.headR = -5 - s * 2
		P.bob = -absf(s) * 3.5
		P.shR = -74 + 10 * s - q * 34
		P.shL = -66 - 10 * s - q * 34
		P.elR = -12 - q * 12
		P.elL = -12 - q * 12
		P.lean += q * 9
	else:
		P.hpR = s * 9
		P.hpL = -s * 9
		P.knR = maxf(0.0, -s * 12)
		P.knL = maxf(0.0, s * 12)
		P.lean = s * 2.5
		P.headR = -s * 3
		P.bob = -absf(s) * 4
		P.shR = 16 + 7 * c + q * 40
		P.shL = -16 - 7 * c - q * 40
		P.elR = 10 + q * 25
		P.elL = -10 - q * 25
	return P

func dead_pose(v: String, u: float) -> Dictionary:
	var e := 1.0 - pow(1.0 - minf(1.0, u), 3.0)
	return {"lean": -4 * e, "headR": -12 * e, "shR": (-20.0 if v == "s" else 55.0) * e, "elR": 18 * e, "shL": (30.0 if v == "s" else -60.0) * e, "elL": -18 * e, "hpR": 12 * e, "knR": 18 * e, "hpL": -10 * e, "knL": 28 * e, "bob": 0.0}

func scale_of(ch: String) -> float:
	return TH[ch] / (GR[ch].f.bot - GR[ch].f.top)

# draw on canvas item c; feet at (x,y). o: {fall, dir, lost, stain, hit, bright, tint, alpha}
func draw(c: CanvasItem, x: float, y: float, ch: String, view: String, flip: int, anim: String, t: float, atk: float, o: Dictionary) -> void:
	var g: Dictionary = GR[ch][view]
	var sc := scale_of(ch)
	var P: Dictionary = dead_pose(view, o.fall) if o.has("fall") else pose_of(view, anim, t, atk)
	if o.get("hit", 0.0) > 0:
		P.lean -= 12 * o.hit
		P.headR -= 8 * o.hit
	var xf := Transform2D(0.0, Vector2(x, y))
	if o.has("fall"):
		var e := 1.0 - pow(1.0 - minf(1.0, o.fall), 3.0)
		var rot: float = e * deg_to_rad(88.0) * o.get("dir", 1) * flip * (1.0 if view == "s" else -1.0)
		xf = xf * Transform2D(rot, Vector2.ZERO)
	if view == "s":
		xf = xf * Transform2D(Vector2(float(flip), 0), Vector2(0, 1), Vector2.ZERO)
	var col := Color(1, 1, 1, o.get("alpha", 1.0))
	if o.get("bright", false):
		col = Color(2.4, 2.4, 2.4, col.a)
	elif o.has("tint"):
		col = o.tint
		col.a = o.get("alpha", 1.0)
	var root := xf * Transform2D(0.0, Vector2(0, -g.bot * sc + P.bob * sc))
	walk(c, ch, view, TREES[view], P, root, sc, o.get("lost", {}), o.get("stain", []), col)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func walk(c: CanvasItem, ch: String, v: String, nd: Dictionary, P: Dictionary, xf: Transform2D, sc: float, lost: Dictionary, stain: Array, col: Color) -> void:
	var t := img(ch, v, nd.n)
	if t == null:
		return
	var sz := t.get_size() * sc
	var kids: Array = nd.get("kids", [])
	for k in kids:
		if k.has("back"):
			kid(c, ch, v, k, P, xf, sc, lost, stain, col, nd, sz)
	var xn := xf
	if nd.has("mir"):
		xn = xf * Transform2D(Vector2(-1, 0), Vector2(0, 1), Vector2.ZERO)
	c.draw_set_transform_matrix(xn)
	c.draw_texture_rect(t, Rect2(-nd.pv[0] * sz.x, -nd.pv[1] * sz.y, sz.x, sz.y), false, col)
	if stain.size() > 0 and not nd.has("mir"):
		var base: String = nd.n.replace("_d", "")
		for st in stain:
			if st.p == base:
				var st_t := Core.tex(st.k)
				if st_t:
					var sw: float = st.s * sz.x
					var sh := sw * st_t.get_size().y / st_t.get_size().x
					c.draw_texture_rect(st_t, Rect2((-nd.pv[0] + .5 + st.ox) * sz.x - sw / 2, (-nd.pv[1] + .5 + st.oy) * sz.y - sh / 2, sw, sh), false, Color(col.r, col.g, col.b, .92 * col.a))
	for k in kids:
		if not k.has("back"):
			kid(c, ch, v, k, P, xf, sc, lost, stain, col, nd, sz)

func kid(c: CanvasItem, ch: String, v: String, k: Dictionary, P: Dictionary, xf: Transform2D, sc: float, lost: Dictionary, stain: Array, col: Color, par: Dictionary, psz: Vector2) -> void:
	if k.has("lim") and lost.has(k.lim):
		return
	var a: float = P.get(k.j, 0.0) if k.has("j") else 0.0
	var kx := xf * Transform2D(deg_to_rad(a), Vector2((-par.pv[0] + k.at[0]) * psz.x, (-par.pv[1] + k.at[1]) * psz.y))
	walk(c, ch, v, k, P, kx, sc, lost, stain, col)
