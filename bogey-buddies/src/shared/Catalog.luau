--!strict
--[[
	Everything a player can put on: balls, hats, trails and celebrations, with prices and what has to be done for the
	ones that are not for sale. Nothing here changes how a ball rolls.

	A thing is owned when it is `free`, when its key is in the profile, or when its `unlock` was reached (Catalog.reached).
	Balls and hats are props called ball_<id> and hat_<id>. Their `look` tells the artist what to make; for trails and
	celebrations it says what the effect does.
]]

local Profile = require(script.Parent.Profile)
local Rules = require(script.Parent.Rules)

export type Kind = "Skin" | "Hat" | "Trail" | "Celebration"

export type Unlock = {
	-- "level", "medal" (`medal` or better on `course`), "medals" (so many courses with `medal` or better), or the name
	-- of a number in the profile's stats
	stat: string,
	count: number,
	course: string?,
	medal: Rules.Medal?,
	text: string, -- what to do, for the shop
}

export type Entry = {
	key: string, -- "skin:marble", as in the profile's `owned`
	kind: Kind,
	id: string,
	name: string,
	price: number, -- coins, 0 when it is not for sale
	tier: number, -- 1 everyday, 2 nice, 3 special, 4 the best
	level: number, -- needed to buy it
	free: boolean, -- everybody has it
	unlock: Unlock?,
	tint: boolean, -- takes the racer's colour in place of the first one below
	colours: { string }, -- "RRGGBB", the most important first
	look: string,
}

type Extra = { tint: boolean?, level: number?, unlock: Unlock? }

local Catalog = {
	KINDS = { "Skin", "Hat", "Trail", "Celebration" } :: { Kind }, -- in the order of the shop
}

local LEVEL_OF_TIER = { 1, 1, 4, 8 }
local MEDALS: { [string]: number } = { bronze = 1, silver = 2, gold = 3 }

local lists: { [string]: { Entry } } = { Skin = {}, Hat = {}, Trail = {}, Celebration = {} }
local byKey: { [string]: Entry } = {}

-- A price of 0 means free for everybody, unless there is something to do for it.
local function add(kind: Kind)
	return function(
		id: string,
		name: string,
		tier: number,
		price: number,
		colours: { string },
		look: string,
		extra: Extra?
	)
		local more: Extra = extra or {}
		local entry: Entry = {
			key = Catalog.key(kind, id),
			kind = kind,
			id = id,
			name = name,
			price = price,
			tier = tier,
			level = more.level or if price > 0 then LEVEL_OF_TIER[tier] else 1,
			free = price == 0 and more.unlock == nil,
			unlock = more.unlock,
			tint = more.tint == true,
			colours = colours,
			look = look,
		}
		table.insert(lists[kind], entry)
		byKey[entry.key] = entry
	end
end

function Catalog.key(kind: string, id: string): string
	return `{string.lower(kind)}:{id}`
end

-- Nil for "" and for things that do not exist (any more).
function Catalog.get(kind: string, id: string): Entry?
	return byKey[Catalog.key(kind, id)]
end

function Catalog.byKey(key: string): Entry?
	return byKey[key]
end

-- All of a kind, in the order of the shop. Shared by everybody: do not change it.
function Catalog.list(kind: string): { Entry }
	return lists[kind]
end

-- What everybody has from the start.
function Catalog.free(kind: string): { Entry }
	local free = {}
	for _, entry in lists[kind] do
		if entry.free then
			table.insert(free, entry)
		end
	end
	return free
end

local function medalsFrom(profile: Profile.Profile, least: string, course: string?): number
	local count = 0
	for id, best in profile.best do
		if (course == nil or id == course) and (MEDALS[best.medal] or 0) >= MEDALS[least] then
			count += 1
		end
	end
	return count
end

