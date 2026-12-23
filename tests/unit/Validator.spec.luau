local Loader = require("../lib/loader")
local expect = require("../lib/expect")

return function(test)
	local loader = Loader.new()
	local Parameter = loader.require("Parameter")
	local Validator = loader.require("Validator")
	local validator = Validator.New(nil)

	test("matching types produce no messages", function()
		local messages = validator:CheckParamlist(
			{ Parameter.String("name"), Parameter.Number("amount") },
			{ "apple", 3 }
		)
		expect.equal(#messages, 0, "message count")
	end)

	test("a wrong type produces one warning that names the parameter", function()
		local messages = validator:CheckParamlist({ Parameter.String("name") }, { 123 })
		expect.equal(#messages, 1, "message count")
		expect.equal(messages[1].Type, "Warning", "message type")
		expect.contains(messages[1].Message, "'name'")
	end)

	-- Regression test for #1: Parameter.Any used to reject every value
	test("Any accepts any value except nil", function()
		local params = { Parameter.Any("value") }
		expect.equal(#validator:CheckParamlist(params, { "text" }), 0, "string")
		expect.equal(#validator:CheckParamlist(params, { {} }), 0, "table")
		expect.equal(#validator:CheckParamlist(params, {}), 1, "nil")
	end)

	test("Optional accepts nil", function()
		local messages = validator:CheckParamlist({ Parameter.Optional(Parameter.Number("amount")) }, {})
		expect.equal(#messages, 0, "message count")
	end)

	test("GetParamCount counts optional parameters only towards the maximum", function()
		local minCount, maxCount = validator:GetParamCount(0, {
			Parameter.String("name"),
			Parameter.Optional(Parameter.Number("amount")),
		})
		expect.equal(minCount, 1, "minimum")
		expect.equal(maxCount, 2, "maximum")
	end)
end
