--[[
	Studio smoke test: checks EventBroker in a real Roblox server, with a real client.

	1. rojo serve smoke.project.json
	2. Connect from Studio and press Play
	3. Read the Output: every check prints PASS or FAIL, then a "done" line.
	   Press Stop to run the last check (hooks removed when the player leaves).

	SmokeTest.client.luau sends the requests. Run this before every release.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EventBroker = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("EventBroker")) :: any
local Parameter = EventBroker.Parameter

-- Parented at the end, so the client only finds the remotes once all are registered
local folder = Instance.new("Folder")
folder.Name = "SmokeTest"

local function makeRemote(className: string, name: string): any
	local remote = (Instance.new :: any)(className)
	remote.Name = name
	remote.Parent = folder
	return remote
end

local passed, failed = 0, 0

local function check(name: string, ok: boolean, detail: string?)
	if ok then
		passed += 1
		print(`[SmokeTest] PASS  {name}`)
	else
		failed += 1
		warn(`[SmokeTest] FAIL  {name}{if detail then ` ({detail})` else ""}`)
	end
end

local function entriesFor(remote: Instance): { any }
	local found = {}
	for _, entry in EventBroker.RetrieveLogs() do
		if entry.EventOrigin == remote:GetFullName() then
			table.insert(found, entry)
		end
	end
	return found
end

local function hasMessage(entries: { any }, text: string): boolean
	for _, entry in entries do
		for _, message in entry.EventLogs do
			if string.find(message.Message, text, 1, true) then
				return true
			end
		end
	end
	return false
end

local calls: { [string]: number } = {}

local function count(name: string)
	calls[name] = (calls[name] or 0) + 1
end

-- Registering twice throws; disconnect() frees the remote
do
	local remote = makeRemote("RemoteEvent", "Duplicate")
	local disconnect = EventBroker.RegisterRemote(remote, function() end)

	local ok, err = pcall(EventBroker.RegisterRemote, remote, function() end)
	check("registering a remote twice throws", not ok and string.find(tostring(err), "already been registered", 1, true) ~= nil, tostring(err))

	disconnect()
	check("registering again after disconnect() works", (pcall(EventBroker.RegisterRemote, remote, function() end)))
end

-- An old disconnect() leaves a newer registration alone
do
	local remote = makeRemote("RemoteFunction", "Reregistered")
	local disconnectOld = EventBroker.RegisterRemote(remote, function() end)
	disconnectOld()
	EventBroker.RegisterRemote(remote, function() end)
	disconnectOld()

	local ok = pcall(EventBroker.RegisterRemote, remote, function() end)
	check("an old disconnect() keeps the newer registration", not ok)
end

-- Without RegisterInfo: no parameter checks, nothing logged
local plain = makeRemote("RemoteEvent", "Plain")
EventBroker.RegisterRemote(plain, function()
	count("Plain")
end)

-- Strict mode rejects wrong types
local strict = makeRemote("RemoteEvent", "Strict")
EventBroker.RegisterRemote(strict, function()
	count("Strict")
end, {
	Parameters = { Parameter.String("name") },
	Strict = true,
})

-- Default mode logs wrong types but still runs the callback
local loose = makeRemote("RemoteEvent", "Loose")
EventBroker.RegisterRemote(loose, function()
	count("Loose")
end, {
	Parameters = { Parameter.String("name") },
})

-- An optional parameter can be left out
local optional = makeRemote("RemoteEvent", "Optional")
EventBroker.RegisterRemote(optional, function()
	count("Optional")
end, {
	Parameters = { Parameter.String("item"), Parameter.Optional(Parameter.Number("amount")) },
})

-- A trailing nil counts as an extra argument, if it arrives at all.
-- CountArgs isn't registered: it records how many arguments Roblox delivered.
local trailingNil = makeRemote("RemoteEvent", "TrailingNil")
EventBroker.RegisterRemote(trailingNil, function() end, {
	Parameters = { Parameter.String("item") },
})

local deliveredCount: number? = nil
makeRemote("RemoteEvent", "CountArgs").OnServerEvent:Connect(function(_player, ...)
	deliveredCount = select("#", ...)
end)

-- ForceLogging keeps calls without problems in the log
local forced = makeRemote("RemoteEvent", "Forced")
EventBroker.RegisterRemote(forced, function() end, { ForceLogging = true })

-- The deprecated API still works
local legacy = makeRemote("RemoteEvent", "Legacy")
EventBroker.RegisterRemoteEvent(legacy, function()
	count("Legacy")
end, { "value", "string" })

-- RemoteFunctions return the callback's value
local echo = makeRemote("RemoteFunction", "Echo")
EventBroker.RegisterRemote(echo, function(_player, _logId, value)
	return value
end)

-- UnreliableRemoteEvents run middleware and callback
local unreliable = makeRemote("UnreliableRemoteEvent", "Unreliable")
EventBroker.RegisterRemote(unreliable, function()
	count("Unreliable")
end)
EventBroker.AddMiddleware(unreliable, function()
	count("UnreliableMiddleware")
	return true
end)

-- Hooks fire for their player and remote, and are removed when the player leaves
local hooked = makeRemote("RemoteEvent", "Hooked")
EventBroker.RegisterRemote(hooked, function() end)

local function hookPlayer(player: Player)
	EventBroker.HookToPlayerEvent(hooked, player, function()
		count("Hook")
	end)
end

Players.PlayerAdded:Connect(hookPlayer)
for _, player in Players:GetPlayers() do
	hookPlayer(player)
end

Players.PlayerRemoving:Connect(function(player)
	task.wait(0.5) -- let EventBroker's own PlayerRemoving handler run first
	check(`hooks removed when {player.Name} left`, EventBroker.RemovePlayerHooks(player) == 0)
end)

-- The rate limit logs only the first blocked request
local spam = makeRemote("RemoteEvent", "Spam")
EventBroker.RegisterRemote(spam, function() end)

-- Not registered with EventBroker, so it's never rate-limited
local report = makeRemote("RemoteEvent", "Report")

report.OnServerEvent:Connect(function(_player, phase, echoed)
	task.wait(1) -- let hooks and the last requests finish

	if phase == "phase1" then
		check("RegisterRemote without RegisterInfo runs the callback", calls.Plain == 1)
		check("RegisterRemote without RegisterInfo logs nothing", #entriesFor(plain) == 0)
		check("strict mode only runs the valid call", calls.Strict == 1, `callback ran {calls.Strict or 0}x`)
		check("strict mode logs the rejection", hasMessage(entriesFor(strict), "Request rejected by strict mode"))
		check("default mode still runs the invalid call", calls.Loose == 1)
		check("default mode logs the type mismatch", hasMessage(entriesFor(loose), "Type mismatch"))
		check("an optional parameter can be left out", calls.Optional == 1 and #entriesFor(optional) == 0)
		check("ForceLogging keeps a call without problems", #entriesFor(forced) == 1)
		check("deprecated RegisterRemoteEvent runs and checks types", calls.Legacy == 1 and hasMessage(entriesFor(legacy), "Type mismatch"))
		check("RemoteFunction returns the callback's value", echoed == "hi", tostring(echoed))
		check("UnreliableRemoteEvent runs middleware and callback", calls.UnreliableMiddleware == 1 and calls.Unreliable == 1)
		check("hook fires once for its player and remote", calls.Hook == 1, `fired {calls.Hook or 0}x`)

		local warnedTrailingNil = hasMessage(entriesFor(trailingNil), "Paramlist larger than expected")
		if deliveredCount == 2 then
			check("a trailing nil counts as an extra argument", warnedTrailingNil)
		else
			print(`[SmokeTest] INFO  Roblox delivered {deliveredCount} of 2 arguments for ("Apple", nil); trailing nil check skipped`)
		end
	elseif phase == "phase2" then
		local spamEntries = entriesFor(spam)
		check("rate limit logs only the first blocked request", #spamEntries == 1 and hasMessage(spamEntries, "Rate limit exceeded"), `{#spamEntries} entries`)

		local stored = 0
		for _ in EventBroker.RetrieveLogs() do
			stored += 1
		end
		check("RetrieveLogCount matches the stored entries", EventBroker.RetrieveLogCount() == stored, `{EventBroker.RetrieveLogCount()} vs {stored}`)

		print(`[SmokeTest] done: {passed} passed, {failed} failed`)
	end
end)

folder.Parent = ReplicatedStorage
print("[SmokeTest] ready")
