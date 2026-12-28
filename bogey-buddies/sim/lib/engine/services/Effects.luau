--!nonstrict
--[[
	Particle emitters. Nothing is drawn; what a player would see start is recorded in session.vfxLog
	{ time, peer, kind, name, count, position, emitter }:
		kind "Emit"     a burst of count particles
		kind "Enabled"  a steady emitter was switched on or appeared (count: its Rate)
	Roblox may lose a burst of an emitter that came into the world in the same frame. Here it is always lost, with a warning.
	Beams, trails, fire, smoke and sparkles only keep their properties.
]]

return function(engine)
	local OnClients = engine.include("services/logic/OnClients.luau")(engine)
	local session = engine.session
	session.vfxLog = {}

	local function positionOf(instance)
		local parent = instance.Parent
		if engine.isA(parent, "Attachment") then
			return parent.WorldPosition
		end
		return if engine.isA(parent, "BasePart") then parent.Position else nil
	end

	local function record(peer, self, kind, count)
		if not peer.isServer and engine.raw(self).inGame then
			table.insert(session.vfxLog, {
				time = session.now,
				peer = peer,
				kind = kind,
				name = self.Name,
				count = count,
				position = positionOf(self),
				emitter = self,
			})
		end
	end

	local entered = setmetatable({}, { __mode = "k" }) -- when an emitter came into the world
	engine.methods("ParticleEmitter", {
		Emit = function(peer, self, count)
			if not peer.isServer and entered[engine.raw(self)] == session.now then
				engine.warn(
					peer,
					`rosim: {self:GetFullName()} came into the world just now, its burst is lost`
				)
				return
			end
			record(peer, self, "Emit", count)
			if peer.isServer then
				OnClients.all(self, function(client, copy)
					record(client, copy, "Emit", count)
				end)
			end
		end,
		Clear = function() end,
	})

	engine.methods("Trail", {
		Clear = function() end,
	})
	engine.methods("Beam", {
		SetTextureOffset = function() end,
	})

	engine.setters("ParticleEmitter", {
		Enabled = function(peer, self, enabled)
			if enabled and self.Rate > 0 then
				record(peer, self, "Enabled", self.Rate)
			end
		end,
	})
	engine.onEnterGame("ParticleEmitter", function(peer, self)
		entered[engine.raw(self)] = session.now
		if self.Enabled and self.Rate > 0 then
			record(peer, self, "Enabled", self.Rate)
		end
	end)
end
