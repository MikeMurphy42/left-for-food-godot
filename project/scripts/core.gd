extends Node
# CORE: shared data, profiles + saves, sound, music. (Autoload "Core")

const VERSION := "godot 0.1"
const DIFFS := {
	"easy": {"nm": "Easy", "hp": .9, "dmg": .8, "spd": .95, "spawn": 1.0, "gold": 1.0, "ds": "Slower, weaker zombies. Good for kids."},
	"normal": {"nm": "Normal", "hp": 1.9, "dmg": 2.1, "spd": 1.1, "spawn": 1.6, "gold": 1.0, "ds": "The intended challenge. Upgrades matter."},
	"hard": {"nm": "Hard", "hp": 2.3, "dmg": 2.2, "spd": 1.15, "spawn": 1.8, "gold": 1.25, "ds": "Tough and crowded. +25% gold."},
	"nightmare": {"nm": "Nightmare", "hp": 3.2, "dmg": 3.0, "spd": 1.22, "spawn": 2.3, "gold": 1.5, "ds": "Brutal. +50% gold."},
}
# main magic (the auto-aim attack): name, cooldown, damage, colour, icon, price, text
const MM := {
	"bolt": {"nm": "Magic Bolt", "cd": .55, "dmg": 14.0, "col": "#c9a0ff", "ic": "i_orbit_spears", "price": 0, "ds": "Fast glowing bolt at the nearest zombie. Lv3 and Lv5 add a bolt."},
	"voltage": {"nm": "Voltage", "cd": 2.2, "dmg": 34.0, "col": "#7be8ff", "ic": "i_lightning", "price": 150, "ds": "A piercing laser beam that cuts through every zombie in a line."},
	"lightning": {"nm": "Lightning", "cd": 1.3, "dmg": 26.0, "col": "#ffe96b", "ic": "lightning_a", "price": 200, "ds": "Chain lightning that jumps from zombie to zombie."},
	"fireball": {"nm": "Fireball", "cd": 1.9, "dmg": 40.0, "col": "#ff8a3d", "ic": "i_pipe_bomb", "price": 250, "ds": "A slow fireball that explodes and sets zombies on fire."},
	"implosion": {"nm": "Implosion", "cd": 4.6, "dmg": 8.0, "col": "#a35bff", "ic": "i_perk_magnet", "price": 350, "ds": "A black vortex that drags zombies into a pile. Follow it with Explosion!"},
	"explosion": {"nm": "Explosion", "cd": 3.4, "dmg": 70.0, "col": "#ff5a3a", "ic": "i_perk_damage", "price": 350, "ds": "A huge blast on the thickest crowd. 50% stronger right after an Implosion."},
}
const MM_ORDER := ["bolt", "voltage", "lightning", "fireball", "implosion", "explosion"]
# zombie types: height, hp, speed, radius, damage, first wave, name, sprite style
const ZT := {
	"worker": {"h": 104, "hp": 1.0, "spd": 1.0, "r": 17, "dmg": 1.0, "w": 1, "nm": "Worker", "sheet": "walk_zombie_worker"},
	"scientist": {"h": 100, "hp": .8, "spd": 1.35, "r": 15, "dmg": .8, "w": 1, "nm": "Scientist", "sheet": "walk_zombie_scientist"},
	"suit": {"h": 118, "hp": 3.5, "spd": .75, "r": 22, "dmg": 1.5, "w": 2, "nm": "Suit", "sheet": "walk_zombie_suit"},
	"runner": {"h": 96, "hp": .7, "spd": 1.9, "r": 15, "dmg": .8, "w": 2, "nm": "Runner", "gem": "runner"},
	"bloater": {"h": 106, "hp": 2.6, "spd": .65, "r": 26, "dmg": 1.1, "w": 3, "nm": "Bloater", "gem": "bloater"},
	"nurse": {"h": 98, "hp": 1.3, "spd": 1.0, "r": 16, "dmg": .9, "w": 3, "nm": "Nurse", "gem": "nurse"},
	"riot": {"h": 112, "hp": 3.2, "spd": .75, "r": 21, "dmg": 1.2, "w": 4, "nm": "Riot", "gem": "riot"},
	"spitter": {"h": 100, "hp": 1.1, "spd": .9, "r": 16, "dmg": 1.0, "w": 5, "nm": "Spitter", "gem": "spitter"},
	"fireman": {"h": 112, "hp": 2.2, "spd": .85, "r": 20, "dmg": 1.2, "w": 5, "nm": "Fireman", "gem": "fireman"},
	"brute": {"h": 134, "hp": 4.5, "spd": .55, "r": 28, "dmg": 1.8, "w": 7, "nm": "Brute", "gem": "brute"},
	"vampire": {"h": 104, "hp": 1.6, "spd": 1.1, "r": 16, "dmg": 1.1, "w": 3, "nm": "Vampire", "anim": "vampire"},
	"vlord": {"h": 130, "hp": 4.2, "spd": .9, "r": 22, "dmg": 1.5, "w": 8, "nm": "Vampire Lord", "anim": "vlord"},
	"ghoul": {"h": 92, "hp": .9, "spd": 1.7, "r": 14, "dmg": .8, "w": 4, "nm": "Ghoul", "anim": "ghoul"},
	"werewolf": {"h": 128, "hp": 3.4, "spd": 1.2, "r": 24, "dmg": 1.4, "w": 6, "nm": "Werewolf", "anim": "werewolf"},
	"wraith": {"h": 108, "hp": 1.3, "spd": 1.15, "r": 16, "dmg": 1.0, "w": 6, "nm": "Wraith", "anim": "wraith"},
	"bats": {"h": 58, "hp": .45, "spd": 2.5, "r": 12, "dmg": .7, "w": 5, "nm": "Bats", "gem": "bats"},
	"boss": {"h": 235, "hp": 1.0, "spd": 1.0, "r": 40, "dmg": 1.0, "w": 0, "nm": "Boss", "gem": "boss"},
}
const PERKS := {
	"hp": {"nm": "Vitality", "ds": "+10% max health per level", "base": 80, "max": 6, "ic": "i_perk_health"},
	"dmg": {"nm": "Intelligence", "ds": "+5% damage per level", "base": 100, "max": 5, "ic": "i_perk_damage"},
	"magic": {"nm": "Arcane Effuse", "ds": "+3% spell size per level", "base": 110, "max": 4, "ic": "i_orbit_spears"},
	"cd": {"nm": "Fast Casting", "ds": "-2% cooldowns per level", "base": 120, "max": 5, "ic": "i_perk_speed"},
	"res": {"nm": "Resistance", "ds": "-5% damage taken per level", "base": 110, "max": 4, "ic": "i_perk_health"},
	"xp": {"nm": "Mana Refining", "ds": "+3% XP per level", "base": 90, "max": 6, "ic": "i_perk_magnet"},
	"spd": {"nm": "Haste", "ds": "+5% move speed per level", "base": 90, "max": 4, "ic": "i_perk_speed"},
	"magnet": {"nm": "Explorer", "ds": "+10% pickup range per level", "base": 70, "max": 5, "ic": "i_perk_magnet"},
	"luck": {"nm": "Gold Luck", "ds": "+8% gold after each run", "base": 90, "max": 12, "ic": "i_gold_coin"},
}
const ARTS := [
	{"id": "cd", "nm": "Quick Cast Staff", "ds": "All spell cooldowns -10%", "ic": "i_lightning", "c": "#ffe96b"},
	{"id": "num", "nm": "Magic Mirror", "ds": "+1 projectile / blade / strike on every spell", "ic": "i_orbit_spears", "c": "#9fe8ff"},
	{"id": "size", "nm": "Giant's Ring", "ds": "All spells +12% bigger", "ic": "i_shield_ring", "c": "#b49bff"},
	{"id": "dmg", "nm": "Power Rune", "ds": "+20% spell damage", "ic": "i_perk_damage", "c": "#ff6a6a"},
	{"id": "hp", "nm": "Ogre Elixir", "ds": "+40 max HP and heal 40", "ic": "i_perk_health", "c": "#7dff9b"},
	{"id": "spd", "nm": "Magic Broom", "ds": "+10% move speed", "ic": "i_perk_speed", "c": "#59b8ff"},
	{"id": "mag", "nm": "Mana Magnet", "ds": "Pick up from much farther away", "ic": "i_perk_magnet", "c": "#d68bff"},
	{"id": "heal", "nm": "Healing Spring", "ds": "Heal 60% of your HP now", "ic": "i_medkit", "c": "#7dff9b"},
]
const ACH := [
	{"id": "k50", "nm": "First Blood", "ds": "Kill 50 zombies", "goal": 50, "s": "kills", "gold": 50},
	{"id": "k500", "nm": "Zombie Slayer", "ds": "Kill 500 zombies", "goal": 500, "s": "kills", "gold": 200},
	{"id": "k2500", "nm": "Exterminator", "ds": "Kill 2500 zombies", "goal": 2500, "s": "kills", "gems": 2},
	{"id": "t3", "nm": "Still Breathing", "ds": "Survive 3:00", "goal": 180, "s": "best", "gold": 100},
	{"id": "t6", "nm": "Night Owl", "ds": "Survive 6:00", "goal": 360, "s": "best", "gold": 300},
	{"id": "t10", "nm": "Dawn Breaker", "ds": "Survive 10:00", "goal": 600, "s": "best", "gems": 2},
	{"id": "r5", "nm": "Wrecking Crew", "ds": "Raze 5 buildings", "goal": 5, "s": "razed", "gold": 100},
	{"id": "r25", "nm": "Demolition Man", "ds": "Raze 25 buildings", "goal": 25, "s": "razed", "gems": 1},
	{"id": "l10", "nm": "Getting Strong", "ds": "Reach level 10 in a run", "goal": 10, "s": "maxLevel", "gold": 120},
	{"id": "l20", "nm": "Powered Up", "ds": "Reach level 20 in a run", "goal": 20, "s": "maxLevel", "gems": 1},
	{"id": "e1", "nm": "Mutation", "ds": "Evolve a spell", "goal": 1, "s": "evolves", "gems": 1},
	{"id": "e5", "nm": "Mutation Control", "ds": "Evolve 5 times", "goal": 5, "s": "evolves", "gold": 400},
	{"id": "g2k", "nm": "Scavenger", "ds": "Earn 2000 gold in total", "goal": 2000, "s": "gold", "gems": 1},
	{"id": "c5", "nm": "Lucky Streak", "ds": "Open 5 crates", "goal": 5, "s": "crates", "gold": 200},
	{"id": "run10", "nm": "Veteran", "ds": "Play 10 runs", "goal": 10, "s": "runs", "gold": 150},
	{"id": "st1", "nm": "Out of Gary", "ds": "Finish the story", "goal": 1, "s": "wins", "gems": 3},
]
const STOPS := [
	{"nm": "Steel Yard Lot", "ty": "hold", "t": 60, "wave": 2, "tag": "HOLD OUT", "ground": "LFF_Ground1_v1", "stage": "LFF_Story_Stage1_v1", "intro": ["Night shift. The buses just left without you.", "DISPATCH: \"I hear you, kid. Hold that spot for 60 seconds while I lock your signal.\""], "outro": ["DISPATCH: \"Got you. Head for the bus depot, there might be a ride.\""]},
	{"nm": "Gary Bus Depot", "ty": "journey", "goal": 7000, "wave": 3, "tag": "JOURNEY", "ground": "LFF_Ground2_v1", "stage": "LFF_Story_Stage2_v1", "intro": ["Walk through the depot and find that bus.", "DISPATCH: \"Keep moving. Standing still gets you eaten.\""], "outro": ["The last bus is empty. Someone planned this."]},
	{"nm": "St. Luke Hospital", "ty": "boss", "hp": 1.0, "wave": 4, "tag": "BOSS HUNT", "ground": "LFF_Ground3_v1", "stage": "LFF_Story_Stage3_v1", "intro": ["The hospital. The goo came from here.", "DISPATCH: \"Something big is walking around in there. Find it. Follow the arrow.\""], "outro": ["The scientist runs off, still growing. He is not done."]},
	{"nm": "Skyway Overpass", "ty": "journey", "goal": 9000, "wave": 5, "tag": "JOURNEY", "ground": "LFF_Ground4_v1", "stage": "LFF_Story_Stage4_v1", "intro": ["The highway out of town. Runners and spitters.", "DISPATCH: \"Reach the next exit. Do not stop for the noise.\""], "outro": ["You made it off the Skyway. The mall is ahead."]},
	{"nm": "Calumet Mall", "ty": "horde", "t": 60, "wave": 6, "tag": "EXPLOSIVE HORDE", "ground": "LFF_Ground5_v1", "stage": "LFF_Story_Stage5_v1", "intro": ["The mall. Something is rattling the doors.", "DISPATCH: \"Bloaters and runners. Pop them early. Hold 60 seconds.\""], "outro": ["The doors hold. Barely. Time to end this at the lab."]},
	{"nm": "Ironlake Lab", "ty": "boss", "hp": 1.8, "wave": 7, "tag": "FINAL BOSS", "ground": "LFF_Ground6_v1", "stage": "LFF_Story_Stage6_v1", "intro": ["The lab. Dr. Halloran, fully grown.", "DISPATCH: \"Take him down. The ferry leaves at dawn.\""], "outro": ["The Glow goes quiet. The lake is right there."]},
]
const NOTES := [
	"Memo: Batch 7 of the Glow is NOT approved for outdoor storage. - Dr. H.", "Dock log: 14 pallets of \"fertilizer\". Nobody told us it glows.",
	"Bus schedule: Evacuation 11:40 PM. Staff only. Do not announce.", "Scrawled on a wall: They KNEW. The buses were booked a week ago.",
	"Nurse Joy: Patients keep asking for the green juice. Please send help.", "Halloran tested it on himself. He says he feels amazing. He looks worse.",
	"Radio log: Skyway closed. Whatever is out there likes noise.", "A driver wrote: The Glow fades the farther you get from the lab. Keep moving.",
	"Mall PA tape: Sale on bloater repellent! Just kidding. Nobody was ready.", "Fireman Dale: Tell my wife the chili recipe is in the drawer.",
	"Freezer sticker: CURE. Do not drink. Dale, that means you.", "Halloran, last tape: I only wanted bigger tomatoes.",
]
const ENDINGS := [
	{"id": "burn", "nm": "DESTROY IT", "img": "LFF_Story_EndBurn_v1", "ds": "Burn the lab. The boat leaves. The Glow powers fade.", "txt": ["You torch the lab and the freezer with it.", "The ferry horn blows. Gary is quiet at last. Your hands stop glowing. You sleep the whole way across the lake."]},
	{"id": "cure", "nm": "TAKE THE CURE", "img": "LFF_Story_EndCure_v1", "ds": "Carry the cure to the city. Powers fade slowly.", "txt": ["You grab the frozen vials from the lab freezer.", "Across the lake, doctors wait with open doors. The Glow fades a little each day, and so do the zombies."]},
	{"id": "keep", "nm": "KEEP THE GLOW", "img": "LFF_Story_EndKeep_v1", "ds": "Stay powerful. Unlocks Hard+ and a golden hood.", "txt": ["You leave the cure on the shelf.", "The ferry sails without a glowing hero on board. You turn back toward Gary. The night is yours."]},
]