-- Whether what `unlock` asks for has been done, and how far it is: 3 of 10. False, 0, 0 for things without `unlock`.
function Catalog.reached(entry: Entry, profile: Profile.Profile): (boolean, number, number)
	local unlock = entry.unlock
	if not unlock then
		return false, 0, 0
	end
	local have
	if unlock.stat == "level" then
		have = Rules.level(profile.xp)
	elseif unlock.stat == "medal" or unlock.stat == "medals" then
		have = medalsFrom(profile, unlock.medal or "bronze", unlock.course)
	else
		have = (profile.stats :: any)[unlock.stat] or 0
	end
	return have >= unlock.count, math.min(have, unlock.count), unlock.count
end

function Catalog.owned(entry: Entry, profile: Profile.Profile): boolean
	return entry.free or profile.owned[entry.key] == true or (Catalog.reached(entry, profile))
end

local function atLevel(level: number): Extra
	return { unlock = { stat = "level", count = level, text = `Reach level {level}` } }
end

local function withMedal(course: string, courseName: string, medal: Rules.Medal): Extra
	return {
		unlock = {
			stat = "medal",
			count = 1,
			course = course,
			medal = medal,
			text = if medal == "bronze"
				then `Win any medal in {courseName}`
				else `Win a {medal} medal in {courseName}`,
		},
	}
end

-- Balls ------------------------------------------------------------------------------------------------------------

local skin = add("Skin")
local TINTED: Extra = { tint = true }

