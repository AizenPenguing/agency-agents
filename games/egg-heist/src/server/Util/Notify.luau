--!strict
-- Notify: fire the Notify remote at one player (kind: "info"|"success"|"warning"|"danger").
-- Light per-player dedupe so holding a prompt can't spam identical toasts.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local DEDUPE_SECONDS = 1.0
local lastSent: { [Player]: { text: string, at: number } } = setmetatable({}, { __mode = "k" }) :: any

local function notify(player: Player, kind: string, text: string)
	if not player or player.Parent == nil then
		return
	end
	local now = os.clock()
	local last = lastSent[player]
	if last and last.text == text and now - last.at < DEDUPE_SECONDS then
		return
	end
	lastSent[player] = { text = text, at = now }
	Remotes.get("Notify"):FireClient(player, kind, text)
end

return notify
