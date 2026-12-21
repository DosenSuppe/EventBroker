local Loader = require("../lib/loader")
local expect = require("../lib/expect")

-- A logger stand-in that records the messages instead of storing log entries
local function setup()
	local loader = Loader.new()
	local Assert = loader.require("Assert")

	local recorded = {}
	local logger = {
		AddMessage = function(_, logId, message)
			table.insert(recorded, { logId = logId, message = message })
		end,
	}

	return Assert.New(logger), recorded
end

return function(test)
	test("AssertInList passes for an element in the list", function()
		local asserts, recorded = setup()

		expect.equal(asserts:AssertInList(1, "Apple", { "Apple", "Book" }), true, "result")
		expect.equal(#recorded, 0, "messages")
	end)

	test("AssertInList logs an error for an element that isn't in the list", function()
		local asserts, recorded = setup()

		expect.equal(asserts:AssertInList(7, "Car", { "Apple", "Book" }), false, "result")
		expect.equal(#recorded, 1, "messages")
		expect.equal(recorded[1].logId, 7, "log index")
		expect.equal(recorded[1].message.Type, "Error", "message type")
		expect.contains(recorded[1].message.Message, "Car")
	end)

	test("Assert returns the value and logs only when it's false", function()
		local asserts, recorded = setup()

		expect.equal(asserts:Assert(1, true), true, "true")
		expect.equal(#recorded, 0, "no message for true")

		expect.equal(asserts:Assert(1, false), false, "false")
		expect.equal(recorded[1].message.Message, "Assert failed!", "default message")
	end)

	test("Assert uses the custom failure message", function()
		local asserts, recorded = setup()

		asserts:Assert(1, false, "Player is not staff!")

		expect.equal(recorded[1].message.Message, "Player is not staff!", "message")
	end)

	test("AssertInRange includes both ends of the range", function()
		local asserts, recorded = setup()

		expect.equal(asserts:AssertInRange(1, 1, 1, 10), true, "minimum")
		expect.equal(asserts:AssertInRange(1, 10, 1, 10), true, "maximum")
		expect.equal(asserts:AssertInRange(1, 5.5, 1, 10), true, "inside")
		expect.equal(#recorded, 0, "messages")
	end)

	test("AssertInRange logs values outside the range", function()
		local asserts, recorded = setup()

		expect.equal(asserts:AssertInRange(1, 0, 1, 10), false, "below")
		expect.equal(asserts:AssertInRange(1, 11, 1, 10), false, "above")
		expect.equal(#recorded, 2, "messages")
		expect.contains(recorded[1].message.Message, "[1, 10]")
	end)

	-- NaN compares false with everything, so it is outside every range
	test("AssertInRange rejects NaN", function()
		local asserts = setup()

		expect.equal(asserts:AssertInRange(1, 0 / 0, 1, 10), false, "NaN")
	end)

	test("AssertInRange rejects infinity", function()
		local asserts = setup()

		expect.equal(asserts:AssertInRange(1, math.huge, 1, 10), false, "infinity")
	end)

	test("AssertStringPattern checks the pattern", function()
		local asserts, recorded = setup()

		expect.equal(asserts:AssertStringPattern(1, "abc123", "^%a+%d+$"), true, "match")
		expect.equal(#recorded, 0, "no message for a match")

		expect.equal(asserts:AssertStringPattern(1, "123abc", "^%a+%d+$"), false, "no match")
		expect.equal(#recorded, 1, "message for a mismatch")
	end)
end