skin(
	"classic",
	"Classic",
	1,
	0,
	{ "FFD629", "FFFDF5" },
	"The golf ball of this toy box: cream white with few, very large, soft dimples, and one broad glossy band in the racer's colour around the middle. The band is a real inlay with a thin groove on both sides, so everybody can see it roll.",
	TINTED
)
skin(
	"felt",
	"Stitched Felt",
	1,
	0,
	{ "4C8DFF", "F4EBD9" },
	"Two fluffy felt halves in the racer's colour, sewn together with one long curvy seam like on a juggling ball: fat cream stitches as thick as rope, one of them a little crooked, and the end of the thread tied into a tiny flat knot.",
	TINTED
)
skin(
	"pinwheel",
	"Pinwheel",
	1,
	0,
	{ "FF5D5D", "FFF6E0" },
	"A painted tin spinning top as a ball: six swirling blades from pole to pole, three in the racer's colour and three cream, with thin raised rims between them and a round brass rivet on both poles. When it rolls the blades seem to turn.",
	TINTED
)
skin(
	"wood",
	"Little Log",
	1,
	120,
	{ "C98F55", "7A4B2A" },
	"Turned from one piece of light wood: big year rings like a bullseye on two sides, long grain between them, one dark knot hole that looks surprised, and a waxed shine. A burnt-in dark ring runs around the middle."
)
skin(
	"beach",
	"Beach Day",
	1,
	150,
	{ "4CC3E8", "FFFDF5", "FF6B5A", "FFD35C" },
	"A blow-up beach ball: six wide panels in sky blue, white, coral and sun yellow with soft puffy welds between them, a white cap on both poles, and a stubby air valve that lies flat in its little dent."
)
skin(
	"clay",
	"Play Clay",
	1,
	180,
	{ "FF7A59", "3FB6A8" },
	"Two lumps of modelling clay, orange and teal, rolled into one ball by impatient hands: a wavy border where they were squeezed together, several big finger prints with real ridges and one deep thumb dent."
)
skin(
	"yarn",
	"Ball of Yarn",
	1,
	220,
	{ "C8446C", "FFB3C7" },
	"Berry-pink wool wound in five thick bundles that cross each other in different directions, every strand a visible round cord with a twist. The loose end is a lighter pink, wraps around once and is tucked under."
)
skin(
	"melon",
	"Mini Melon",
	1,
	250,
	{ "4FA83D", "1F5C2E", "FF5A6A" },
	"A watermelon the size of a golf ball: jagged dark green stripes on light green, a short curled stem lying in its hollow, and on one side a cut-out triangle that shows juicy red flesh with four fat black seeds."
)
skin(
	"cookie",
	"Lucky Cookie",
	1,
	300,
	{ "D9A05B", "5A3220" },
	"A round golden cookie, cracked on top like the real thing, with ten chunky chocolate pieces half sunk into the dough, a few coloured sugar buttons, and one clean bite with tooth marks. Somebody was hungry before the match."
)
skin(
	"sock",
	"Lost Sock",
	2,
	350,
	{ "F4EBD9", "E4572E", "2E8296" },
	"The lonely sock from the dryer, rolled up into a ball: ribbed cream knit with fat red and teal stripes that run in a spiral, the cuff folded over like a big lip on one side, a clumsy blue patch with cross stitches where the toe wore through."
)
skin(
	"button",
	"Big Button",
	2,
	0,
	{ "3FB6A8", "FF8A5C" },
	"Made of coat buttons: six giant four-hole buttons, each with a raised rim, cover the ball like the sides of a die in teal, coral, mustard, cream, berry and navy. Thick cross-over thread shines in the holes.",
	atLevel(4)
)
skin(
	"candy",
	"Swirl Candy",
	2,
	400,
	{ "FF4F7B", "FFFFFF" },
	"A glossy boiled sweet: hot pink and white bands twist from one pole to the other and get narrower towards the tips, under a clear sugar glaze with a wet shine and a sprinkle of sugar crystals on one side."
)
skin(
	"ladybird",
	"Ladybird",
	2,
	450,
	{ "E93B3B", "2A2430" },
	"A curled-up ladybird: shiny red wing cases with seven large black spots, a clear line where the wings meet, and on the opposite side a black face with two big cream cheeks, closed smiling eyes and six stubby feet folded flat."
)
skin(
	"paper",
	"Paper Lantern",
	2,
	500,
	{ "FFE3A8", "E4572E" },
	"A folded paper globe: fourteen crisp paper ribs from pole to pole like an opened honeycomb decoration, warm cream that glows orange in the folds as if there were a light inside, with red paper rings at both ends."
)
skin(
	"moon",
	"Sleepy Moon",
	2,
	600,
	{ "E8E3D0", "A9A6B8" },
	"A chalky pale moon with big soft-edged craters in three sizes. Two of the craters and a line happen to look like a sleeping face, and a tiny red toy flag of the landing lies flat, painted, on the far side."
)
skin(
	"marble",
	"Cat's Eye",
	2,
	650,
	{ "BFF3E2", "1FA6A0", "FFB53E" },
	"A classic glass marble: clear pale green glass with three thick twisted ribbons inside, teal, amber and white, that meet at both poles like the eye of a cat. One tiny air bubble. Very glossy, see-through at the edge."
)
skin(
	"chess",
	"Checkmate",
	2,
	700,
	{ "F1E3C4", "3A2A26" },
	"A chess board bent into a ball: large squares of ivory and dark walnut inlay with thin brass lines between them. The two poles are round brass coins with a carved crown on one and a horse's head on the other."
)
skin(
	"cactus",
	"Hug Me",
	2,
	750,
	{ "5DBB63", "F4EBD9", "FF7FB0" },
	"The softest cactus in the world: a plush green ball with eight fat ribs, short cream thread crosses instead of spines, one pink felt flower on each pole, and a white felt heart with stitches on two sides."
)
skin(
	"hedgehog",
	"Napping Hedgehog",
	2,
	850,
	{ "8A5A3C", "F2D3A6" },
	"A hedgehog that rolled itself up: overlapping rows of short, blunt, chocolate-brown wooden spikes lying flat like roof tiles, lighter at the tips. On one side a cream belly with a sleeping face, a black button nose and four tiny paws."
)
skin(
	"tin",
	"Wind-up",
	3,
	900,
	{ "E4572E", "F2C14E", "2E8296" },
	"Printed tin toy from grandma's attic: two pressed halves in red and teal with a zigzag border in yellow, a rolled seam with folded tabs, slightly worn edges with bare metal, and a flat brass wind-up key folded into its slot."
)
skin(
	"peeper",
	"Peepers",
	3,
	950,
	{ "FFFFFF", "49C5B1", "6B4BA3" },
	"A friendly monster that is all eyes: a purple velvet ball with four huge glossy eyes looking in four directions, one teal, one orange, one lime, one half asleep behind its lid. Somebody is always looking at you."
)
skin(
	"lava",
	"Hot Rock",
	3,
	1000,
	{ "3B2B2F", "FF7A1F" },
	"Black volcanic rock broken into eight chunky plates with rounded edges. Between them wide cracks glow from deep red to bright yellow, brightest where three cracks meet. The glow is real light, the rock is matt."
)
skin(
	"porcelain",
	"Teatime",
	3,
	1100,
	{ "F7FAFF", "2F5DB8" },
	"Fine white porcelain with cobalt-blue brush painting: two round koi chase each other around the middle between curling waves, with a thin gold rim at both poles and one repaired crack filled with gold."
)
skin(
	"disco",
	"Disco",
	3,
	1200,
	{ "DDE6F5", "FF7AD9" },
	"A mirror ball: real flat square tiles in rings, big enough to count, silver with a few in pink, cyan and gold that catch the light one after the other while it rolls. A ring to hang it up is folded flat at the top."
)
skin(
	"planet",
	"Ringed Planet",
	3,
	1400,
	{ "F2B36B", "7C5BD6", "FFE9C4" },
	"A small gas planet in soft bands of peach, plum and cream with one big swirling storm. Its ring is a golden tin disc that only just looks out all around the middle, with stars punched into it and a tiny moon riding on it."
)
skin(
	"geode",
	"Geode",
	3,
	0,
	{ "8D8592", "B071FF", "EBD5FF" },
	"A plain grey pebble that cracked open: three jagged windows show a hollow full of violet crystals with sharp glittering facets, framed by thin bands of white and gold agate. Dull rock outside, treasure inside.",
	atLevel(15)
)
skin(
	"snowglobe",
	"Snow Globe",
	3,
	0,
	{ "BFE6FF", "E8465A", "2F6B4F" },
	"A glass ball that holds a whole winter: inside stand a tiny red cabin with a lit window and two pine trees on a round hill of snow, with fat snowflakes frozen in the air around them. A red knitted band runs around the glass.",
	withMedal("frost", "Frosty Hollow", "silver")
)
skin(
	"friendship",
	"Friendship",
	3,
	0,
	{ "FF9A3D", "4FC4CF", "FF7FB0" },
	"A ball wrapped in friendship bracelets: five braided bands with arrow, wave and diamond patterns in orange, turquoise, pink and cream, and one string of chunky wooden beads with painted hearts and smiles.",
	{ unlock = { stat = "friendMatches", count = 10, text = "Finish 10 matches with a friend" } }
)
skin(
	"galaxy",
	"Pocket Galaxy",
	4,
	2000,
	{ "1A1446", "FF7AD9", "8FE8FF" },
	"Deep midnight-blue glass with a whole galaxy caught inside: a glowing spiral of pink, violet and icy blue seen from both sides, a bright warm core and a dozen large stars with four points. Polished like a gem."
)
skin(
	"dragon",
	"Dragon Egg",
	4,
	2500,
	{ "1E8C7A", "FFC94D", "0F4A4F" },
	"Big overlapping scales from pole to pole, emerald in the middle and deep teal towards the ends, every scale with a polished golden edge. A zigzag crack glows warm from inside, and two curious golden eyes look out of it."
)
skin(
	"clockwork",
	"Clockwork Heart",
	4,
	3000,
	{ "D9A441", "7C2D2D", "FFE9B0" },
	"The masterpiece of the toymaker: a cage of polished brass bands over a dark red velvet core, four round glass windows with golden cog wheels behind them, blue steel screws at the crossings and a ruby on each pole."
)
skin(
	"gold",
	"Solid Gold",
	4,
	0,
	{ "FFC83D", "FFF3B8" },
	"The classic ball cast in solid gold: deep polished dimples with bright rims and warm orange shadows, a laurel wreath engraved around the middle and one small star-shaped diamond on each pole. Heavy, spotless, famous.",
	{ unlock = { stat = "medals", count = 3, medal = "gold", text = "Win gold medals on 3 courses" } }
)

