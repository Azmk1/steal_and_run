--[[
	UnitLook — build a unit variant's look on a standard R15 rig.

	What: the one place that turns config.units[i].accessories into real parts.
	It tints the 15 standard R15 body parts to the variant color, clears the
	accessories that came with the template (the guardian face, horns and armor)
	and creates the variant's own box-part accessories in the rig's Accessories
	folder. Every accessory is welded to its R15 body part with a WeldConstraint
	and is a plain Part: Block shape, SmoothPlastic, Transparency 0, Anchored
	false, Massless true, CanCollide false. No body part is added, resized or
	replaced, and no accessory is hardcoded here: everything comes from config.
	Reads: config.units passed in by the caller; Rules.R15_BODY_PARTS.
	Calls: no modules except Rules. No Roblox globals at load time, so Lune
	tests pass the Roblox API in through the api argument.
]]--

local Rules = require("./Rules")

local UnitLook = {}

-- Roblox API used by apply. Called only inside Roblox; Lune tests pass their
-- own api table instead.
function UnitLook.robloxApi()
	return {
		Instance = Instance,
		CFrame = CFrame,
		Vector3 = Vector3,
		Color3 = Color3,
		Enum = Enum,
	}
end

-- Accessories one variant adds, from config.
function UnitLook.accessoryCount(variant: any): number
	if type(variant) ~= "table" or type(variant.accessories) ~= "table" then
		return 0
	end
	return #variant.accessories
end

-- Apply the variant look to a cloned standard R15 rig. Returns how many
-- accessories were welded to body parts.
function UnitLook.apply(rig: Instance, variant: any, api: any?): number
	local lib = api or UnitLook.robloxApi()
	local body: { [string]: BasePart } = {}
	for _, name in Rules.R15_BODY_PARTS do
		local part = rig:FindFirstChild(name)
		if part ~= nil and part:IsA("BasePart") then
			body[name] = part
		end
	end

	local colour = lib.Color3.fromRGB(variant.color.r, variant.color.g, variant.color.b)
	for _, part in body do
		part.Color = colour
	end

	local folder = rig:FindFirstChild("Accessories")
	if folder == nil or not folder:IsA("Folder") then
		folder = lib.Instance.new("Folder")
		folder.Name = "Accessories"
		folder.Parent = rig
	else
		-- The unit template carries guardian accessories; a unit uses its own look.
		for _, child in folder:GetChildren() do
			child:Destroy()
		end
	end

	local added = 0
	for _, spec in variant.accessories or {} do
		local limb = body[spec.weldTo]
		if limb == nil then
			continue
		end
		local accessory = lib.Instance.new("Part")
		accessory.Name = spec.name
		accessory.Shape = lib.Enum.PartType.Block
		accessory.Size = lib.Vector3.new(spec.size.x, spec.size.y, spec.size.z)
		accessory.Color = lib.Color3.fromRGB(spec.color.r, spec.color.g, spec.color.b)
		accessory.Material = lib.Enum.Material.SmoothPlastic
		accessory.Transparency = 0
		accessory.Anchored = false
		accessory.Massless = true
		accessory.CanCollide = false
		accessory.CanTouch = false
		accessory.CanQuery = false
		accessory.TopSurface = lib.Enum.SurfaceType.Smooth
		accessory.BottomSurface = lib.Enum.SurfaceType.Smooth
		accessory.CFrame = limb.CFrame * lib.CFrame.new(spec.offset.x, spec.offset.y, spec.offset.z)
		accessory.Parent = folder

		local weld = lib.Instance.new("WeldConstraint")
		weld.Name = spec.name .. "To" .. spec.weldTo
		weld.Part0 = limb
		weld.Part1 = accessory
		weld.Parent = accessory
		added += 1
	end
	return added
end

return UnitLook