# ------------------------------------------------------------ data
var abil: Dictionary = {}
var tex_cache: Dictionary = {}
var save: Dictionary = {}
var prof: Dictionary = {"list": [{"id": "p1", "name": "Player 1"}], "cur": "p1"}
var set_music := true

func _ready() -> void:
	var f := FileAccess.open("res://data/abil.json", FileAccess.READ)
	if f:
		abil = JSON.parse_string(f.get_as_text())
	load_profiles()
	load_save()
	_init_audio()

func tex(n: String) -> Texture2D:
	if tex_cache.has(n):
		return tex_cache[n]
	var p := "res://art/%s.webp" % n
	var t: Texture2D = load(p) if ResourceLoader.exists(p) else null
	if t == null:
		p = "res://art/gem/%s.webp" % n
		t = load(p) if ResourceLoader.exists(p) else null
	if t == null:
		p = "res://art/x2/%s.webp" % n
		t = load(p) if ResourceLoader.exists(p) else null
	tex_cache[n] = t
	return t

# ------------------------------------------------------------ save / profiles
func def_save() -> Dictionary:
	return {"gold": 0, "gems": 0, "best": 0, "diff": "normal", "tut": 0, "set": {"music": true, "sfx": true, "gore": true, "shake": true, "vol": .7},
		"mw": {"bolt": 1}, "AB": {"lightning": 1}, "AL": {}, "MWL": {"bolt": 1}, "PK": {"hp": 0, "dmg": 0, "spd": 0, "magic": 0, "magnet": 0, "luck": 0, "cd": 0, "res": 0, "xp": 0},
		"ACH": {}, "ST": {"runs": 0, "kills": 0, "time": 0, "razed": 0, "maxLevel": 1, "evolves": 0, "gold": 0, "crates": 0, "wins": 0}, "notes": [], "story": 0, "hardplus": false, "mm": "bolt"}

