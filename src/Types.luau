--!strict

export type LogMessageType = "Info" | "Warning" | "Error"

export type Remote = RemoteEvent | UnreliableRemoteEvent | RemoteFunction

export type LogMessage = {
	Type: LogMessageType,
	Message: string,
}

-- Type `IRemoteLog` is outdated, use type `RemoteLog` instead!
--- @deprecated
export type IRemoteLog = {
	Type: "RemoteEvent" | "UnreliableRemoteEvent" | "RemoteFunction",
	EventOrigin: string,
	Sender: number,
	LogId: string,
	EventLogs: { LogMessage },
	Paramlist: { Parameter },
	GivenParams: { any },
	Timestamp: number,
}

export type RemoteLog = IRemoteLog
export type PackageInfo = {
	EstimatedSize: number,
}

export type EventDataLog = {
	PackageInfo: PackageInfo,
	RemoteLog: RemoteLog,
	Response: any?,
}

export type HookCallback = (pDataLog: EventDataLog) -> ()

export type Disconnect = () -> ()

export type Middleware = (pPlayer: Player, pLogId: number, ...any) -> boolean

export type LogStatistics = {
	TotalLogs: number,
	ErrorLogs: number,
	WarningLogs: number,
	EventTypes: { [string]: number },
}

export type EventBrokerStatistics = {
	TotalLogs: number,
	ErrorLogs: number,
	WarningLogs: number,
	EventTypes: { [string]: number },
	RateLimitedUsers: number,
}

export type Parameter = {
	Name: string,
	_type: string,
	_isOptional: boolean?,
}

export type RegisterInfo = {
	Strict: boolean?,
	ForceLogging: boolean?,
	Parameters: { Parameter }?,
}

export type Callback = (pPlayer: Player, pLogIndex: number, ...any) -> any

export type EventBrokerConfig = {
	MaxLogCount: number?,
	CleanupInterval: number?,
	RateLimitWindow: number?,
	RateLimitMaxRequests: number?,
	DebuggingMode: boolean?,
}

return {}
