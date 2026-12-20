# EventBroker

Server-side handling, validation and logging for Roblox `RemoteEvent`s, `UnreliableRemoteEvent`s, and `RemoteFunction`s.

You register a callback for each remote. EventBroker then wraps every request from a client with per-player rate limiting, per-remote middleware and parameter type checks. It also keeps a log of the requests that went wrong, so you can see who sent what and why it was rejected.

## Features

- **Logged requests:** every request gets a log entry. Problems such as type mismatches, blocked requests and errors are attached as messages.
- **Parameter checks:** declare the expected arguments of a remote, and EventBroker logs every mismatch.
- **Rate limiting:** a per-player request limit across all remotes.
- **Middleware:** functions per remote that allow or block a request before your callback runs.
- **Assertion helpers:** check a value and log a failure in one call.
- **Bounded log:** a ring buffer of recent problem requests, with queries and statistics.
- **Hooks:** watch a specific player's traffic on a remote, including estimated packet sizes.
- **Typed:** written in strict Luau.

## Installation

Add EventBroker to your `wally.toml`:

```toml
[dependencies]
eventbroker = "dosensuppe/eventbroker@2.4.0"
```

Then run `wally install`.

EventBroker only works on the **server**, so require it from server scripts. With the usual Wally setup, the package is in `ReplicatedStorage.Packages`:

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local EventBroker = require(ReplicatedStorage.Packages.EventBroker)
```

## Quick start

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local EventBroker = require(ReplicatedStorage.Packages.EventBroker)
local Parameter = EventBroker.Parameter

EventBroker.Initialize()

EventBroker.RegisterRemote(ReplicatedStorage.Remotes.SendChat, function(player, logId, message)
	if not EventBroker.AssertTrue(logId, typeof(message) == "string" and #message <= 200, "Invalid chat message") then
		return
	end

	broadcastMessage(player, message)
end, {
	Parameters = { Parameter.String("message") },
	ForceLogging = false,
})
```

## How a request is handled

For every request to a registered remote, EventBroker goes through these steps in order:

1. **Rate limit.** If the player has sent more than `RateLimitMaxRequests` requests (to any registered remote) in the current `RateLimitWindow`, the request is dropped. Only the first dropped request in each window is logged, as an error.
2. **Log entry.** A log entry is created for the request.
3. **Middleware.** The remote's middleware runs in the order it was added. If one returns `false` or raises an error, the request is blocked and the reason is logged.
4. **Parameter checks.** The arguments are compared with the declared parameters. Mismatches and a wrong number of arguments are logged as warnings. **The request is not blocked, unless `Strict` is set.**
5. **Callback.** Your callback runs. If it raises an error, the error and its traceback are logged, and printed to the output in debugging mode.
6. **Cleanup.** If no messages were added to the entry and `ForceLogging` is off, the entry is removed again. The log only keeps requests that had problems.
7. **Hooks.** Hooks for this player and remote receive the request.

## Registering remotes

```lua
local disconnect = EventBroker.RegisterRemote(remote, callback, registerInfo)
```

