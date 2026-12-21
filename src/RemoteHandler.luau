--!strict

local Types = require(script.Parent.Types)
local PacketSizeCounter = require(script.Parent.Dependencies).PacketSizeCounter
local Hook = require(script.Parent.Hook)

type LogMessage = Types.LogMessage
type IRemoteLog = Types.IRemoteLog
type Middleware = Types.Middleware
type Parameter = Types.Parameter
type Callback = Types.Callback
type Disconnect = Types.Disconnect
type EventDataLog = Types.EventDataLog
type Remote = Types.Remote
type RegisterInfo = Types.RegisterInfo

local RemoteHandler = {}
RemoteHandler.__index = RemoteHandler

export type RemoteHandler = {
	Logger: any,
	Validator: any,
	RateLimit: any,
	Hook: Hook.Hook,
	_registeredMiddlewares: {[Remote]: { Middleware }},
	_registrations: {[Remote]: boolean}
} & typeof(RemoteHandler)

local function withTraceback(pError: any): string
	return debug.traceback(tostring(pError), 2)
end

RemoteHandler.New = function(pLogger: any, pValidator: any, pRateLimit: any, pHook: Hook.Hook?): RemoteHandler
	return setmetatable({
		Logger = pLogger,
		Validator = pValidator,
		RateLimit = pRateLimit,
		Hook = pHook or Hook.New(),
		_registeredMiddlewares = {},
		_registrations = {}
	} :: RemoteHandler, RemoteHandler)
end

