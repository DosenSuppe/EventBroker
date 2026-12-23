local Loader = require("../lib/loader")
local expect = require("../lib/expect")

local function setup(maxLogCount: number?)
	local loader = Loader.new()
	local Logger = loader.require("Logger")
	local logger = Logger.New({ _maxLogCount = maxLogCount or 10 })
	return logger
end

-- A log entry with a fresh ID, like RemoteHandler creates them
local function entry(logger: any, overrides: { [string]: any }?)
	overrides = overrides or {}

	local log = {
		Type = "RemoteEvent",
		EventOrigin = "ReplicatedStorage.Test",
		Sender = 1,
		LogId = logger:GenerateLogId(),
		EventLogs = {},
		Paramlist = {},
		GivenParams = {},
		Timestamp = 100,
	}

	for key, value in overrides :: {} do
		log[key] = value
	end

	return log
end

local function storedCount(logger: any): number
	local count = 0
	for _ in logger:RetrieveLogs() do
		count += 1
	end
	return count
end

return function(test)
	test("GenerateLogId gives unique IDs and tracks them", function()
		local logger = setup()

		local first = logger:GenerateLogId()
		local second = logger:GenerateLogId()

		expect.truthy(first ~= second, "IDs differ")
		expect.equal(logger:GetUsedLogIdsCount(), 2, "tracked IDs")
	end)

	test("AddLogEntry stores the entry and returns its index", function()
		local logger = setup()

		local first = logger:AddLogEntry(entry(logger))
		local second = logger:AddLogEntry(entry(logger))

		expect.equal(first, 1, "first index")
		expect.equal(second, 2, "second index")
		expect.equal(logger:RetrieveLogCount(), 2, "count")
	end)

	test("RemoveLogEntry removes the entry, frees its ID and lowers the count", function()
		local logger = setup()
		local index = logger:AddLogEntry(entry(logger))

		logger:RemoveLogEntry(index)

		expect.equal(logger:RetrieveLogCount(), 0, "count")
		expect.equal(logger:GetUsedLogIdsCount(), 0, "tracked IDs")
		expect.equal(logger.LogHistory[index], nil, "slot")
	end)

	test("removing an empty slot leaves the count alone", function()
		local logger = setup()
		logger:AddLogEntry(entry(logger))

		logger:RemoveLogEntry(5)
		logger:RemoveLogEntry(1)
		logger:RemoveLogEntry(1)

		expect.equal(logger:RetrieveLogCount(), 0, "count")
	end)

	-- Regression test for #16: the count used to drift upwards when the buffer wrapped
	test("the count stays correct when the buffer wraps over removed entries", function()
		local logger = setup(3)

		local first = logger:AddLogEntry(entry(logger))
		local second = logger:AddLogEntry(entry(logger))
		logger:AddLogEntry(entry(logger))
		logger:RemoveLogEntry(second)

		-- The next write lands on slot 1 and overwrites the oldest entry
		logger:AddLogEntry(entry(logger))

		expect.equal(first, 1, "the overwritten slot")
		expect.equal(storedCount(logger), 2, "entries really stored")
		expect.equal(logger:RetrieveLogCount(), 2, "LogCount")
	end)

	test("a full buffer overwrites the oldest entry and frees its ID", function()
		local logger = setup(2)

		local oldest = entry(logger)
		logger:AddLogEntry(oldest)
		logger:AddLogEntry(entry(logger))
		logger:AddLogEntry(entry(logger))

		expect.equal(logger:RetrieveLogCount(), 2, "count")
		expect.equal(logger:GetUsedLogIdsCount(), 2, "tracked IDs")
		local found = logger:RetrieveLog(oldest.LogId)
		expect.equal(found, nil, "the overwritten entry")
	end)

	test("AddMessage appends to the entry at that index", function()
		local logger = setup()
		local index = logger:AddLogEntry(entry(logger))

		logger:AddMessage(index, { Type = "Warning", Message = "one" })
		logger:AddMessage(index, { Type = "Error", Message = "two" })

		local messages = logger.LogHistory[index].EventLogs
		expect.equal(#messages, 2, "message count")
		expect.equal(messages[2].Message, "two", "order")
	end)

	test("AddMessage on an empty slot does nothing", function()
		local logger = setup()

		logger:AddMessage(7, { Type = "Warning", Message = "lost" })

		expect.equal(storedCount(logger), 0, "stored entries")
	end)

	test("RetrieveLog finds an entry by index and by ID", function()
		local logger = setup()
		local log = entry(logger)
		local index = logger:AddLogEntry(log)

		local byIndex, foundIndex = logger:RetrieveLog(index)
		expect.equal(byIndex, log, "by index")
		expect.equal(foundIndex, index, "index returned for an index")

		local byId, indexOfId = logger:RetrieveLog(log.LogId)
		expect.equal(byId, log, "by ID")
		expect.equal(indexOfId, index, "index returned for an ID")
	end)

	test("RetrieveLog returns nothing for unknown IDs", function()
		local logger = setup()

		local found, index = logger:RetrieveLog("no-such-id")

		expect.equal(found, nil, "entry")
		expect.equal(index, nil, "index")
	end)

	test("RetrieveLogsBySender returns only that player's entries", function()
		local logger = setup()
		logger:AddLogEntry(entry(logger, { Sender = 1 }))
		logger:AddLogEntry(entry(logger, { Sender = 2 }))
		logger:AddLogEntry(entry(logger, { Sender = 1 }))

		expect.equal(#logger:RetrieveLogsBySender(1), 2, "player 1")
		expect.equal(#logger:RetrieveLogsBySender(2), 1, "player 2")
		expect.equal(#logger:RetrieveLogsBySender(3), 0, "player 3")
	end)

	test("RetrieveLogsByTimeRange includes both ends of the range", function()
		local logger = setup()
		logger:AddLogEntry(entry(logger, { Timestamp = 10 }))
		logger:AddLogEntry(entry(logger, { Timestamp = 20 }))
		logger:AddLogEntry(entry(logger, { Timestamp = 30 }))

		expect.equal(#logger:RetrieveLogsByTimeRange(10, 20), 2, "10 to 20")
		expect.equal(#logger:RetrieveLogsByTimeRange(21, 29), 0, "21 to 29")
		expect.equal(#logger:RetrieveLogsByTimeRange(nil, 20), 2, "up to 20")
		expect.equal(#logger:RetrieveLogsByTimeRange(20, 30), 2, "20 to 30")
	end)

	test("RetrieveLogsWithInfoCount returns entries with at least that many messages", function()
		local logger = setup()
		local message = { Type = "Info", Message = "x" }
		logger:AddLogEntry(entry(logger, { EventLogs = {} }))
		logger:AddLogEntry(entry(logger, { EventLogs = { message } }))
		logger:AddLogEntry(entry(logger, { EventLogs = { message, message } }))

		expect.equal(#logger:RetrieveLogsWithInfoCount(1), 2, "at least 1")
		expect.equal(#logger:RetrieveLogsWithInfoCount(2), 1, "at least 2")
		expect.equal(#logger:RetrieveLogsWithInfoCount(3), 0, "at least 3")
	end)

	test("GetStatistics counts entries, errors, warnings and event types", function()
		local logger = setup()
		local warning = { Type = "Warning", Message = "w" }
		local errorMessage = { Type = "Error", Message = "e" }
		logger:AddLogEntry(entry(logger, { Type = "RemoteEvent", EventLogs = { warning, errorMessage } }))
		logger:AddLogEntry(entry(logger, { Type = "RemoteFunction", EventLogs = { errorMessage } }))
		logger:AddLogEntry(entry(logger, { Type = "RemoteEvent" }))

		local stats = logger:GetStatistics()

		expect.equal(stats.TotalLogs, 3, "TotalLogs")
		expect.equal(stats.ErrorLogs, 2, "ErrorLogs")
		expect.equal(stats.WarningLogs, 1, "WarningLogs")
		expect.equal(stats.EventTypes.RemoteEvent, 2, "RemoteEvent entries")
		expect.equal(stats.EventTypes.RemoteFunction, 1, "RemoteFunction entries")
	end)
end
