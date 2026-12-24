extends RefCounted
# Cheat skills and the opening's words, as data (PLANS.md M4.6a). Pure: no nodes. The rolled skill is player.cheat ("" = none).
# A skill's numbers live in its entry; the code that uses one reads it with num(). The opening's lines and questions are here
# too (opening.gd only shows them), so M4.6e can remap the questions' class ids to skills in one place.

# the pool one skill is rolled from: one modest effect each, the flaw is flavour only
const POOL := {
	"appraisal": {"name": "Appraisal+", "effect": "See a monster's level, exact HP and possible drops.",
		"flaw": "Works on monsters only. Your own flaws stay a mystery."},
	"lucky": {"name": "Lucky Star", "effect": "Drop chances x1.25, and a 5% chance to crit for 1.5x.",
		"flaw": "Never works on coin tosses. Or queues. Or buses.",
		"drop_mult": 1.25, "crit": 0.05, "crit_mult": 1.5},
	"second_wind": {"name": "Second Wind", "effect": "Once per rest, a killing blow leaves you at 1 HP.",
		"flaw": "The second wind smells faintly of onions."},
	"beast": {"name": "Beast Affinity", "effect": "Tame chance +10 points (still 90% at most).",
		"flaw": "Cats remain completely unmoved.", "tame": 0.10},
	"haggler": {"name": "Haggler", "effect": "Shops charge you 10% less and pay you 10% more.",
		"flaw": "You must now say \"Is that your best price?\" in your head.", "buy": 0.9, "sell": 1.1},
	"green": {"name": "Green Thumb", "effect": "A picked herb gives 2 of them 25% of the time.",
		"flaw": "Your thumbs are actually a little green.", "double": 0.25},
}

static func has(id: String) -> bool:
	return POOL.has(id)

static func info(id: String) -> Dictionary:
	return POOL.get(id, {})

static func num(id: String, key: String, def: float) -> float:
	return float(info(id).get(key, def))

static func roll(rng: RandomNumberGenerator) -> String:
	var ids := POOL.keys()
	return str(ids[rng.randi() % ids.size()])

# the goddess's "cheat menu": everything on it is unavailable
const GRAND := [
	{"name": "Infinite Mana", "excuse": "Ah. Out of stock. Some wizard bought the whole supply and is now floating."},
	{"name": "Sword Saint", "excuse": "That one is reserved for a premium hero. Did you subscribe? ...No? Shame."},
	{"name": "Time Stop", "excuse": "Currently broken. It stops time for everyone, including whoever fixes it."},
	{"name": "Harem Charm", "excuse": "Under maintenance. Please hold. The last user is still being chased."},
	{"name": "Max Luck", "excuse": "Region-locked. It only works in a world with lotteries."},
]
const TRIES := 3                   # after this many she gives up and rolls

const LINES := {
	"bedroom": "...huh?",
	"exposition": [
		"Welcome, brave soul! I am the Goddess of Second Chances. Try to look surprised.",
		"You were hit by a truck. Don't look like that. It happens a lot.",
		"Fortunately, there is a lovely world in need of heroes. Or at least of people who turn up.",
		"Every newcomer receives the Item Box. Bottomless storage. Standard issue, no refunds.",
		"And, as a bonus, one Cheat Skill! Pick anything you like. Go on. Anything at all.",
	],
	"giveup": "...Alright. You know what? I will just give you something. Hold still.",
	"reveal": "Ta-da. Use it wisely. Or don't. I'm on a break.",
	"questions": "One last thing. Small talk! Company policy. Answer honestly.",
	"farewell": "Lovely. Off you go, hero. Try not to get run over again.",
	"arrival": [                                  # what you say on landing in Aldwick (arrival.gd)
		"Wait. Real walls. Real cobbles. I got hit by a truck and woke up in an isekai!",
		"Pointed ears. Wolf tails. A dwarf with a beard bigger than my head. This is really happening.",
		"Okay. Breathe. What does every hero do first?  ...Status Window!",
	],
}

# three questions, three answers each; `up`/`down` nudge the crystal's grade of a base class (classes.gd aptitude), never named aloud
const QUESTIONS := [
	{"q": "A stranger is cornered by thugs in an alley. You...", "a": [
		{"t": "Step in between them before you have a plan.", "up": "swordsman", "down": "thief"},
		{"t": "Get help, then see that nobody stays hurt.", "up": "acolyte"},
		{"t": "Make a noise somewhere else and slip them away.", "up": "thief", "down": "swordsman"},
	]},
	{"q": "A lost animal follows you home in the rain. You...", "a": [
		{"t": "Take it in. Obviously. It has a name by bedtime.", "up": "tamer"},
		{"t": "Ask around until you find where it came from.", "up": "mage", "down": "tamer"},
		{"t": "Watch from the window until it shows what it wants.", "up": "archer"},
	]},
	{"q": "Two friends ask you to settle a long argument. You...", "a": [
		{"t": "Look up the facts and prove who is right.", "up": "mage", "down": "acolyte"},
		{"t": "Sit them both down until they talk it out.", "up": "acolyte"},
		{"t": "Wait, then say the one sentence that ends it.", "up": "archer"},
	]},
]

# adds an answer to the nudges: each class stays within one step either way
static func nudge(nudges: Dictionary, answer: Dictionary) -> void:
	if answer.has("up"):
		nudges[answer.up] = clampi(int(nudges.get(answer.up, 0)) + 1, -1, 1)
	if answer.has("down"):
		nudges[answer.down] = clampi(int(nudges.get(answer.down, 0)) - 1, -1, 1)