--[[
	Generic handler for both RemoteEvents and RemoteFunctions
	Eliminates duplicate code between the two
]]
local function HandleRemoteCall(
	self: RemoteHandler,
	pRemoteObject: Remote,
	pSender: Player,
	pCallback: any,
	pRegisterInfo: RegisterInfo,
	...: any
): any?

	if (self.RateLimit:CheckRateLimit(pSender.UserId)) then
		local userRateLimit = self.RateLimit:GetPlayerRateLimitStats(pSender.UserId)

		if (userRateLimit.count > self.RateLimit.config.RateLimitMaxRequests + 1) then
			return nil
		end

		local logId: string = self.Logger:GenerateLogId()

		local logEntry: IRemoteLog = {
			['Type'] = pRemoteObject.ClassName :: "RemoteEvent" | "UnreliableRemoteEvent" | "RemoteFunction",
			['EventOrigin'] = pRemoteObject:GetFullName(),
			['Sender'] = pSender.UserId,
			['LogId'] = logId,
			['EventLogs'] = {{
				Type = "Error",
				Message = "Rate limit exceeded - further requests in this window are blocked without logging"
			}},
			['Paramlist'] = {},
			['GivenParams'] = {},
			['Timestamp'] = os.time()
		}

		self.Logger:AddLogEntry(logEntry)

		return nil
	end

	local logId: string = self.Logger:GenerateLogId()
	local givenParams = {...}

	local params = pRegisterInfo.Parameters

	local logEntry: IRemoteLog = {
		['Type'] = pRemoteObject.ClassName :: "RemoteEvent" | "UnreliableRemoteEvent" | "RemoteFunction",
		['EventOrigin'] = pRemoteObject:GetFullName(),
		['Sender'] = pSender.UserId,
		['LogId'] = logId,
		['EventLogs'] = {},
		['Paramlist'] = params or {},
		['GivenParams'] = givenParams,
		['Timestamp'] = os.time()
	}

	local id = self.Logger:AddLogEntry(logEntry)

	-- Execute middleware chain for this specific remote
	local middlewares = self._registeredMiddlewares[pRemoteObject] or {} :: { Middleware }

	for _, middleware in middlewares do
		local hasRun, shouldContinue: boolean | string = xpcall(middleware, withTraceback, pSender, id, ...)

		if not (hasRun) then
			self.Logger:AddMessage(id, {
				Type = "Error",
				Message = `Middleware experienced an error during execution: {tostring(shouldContinue :: string)}`
			})

			if (self.Logger.Config.DebuggingMode) then
				warn(`[EventBroker] Middleware for {pRemoteObject:GetFullName()} failed: {tostring(shouldContinue)}`)
			end

			return nil
		end

		if not (shouldContinue) then
			self.Logger:AddMessage(id, {
				Type = "Warning",
				Message = "Request blocked by middleware"
			})

			return nil
		end
	end

	if (params) then
		local messageCount = #logEntry.EventLogs

		for _, message in self.Validator:CheckParamlist(params, givenParams) do
			table.insert(logEntry.EventLogs, message)
		end

		local minParamCount: number, maxParamCount: number = self.Validator:GetParamCount(id, params)
		local givenParamCount: number = select("#", ...)

		if (givenParamCount < minParamCount) then
			self.Logger:AddMessage(id, {
				Type = "Warning",
				Message = `Paramlist shorter than expected - given: {givenParamCount} expected at least: {minParamCount}!`
			})
		elseif (givenParamCount > maxParamCount) then
			self.Logger:AddMessage(id, {
				Type = "Warning",
				Message = `Paramlist larger than expected - given: {givenParamCount} expected at most: {maxParamCount}!`
			})
		end

		if (pRegisterInfo.Strict and #logEntry.EventLogs > messageCount) then
			self.Logger:AddMessage(id, {
				Type = "Error",
				Message = "Request rejected by strict mode"
			})

			return nil
		end
	end

	-- Execute callback
	local success, result = xpcall(pCallback, withTraceback, pSender, id, ...)

	if not (success) then
		self.Logger:AddMessage(id, {
			Type = "Error",
			Message = `Callback execution failed! Error: {tostring(result)}`
		})

		if (self.Logger.Config.DebuggingMode) then
			warn(`[EventBroker] Callback for {pRemoteObject:GetFullName()} failed: {tostring(result)}`)
		end

		return nil
	end

	

	if (#logEntry.EventLogs == 0 and not pRegisterInfo.ForceLogging) then
		self.Logger:RemoveLogEntry(id)
	end

	-- forward EventDataLog to possible hooks
	local eventDataLog: EventDataLog = {
		Response = result,
		RemoteLog = logEntry,
		PackageInfo = {
			EstimatedSize = PacketSizeCounter.GetPacketSize({
				RunContext = "Server",
				RemoteType = pRemoteObject.ClassName :: "RemoteEvent" | "RemoteFunction",
				PacketData = { ... }
			})
		}
	}

	self.Hook:Fire(pRemoteObject, pSender, eventDataLog)

	return result
end

--[[
	Registers a RemoteEvent to the broker.

	Throws error on double registration
]]
RemoteHandler.RegisterRemoteEvent = function(
	self: RemoteHandler,
	pRemoteEvent: RemoteEvent | UnreliableRemoteEvent, 
	pCallback: Callback, 
	pRegisterInfo: RegisterInfo
): Disconnect
	if (self._registrations[pRemoteEvent]) then
		error(`[EventBroker] {pRemoteEvent.ClassName} {pRemoteEvent:GetFullName()} has already been registered!`, 3)
	end

	local connection = (pRemoteEvent :: RemoteEvent).OnServerEvent:Connect(function(pSender: Player, ...)
		HandleRemoteCall(self, pRemoteEvent, pSender, pCallback, pRegisterInfo, ...)
	end)

	self._registrations[pRemoteEvent] = true
	local isConnected = true

	return function()
		if not (isConnected) then
			return
		end

		isConnected = false

		connection:Disconnect()
		self._registrations[pRemoteEvent] = nil
	end
end

--[[
	Registers a RemoteFunction to the broker

	Throws error on double registration
]]
RemoteHandler.RegisterRemoteFunction = function(
	self: RemoteHandler,
	pRemoteFunction: RemoteFunction, 
	pCallback: Callback, 
	pRegisterInfo: RegisterInfo
): Disconnect
	if (self._registrations[pRemoteFunction] ~= nil) then
		error(`[EventBroker] RemoteFunction {pRemoteFunction:GetFullName()} has already been registered!`, 3)
	end

	pRemoteFunction.OnServerInvoke = function(pSender: Player, ...): any
		return HandleRemoteCall(self, pRemoteFunction, pSender, pCallback, pRegisterInfo, ...)
	end

	self._registrations[pRemoteFunction] = true
	local isConnected = true

	return function()
		if not (isConnected) then
			return
		end

		isConnected = false

		pRemoteFunction.OnServerInvoke = function()	end
		self._registrations[pRemoteFunction] = nil
	end
end

--[[
	Adds middleware to a specific remote's execution chain
]]
function RemoteHandler.AddMiddleware(
	self: RemoteHandler,
	pRemote: Remote,
	pMiddleware: Middleware
): nil

	if not (self._registeredMiddlewares[pRemote]) then
		self._registeredMiddlewares[pRemote] = {}
	end

	table.insert(self._registeredMiddlewares[pRemote], pMiddleware)
	
	return nil
end

--[[
	Removes middleware from a specific remote's execution chain
]]
function RemoteHandler.RemoveMiddleware(
	self: RemoteHandler,
	pRemote: Remote,
	pMiddleware: Middleware
): nil
	local middlewares = self._registeredMiddlewares[pRemote]

	if not (middlewares) then
		return nil
	end

	for i, existingMiddleware in middlewares do
		if existingMiddleware == pMiddleware then
			table.remove(middlewares, i)
			break
		end
	end

	if (#middlewares == 0) then
		self._registeredMiddlewares[pRemote] = nil
	end

	return nil
end

--[[
	Registers a hook to listen to a specific player's network traffic on a remote
	Returns a disconnect function to remove the hook
]]
function RemoteHandler.HookToPlayerEvent(
	self: RemoteHandler,
	pRemote: Remote,
	pPlayer: Player,
	pCallback: (pDataLog: EventDataLog) -> ()
): Disconnect
	return self.Hook:Register(pRemote, pPlayer, pCallback)
end

--[[
	Gets the Hook module for direct access if needed
]]
function RemoteHandler.GetHook(self: RemoteHandler): Hook.Hook
	return self.Hook
end

return RemoteHandler