--[[
	Turns hundreds of positions into the few spots a designer has to look at.
]]

local Clusters = {}

function Clusters.new(radius)
	return { radius = radius, list = {}, total = 0 }
end

-- Adds a position to the spot it lies in or starts a new one. `example` is kept from the first position of a spot.
-- Returns how many positions the spot has now.
function Clusters.add(clusters, pos, example)
	clusters.total += 1
	for _, cluster in clusters.list do
		if (cluster.pos - pos).Magnitude < clusters.radius then
			cluster.count += 1
			return cluster.count
		end
	end
	table.insert(clusters.list, { pos = pos, count = 1, example = example })
	return 1
end

-- The spots, most frequent first.
function Clusters.sorted(clusters)
	local list = table.clone(clusters.list)
	table.sort(list, function(a, b)
		if a.count ~= b.count then
			return a.count > b.count
		end
		return if a.pos.X ~= b.pos.X then a.pos.X < b.pos.X else a.pos.Z < b.pos.Z
	end)
	return list
end

return Clusters
