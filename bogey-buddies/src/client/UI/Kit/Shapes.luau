--!strict
--[[
	Pictures made of rounded boxes, so that the game has icons before our icon sheet was uploaded.
	Each icon is a list of pieces on a field of 24 x 24 units; x and y are the middle of the piece.

		{ x, y, width, height, corner radius, rotation, tone, line }

	tone: 1 = the icon's colour, 2 = the same but fainter, 3 = the colour of the background.
	line: thickness when only the outline is drawn. Text pieces are { text = "?", x, y, size, tone }.
]]

export type Piece = {
	x: number,
	y: number,
	w: number,
	h: number,
	round: number,
	turn: number,
	tone: number,
	line: number,
	text: string?,
}

local function box(
	x: number,
	y: number,
	w: number,
	h: number,
	round: number?,
	turn: number?,
	tone: number?,
	line: number?
): Piece
	return {
		x = x,
		y = y,
		w = w,
		h = h,
		round = round or 1.2,
		turn = turn or 0,
		tone = tone or 1,
		line = line or 0,
		text = nil,
	}
end

local function dot(x: number, y: number, size: number, tone: number?): Piece
	return box(x, y, size, size, size / 2, 0, tone)
end

local function ring(x: number, y: number, size: number, line: number, tone: number?): Piece
	return box(x, y, size, size, size / 2, 0, tone, line)
end

local function letter(text: string, x: number, y: number, size: number, tone: number?): Piece
	local piece = box(x, y, size * 1.6, size * 1.2, 0, 0, tone)
	piece.text = text
	return piece
end

-- Boxes around a middle point, like the rays of a sun. `radius` is where their middles are.
local function rays(
	x: number,
	y: number,
	count: number,
	radius: number,
	w: number,
	h: number,
	round: number,
	tone: number?
): { Piece }
	local pieces = {}
	for i = 1, count do
		local angle = (i - 1) / count * math.pi * 2
		table.insert(
			pieces,
			box(
				x + math.sin(angle) * radius,
				y - math.cos(angle) * radius,
				w,
				h,
				round,
				math.deg(angle),
				tone
			)
		)
	end
	return pieces
end