-- Hats -------------------------------------------------------------------------------------------------------------

local hat = add("Hat")

hat(
	"party",
	"Party Cone",
	1,
	0,
	{ "FF5D8F", "FFD629" },
	"A cardboard party cone, pink with a yellow spiral stripe, a big fluffy white pompom on the tip and an elastic string that hangs down in a loop on one side. The tip is bent a little."
)
hat(
	"sprout",
	"Little Sprout",
	1,
	0,
	{ "6DBE4F", "8A5A3C" },
	"Two round fresh-green leaves, one bigger than the other, on a short curved stem that grows out of a flat crumb of brown felt earth. The simplest hat, and everybody's favourite."
)
hat(
	"beanie",
	"Bobble Beanie",
	1,
	200,
	{ "2E8296", "FFF6E0" },
	"A chunky knitted beanie in teal with one cream snowflake row, a thick ribbed cuff that sits low, and an oversized cream pompom that flops to one side."
)
hat(
	"cone",
	"Traffic Cone",
	1,
	0,
	{ "FF7A2F", "FFFFFF" },
	"A rubber traffic cone in bright orange with two white bands and a square black foot, a little scuffed and dented near the top, worn slightly crooked. Out of order: this ball.",
	atLevel(2)
)
hat(
	"chef",
	"Chef's Hat",
	1,
	250,
	{ "FFFDF5", "E4572E" },
	"A tall white chef's hat: a stiff band below and five big puffy clouds of cloth above that lean to one side, with a small wooden spoon stuck behind the band and one tomato stain."
)
hat(
	"boat",
	"Paper Boat",
	1,
	300,
	{ "F2EFE6", "4C8DFF" },
	"A boat folded from a page of the toy newspaper: crisp white paper with grey picture and text blocks (no letters), sharp folds, and a blue paper pennant on a match in the middle."
)
hat(
	"propeller",
	"Propeller Cap",
	2,
	500,
	{ "FF5D5D", "FFD629", "4C8DFF" },
	"A round cap with four panels in red, yellow, blue and green, a short stiff brim at the front, and on top a two-bladed yellow propeller on a silver pin. The propeller turns: put it on a mover of its own."
)
hat(
	"tophat",
	"Top Hat",
	2,
	600,
	{ "2B2B3A", "C8446C" },
	"A slightly squashed black velvet top hat with a curled brim, a wide berry-red ribbon with a brass buckle, and a playing card with a heart tucked behind it."
)
hat(
	"umbrella",
	"Cocktail Umbrella",
	2,
	700,
	{ "FF9A3D", "FF5D8F" },
	"An opened paper cocktail umbrella on a toothpick: eight segments in orange and pink with a ring of white dots, a wooden ribbed underside, tilted like on a drink, with a cherry at the foot."
)
hat(
	"duck",
	"Rubber Duck",
	2,
	850,
	{ "FFD629", "FF8A2F" },
	"A tiny chubby bath duck that sits on the ball as if it swam there: sun yellow, orange beak with a cheeky smile, dot eyes, and a red-and-white sailor collar. It looks ahead, very sure of itself."
)
hat(
	"birdie",
	"Birdie Nest",
	3,
	1100,
	{ "8A5A3C", "6EC5FF", "FFD629" },
	"A round nest of thick twigs and one drinking straw. In it sit a plump sky-blue bird with a yellow open beak and two white eggs, one of which has dimples like a golf ball."
)
hat(
	"flower",
	"Daisy",
	2,
	0,
	{ "FFFDF5", "FFCA3A" },
	"One large daisy lying flat on the ball: nine thick white felt petals, not all the same length, around a domed yellow button centre, with a green leaf peeping out on one side.",
	withMedal("clover", "Clover Hills", "bronze")
)
hat(
	"pirate",
	"Captain's Hat",
	3,
	0,
	{ "1E3A5F", "FFC83D" },
	"A navy-blue three-cornered captain's hat with a thick golden border and a coral feather. On the front a golden golf ball over two crossed golf clubs instead of a skull and bones.",
	withMedal("cove", "Cannonball Cove", "silver")
)
hat(
	"antenna",
	"Hello, Earth",
	3,
	0,
	{ "B6FF4A", "C9D2F0" },
	"A silver headband with two springy coils that lean apart, each with a fat glowing lime-green ball at the end, and a small satellite dish with a blinking red light between them.",
	withMedal("nebula", "Neon Nebula", "silver")
)
hat(
	"halo",
	"Halo",
	3,
	0,
	{ "FFE680", "FFFFFF" },
	"A thick glowing golden ring that floats a hand's width above the ball, slightly tilted, held by a thin bent wire like in a school play, with two small white paper wings at the foot of the wire.",
	{ unlock = { stat = "aces", count = 1, text = "Sink a hole in one" } }
)
hat(
	"wizard",
	"Star Wizard",
	3,
	0,
	{ "5B3A8C", "FFD629" },
	"A tall violet felt wizard's hat, bent twice like a tired snake, with a wide wavy brim, sewn-on yellow stars and a moon of different sizes, and a rope belt with a glowing green bottle.",
	atLevel(20)
)
hat(
	"crown",
	"Champion's Crown",
	4,
	0,
	{ "FFC83D", "E8465A" },
	"A chunky golden crown with five round-tipped points, a red, a blue and a green gem as big as buttons, a red velvet cushion inside and a white fur border with black dots. A little too big for the ball.",
	{ unlock = { stat = "wins", count = 10, text = "Win 10 matches" } }
)
hat(
	"carousel",
	"Merry-go-round",
	4,
	2500,
	{ "FF8AC4", "FFFDF5", "FFC83D" },
	"A working toy carousel: a round golden base and a striped pink-and-cream tent roof with bunting and a star on top. Between them three tiny horses on golden poles, white, mint and lilac. Roof and horses turn slowly: put them on a mover."
)

