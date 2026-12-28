--!strict
--[[
	Where avatars stand on a platform: rows of four, the front row first, everybody centred. The frames of a platform look
	at the hole (front = -Z), so everybody looks at the hole, too.
]]

local Spots = {}

local MARGIN = 1.3 -- room for the railing and its posts
local APART = 3.8 -- so that wide avatars do not touch
local ROW_APART = 2.7
local STAGGER = 0.9 -- every second row looks through the gaps of the one before

-- Places relative to the platform. Neighbours in the list are neighbours on the platform: the rows run back and forth.
function Spots.gallery(width: number, depth: number, count: number): { CFrame }
	local room = width - 2 * MARGIN
	local columns = math.max(math.floor((room - 2 * STAGGER) / APART + 0.001) + 1, 1)
	local rows = math.ceil(count / columns)
	local front = -depth / 2 + MARGIN + 0.5
	local rowApart = if rows > 1 then math.min(ROW_APART, (depth - 2 * MARGIN - 0.5) / (rows - 1)) else 0

	local places = {}
	for row = 1, rows do
		local people = math.min(columns, count - (row - 1) * columns)
		-- An odd row behind an even one stands in the gaps by itself.
		local aside = rows > 1 and people % 2 == columns % 2
		local shift = if aside then STAGGER * (if row % 2 == 1 then -1 else 1) else 0
		local direction = if row % 2 == 1 then 1 else -1
		for column = 1, people do
			local x = direction * (column - (people + 1) / 2) * APART + shift
			table.insert(places, CFrame.new(x, 0, front + (row - 1) * rowApart))
		end
	end
	return places
end

return Spots
