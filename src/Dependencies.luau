--!strict
--[[
	The one place EventBroker loads its Wally dependencies.

	Wally installs dependencies next to a package, not inside it:

		Packages/_Index/dosensuppe_eventbroker@<version>/
			eventbroker/               this package (src/), which holds this module
			remotepacketsizecounter    link to the dependency

	So from this module, dependencies are two levels up: script.Parent.Parent.
	scripts/check-requires.luau verifies these paths against the dev place,
	which uses the same layout.
]]

return {
	PacketSizeCounter = require(script.Parent.Parent.remotepacketsizecounter),
}
