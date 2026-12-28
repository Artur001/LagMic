--!nonstrict
--[[
	PhysicsService: collision groups can be made and named. Bodies do not collide in this engine, so that is all.
]]

local MOST = 32

return function(engine)
	local groups = {} -- by peer

	local function groupsOf(peer)
		groups[peer] = groups[peer] or { Default = true }
		return groups[peer]
	end

	local function known(peer, name)
		if not groupsOf(peer)[name] then
			engine.fail(`Collision group "{name}" does not exist.`)
		end
	end

	engine.methods("PhysicsService", {
		RegisterCollisionGroup = function(peer, _, name)
			local own = groupsOf(peer)
			local count = 0
			for _ in own do
				count += 1
			end
			if not own[name] and count >= MOST then
				engine.fail("Cannot register collision group: there are too many.")
			end
			own[name] = true
		end,
		IsCollisionGroupRegistered = function(peer, _, name)
			return groupsOf(peer)[name] == true
		end,
		CollisionGroupSetCollidable = function(peer, _, first, second, _collidable)
			known(peer, first)
			known(peer, second)
		end,
	})
end