local function join(...: { Piece }): { Piece }
	local all = {}
	for _, list in { ... } do
		table.move(list, 1, #list, #all + 1, all)
	end
	return all
end

-- Every point is a wide box with a slimmer one on top, so that it gets narrower towards the tip.
local function star(x: number, y: number, size: number, tone: number?): { Piece }
	return join(
		{ dot(x, y, size * 0.5, tone) },
		rays(x, y, 5, size * 0.2, size * 0.36, size * 0.3, size * 0.07, tone),
		rays(x, y, 5, size * 0.32, size * 0.23, size * 0.3, size * 0.08, tone),
		rays(x, y, 5, size * 0.4, size * 0.12, size * 0.26, size * 0.06, tone)
	)
end

-- Points to the right.
local function triangle(x: number): { Piece }
	return {
		box(x - 5, 12, 4.6, 17.4, 2.3),
		box(x + 0.4, 8.4, 14.6, 4.6, 2.3, 32),
		box(x + 0.4, 15.6, 14.6, 4.6, 2.3, -32),
		box(x - 1.8, 12, 5, 10, 1),
		box(x + 1.6, 12, 5, 5, 1),
	}
end

local function chevron(turn: number): { Piece }
	-- Two bars that meet; `turn` = 0 points up.
	local angle = math.rad(turn)
	local function place(px: number, py: number, own: number): Piece
		local x = 12 + px * math.cos(angle) - py * math.sin(angle)
		local y = 12 + px * math.sin(angle) + py * math.cos(angle)
		return box(x, y, 13, 4.6, 2.3, own + turn)
	end
	return { place(-3.9, 0, -45), place(3.9, 0, 45) }
end

local function person(x: number, y: number, scale: number, tone: number?): { Piece }
	return {
		dot(x, y - 5 * scale, 8 * scale, tone),
		box(x, y + 4.5 * scale, 14 * scale, 8.5 * scale, 4 * scale, 0, tone),
	}
end

local function medal(): { Piece }
	return {
		box(8, 6, 5, 11, 1, -20, 2),
		box(16, 6, 5, 11, 1, 20, 2),
		dot(12, 15, 15),
		ring(12, 15, 10, 1.6, 3),
	}
end

local function mouse(button: number): { Piece }
	return {
		box(12, 12, 14, 20, 7, 0, 1, 2.2),
		box(if button == 1 then 8.8 else 15.2, 7.6, 5, 8, 2),
		box(12, 7, 1.6, 8, 0.8, 0, 2),
	}
end

local PLUS = { box(12, 12, 16, 4.8, 2.4), box(12, 12, 4.8, 16, 2.4) }
local CROSS = { box(12, 12, 18, 4.8, 2.4, 45), box(12, 12, 18, 4.8, 2.4, -45) }

local Shapes: { [string]: { Piece } } = {
	coin = { dot(12, 12, 21), ring(12, 12, 15.5, 1.8, 3), box(12, 12, 3, 7.5, 1.5, 0, 3) },
	star = star(12, 12.6, 23),
	trophy = {
		ring(6, 7.5, 8, 2, 2),
		ring(18, 7.5, 8, 2, 2),
		box(12, 8, 12, 13, 5),
		box(12, 15, 3.4, 6, 1),
		box(12, 20, 12, 4, 1.6),
	},
	medal_gold = medal(),
	medal_silver = medal(),
	medal_bronze = medal(),
	crown = {
		box(12, 18.6, 19, 4.6, 2),
		box(12, 14.4, 15.6, 6, 0.6),
		box(5.6, 12, 4.6, 11, 1.6, -12),
		box(12, 11, 5.4, 12, 1.6),
		box(18.4, 12, 4.6, 11, 1.6, 12),
		dot(4.2, 5.4, 4),
		dot(12, 3.6, 4),
		dot(19.8, 5.4, 4),
	},
	flag = { box(7, 12, 3, 21, 1.5), box(13.5, 7, 12, 9, 2), box(12, 21.5, 14, 3, 1.5, 0, 2) },
	ball = {
		dot(12, 12, 20),
		dot(9, 9, 2.6, 3),
		dot(14, 8, 2.6, 3),
		dot(11.6, 13.4, 2.6, 3),
		dot(16.4, 12.4, 2.6, 3),
	},
	strokes = { box(15, 9, 3, 18, 1.5, 18), box(9.6, 18, 9, 4.6, 2), dot(18.4, 19, 5, 2) },
	clock = {
		ring(12, 13, 18, 2.8),
		box(12, 10, 2.6, 7, 1.3),
		box(14, 13, 6, 2.6, 1.3),
		box(12, 2.6, 6, 3, 1.4),
	},
	reset = {
		ring(12, 13, 16, 3.2),
		box(18.5, 5.4, 7, 8, 1, 0, 3),
		box(15.4, 5.6, 9, 3.4, 1.7, 45),
		box(15.4, 9.4, 9, 3.4, 1.7, -45),
	},
	camera = {
		box(12, 13.4, 21, 14.6, 3.6),
		box(12, 6, 9, 5, 1.8),
		ring(12, 13.4, 9.4, 2.4, 3),
	},
	eye = { box(12, 12, 17, 17, 6, 45, 1, 2.6), dot(12, 12, 8) },
	emote = {
		dot(12, 12, 21),
		dot(8.4, 9.6, 3.2, 3),
		dot(15.6, 9.6, 3.2, 3),
		box(8.4, 14.8, 4.6, 2.8, 1.4, 42, 3),
		box(12, 16.4, 5.6, 2.8, 1.4, 0, 3),
		box(15.6, 14.8, 4.6, 2.8, 1.4, -42, 3),
	},
	confetti = {
		box(8, 16, 8, 13, 2.4, 45),
		dot(13, 5, 3.4),
		dot(19, 11, 3.4),
		box(18, 4.6, 5, 2.6, 1, 30, 2),
		box(20, 17, 5, 2.6, 1, -40, 2),
		box(8, 5.4, 5, 2.6, 1, 60, 2),
	},
	horn = {
		box(8, 16, 9.4, 13, 2.4),
		box(8, 7.4, 5, 5, 1, 0, 2),
		box(13, 5.6, 12, 4.4, 1.4),
		box(19, 5.6, 4.4, 10.4, 1.8),
	},
	clap = {
		box(9.4, 14, 9, 13, 4, -24),
		box(15.4, 14.6, 8, 12, 4, 18, 2),
		box(5, 4.4, 2.6, 5.6, 1.3, -30),
		box(11, 3, 2.6, 5.6, 1.3),
		box(17, 4.4, 2.6, 5.6, 1.3, 30),
	},
	wave = {
		box(12, 15, 12, 11, 4.6),
		box(6.8, 9, 3, 9, 1.5, -12),
		box(10.4, 7, 3, 11, 1.5, -4),
		box(14, 7, 3, 11, 1.5, 4),
		box(17.4, 9, 3, 9, 1.5, 12),
		box(5, 15, 3, 7, 1.5, -50),
	},
	dance = {
		dot(12, 4.6, 6.4),
		box(12, 12, 5.4, 9, 2.4),
		box(6.6, 8.6, 8, 2.8, 1.4, 35),
		box(17.4, 8.6, 8, 2.8, 1.4, -35),
		box(9.2, 19, 2.9, 8.6, 1.4, 22),
		box(15.2, 19, 2.9, 8.6, 1.4, -28),
	},
	aww = {
		dot(12, 12, 21),
		dot(8.4, 10, 3.2, 3),
		dot(15.6, 10, 3.2, 3),
		ring(12, 16.6, 5, 1.8, 3),
	},
	invite = {
		box(12, 12.6, 21, 15.4, 3),
		box(7.8, 10.4, 11, 2.2, 1.1, 38, 3),
		box(16.2, 10.4, 11, 2.2, 1.1, -38, 3),
	},
	add_friend = join(person(9.4, 11.4, 1.05), { box(20, 7, 7.4, 2.8, 1.4), box(20, 7, 2.8, 7.4, 1.4) }),
	friends = join(person(16.6, 10.6, 0.86, 2), person(8.4, 12, 1)),
	party = {
		box(8, 16, 8, 13, 2.4, 45),
		dot(13, 5, 3.4),
		dot(19, 11, 3.4),
		box(18, 4.6, 5, 2.6, 1, 30, 2),
		box(20, 17, 5, 2.6, 1, -40, 2),
	},
	room = { box(12, 12.6, 15, 20, 3), dot(15.6, 13, 3, 3), box(12, 22, 21, 2.6, 1.3, 0, 2) },
	key = {
		ring(7.4, 12, 11.4, 3.2),
		box(16, 12, 12, 3.2, 1.2),
		box(17, 14.6, 2.8, 5, 1),
		box(21, 14.4, 2.8, 4.6, 1),
	},
	shop = {
		box(12, 14.6, 17, 12.6, 2.6),
		box(5, 6.6, 5, 8, 1.8),
		box(9.7, 6.6, 4.7, 8, 1.8, 0, 2),
		box(14.3, 6.6, 4.7, 8, 1.8),
		box(19, 6.6, 5, 8, 1.8, 0, 2),
		box(12, 17.6, 6, 7, 1.4, 0, 3),
	},
	bag = { box(12, 14, 17, 15, 4), box(12, 6, 9, 8, 4, 0, 1, 2.4) },
	trail = { dot(17.6, 7, 10), dot(10.4, 13, 6.4, 2), dot(5.6, 17.4, 4, 2), dot(2.8, 20.4, 2.4, 2) },
	hat = { box(12, 9.6, 12, 12, 2.4), box(12, 17.4, 22, 4.4, 2.2), box(12, 13.4, 12, 2.8, 0, 0, 3) },
	celebrate = join(star(12, 12, 14), rays(12, 12, 8, 10, 2.2, 4, 1.1, 2)),
	lock = {
		box(12, 8, 11, 13, 5.5, 0, 1, 2.8),
		box(12, 15.4, 17, 13, 3.4),
		box(12, 15.4, 3, 5.4, 1.5, 0, 3),
	},
	check = { box(7.4, 14.4, 9.6, 4.6, 2.3, 45), box(14.6, 11.6, 17, 4.6, 2.3, -50) },
	cross = CROSS,
	plus = PLUS,
	minus = { box(12, 12, 16, 4.8, 2.4) },
	gear = join(rays(12, 12, 8, 8.6, 4.6, 5, 1.4), { dot(12, 12, 16), dot(12, 12, 6.4, 3) }),
	-- Our menu: the box where all the toys are.
	toybox = {
		dot(8, 7.6, 7.6, 2),
		box(15.6, 6.6, 6, 7, 1.4, 14, 2),
		box(12, 16.6, 19, 11.4, 2.6),
		box(12, 11.6, 21.6, 4, 1.8),
		box(12, 16.8, 5.4, 3, 1.5, 0, 3),
	},
	menu = { box(12, 5.4, 18, 4, 2), box(12, 12, 18, 4, 2), box(12, 18.6, 18, 4, 2) },
	music = {
		box(9.4, 10, 2.6, 15, 1),
		box(18.4, 8, 2.6, 15, 1),
		box(14, 4, 11.6, 4, 1.4, -10),
		dot(7, 18, 7.4),
		dot(16, 16, 7.4),
	},
	sound = {
		box(5.6, 12, 6.4, 8, 1.8),
		box(10.4, 12, 6, 15, 2.6),
		box(17, 12, 2.6, 8, 1.3),
		box(21, 12, 2.6, 14, 1.3, 0, 2),
	},
	mute = {
		box(5.6, 12, 6.4, 8, 1.8),
		box(10.4, 12, 6, 15, 2.6),
		box(18.4, 12, 9, 2.6, 1.3, 45),
		box(18.4, 12, 9, 2.6, 1.3, -45),
	},
	home = { box(12, 10, 13.4, 13.4, 2.4, 45), box(12, 15.4, 14, 12, 2), box(12, 18, 4.6, 7, 1.4, 0, 3) },
	play = triangle(12),
	skip = join(triangle(9.6), { box(20.4, 12, 4, 17, 2) }),
	arrow_up = chevron(0),
	arrow_right = chevron(90),
	arrow_down = chevron(180),
	arrow_left = chevron(270),
	crosshair = join({ ring(12, 12, 15, 2.6), dot(12, 12, 4) }, rays(12, 12, 4, 9.6, 2.6, 5, 1.3)),
	hand = {
		box(12, 16, 13, 11, 4.4),
		box(9.6, 7.4, 3.8, 13, 1.9),
		box(13.4, 11, 3.4, 8, 1.7),
		box(16.8, 12, 3.2, 7, 1.6),
	},
	hand_drag = {
		box(12, 17, 12, 9.6, 4),
		box(9.8, 9.4, 3.8, 12, 1.9),
		box(13.4, 12.4, 3.4, 7, 1.7),
		box(18.6, 5.6, 9, 2.4, 1.2, 0, 2),
		box(21, 4, 4.4, 2.2, 1.1, 45, 2),
		box(21, 7.2, 4.4, 2.2, 1.1, -45, 2),
	},
	mouse_left = mouse(1),
	mouse_right = mouse(2),
	bot = {
		box(12, 13.6, 18, 14, 4.4),
		dot(8.4, 12.8, 4, 3),
		dot(15.6, 12.8, 4, 3),
		box(12, 18, 7, 2, 1, 0, 3),
		box(12, 4.6, 2.4, 5, 1.2),
		dot(12, 2.6, 4),
	},
	restart = {
		ring(12, 13, 18, 3),
		box(18.6, 5.8, 8, 8, 1, 0, 3),
		box(15.6, 4, 3.6, 9, 1.6, -45),
		box(15.6, 8.4, 3.6, 7, 1.6, 45),
		dot(12, 13, 7.4),
	},
	info = { dot(12, 12, 21), dot(12, 7, 3.4, 3), box(12, 14.4, 3.2, 8, 1.6, 0, 3) },
	warning = { box(12, 12, 16, 16, 3.4, 45), box(12, 9.8, 3, 7.4, 1.5, 0, 3), dot(12, 16.4, 3.2, 3) },
	help = { dot(12, 12, 21), letter("?", 12, 12.4, 16, 3) },
	mystery = { letter("?", 12, 12.4, 23) },
	goo = {
		box(12, 17.6, 21, 7.6, 3.8),
		dot(9.4, 13.6, 9.4),
		dot(16, 14.6, 6.4),
		dot(17.4, 6.4, 4.4),
		dot(12.8, 4.2, 2.6),
		dot(7.8, 12, 2.8, 3),
	},
	spring = {
		box(12, 4, 15, 3.6, 1.8),
		box(12, 8, 13, 3, 1.5, 12, 2),
		box(12, 12, 13, 3, 1.5, 12),
		box(12, 16, 13, 3, 1.5, 12, 2),
		box(12, 20.4, 15, 3.6, 1.8),
	},
	ice = join(rays(12, 12, 6, 6.4, 2.8, 9.6, 1.4), { dot(12, 12, 6) }, rays(12, 12, 6, 9, 6, 2.2, 1.1, 2)),
	shape = { box(8, 8, 11, 11, 2.4), dot(16.4, 16.4, 11, 2) },
	magnet = {
		box(12, 11, 18, 20, 9, 0, 1, 5.4),
		box(12, 19.4, 20, 7, 0, 0, 3),
		box(5.7, 17.4, 5.4, 6, 1.2, 0, 2),
		box(18.3, 17.4, 5.4, 6, 1.2, 0, 2),
	},
	gust = {
		box(10, 7, 16, 3.2, 1.6),
		box(13, 12, 20, 3.2, 1.6),
		box(9, 17, 13, 3.2, 1.6, 0, 2),
		ring(18.6, 5.6, 6, 2.4, 2),
	},
	bubble = { ring(12, 12, 21, 2.4), dot(8.4, 8.4, 5, 2) },
	classic = { box(7, 12, 3, 21, 1.5), box(13.5, 7, 12, 9, 2), dot(17.4, 19, 6.4) },
	rush = {
		ring(13, 13.4, 17, 2.8),
		box(13, 10.8, 2.6, 6.4, 1.3),
		box(13, 2.8, 6, 3, 1.4),
		box(3, 9, 5, 2.4, 1.2, 0, 2),
		box(2.4, 14, 4.4, 2.4, 1.2, 0, 2),
	},
	vote = { box(12, 16.4, 19, 11, 2.6), box(12, 12.6, 11, 2.2, 1, 0, 3), box(12, 6.4, 8, 10, 1.4, 8) },
}

return Shapes
