-- Client half of the Studio smoke test. It fires the remotes that
-- SmokeTest.server.luau creates, then asks the server to report.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local remotes = ReplicatedStorage:WaitForChild("SmokeTest") :: any

remotes.Plain:FireServer(1, "x", {})
remotes.Strict:FireServer("ok")
remotes.Strict:FireServer(123)
remotes.Loose:FireServer(123)
remotes.Optional:FireServer("Apple")
remotes.TrailingNil:FireServer("Apple", nil)
remotes.CountArgs:FireServer("Apple", nil)
remotes.Forced:FireServer()
remotes.Legacy:FireServer(123)
remotes.Unreliable:FireServer("ping")
remotes.Hooked:FireServer()
remotes.Report:FireServer("phase1", remotes.Echo:InvokeServer("hi"))

task.wait(3)

for _ = 1, 150 do
	remotes.Spam:FireServer()
end
remotes.Report:FireServer("phase2")
