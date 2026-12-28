--!strict
-- Cuts a finished list into the pages behind Roblox's "Pages" objects.

local Listing = {}
Listing.__index = Listing

type Fields = { items: { any }, pageSize: number, page: number }
export type Listing = typeof(setmetatable({} :: Fields, Listing))

function Listing.new(items: { any }, pageSize: number): Listing
	return setmetatable({ items = items, pageSize = math.max(pageSize, 1), page = 1 }, Listing)
end

function Listing.current(self: Listing): { any }
	local first = (self.page - 1) * self.pageSize + 1
	return table.move(self.items, first, math.min(first + self.pageSize - 1, #self.items), 1, {})
end

function Listing.isFinished(self: Listing): boolean
	return self.page * self.pageSize >= #self.items
end

-- Returns false when there is no further page.
function Listing.advance(self: Listing): boolean
	if self:isFinished() then
		return false
	end
	self.page += 1
	return true
end

return Listing
