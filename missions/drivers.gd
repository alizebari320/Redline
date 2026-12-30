extends RefCounted
## The people of Port Azure. "pace" shifts the difficulty of a race around them,
## "nerve" (0 careful, 1 reckless) decides how much room they leave you.

const TABLE := {
	"nova": {"name": "Nova Okafor", "crew": "Harbor Lights", "car": "kairo_s1", "paint": "2583f4", "pace": -0.06, "nerve": 0.3,
		"about": "Tow-truck driver and your first friend in town. Keeps the scene honest.",
		"start": "Clean lines, no drama. Try to keep up.", "ahead": "Told you. Smooth is quick.", "behind": "There it is! Nice move.", "win": "Good run. Breakfast is on you.", "lose": "Well driven. The harbor will hear about this."},
	"dez": {"name": "Dez Calloway", "crew": "Harbor Lights", "car": "tempest_rs", "paint": "ffb022", "pace": -0.10, "nerve": 0.7,
		"about": "Courier by day. Has never once lifted for an amber light.",
		"start": "Last one back does the dishes!", "ahead": "Was that you back there? Tiny little thing?", "behind": "Hey! I was using that lane!", "win": "Ha! I'll leave the pans to soak.", "lose": "The car was heavy. I had lunch in it."},
	"ines": {"name": "Ines Varga", "crew": "Ridge Runners", "car": "tempest_rs", "paint": "51c46b", "pace": 0.02, "nerve": 0.4,
		"about": "Surveyed the summit road for the city, then learned every bump of it at night.",
		"start": "The mountain decides who wins. I only listen.", "ahead": "You brake where the road tells you not to.", "behind": "Good. You heard it too.", "win": "Come back when you know its name.", "lose": "The ridge likes you. It does not like many."},
	"tomas": {"name": "Tomas Reyl", "crew": "Ridge Runners", "car": "mistral_x", "paint": "dfe6ee", "pace": 0.04, "nerve": 0.2,
		"about": "Watchmaker. Drives as if every corner were a gear he cut himself.",
		"start": "One hundred and four seconds. That is my number.", "ahead": "Half a second. It adds up.", "behind": "Interesting. Your line, not mine.", "win": "Precisely as planned.", "lose": "I will check my watch. And then my brakes."},
	"cass": {"name": "Cass Moreau", "crew": "Slipstream Social", "car": "mistral_x", "paint": "9851eb", "pace": 0.0, "nerve": 0.8,
		"about": "Runs the late show on Neon Tide and drives sideways between songs.",
		"start": "This one goes out to whoever comes second.", "ahead": "Wave at the cameras, darling.", "behind": "Oh, now we have a show!", "win": "Roll the credits.", "lose": "Encore. I demand an encore."},
	"bruno": {"name": "Bruno Achterberg", "crew": "Eastside Iron", "car": "vanta_gt", "paint": "d6392b", "pace": 0.03, "nerve": 0.95,
		"about": "Crane operator. Believes any gap wider than a door is a lane.",
		"start": "Big engine. Straight road. Simple.", "ahead": "Move over or be moved.", "behind": "You will not keep that place.", "win": "Simple. I told you.", "lose": "Hm. Bigger engine next time."},
	"mika": {"name": "Mika Sorel", "crew": "Eastside Iron", "car": "vanta_gt", "paint": "263041", "pace": 0.06, "nerve": 0.6,
		"about": "Bruno's mechanic and the quicker of the two. Do not tell Bruno.",
		"start": "I built his car. I built mine better.", "ahead": "That noise is your clutch, by the way.", "behind": "What did you do to that engine?", "win": "Bring it by the shop. I will fix what is wrong. All of it.", "lose": "Leave the hood open. I want to look."},
	"yuki": {"name": "Yuki Hollander", "crew": "Glass Avenue", "car": "solstice_r", "paint": "f1f2ef", "pace": 0.08, "nerve": 0.35,
		"about": "Architect of half the skyline. Treats downtown as her own drawing.",
		"start": "I designed this corner. You are welcome.", "ahead": "Every sightline leads to me.", "behind": "An unplanned extension. How rude.", "win": "Form and function.", "lose": "I shall have to redraw that."},
	"orson": {"name": "Orson Pike", "crew": "Glass Avenue", "car": "solstice_r", "paint": "caa24b", "pace": 0.05, "nerve": 0.75,
		"about": "Knows every inch of the quay. Insists he can take it blindfolded.",
		"start": "Watch my line. You might learn something.", "ahead": "Right on schedule.", "behind": "You know this turn too?", "win": "Just as I practiced.", "lose": "Show me that last corner again."},
	"sable": {"name": "Sable", "crew": "The Night Shift", "car": "solstice_r", "paint": "16181f", "pace": 0.12, "nerve": 0.55,
		"about": "Nobody knows the rest of the name. Holds every record worth having.",
		"start": "...", "ahead": "Not yet.", "behind": "Finally.", "win": "Again. When you are ready.", "lose": "The city is yours. Look after it."},
	"ghost": {"name": "House ghost", "crew": "", "car": "mistral_x", "paint": "72f7fa", "pace": 0.0, "nerve": 0.0,
		"about": "A reference lap by the event crew.", "start": "", "ahead": "", "behind": "", "win": "", "lose": ""},
}
## Who turns up when an event does not name its field.
const REGULARS := ["nova", "dez", "bruno", "cass", "ines", "tomas", "mika", "orson"]


static func title(id: String) -> String:
	return TABLE.get(id, {}).get("name", id.capitalize())