-- Trails -----------------------------------------------------------------------------------------------------------

local trail = add("Trail")

trail("ribbon", "Ribbon", 1, 0, { "FFD629", "FFFFFF" }, "A smooth silk ribbon in the racer's colour.", TINTED)
trail("chalk", "Chalk Line", 1, 0, { "FFFFFF" }, "A dusty white line on the ground, as if drawn with chalk.")
trail("stitches", "Stitches", 1, 150, { "F4EBD9" }, "The ball sews a seam of cream thread into the lane.")
trail(
	"paint",
	"Wet Paint",
	1,
	250,
	{ "FF5D5D", "FFD629", "4C8DFF" },
	"Blots of red, yellow and blue paint on the ground."
)
trail("bubbles", "Soap Bubbles", 1, 300, { "BFEFFF", "FFC9F0" }, "Soap bubbles that wobble upwards and pop.")
trail("petals", "Cherry Petals", 1, 300, { "FFB3D1", "FF7FB0" }, "Pink petals that sail to the ground.")
trail("footprints", "Tiny Paws", 2, 400, { "6B4A3A" }, "Paw prints, left and right. Who was here?")
trail("snow", "Snow Flurry", 2, 400, { "FFFFFF", "BFE6FF" }, "A small snowfall that follows the ball.")
trail("stars", "Paper Stars", 2, 550, { "FFD629", "FFF3B8" }, "Golden paper stars that spin and fade.")
trail(
	"notes",
	"Humming",
	2,
	600,
	{ "8CE05A", "FF8AC4", "4C8DFF" },
	"Colourful notes that dance up from the ball."
)
trail("sparks", "Sparkler", 2, 800, { "FFE9A8", "FF8A2F" }, "Hot sparks that jump and bounce away.")
trail(
	"rainbow",
	"Rainbow",
	3,
	1000,
	{ "FF5D5D", "FFB53E", "FFE94D", "6DD66B", "4CB4FF", "A97BFF" },
	"A wide rainbow in six clear stripes."
)
trail(
	"static",
	"Static",
	3,
	1200,
	{ "9CF3FF", "4C8DFF" },
	"Crackling blue lightning between ball and ground."
)
trail("comet", "Comet", 3, 1500, { "FFF3B8", "FF8A2F", "E8465A" }, "A burning tail with glowing embers.")
trail(
	"aurora",
	"Northern Lights",
	4,
	2500,
	{ "5CFFB1", "3FC9FF", "B071FF" },
	"A high, slowly waving curtain of green, blue and violet light with stars in it."
)
trail(
	"confetti",
	"Paper Party",
	2,
	0,
	{ "FF5D5D", "FFD629", "4C8DFF", "8CE05A" },
	"Bits of coloured paper that flutter down behind the ball.",
	atLevel(10)
)
trail(
	"ghost",
	"Little Ghosts",
	3,
	0,
	{ "9FFFD0", "E9E2CF" },
	"Small mint-green wisps that rise, turn around and vanish.",
	withMedal("manor", "Midnight Manor", "silver")
)
trail(
	"gilded",
	"Gilded Thread",
	3,
	0,
	{ "FFC83D", "FFF3B8" },
	"A narrow ribbon of golden thread with small stars along it, for somebody who knows a whole course by heart.",
	{ unlock = { stat = "boldCourses", count = 1, text = "Collect the bold line stamps of a whole course" } }
)
trail(
	"duo",
	"Duo",
	3,
	0,
	{ "FFD629", "FF8AC4" },
	"Two intertwined ribbons, one in the racer's colour, one pink, with a small heart where they cross.",
	{ tint = true, unlock = { stat = "friendMatches", count = 1, text = "Finish a match with a friend" } }
)

