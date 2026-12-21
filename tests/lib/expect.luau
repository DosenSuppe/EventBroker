--[[
	Small assertion helpers. Each one raises an error with a readable message,
	which the runner reports as a failed test.
]]

local function show(value: any): string
	return if type(value) == "string" then `"{value}"` else tostring(value)
end

local expect = {}

function expect.equal(actual: any, expected: any, label: string?)
	if actual ~= expected then
		error(`{label or "value"}: expected {show(expected)}, got {show(actual)}`, 2)
	end
end

function expect.truthy(value: any, label: string?)
	if not value then
		error(`{label or "value"}: expected a truthy value, got {show(value)}`, 2)
	end
end

function expect.contains(text: string, part: string, label: string?)
	if not string.find(text, part, 1, true) then
		error(`{label or "text"}: expected {show(text)} to contain {show(part)}`, 2)
	end
end

function expect.errors(fn: () -> (), part: string?)
	local ok, err = pcall(fn)
	if ok then
		error("expected an error, but none was raised", 2)
	end
	if part and not string.find(tostring(err), part, 1, true) then
		error(`expected an error containing {show(part)}, got {show(tostring(err))}`, 2)
	end
end

return expect
