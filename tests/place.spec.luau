--[[
	place.spec.luau — structure checks for the built place file.

	Run after:  rojo build default.project.json -o build/game.rbxl
	Then:       lune run tests/place.spec.luau
	These checks prove the built place has the script tree. They do not prove
	Roblox engine behavior.
]]

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local PLACE_PATH = "build/game.rbxl"
local BINARY_MAGIC = "<roblox!"

local checks = 0

local function check(name: string, condition: boolean, detail: string?)
	checks += 1
	if not condition then
		error(string.format("FAIL: %s%s", name, if detail then " (" .. detail .. ")" else ""), 2)
	end
	print(string.format("  ok  %s%s", name, if detail then " — " .. detail else ""))
end

print("Steal-and-run template place checks")

check("place file exists", fs.isFile(PLACE_PATH))
local contents = fs.readFile(PLACE_PATH)
check("place file starts with the binary .rbxl header", string.sub(contents, 1, #BINARY_MAGIC) == BINARY_MAGIC)

local game = roblox.deserializePlace(contents)
check("place deserializes", game ~= nil)

local replicatedStorage = game:GetService("ReplicatedStorage")
local config = replicatedStorage:FindFirstChild("Config")
check("ReplicatedStorage.Config exists", config ~= nil)
check("Config is a ModuleScript", config ~= nil and config.ClassName == "ModuleScript")
local shared = replicatedStorage:FindFirstChild("Shared")
check("ReplicatedStorage.Shared exists", shared ~= nil)
check("Shared.Rules exists", shared ~= nil and shared:FindFirstChild("Rules") ~= nil)

local serverScriptService = game:GetService("ServerScriptService")
local server = serverScriptService:FindFirstChild("Server")
check("ServerScriptService.Server exists", server ~= nil)
check("Server is a Script", server ~= nil and server.ClassName == "Script")
for _, moduleName in { "World", "PlayerData", "Plots", "Items", "Guardians", "Economy" } do
	check("Server." .. moduleName .. " exists", server ~= nil and server:FindFirstChild(moduleName) ~= nil)
end

local starterPlayer = game:GetService("StarterPlayer")
local starterPlayerScripts = starterPlayer:FindFirstChild("StarterPlayerScripts")
local client = starterPlayerScripts and starterPlayerScripts:FindFirstChild("Client")
check("StarterPlayerScripts.Client exists", client ~= nil)
check("Client is a LocalScript", client ~= nil and client.ClassName == "LocalScript")

print(string.format("PASS: %d place checks", checks))
