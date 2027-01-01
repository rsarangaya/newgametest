extends Node
# Game sounds, generated at start with ZzFX (zzfx.gd): no sound files. Each entry is a ZzFX parameter list
# (volume, randomness, frequency, attack, sustain, release, shape, shapeCurve, slide, deltaSlide, pitchJump, pitchJumpTime,
#  repeatTime, noise, modulation, bitCrush, delay, sustainVolume, decay, tremolo, filter); paste new ones from the ZzFX designer.
# filter (the last number): negative is a low-pass at that frequency, positive a high-pass.
# Sounds with variants get a few builds so repeats (footsteps) do not sound identical.

const Z := preload("res://scripts/zzfx.gd")

const SOUNDS := {
	"horn":   [0.55, 0, 233, 0.03, 0.55, 0.12, 2, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, -2600],      # the truck (the opening)
	"jump":   [0.5, 0.05, 320, 0, 0.04, 0.12, 0, 1.5, 12, 0, 0, 0, 0, 0, 0, 0, 0, 0.8, 0.02, 0, -1800],
	"land":   [0.9, 0.1, 90, 0, 0.02, 0.12, 4, 1, 0, 0, 0, 0, 0, 0.6, 0, 0, 0, 0.5, 0.03, 0, -600],
	"step":   [0.45, 0.25, 140, 0, 0, 0.05, 4, 1, 0, 0, 0, 0, 0, 0.8, 0, 0, 0, 0.4, 0.02, 0, -900],
	"slide":  [0.5, 0.05, 300, 0.02, 0.3, 0.25, 4, 1, -2, 0, 0, 0, 0, 1, 0, 0, 0, 0.6, 0.05, 0, -1400],
	"mantle": [0.45, 0.05, 180, 0.01, 0.05, 0.1, 1, 1, 6, 0, 0, 0, 0, 0.3, 0, 0, 0, 0.7, 0.02, 0, -1200],
	"climb":  [0.35, 0.1, 220, 0, 0.02, 0.05, 4, 1, 0, 0, 0, 0, 0.07, 0.5, 0, 0, 0, 0.6, 0, 0, -1500],
	"kick":   [0.6, 0.05, 200, 0, 0.03, 0.15, 2, 1, 20, 0, 0, 0, 0, 0.2, 0, 0, 0, 0.8, 0.02, 0, -2000],
	"launch": [0.7, 0.02, 150, 0.02, 0.2, 0.3, 0, 1, 18, 0, 0, 0, 0, 0, 10, 0, 0, 0.8, 0.05, 0, 0],
	"cash":   [0.5, 0, 1200, 0, 0.04, 0.18, 1, 1, 0, 0, 400, 0.06, 0, 0, 0, 0, 0, 0.8, 0.02],
	"hurt":   [0.7, 0.1, 140, 0, 0.05, 0.2, 2, 2, -6, 0, 0, 0, 0, 0.4, 0, 0, 0, 0.7, 0.03, 0, -900],
	"dead":   [0.9, 0.05, 220, 0.02, 0.3, 0.6, 2, 1.5, -3, 0, 0, 0, 0, 0.2, 0, 0.2, 0, 0.6, 0.1, 0, -700],
	"levelup": [0.6, 0, 520, 0.02, 0.25, 0.35, 0, 1, 0, 0, 260, 0.08, 0.12, 0, 0, 0, 0, 0.8, 0.02, 0, -3000],
	"block":  [0.7, 0.05, 900, 0, 0.02, 0.12, 2, 1, -4, 0, 0, 0, 0, 0.5, 0, 0, 0, 0.6, 0.02, 0, -4000],
	"splash": [0.7, 0.3, 400, 0.01, 0.1, 0.4, 4, 1, -1, 0, 0, 0, 0, 1, 0, 0, 0, 0.5, 0.05, 0, -2500],
	# menus: a soft tick on hover, a bright two-note confirm, a falling back/cancel blip
	"ui_hover":   [0.25, 0, 1600, 0, 0.005, 0.03, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0.6, 0.01, 0, -5000],
	"ui_confirm": [0.45, 0, 880, 0, 0.03, 0.12, 0, 1, 0, 0, 440, 0.04, 0, 0, 0, 0, 0, 0.7, 0.02, 0, -4000],
	"ui_back":    [0.4, 0, 660, 0, 0.03, 0.1, 0, 1, -8, 0, 0, 0, 0, 0, 0, 0, 0, 0.7, 0.02, 0, -3500],
	# the guild's appraisal crystal: a rising shimmer while it reads you, a burst when it flares (A and S grades)
	"crystal":    [0.45, 0, 660, 0.4, 0.8, 0.9, 0, 1, 0, 0, 220, 0.2, 0.15, 0, 0, 0, 0.1, 0.6, 0.1, 0.2, -2000],
	"flare":      [0.8, 0.1, 180, 0.01, 0.25, 0.9, 4, 1, 0, 0, 0, 0, 0, 0.7, 0, 0, 0.08, 0.6, 0.15, 0, -800],
	# shops: coins into a till (buy), a bright coin drop (sell), a low dull buzz (refused: not enough gold, nothing to sell)
	"buy":        [0.5, 0, 1050, 0, 0.04, 0.2, 1, 1, 0, 0, 520, 0.05, 0.07, 0, 0, 0, 0.04, 0.8, 0.03, 0, -5000],
	"sell":       [0.45, 0, 1500, 0, 0.03, 0.16, 1, 1, -6, 0, -420, 0.05, 0.06, 0, 0, 0, 0.03, 0.7, 0.02, 0, -5000],
	"refused":    [0.5, 0, 150, 0, 0.05, 0.16, 2, 1, -3, 0, -50, 0.06, 0, 0.05, 0, 0, 0, 0.7, 0.02, 0, -1500],
	# the church: a soft bell for a healing, a rising two-note blessing for returned points
	"chime":      [0.7, 0, 1046, 0.005, 0.12, 0.9, 0, 1, 0, 0, 392, 0.1, 0, 0, 0, 0, 0.12, 0.6, 0.15, 0.08, -4500],      # (the low-pass must stay under about 5500: above it the filter blows up)
	"blessing":   [0.7, 0, 523, 0.01, 0.3, 1.1, 0, 1, 0, 0, 262, 0.18, 0.22, 0, 0, 0, 0.14, 0.65, 0.2, 0.1, -5000],
	"door":       [0.6, 0.05, 95, 0.01, 0.06, 0.25, 1, 1, -1, 0, 0, 0, 0, 0.5, 0, 0, 0.04, 0.6, 0.05, 0, -700],
	"clang":      [0.45, 0.05, 1300, 0, 0.01, 0.25, 2, 1, 0, 0, 0, 0, 0, 0.2, 40, 0, 0, 0.5, 0.06, 0, 0],
	# combat: a sword whoosh, a meaty hit, a heavy slam, the parry ring and the perfect-dodge swell
	"swing":      [0.35, 0.1, 500, 0.01, 0.03, 0.12, 4, 1, -25, 0, 0, 0, 0, 1.2, 0, 0, 0, 0.5, 0.02, 0, 1800],
	"hit":        [0.7, 0.1, 160, 0, 0.03, 0.16, 2, 1.5, -8, 0, 0, 0, 0, 0.7, 0, 0, 0, 0.6, 0.02, 0, -1600],
	"slam":       [0.9, 0.05, 70, 0.01, 0.15, 0.6, 4, 1, -2, 0, 0, 0, 0, 0.9, 0, 0, 0.05, 0.5, 0.1, 0, -500],
	"parry":      [0.6, 0, 1400, 0, 0.02, 0.4, 1, 1, 0, 0, 700, 0.03, 0, 0, 30, 0, 0.05, 0.6, 0.1, 0, 0],
	"slowmo":     [0.5, 0, 300, 0.05, 0.2, 0.5, 0, 1, -6, 0, 0, 0, 0, 0, 0, 0, 0.1, 0.6, 0.1, 0.3, -2000],
	"bell":       [0.75, 0, 392, 0.005, 0.25, 1.8, 1, 1, 0, 0, 196, 0.1, 0, 0, 0, 0, 0.16, 0.7, 0.25, 0.12, -4200],      # M4.8b: the pilgrim shrine's bell
	"sob":        [0.3, 0.1, 440, 0.05, 0.14, 0.35, 0, 1, -3, 0, -40, 0.16, 0.18, 0, 6, 0, 0, 0.6, 0.06, 0.35, -1800],      # M4.7b: a child crying at the well
	"tame":       [0.55, 0, 700, 0.03, 0.3, 0.5, 0, 1, 0, 0, 350, 0.1, 0.1, 0, 0, 0, 0.12, 0.7, 0.1, 0.25, -3500],
	"cry":        [1.0, 0.1, 110, 0.05, 0.35, 0.5, 2, 1.5, -1, 0, 0, 0, 0, 0.6, 0, 0.1, 0, 0.7, 0.1, 0.2, -800],
	# the whip: the lash cutting the air, and the crack when it is out at full length
	"whip_whoosh": [0.4, 0.1, 420, 0.03, 0.06, 0.2, 4, 1, -14, 0, 0, 0, 0, 1.4, 0, 0, 0, 0.55, 0.03, 0, 2400],
	"whip_crack":  [0.9, 0.05, 2600, 0, 0.004, 0.09, 4, 2, -70, 0, 0, 0, 0, 2.2, 0, 0.15, 0, 0.5, 0.01, 0, 1800],
	# MX.2: the new species (the boar's grunt and hoofbeats, the hobgoblin's bark and shield, the archer's yip and bow, the orc's roar and heave, the giant)
	"boar_grunt":  [0.8, 0.12, 120, 0.02, 0.12, 0.18, 2, 1.6, -4, 0, -40, 0.06, 0.09, 0.3, 0, 0, 0, 0.7, 0.03, 0, -900],
	"boar_charge": [0.8, 0.1, 85, 0.03, 0.4, 0.25, 4, 1, 0, 0, 0, 0, 0.11, 0.9, 0, 0, 0, 0.8, 0.05, 0.5, -700],
	"hob_bark":    [0.8, 0.1, 210, 0.01, 0.08, 0.14, 2, 1.8, -9, 0, 60, 0.05, 0, 0.3, 0, 0.05, 0, 0.7, 0.02, 0, -1800],
	"hob_clang":   [0.7, 0.05, 520, 0, 0.02, 0.22, 2, 1.4, -2, 0, 0, 0, 0, 0.3, 18, 0, 0, 0.5, 0.05, 0, -3500],
	"gob_yip":     [0.55, 0.15, 520, 0.01, 0.05, 0.1, 2, 1.5, 12, 0, 0, 0, 0, 0.2, 0, 0, 0, 0.6, 0.02, 0, -2500],
	"bow_twang":   [0.5, 0.05, 260, 0, 0.01, 0.2, 2, 2.5, -18, 0, 0, 0, 0, 0, 0, 0, 0, 0.6, 0.03, 0, -2000],
	"orc_roar":    [1.0, 0.08, 90, 0.08, 0.45, 0.5, 2, 1.7, -0.6, 0, 0, 0, 0, 0.7, 0, 0.12, 0, 0.8, 0.08, 0.25, -650],
	"orc_heave":   [0.9, 0.06, 130, 0.2, 0.3, 0.3, 2, 1.5, 2, 0, 0, 0, 0, 0.5, 0, 0.1, 0, 0.8, 0.05, 0.2, -800],
	"giant_roar":  [1.0, 0.05, 55, 0.15, 0.7, 0.9, 2, 1.8, -0.4, 0, 0, 0, 0, 0.8, 0, 0.1, 0.06, 0.8, 0.1, 0.3, -420],
	"giant_slam":  [1.0, 0.05, 40, 0.01, 0.25, 1.1, 4, 1, -1, 0, 0, 0, 0, 1.2, 0, 0, 0.08, 0.5, 0.2, 0, -320],
}
const VARIANTS := {"step": 4, "land": 2, "climb": 2}

var bank := {}
var voices: Array[AudioStreamPlayer] = []
var next := 0
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.seed = 5
	for name in SOUNDS:
		var list: Array = []
		for k in VARIANTS.get(name, 1):
			list.append(Z.build(SOUNDS[name], rng))
		bank[name] = list
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		voices.append(p)

func play(name: String, volume_db := 0.0, pitch := 1.0) -> void:
	if not bank.has(name):
		return
	var list: Array = bank[name]
	var p := voices[next]
	next = (next + 1) % voices.size()
	p.stream = list[rng.randi() % list.size()]
	p.volume_db = volume_db
	p.bus = &"Effects"                 # the options' effects volume (settings.gd makes the bus)
	p.pitch_scale = pitch
	p.play()
