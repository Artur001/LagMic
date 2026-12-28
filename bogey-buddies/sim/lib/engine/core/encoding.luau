--!strict
-- Base64 for buffers: JSON text of HttpService and the scene dump.

local LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local PAD = string.byte("=")

local Encoding = {}

function Encoding.toBase64(content: buffer): buffer
	local length = buffer.len(content)
	local out = buffer.create(math.ceil(length / 3) * 4)
	local at = 0
	for index = 0, length - 1, 3 do
		local left = length - index
		local b = if left > 1 then buffer.readu8(content, index + 1) else 0
		local c = if left > 2 then buffer.readu8(content, index + 2) else 0
		local bits = buffer.readu8(content, index) * 65536 + b * 256 + c
		for place = 0, 3 do
			local digit = bit32.extract(bits, 18 - place * 6, 6)
			buffer.writeu8(out, at + place, if place > left then PAD else string.byte(LETTERS, digit + 1))
		end
		at += 4
	end
	return out
end

local valueOf: { [number]: number } = {}
for index = 1, #LETTERS do
	valueOf[string.byte(LETTERS, index)] = index - 1
end

function Encoding.fromBase64(text: string): buffer
	local length = #text // 4 * 3
	local padding = #(string.match(text, "=*$") :: string)
	local out = buffer.create(length - padding)
	for index = 0, #text // 4 - 1 do
		local bits = 0
		for place = 1, 4 do
			bits = bits * 64 + (valueOf[string.byte(text, index * 4 + place)] or 0)
		end
		for place = 0, 2 do
			local target = index * 3 + place
			if target < length - padding then
				buffer.writeu8(out, target, bit32.extract(bits, 16 - place * 8, 8))
			end
		end
	end
	return out
end

return Encoding
