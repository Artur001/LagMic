--!nonstrict
-- Creates one of Roblox's Pages objects from a finished list. ../Pages.luau implements its members.

return function(engine)
	local Listing = engine.include("services/logic/Listing.luau")

	return function(peer, className: string, items: { any }, pageSize: number)
		local pages = engine.new(peer, className)
		engine.raw(pages).listing = Listing.new(items, pageSize)
		return pages
	end
end
