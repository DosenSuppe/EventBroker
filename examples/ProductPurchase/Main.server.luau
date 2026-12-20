--!strict

local EventBroker = require(game.ReplicatedStorage.Packages.EventBroker)
local PurchaseRateLimit = require(script.Parent.PurchaseRateLimit)

local Parameter = EventBroker.Parameter

local PurchaseEvent: RemoteEvent = game.ReplicatedStorage.Purchase

--- Purchase event
local ValidProducts = {"Apple", "Book", "Car"}

local function HandlePurchaseEvent(pPlayer: Player, pLogId: number, pProduct: string)
	
    -- Checking if the product is valid.
    -- "ValidProducts" could be fetched from a database or defined elsewhere
    if not (EventBroker.AssertInList(pLogId, pProduct, ValidProducts)) then
        -- Invalid products will be logged
        -- event will not execute the purchase process
		return
	end

    -- Process the purchase
	print(`Server received Purchase request from {pPlayer.Name} for {pProduct}`)

	return
end

EventBroker.RegisterRemote(PurchaseEvent, HandlePurchaseEvent, {
	Parameters = { Parameter.String("pProduct") }
})

EventBroker.AddMiddleware(PurchaseEvent, PurchaseRateLimit)

