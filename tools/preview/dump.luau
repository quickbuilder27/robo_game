-- Plays the real screen code and writes what it drew to a JSON file for render.html.
-- Run with: lune run tools/preview/dump <scene> <width> <height> <out.json>
local process = require("@lune/process")
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local args = process.args
local scene, width, height, out = args[1], tonumber(args[2]), tonumber(args[3]), args[4]
local ui = require("../../tests/screen")(width, height)
local roblox = ui.roblox
local V, CFrame = roblox.Vector3.new, require("../../tests/cframe")

ui.plots.build()
local function neighbour(id, name, rebirths, meter, bird)
	local attributes = { Meter = meter, Bird = bird }
	local other = { UserId = id, DisplayName = name, Parent = ui.workspace,
		GetAttribute = function(_, k) return attributes[k] end }
	table.insert(ui.others, other)
	local plot = ui.plots.claim(other)
	ui.plots.redraw(plot, rebirths)
	ui.character(other, plot.spawn * CFrame.new(-6, 0, -12))
	return plot
end
local level = tonumber(args[5]) or 0
local plot = ui.plots.claim(ui.player)
ui.plots.redraw(plot, level)
local torso = ui.character(ui.player, plot.spawn * CFrame.new(5, -1, -10))
if scene ~= "first" then
	neighbour(2, "Mia", 1, 40, "parrot")
	neighbour(3, "Leo", 3, 85, "owl")
end
ui.player:SetAttribute("PlotCenter", plot.center)
local camera = ui.named("Camera", "Cam", ui.workspace)
ui.workspace.CurrentCamera = camera
ui.start()
ui.workspace:SetAttribute("MegaSeconds", 95)
ui.player:SetAttribute("Meter", 62)
local index = { boot = 212, spoon = 90, coin = 31, pearl = 9, ruby = 2 }
local state = { coins = 12840, rebirths = level, upgrades = { itch = 6, lungs = 5, luck = 3 }, index = index, birds = { sparrow = true, parrot = true }, bird = "parrot",
	streak = 2, dailyStreak = 3, funnel = 4, multiplier = 1.4 + level, quests = { day = if level > 0 then 1 else 3, progress = { upgrade = 8, rare = 2 }, claimed = {} } }
if scene == "first" then
	state = { coins = 0, funnel = 1 }
	ui.player:SetAttribute("Meter", 35)
elseif scene ~= "Daily" then
	state.dailyReady = false
end
ui.state(state)
if scene ~= "first" then ui.player:SetAttribute("Bird", "parrot") end
ui.step(0.2)
if scene == "Daily" then ui.press("X") end -- it opens by itself for returning players

local function throw(owner, from, count, spot)
	local drawn = {}
	for i = 1, count do
		drawn[i] = { id = math.random(1e9), tier = ui.Economy.pickTreasure(math.random(), 9), position = spot(), flight = 1 + math.random() * 0.5 }
	end
	ui.fire("Sneeze", owner, from, drawn)
end
math.randomseed(4)
if scene == "play" or scene == "art" then
	throw(ui.player, plot.nose, 12, function() return ui.plots.landingSpot(plot, math.random) end)
	ui.step(1.7)
	throw(ui.player, plot.nose, if scene == "art" then 22 else 12, function() return ui.plots.landingSpot(plot, math.random) end)
	ui.step(if scene == "art" then 0.3 else 0.3)
	if scene == "play" then ui.fire("Toast", "New treasure for your hoard: Ruby! +1.0K bonus", 5) end
elseif scene == "mega" then
	ui.workspace:SetAttribute("MegaOn", true)
	ui.workspace:SetAttribute("MegaSeconds", 24)
	torso.Position = V(18, 3, -48)
	torso.CFrame = CFrame.lookAt(V(18, 3, -48), V(0, 3, 0))
	ui.step(0.5)
	throw(nil, V(0, 14.5, -13) * ui.Config.GrumbleScale, 24, function()
		local a, d = math.random() * 2 * math.pi, 30 + math.random() * 28
		return V(math.cos(a) * d, 1.8, math.sin(a) * d)
	end)
	ui.fire("Toast", "OLD GRUMBLE IS WAKING UP! Run to the middle!", 6)
	ui.step(0.45)