-- Celebrations: Effects.celebrate(id, position) plays them at the cup ------------------------------------------------

local celebration = add("Celebration")

celebration(
	"confetti",
	"Confetti",
	1,
	0,
	{ "FF5D5D", "FFD629", "6DD66B", "4C8DFF", "C8A0FF" },
	"A cannon of paper squares and streamers shoots out of the cup and flutters down."
)
celebration(
	"starburst",
	"Starburst",
	1,
	0,
	{ "FFD629", "FFFFFF", "FF8A2F" },
	"A ring of golden paper stars jumps out of the cup, grows, spins and falls back."
)
celebration(
	"hearts",
	"Heartfelt",
	1,
	250,
	{ "FF5D8F", "FFB3C7", "FFFFFF" },
	"Red and pink felt hearts well up, sway from side to side and pop one after the other."
)
celebration(
	"planes",
	"Paper Planes",
	2,
	500,
	{ "FFFFFF", "4C8DFF", "FFD629" },
	"A flock of paper planes starts from the cup, flies one loop with thin dashed lines behind it and sails away."
)
celebration(
	"balloons",
	"Balloons",
	2,
	0,
	{ "FF5D5D", "FFD629", "4C8DFF", "8CE05A" },
	"A bunch of glossy balloons squeezes out of the cup, rises with curly strings, and the last one pops.",
	atLevel(7)
)
celebration(
	"fountain",
	"Fountain",
	2,
	700,
	{ "4CC3E8", "BFEFFF", "FFFFFF" },
	"The cup turns into a fountain: a tall jet of blue water with a crown, droplets and a small rainbow in the mist."
)
celebration(
	"coins",
	"Coins of Light",
	3,
	1000,
	{ "FFC83D", "FFF3B8", "FF9A3D" },
	"Glowing golden discs rise in a double spiral, flip over at the top, ring and melt into light."
)
celebration(
	"butterflies",
	"Butterflies",
	3,
	1300,
	{ "FF9A3D", "B071FF", "4FC4CF" },
	"Paper butterflies in three colours burst out, fly around the flag in circles and scatter in all directions."
)
celebration(
	"fireworks",
	"Fireworks",
	4,
	2200,
	{ "FF5D8F", "FFD629", "5CFFB1", "4CB4FF" },
	"Three toy rockets with a tail of sparks climb out of the cup and burst into big round flowers high above."
)

return Catalog
