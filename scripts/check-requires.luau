--[[
	Checks that every static require path in EventBroker and the examples points
	at a ModuleScript that exists in the built dev place.

	The dev place puts EventBroker in ReplicatedStorage.Packages, next to its
	Wally dependencies, which is the same layout a Wally install has. A wrong
	number of `.Parent` hops or a misspelled module name fails here, instead of
	in a published release.

	Usage: lune run scripts/check-requires.luau build/dev.rbxl
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local SCAN_ROOTS = {
	"ReplicatedStorage.Packages.EventBroker",
	"ServerScriptService.Examples",
}

local placePath = process.args[1] or "build/dev.rbxl"
local game = roblox.deserializePlace(fs.readFile(placePath))

local function findPath(path: string)
	local current = game
	for _, name in string.split(path, ".") do
		current = current:FindFirstChild(name)
		if current == nil then
			return nil
		end
	end
	return current
end

local function stripComments(source: string): string
	source = string.gsub(source, "%-%-%[(=*)%[.-%]%1%]", "")
	source = string.gsub(source, "%-%-[^\n]*", "")
	return source
end

-- Resolves a dotted path like `script.Parent.Types` or `game.ReplicatedStorage.X`.
-- Returns the instance, or nil and the part of the path that didn't resolve.
local function resolve(from, expression: string)
	local parts = string.split(expression, ".")
	local current = if parts[1] == "script" then from else game
	local walked = parts[1]

	for i = 2, #parts do
		local name = parts[i]
		local nextInstance = if name == "Parent" then current.Parent else current:FindFirstChild(name)
		if nextInstance == nil then
			local location = if current == game then "" else ` ({current:GetFullName()})`
			return nil, `{walked}{location} has no {if name == "Parent" then "parent" else `child "{name}"`}`
		end
		current = nextInstance
		walked ..= "." .. name
	end

	return current, nil
end

local failures = {}
local checked = 0
local skipped = 0

for _, rootPath in SCAN_ROOTS do
	local root = findPath(rootPath)
	if root == nil then
		table.insert(failures, `{rootPath} is missing from {placePath}`)
		continue
	end

	local scripts = root:GetDescendants()
	table.insert(scripts, root)

	for _, container in scripts do
		if not container:IsA("LuaSourceContainer") then
			continue
		end

		local source = stripComments(container.Source)
		for argument in string.gmatch(source, "require%s*%(([^%)]*)%)") do
			local expression = string.match(argument, "^%s*(.-)%s*$") :: string
			local isStatic = string.match(expression, "^[%w_%.]+$") ~= nil
				and (string.match(expression, "^script%.") ~= nil or string.match(expression, "^game%.") ~= nil)

			if not isStatic then
				skipped += 1
				print(`skip  {container:GetFullName()}: require({expression}) is not a static path`)
				continue
			end

			checked += 1
			local target, problem = resolve(container, expression)
			if target == nil then
				table.insert(failures, `{container:GetFullName()}: require({expression}): {problem}`)
			elseif not target:IsA("ModuleScript") then
				table.insert(
					failures,
					`{container:GetFullName()}: require({expression}) is a {target.ClassName}, not a ModuleScript`
				)
			end
		end
	end
end

for _, failure in failures do
	print(`FAIL  {failure}`)
end

print(`Checked {checked} require paths, {#failures} failed, {skipped} skipped.`)
process.exit(if #failures > 0 then 1 else 0)
