--!strict
--[[
	The party items as data. What they do is in the server's Items service, what they look like in the client's ItemKit.

		Items[id]        one item, for example Items.goo
		Items.ORDER      the ids
		Items.BOX        the box that floats above the lane and holds an item

	Each item lists the props it shows and exactly what they look like, for the artist. Everything that wraps a ball has the
	size of a normal ball (radius 0.5, the origin in its middle). Until a prop exists the game shows a stand-in.
]]

export type Prop = { prop: string, look: string }

export type Item = {
	id: string,
	name: string,
	icon: string, -- in our icon sheet
	text: string, -- one line for the button
	target: "Self" | "Others" | "Leader" | "World", -- whom it touches
	helpful: boolean, -- helps its owner; the others are for teasing
	seconds: number, -- how long it lasts; 0 = until it has done its work
	colour: string, -- "RRGGBB", of everything it shows
	props: { Prop },
}

local Items = {
	ORDER = { "spring", "ice", "magnet", "bubble", "goo", "shape", "gust" },

	BOX = {
		prop = "item_box",
		look = "A gift box, 1.7 studs wide, origin in its middle, like a wooden toy block with well rounded edges: sides"
			.. " in warm cream wood, each with a big round button (four holes, thick berry-red thread) sewn onto a sunny"
			.. " yellow felt patch; a teal cloth ribbon runs around it both ways and ends on top in a fat, slightly lopsided"
			.. " bow. Must read as a present from every side and as a small thumbnail, because it turns and bobs above the lane.",
	},

	spring = {
		id = "spring",
		name = "Spring Hop",
		icon = "spring",
		text = "Your ball hops, even while it rolls",
		target = "Self",
		helpful = true,
		seconds = 0,
		colour = "FFCA3A",
		props = {
			{
				prop = "item_spring",
				look = "A toy spring, 1 stud wide and 1 stud high, standing on the origin: three and a half thick coils"
					.. " of brushed tin between two round, sunny yellow wooden discs with a darker painted rim. It is squashed"
					.. " and stretched along its height by the game, so the coils must also look right at half the height.",
			},
		},
	},
	ice = {
		id = "ice",
		name = "Ice Lock",
		icon = "ice",
		text = "Stop your ball right where it is",
		target = "Self",
		helpful = true,
		seconds = 0,
		colour = "A9DDF5",
		props = {
			{
				prop = "ice_shell",
				look = "A chunky, slightly crooked ice cube around the ball, 1.25 studs wide, with rounded, melted edges,"
					.. " a few big facets, a small cap of snow on top and three short icicles below. Clear pale blue, so"
					.. " that the ball inside stays easy to recognise; two trapped air bubbles near a corner.",
			},
		},
	},
	magnet = {
		id = "magnet",
		name = "Magnet Cup",
		icon = "magnet",
		text = "The cup pulls your next shot",
		target = "Self",
		helpful = true,
		seconds = 12,
		colour = "FF5D5D",
		props = {},
	},
	bubble = {
		id = "bubble",
		name = "Bubble",
		icon = "bubble",
		text = "Your next splash bounces back",
		target = "Self",
		helpful = true,
		seconds = 0,
		colour = "9FE8FF",
		props = {
			{
				prop = "bubble_shell",
				look = "A soap bubble around the ball, 1.3 studs wide: very clear, with a soft rainbow sheen towards the"
					.. " rim, one big curved window highlight at the upper left and a small one at the lower right.",
			},
		},
	},
	goo = {
		id = "goo",
		name = "Goo Trail",
		icon = "goo",
		text = "Leave sticky puddles for the others",
		target = "World",
		helpful = false,
		seconds = 25,
		colour = "FF86CB",
		props = {
			{
				prop = "goo_puddle",
				look = "A flat puddle of thick jelly, 3 studs wide and 0.18 high in the middle, origin on the floor below"
					.. " its middle: five uneven round lobes, a fat soft rim, two half bubbles on top and one small drop lying"
					.. " beside it. Glossy bubblegum pink (it has to stand out on green, teal and indigo lanes), berry"
					.. " towards the middle, light along the rim. Friendly, not disgusting.",
			},
		},
	},
	shape = {
		id = "shape",
		name = "Shape Swap",
		icon = "shape",
		text = "Turn a rival's ball into a wobbly shape",
		target = "Leader",
		helpful = false,
		seconds = 40,
		colour = "C8A0FF",
		props = {
			{
				prop = "shape_cube",
				look = "A wooden toy block as big as the ball (0.95 studs), very round edges, lime green felt patches with"
					.. " a stitched dashed seam on all six sides and a crooked button eye on two of them.",
			},
			{
				prop = "shape_egg",
				look = "A painted wooden egg, 0.95 wide and 1.25 long, cream with one wavy coral band around the middle,"
					.. " small teal dots in it and a tiny painted crack near the tip.",
			},
			{
				prop = "shape_star",
				look = "A plump five-pointed cushion star, 1.2 studs across and 0.6 thick, sunny yellow felt with a"
					.. " stitched seam along its edge, a button in the middle and round tips; two rosy painted cheeks.",
			},
		},
	},
	gust = {
		id = "gust",
		name = "Gust",
		icon = "gust",
		text = "A breeze pushes the others' rolling balls",
		target = "Others",
		helpful = false,
		seconds = 5,
		colour = "F4F8FF",
		props = {},
	},
}

-- The item with this id; nil for "" and anything unknown.
function Items.get(id: unknown): Item?
	return if type(id) == "string" and table.find(Items.ORDER, id) then (Items :: any)[id] else nil
end

return Items