elseif scene ~= "first" and scene ~= "map" then
	ui.press(if scene == "Grow" then "Grow Up" else scene)
end
ui.arrive() -- real camera code
ui.step(0.05)

-- Write out every shape and every button
local function get(item, name) local ok, value = pcall(function() return item[name] end) if ok then return value end return nil end
local function rgb(c) return { c.R, c.G, c.B } end
local function cf(c) return { c:GetComponents() } end
local parts, texts = {}, {}
for _, item in ui.workspace:GetDescendants() do
	if item:IsA("BasePart") and item.Transparency < 1 then
		local mesh = item:FindFirstChildOfClass("SpecialMesh")
		local shape = get(item, "Shape")
		table.insert(parts, { cf = cf(item.CFrame), size = { item.Size.X, item.Size.Y, item.Size.Z }, color = rgb(item.Color), alpha = 1 - item.Transparency,
			neon = item.Material == roblox.Enum.Material.Neon, shape = if mesh then "Ball" elseif shape then shape.Name else "Block", name = item.Name })
	elseif item.ClassName == "BillboardGui" and item.Enabled then
		local text = item:FindFirstChildOfClass("TextLabel")
		local base = item.Parent.CFrame.Position
		local offset = (get(item, "StudsOffsetWorldSpace") or V(0, 0, 0)) + (get(item, "StudsOffset") or V(0, 0, 0))
		table.insert(texts, { text = text.Text, at = { base.X + offset.X, base.Y + offset.Y, base.Z + offset.Z }, color = rgb(text.TextColor3),
			studs = { item.Size.X.Scale, item.Size.Y.Scale }, pixels = { item.Size.X.Offset, item.Size.Y.Offset } })
	end
end
local people = {}
for _, owner in { ui.player, table.unpack(ui.others) } do
	table.insert(people, cf(owner.Character.HumanoidRootPart.CFrame))
end
local function ud(u) return { u.X.Scale, u.X.Offset, u.Y.Scale, u.Y.Offset } end
local function dumpGui(item)
	local node = { class = item.ClassName, name = item.Name, children = {} }
	if item:IsA("GuiObject") then
		if item.Visible == false then return nil end
		node.size, node.pos, node.z = ud(item.Size), ud(item.Position), item.ZIndex
		node.anchor = { item.AnchorPoint.X, item.AnchorPoint.Y }
		node.bg, node.bgAlpha, node.order = rgb(item.BackgroundColor3), 1 - item.BackgroundTransparency, item.LayoutOrder
		if item.ClassName:find("Text") then
			node.text, node.textSize, node.textColor = item.Text, item.TextSize, rgb(item.TextColor3)
			node.align = item.TextXAlignment.Name
			node.stroke = 1 - item.TextStrokeTransparency
		end
	elseif item.ClassName == "UICorner" then node.radius = item.CornerRadius.Offset
	elseif item.ClassName == "UIStroke" then node.color, node.thickness = rgb(item.Color), item.Thickness
	elseif item.ClassName == "UIScale" then node.scale = item.Scale
	elseif item.ClassName == "UIListLayout" then node.gap = item.Padding.Offset
	elseif item.ClassName == "UIPadding" then node.pad = { item.PaddingTop.Offset, item.PaddingRight.Offset, item.PaddingBottom.Offset, item.PaddingLeft.Offset }
	end
	for _, child in item:GetChildren() do
		local dumped = dumpGui(child)
		if dumped then table.insert(node.children, dumped) end
	end
	return node
end
-- Roblox's camera keeps the direction the game set and orbits the character's head.
local look = camera.CFrame.LookVector
local head = torso.Position + V(0, 1.5, 0)
local eye = { cf = cf(CFrame.lookAt(head - look * 20, head)) }
if scene == "mega" then eye.cf = cf(CFrame.lookAt(head + V(7, 2, -13), head)) end
if scene == "map" then eye.cf = cf(CFrame.lookAt(V(0, 170, -215), V(0, 0, -10))) end
fs.writeFile(out, serde.encode("json", { parts = parts, texts = texts, people = people, camera = eye, scene = scene,
	plot = { plot.center.X, plot.center.Y, plot.center.Z }, nose = { plot.nose.X, plot.nose.Y, plot.nose.Z },
	gui = dumpGui(ui.gui.DragonGui) }))
process.exit(0)