- `remote` is a `RemoteEvent`, `UnreliableRemoteEvent`, or a `RemoteFunction`.
- `callback` is called as `callback(player, logId, ...)`, with the client's arguments after `logId`. Use `logId` to attach messages to this request's log entry (see [Messages and assertions](#messages-and-assertions)).
- `registerInfo` is an optional table with two fields:
  - `Parameters`: the expected arguments (see [Parameters](#parameters)).
  - `ForceLogging`: if `true`, every request stays in the log, even ones without problems.
  - `Strict`: if `true`, a request with wrong parameters is rejected. The callback doesn't run, the request stays in the log, and a `RemoteFunction` returns `nil` to the client. Only has an effect together with `Parameters`.
- `disconnect()` stops EventBroker from handling the remote.

Every call counts toward the per-player rate limit, which all remotes share. High-frequency remotes, such as unreliable position updates, use it up quickly: raise `RateLimitMaxRequests` or don't register them.

For a `RemoteFunction`, the callback's return value is sent back to the client. If the request is blocked or the callback fails, the client receives `nil`. A `RemoteFunction` can only have one callback: registering it again throws an error; call `disconnect()` first to register it again.

```lua
EventBroker.RegisterRemote(ReplicatedStorage.Remotes.GetStat, function(player, logId, statName)
	if not EventBroker.AssertInList(logId, statName, { "Coins", "Level" }) then
		return nil
	end

	return getStat(player, statName)
end, {
	Parameters = { Parameter.String("statName") },
	ForceLogging = false,
})
```

## Parameters

Parameters describe the expected arguments in order. The builders are in `EventBroker.Parameter`:

| Builder | Accepts |
| --- | --- |
| `Parameter.String(name)` | a string |
| `Parameter.Number(name)` | a number |
| `Parameter.Boolean(name)` | a boolean |
| `Parameter.Table(name)` | a table |
| `Parameter.Any(name)` | any value except `nil` |
| `Parameter.Optional(parameter)` | the same as `parameter`, or `nil` |

```lua
Parameters = {
	Parameter.String("itemId"),
	Parameter.Number("quantity"),
	Parameter.Optional(Parameter.Table("options")),
}
```

The `name` only appears in log messages.

**By default, parameter checks only log; they don't block.** Set `Strict = true` to reject requests with wrong parameters. Either way, check the values your code relies on, such as ranges: a type check doesn't catch NaN or a quantity of 1,000,000. When a client sends the wrong types, a warning is logged and your callback still runs with the wrong values. Check every value your code relies on:

```lua
EventBroker.RegisterRemote(ReplicatedStorage.Remotes.Purchase, function(player, logId, itemId, quantity)
	if not EventBroker.AssertTrue(logId, typeof(quantity) == "number", "quantity must be a number") then
		return
	end

	-- Also rejects NaN and infinity, which pass as numbers
	if not EventBroker.AssertInRange(logId, quantity, 1, 10) then
		return
	end

	processPurchase(player, itemId, quantity)
end, {
	Parameters = { Parameter.String("itemId"), Parameter.Number("quantity") },
	ForceLogging = false,
})
```

There are no builders for other Roblox types such as `Vector3` or `Instance` yet. Use `Parameter.Any` and check the type in your callback, for example `typeof(position) == "Vector3"`.

## Middleware

Middleware runs before your callback, for one remote, and decides whether a request goes through. It's called as `middleware(player, logId, ...)` with the client's arguments. Return `true` to continue or `false` to block.

```lua
local function staffOnly(player: Player, logId: number, ...): boolean
	return EventBroker.AssertTrue(logId, isStaff(player), "Player is not staff")
end

EventBroker.AddMiddleware(ReplicatedStorage.Remotes.BanUser, staffOnly)
```

- Middleware for a remote runs in the order it was added. The first one that returns `false` stops the request.
- A blocked request is logged with the warning "Request blocked by middleware". An error inside middleware also blocks the request and is logged with its traceback.
- Middleware runs **before** the parameter checks, so it receives the raw arguments from the client.
- `EventBroker.RemoveMiddleware(remote, middleware)` removes it again. Pass the same function you added.

Middleware doesn't receive the remote. To share one middleware between remotes that need different settings, create one per remote:

```lua
local function cooldown(seconds: number)
	local lastRequest: { [number]: number } = {}

	return function(player: Player, logId: number, ...): boolean
		local now = os.clock()
		if now - (lastRequest[player.UserId] or 0) < seconds then
			return false
		end
		lastRequest[player.UserId] = now
		return true
	end
end

EventBroker.AddMiddleware(ReplicatedStorage.Remotes.Trade, cooldown(30))
EventBroker.AddMiddleware(ReplicatedStorage.Remotes.Emote, cooldown(2))
```

## Messages and assertions

Callbacks and middleware receive a `logId`. Use it to attach messages to the request's log entry. Any message keeps the entry in the log.

```lua
EventBroker.LogInfo(logId, "Player used a gift code")
EventBroker.LogWarning(logId, "Excessively spamming the purchase event")
EventBroker.LogError(logId, "Tried to buy an item that doesn't exist")
```

`EventBroker.AddMessage(logId, { Type = "Warning", Message = "..." })` does the same with a message table. `Type` is `"Info"`, `"Warning"` or `"Error"`.

The assertion helpers check a value, log an error message if the check fails, and return whether it passed:

| Function | Passes when |
| --- | --- |
| `AssertTrue(logId, value, failMessage?)` | `value` is `true` |
| `AssertInList(logId, element, list)` | `element` is in `list` |
| `AssertInRange(logId, value, min, max, failMessage?)` | `min <= value <= max` (fails for NaN) |
| `AssertStringPattern(logId, text, pattern, failMessage?)` | `text` matches the Lua pattern `pattern` |

`AssertInRange` and `AssertStringPattern` expect a number and a string. Since parameter checks don't block, check the type first when the value comes from a client. Otherwise a wrong type makes the helper raise an error, which EventBroker catches and logs as a failed callback.

## Logs

The log is an in-memory ring buffer with room for `MaxLogCount` entries. When it's full, the oldest entries are overwritten. It keeps requests that got at least one message, and every request of remotes registered with `ForceLogging = true`.

Each entry has these fields:

| Field | Content |
| --- | --- |
| `LogId` | a unique string ID |
| `Type` | `"RemoteEvent"`, `"UnreliableRemoteEvent"`, or `"RemoteFunction"` |
| `EventOrigin` | the remote's full name, e.g. `ReplicatedStorage.Remotes.Purchase` |
| `Sender` | the player's `UserId` |
| `Timestamp` | when the request arrived, in Unix seconds (`os.time()`) |
| `EventLogs` | the attached messages: `{ Type, Message }` |
| `Paramlist` | the declared parameters |
| `GivenParams` | the arguments the client sent |

The `logId` number your callbacks receive is the entry's position in the buffer. `LogId` is a separate, unique string.

| Function | Returns |
| --- | --- |
| `RetrieveLogs()` | the buffer itself (see below) |
| `RetrieveLog(id)` | the entry and its position, by `LogId` string or by position |
| `RetrieveLogCount()` | the number of stored entries |
| `RetrieveLogsBySender(userId)` | entries from one player |
| `RetrieveLogsByTimeRange(start?, finish?)` | entries with `start <= Timestamp <= finish` (defaults: `0` and now) |
| `RetrieveLogsWithInfoCount(count)` | entries with at least `count` messages of any type |
| `GetStatistics()` | `TotalLogs`, `ErrorLogs`, `WarningLogs`, `EventTypes` and `RateLimitedUsers` |

`RetrieveLogs()` returns the live buffer. It can have gaps, so loop over it with `for _, entry in logs do`, not with `#logs` or `ipairs`, and don't modify it. None of the functions sort their results; sort by `Timestamp` if you need chronological order.

In `GetStatistics()`:
- `ErrorLogs` and `WarningLogs` count error and warning **messages** across all stored entries.
- `EventTypes` counts entries per remote type.
- `RateLimitedUsers` is the number of players currently over the rate limit.

Checking for suspicious players every 30 seconds:

```lua
task.spawn(function()
	local lastCheck = os.time()

	while true do
		task.wait(30)
		local now = os.time()

		for _, entry in EventBroker.RetrieveLogsByTimeRange(lastCheck, now) do
			if #entry.EventLogs >= 3 then
				warn(`Suspicious activity from {entry.Sender} on {entry.EventOrigin}: {#entry.EventLogs} messages`)
			end
		end

		lastCheck = now
	end
end)
```

## Hooks

Hooks let you watch what one player sends to one remote, for example while investigating a suspected exploiter:

```lua
local stopWatching = EventBroker.HookToPlayerEvent(ReplicatedStorage.Remotes.Trade, player, function(dataLog)
	print(dataLog.RemoteLog.GivenParams)      -- the arguments, see the log entry fields above
	print(dataLog.PackageInfo.EstimatedSize)  -- estimated size of the request in bytes
	print(dataLog.Response)                   -- what the callback returned
end)

stopWatching()
```

- Hooks only receive requests that reached your callback and finished without an error. Rate-limited, blocked and failed requests don't trigger them.
- Hooks aren't removed automatically when the player leaves. Call the returned function, or `EventBroker.RemovePlayerHooks(player)`, when you're done.
- The size estimate comes from [RemotePacketSizeCounter](https://wally.run/package/pysephwasntavailable/remotepacketsizecounter). Its functions are also available as `EventBroker.GetPacketSize` and `EventBroker.GetDataByteSize`.

## Configuration

Call `Configure` once at startup, before registering remotes. Only the keys you pass are changed:

```lua
EventBroker.Configure({
	MaxLogCount = 20_000,
	RateLimitWindow = 60,
	RateLimitMaxRequests = 150,
	DebuggingMode = false,
})
```

| Key | Default | Meaning |
| --- | --- | --- |
| `MaxLogCount` | `15000` | entries the log keeps before overwriting the oldest |
| `CleanupInterval` | `10` | seconds between log cleanups and debug reports |
| `RateLimitWindow` | `60` | length of the rate-limit window in seconds |
| `RateLimitMaxRequests` | `100` | requests per player per window, counted across all registered remotes |
| `DebuggingMode` | `true` in Studio, otherwise `false` | prints failed callbacks and middleware to the output, plus a log report every `CleanupInterval` |

The keys are case-sensitive, and unknown keys are ignored: `maxLogCount` does nothing.

EventBroker currently starts its cleanup loop as soon as it's required. Still call `EventBroker.Initialize()` once at startup, because starting on `require` will be removed in a future version. Calling it more than once is safe.

## Migrating from the old API

`RegisterRemoteEvent` and `RegisterRemoteFunction` still work but are deprecated. They take the old string parameter list and return nothing, so they can't be disconnected.

| Old | New |
| --- | --- |
| `RegisterRemoteEvent(remote, callback, paramlist, forceLogging)` | `RegisterRemote(remote, callback, { Parameters = ..., ForceLogging = forceLogging })` |
| `RegisterRemoteFunction(...)` | `RegisterRemote(...)`, which detects the remote type |
| `{ "message", "string" }` | `{ Parameter.String("message") }` |
| `{ "count", "number?" }` | `{ Parameter.Optional(Parameter.Number("count")) }` |
| `"string\|number"` (unions) | not supported; use `Parameter.Any` and check the type |
| `"integer"`, `"range[1,5]"` | not supported; use `Parameter.Number` and `AssertInRange` |
| middleware `(player, logIndex, remoteObject, ...)` | `(player, logId, ...)`; the remote is no longer passed |

## Troubleshooting

- **`Configure` has no effect:** the keys are PascalCase, e.g. `MaxLogCount`, not `maxLogCount`.
- **The callback never runs:** look at the player's log entries with `RetrieveLogsBySender(player.UserId)`. The request may have been rate-limited or blocked by middleware.
- **Errors in a callback don't appear in the output:** turn on `DebuggingMode` (on in Studio by default). The error and its traceback are always in the request's log entry.
- **All of a player's remotes stop working for up to a minute:** the player hit the rate limit, which all remotes share. Check `GetStatistics().RateLimitedUsers`, and raise `RateLimitMaxRequests` if one remote sends very often.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for the branch workflow, PR titles and the local checks.

## License

MIT, see [LICENSE](LICENSE).
