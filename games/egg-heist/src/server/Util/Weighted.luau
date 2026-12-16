--!strict
-- Weighted random helpers.

local Weighted = {}

-- weights: { [key] = weight }. `order` (optional) fixes iteration order so results are
-- reproducible for a given random stream; defaults to sorted keys.
function Weighted.pick(weights: { [string]: number }, order: { string }?): string?
	local keys: { string }
	if order then
		keys = order
	else
		keys = {}
		for k in weights do
			table.insert(keys, k)
		end
		table.sort(keys)
	end
	local total = 0
	for _, k in keys do
		local w = weights[k]
		if type(w) == "number" and w > 0 then
			total += w
		end
	end
	if total <= 0 then
		return nil
	end
	local roll = math.random() * total
	local last: string? = nil
	for _, k in keys do
		local w = weights[k]
		if type(w) == "number" and w > 0 then
			last = k
			if roll < w then
				return k
			end
			roll -= w
		end
	end
	return last
end

function Weighted.choice<T>(list: { T }): T?
	if #list == 0 then
		return nil
	end
	return list[math.random(1, #list)]
end

return Weighted
