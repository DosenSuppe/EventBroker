--[[
	Runs the unit tests: lune run tests/run.luau

	Every file in tests/unit/ ending in .spec.luau returns a function that
	receives `test(name, fn)` and registers its tests with it.
	Exits with code 1 if any test fails, so CI fails too.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")

local passed, failed = 0, 0

local specs = {}
for _, name in fs.readDir("tests/unit") do
	if string.match(name, "%.spec%.luau$") then
		table.insert(specs, name)
	end
end
table.sort(specs)

for _, specFile in specs do
	print(specFile)

	local register = require(`./unit/{string.gsub(specFile, "%.luau$", "")}`)

	register(function(name: string, fn: () -> ())
		local ok, err = pcall(fn)
		if ok then
			passed += 1
			print(`  ok    {name}`)
		else
			failed += 1
			print(`  FAIL  {name}\n        {err}`)
		end
	end)
end

print(`\n{passed} passed, {failed} failed`)

if failed > 0 then
	process.exit(1)
end