func save_path() -> String:
	return "user://save_%s.json" % prof.cur

func load_profiles() -> void:
	if FileAccess.file_exists("user://profiles.json"):
		var d = JSON.parse_string(FileAccess.get_file_as_string("user://profiles.json"))
		if d is Dictionary and d.has("list") and d.list.size() > 0:
			prof = d

func save_profiles() -> void:
	var f := FileAccess.open("user://profiles.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(prof))

func load_save() -> void:
	save = def_save()
	if FileAccess.file_exists(save_path()):
		var d = JSON.parse_string(FileAccess.get_file_as_string(save_path()))
		if d is Dictionary:
			_merge(save, d)

func _merge(a: Dictionary, b: Dictionary) -> void:
	for k in b:
		if a.has(k) and a[k] is Dictionary and b[k] is Dictionary:
			_merge(a[k], b[k])
		else:
			a[k] = b[k]

func persist() -> void:
	var f := FileAccess.open(save_path(), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(save))
	# rolling backup (up to 3 recent) so a bad write never costs a whole save
	var f2 := FileAccess.open("user://backup_%s_%d.json" % [prof.cur, int(Time.get_unix_time_from_system() / 600) % 3], FileAccess.WRITE)
	if f2:
		f2.store_string(JSON.stringify(save))

func new_profile(nm: String) -> void:
	var id := "p%d" % (int(Time.get_unix_time_from_system()) % 100000000)
	prof.list.append({"id": id, "name": nm.substr(0, 14)})
	prof.cur = id
	save_profiles()
	load_save()

func pick_profile(id: String) -> void:
	prof.cur = id
	save_profiles()
	load_save()

func del_profile(id: String) -> void:
	if prof.list.size() < 2:
		return
	var nl := []
	for p in prof.list:
		if p.id != id:
			nl.append(p)
	prof.list = nl
	DirAccess.remove_absolute("user://save_%s.json" % id)
	if prof.cur == id:
		prof.cur = nl[0].id
	save_profiles()
	load_save()

func prof_name() -> String:
	for p in prof.list:
		if p.id == prof.cur:
			return p.name
	return "Player"

func diff() -> Dictionary:
	return DIFFS.get(save.diff, DIFFS.normal)

func check_ach() -> Array:
	var got := []
	for a in ACH:
		if save.ACH.has(a.id):
			continue
		var v: float = float(save.ST.get(a.s, 0)) if a.s != "best" else float(save.best)
		if v < a.goal:
			continue
		save.ACH[a.id] = 1
		save.gold += a.get("gold", 0)
		save.gems += a.get("gems", 0)
		got.append(a)
	return got

func hexc(h: String, a: float = 1.0) -> Color:
	var c := Color.WHITE
	if h.begins_with("rgb"):
		var p := h.substr(h.find("(") + 1, h.find(")") - h.find("(") - 1).split(",")
		if p.size() >= 3:
			c = Color(float(p[0]) / 255.0, float(p[1]) / 255.0, float(p[2]) / 255.0)
	elif h.begins_with("#"):
		c = Color.html(h)
	c.a = a
	return c

# ------------------------------------------------------------ audio
var sfx_streams: Dictionary = {}
var pool: Array = []
var pi := 0
var music: AudioStreamPlayer
var tracks := ["dusk-caravan", "black-glass-city-night", "gathering-storm", "urgent-marimba-beat", "quiet-strain-dread"]
var cur_track := ""

const SFXMAP := {
	"hit": ["imp_impact_punch_medium_000", 1.15], "kill": ["imp_impact_soft_heavy_000", 1.0], "gib": ["imp_impact_punch_heavy_000", .9],
	"boom": ["imp_impact_plate_heavy_000", .6], "zap": ["imp_impact_glass_light_000", 1.3], "shot": ["rpg_knife_slice", 1.2],
	"hurt": ["imp_impact_mining_000", .8], "gold": ["rpg_handle_coins", 1.1], "level": ["ui_confirmation_001", 1.0], "beep": ["ui_click_001", 1.0],
	"ping": ["imp_impact_metal_light_000", 1.4], "spit": ["imp_impact_wood_medium_000", .8], "plasma": ["imp_impact_bell_heavy_000", 1.2],
	"alarm": ["ui_bong_001", .7], "open": ["ui_open_001", 1.0], "close": ["ui_close_001", 1.0], "select": ["ui_select_001", 1.0], "drop": ["ui_drop_001", 1.0], "dash": ["imp_impact_generic_light_000", 1.6],
}

func _init_audio() -> void:
	for k in SFXMAP:
		var p := "res://snd/%s.ogg" % SFXMAP[k][0]
		if ResourceLoader.exists(p):
			sfx_streams[k] = load(p)
	for i in 14:
		var pl := AudioStreamPlayer.new()
		add_child(pl)
		pool.append(pl)
	music = AudioStreamPlayer.new()
	add_child(music)

func sfx(n: String, vol: float = 1.0) -> void:
	if not save.set.sfx or not sfx_streams.has(n):
		return
	var p: AudioStreamPlayer = pool[pi]
	pi = (pi + 1) % pool.size()
	p.stream = sfx_streams[n]
	p.pitch_scale = SFXMAP[n][1] * randf_range(.92, 1.08)
	p.volume_db = linear_to_db(clampf(vol * float(save.set.get("sv", 1.0)), 0.001, 1.0))
	p.play()

func play_music(i: int = -1) -> void:
	if not save.set.music:
		music.stop()
		return
	var nm: String = tracks[i if i >= 0 else randi() % tracks.size()]
	if i < 0 and save.set.has("track"):
		nm = save.set.track
	if nm == cur_track and music.playing:
		return
	var p := "res://music/m_%s.mp3" % nm
	if not ResourceLoader.exists(p):
		return
	var s: AudioStreamMP3 = load(p)
	s.loop = true
	music.stream = s
	music.volume_db = linear_to_db(maxf(.001, .35 * float(save.set.get("mv", 1.0))))
	music.play()
	cur_track = nm

func stop_music() -> void:
	music.stop()
	cur_track = ""
