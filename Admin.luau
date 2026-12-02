-- luau · Admin.luau · Roblox executor · no external compile
-- Original admin script. Theme: glassmorphism, purple accent.

-- =============================================================================
-- Guard: single instance
-- =============================================================================
local Env = (getgenv and getgenv()) or _G
if type(Env) == "table" and type(Env.__PA_ADMIN_SHUTDOWN) == "function" then
	pcall(Env.__PA_ADMIN_SHUTDOWN)
end

-- =============================================================================
-- Service bag (lazy, cloneref'd)
-- =============================================================================
local cloneRef = (type(cloneref) == "function") and cloneref or function(x) return x end

local Services = setmetatable({}, {
	__index = function(self, name)
		local ok, svc = pcall(game.GetService, game, name)
		if ok and svc then
			local ref = cloneRef(svc)
			rawset(self, name, ref)
			return ref
		end
	end,
})

local Players       = Services.Players
local RunService    = Services.RunService
local UIS           = Services.UserInputService
local TS            = Services.TweenService
local Workspace     = Services.Workspace
local Lighting      = Services.Lighting
local HttpService   = Services.HttpService
local StarterGui    = Services.StarterGui
local CoreGui       = Services.CoreGui
local MarketplaceService = Services.MarketplaceService
local GuiService    = Services.GuiService
local TeleportService    = Services.TeleportService
local VirtualInputManager = Services.VirtualInputManager
local ContextActionService = Services.ContextActionService

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
	Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
	LocalPlayer = Players.LocalPlayer
end

-- =============================================================================
-- Theme
-- =============================================================================
local Theme = {
	backdrop     = Color3.fromRGB(  0,   0,   0),
	void         = Color3.fromRGB( 10,   7,  22),
	glass        = Color3.fromRGB( 28,  20,  52),
	glassHigh    = Color3.fromRGB( 44,  32,  78),
	glassHover   = Color3.fromRGB( 62,  44, 108),
	glassActive  = Color3.fromRGB( 82,  58, 142),

	accent       = Color3.fromRGB(167, 139, 250),
	accentDeep   = Color3.fromRGB(139,  92, 246),
	accentBright = Color3.fromRGB(196, 170, 255),
	accentDark   = Color3.fromRGB(109,  64, 213),

	white        = Color3.fromRGB(246, 242, 255),
	text         = Color3.fromRGB(226, 220, 248),
	muted        = Color3.fromRGB(170, 158, 198),
	dim          = Color3.fromRGB(128, 118, 162),

	success      = Color3.fromRGB(129, 230, 160),
	warn         = Color3.fromRGB(246, 196,  96),
	danger       = Color3.fromRGB(220,  70, 110),

	stroke       = Color3.fromRGB(120, 100, 180),
	strokeBright = Color3.fromRGB(190, 160, 250),
	sheen        = Color3.fromRGB(255, 255, 255),
}

-- =============================================================================
-- Connection/scope tracker
-- =============================================================================
local Connections = { global = {}, loops = {}, scopes = {} }

local function trackGlobal(conn)
	if not conn then return end
	table.insert(Connections.global, conn)
	return conn
end

local function trackScope(name, conn)
	if not conn then return end
	Connections.scopes[name] = Connections.scopes[name] or {}
	table.insert(Connections.scopes[name], conn)
	return conn
end

local function dropScope(name)
	local bucket = Connections.scopes[name]
	if not bucket then return end
	for _, c in bucket do pcall(function() c:Disconnect() end) end
	Connections.scopes[name] = nil
end

local function dropAll()
	for _, c in Connections.global do pcall(function() c:Disconnect() end) end
	for name in Connections.scopes do dropScope(name) end
	Connections.global = {}
end

-- =============================================================================
-- Tween helper
-- =============================================================================
local function tween(inst, dur, props, style, dir)
	if not inst or not inst.Parent or not TS then return nil end
	local info = TweenInfo.new(
		dur,
		style or Enum.EasingStyle.Quart,
		dir   or Enum.EasingDirection.Out
	)
	local t = TS:Create(inst, info, props)
	t:Play()
	return t
end

-- =============================================================================
-- Instance factory
-- =============================================================================
local function make(kind, props, children)
	local inst = Instance.new(kind)
	if props then
		for k, v in props do
			if k ~= "Parent" then
				inst[k] = v
			end
		end
	end
	if children then
		for _, child in children do
			child.Parent = inst
		end
	end
	if props and props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

local function corner(parent, r)
	return make("UICorner", { CornerRadius = UDim.new(0, r), Parent = parent })
end

local function stroke(parent, t, color, thickness)
	return make("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Color           = color or Theme.stroke,
		Transparency    = t or 0,
		Thickness       = thickness or 1,
		Parent          = parent,
	})
end

local function padding(parent, l, r, top, bottom)
	return make("UIPadding", {
		PaddingLeft   = UDim.new(0, l or 0),
		PaddingRight  = UDim.new(0, r or 0),
		PaddingTop    = UDim.new(0, top or 0),
		PaddingBottom = UDim.new(0, bottom or 0),
		Parent        = parent,
	})
end

local function sheen(parent, topT, botT, rot)
	return make("UIGradient", {
		Rotation = rot or 90,
		Color    = ColorSequence.new(Theme.sheen),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0.0, topT or 0.78),
			NumberSequenceKeypoint.new(0.5, 0.92),
			NumberSequenceKeypoint.new(1.0, botT or 1.0),
		}),
		Parent = parent,
	})
end

local function fontOf(weight)
	if weight == "bold"   then return Enum.Font.GothamBold
	elseif weight == "medium" then return Enum.Font.GothamMedium
	elseif weight == "semi"   then return Enum.Font.GothamSemibold
	end
	return Enum.Font.Gotham
end

local function label(parent, text, size, weight, color)
	return make("TextLabel", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Font = fontOf(weight),
		Text = text or "",
		TextColor3 = color or Theme.text,
		TextSize = size or 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		Parent = parent,
	})
end

local function button(parent, text, radius)
	local b = make("TextButton", {
		AutoButtonColor = false,
		BackgroundColor3 = Theme.glass,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Font = Enum.Font.GothamSemibold,
		Text = text or "",
		TextColor3 = Theme.text,
		TextSize = 12,
		Parent = parent,
	})
	corner(b, radius or 10)
	local str = stroke(b, 0.55, Theme.stroke)
	local scale = make("UIScale", { Scale = 1, Parent = b })
	sheen(b, 0.78, 1.0, 90)
	return b, str, scale
end

local function bindButtonMotion(btn, str, scale, baseColor, hoverColor)
	baseColor  = baseColor  or Theme.glass
	hoverColor = hoverColor or Theme.glassHover
	trackGlobal(btn.MouseEnter:Connect(function()
		tween(btn, 0.14, { BackgroundColor3 = hoverColor })
		if str   then tween(str,   0.14, { Transparency = 0.2,  Color = Theme.strokeBright }) end
		if scale then tween(scale, 0.14, { Scale = 1.035 }) end
	end))
	trackGlobal(btn.MouseLeave:Connect(function()
		tween(btn, 0.14, { BackgroundColor3 = baseColor })
		if str   then tween(str,   0.14, { Transparency = 0.55, Color = Theme.stroke }) end
		if scale then tween(scale, 0.14, { Scale = 1 }) end
	end))
	trackGlobal(btn.MouseButton1Down:Connect(function()
		if scale then tween(scale, 0.08, { Scale = 0.965 }, Enum.EasingStyle.Quad) end
	end))
	trackGlobal(btn.MouseButton1Up:Connect(function()
		if scale then tween(scale, 0.12, { Scale = 1.035 }, Enum.EasingStyle.Back) end
	end))
end

-- =============================================================================
-- Dragger
-- =============================================================================
local function makeDraggable(root, handle)
	handle = handle or root
	local scope = "drag_" .. tostring(root:GetDebugId())
	dropScope(scope)

	local parent = root:FindFirstAncestorWhichIsA("ScreenGui") or root.Parent
	if not parent then return end
	local anchor = root.AnchorPoint
	local dragging, startInput, startPos, lastInput

	local function clampXY(x, y)
		local p = parent.AbsoluteSize
		local s = root.AbsoluteSize
		if p.X <= 0 or p.Y <= 0 then return x, y end
		local minX = anchor.X * s.X
		local maxX = p.X - (1 - anchor.X) * s.X
		local minY = anchor.Y * s.Y
		local maxY = p.Y - (1 - anchor.Y) * s.Y
		if maxX < minX then maxX = minX end
		if maxY < minY then maxY = minY end
		return math.clamp(x, minX, maxX), math.clamp(y, minY, maxY)
	end

	local function apply(input)
		if not (dragging and startInput and startPos) then return end
		local p = parent.AbsoluteSize
		if p.X <= 0 or p.Y <= 0 then return end
		local sx = startPos.X.Scale * p.X + startPos.X.Offset
		local sy = startPos.Y.Scale * p.Y + startPos.Y.Offset
		local nx, ny = clampXY(
			sx + (input.Position.X - startInput.X),
			sy + (input.Position.Y - startInput.Y)
		)
		root.Position = UDim2.new(nx / p.X, 0, ny / p.Y, 0)
	end

	trackScope(scope, handle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			startInput = input.Position
			startPos = root.Position
			trackScope(scope, input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end))
		end
	end))
	trackScope(scope, handle.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch then
			lastInput = input
		end
	end))
	trackScope(scope, UIS.InputChanged:Connect(function(input)
		if dragging and input == lastInput then apply(input) end
	end))
	pcall(function() root.Active = true end)
	pcall(function() handle.Active = true end)
end

-- =============================================================================
-- GUI protect
-- =============================================================================
local function protectGui(gui)
	local target
	if type(gethui) == "function" then
		local ok, h = pcall(gethui)
		if ok and typeof(h) == "Instance" then target = h end
	end
	target = target or CoreGui or (LocalPlayer and LocalPlayer:FindFirstChildWhichIsA("PlayerGui"))
	if not target then return gui end
	pcall(function() gui.Archivable = false end)
	gui.Name = "\0"
	gui.Parent = target
	return gui
end

-- =============================================================================
-- State
-- =============================================================================
local State = {
	prefix       = "!",
	chatPrefix   = "/",   -- optional secondary trigger for in-chat commands
	minimized    = false,
	uiVisible    = true,
	toggleKey    = Enum.KeyCode.RightShift,
	outputHistory = {},
	commandHistory = {},
	historyIndex = 0,
	waypoints    = {},
	keybinds     = {},     -- [keycode.Name] = commandString
	aliases      = {},     -- [alias] = commandString
	toggles      = {       -- current toggle states
		fly = false, noclip = false, god = false, invisible = false,
		infjump = false, antiafk = false, antikick = false,
		fullbright = false, nofog = false, esp = false,
	},
	numbers = {
		walkspeed = 16, jumppower = 50, gravity = 196.2,
		flySpeed = 60, fov = 70, hipheight = 2,
	},
	loops   = {},   -- [label] = { stop = function() end }
	espRigs = {},   -- [player] = { ... }
}

-- =============================================================================
-- Config (persistent)
-- =============================================================================
local hasFS = (type(writefile) == "function") and (type(readfile) == "function") and (type(isfile) == "function")
local CONFIG_PATH = "PurpleAdmin/config.json"

local function ensureFolder()
	if type(makefolder) == "function" and type(isfolder) == "function" and not isfolder("PurpleAdmin") then
		pcall(makefolder, "PurpleAdmin")
	end
end

local function configSave()
	if not hasFS then return end
	ensureFolder()
	local payload = {
		prefix = State.prefix,
		toggleKey = tostring(State.toggleKey),
		keybinds = State.keybinds,
		aliases = State.aliases,
		waypoints = {},
	}
	for name, cf in State.waypoints do
		payload.waypoints[name] = { cf.X, cf.Y, cf.Z,
			cf.RightVector.X, cf.RightVector.Y, cf.RightVector.Z,
			cf.UpVector.X, cf.UpVector.Y, cf.UpVector.Z,
			-cf.LookVector.X, -cf.LookVector.Y, -cf.LookVector.Z }
	end
	pcall(function()
		writefile(CONFIG_PATH, HttpService:JSONEncode(payload))
	end)
end

local function configLoad()
	if not hasFS then return end
	if not isfile(CONFIG_PATH) then return end
	local ok, raw = pcall(readfile, CONFIG_PATH)
	if not ok or type(raw) ~= "string" or raw == "" then return end
	local ok2, data = pcall(function() return HttpService:JSONDecode(raw) end)
	if not ok2 or type(data) ~= "table" then return end
	if type(data.prefix)    == "string" then State.prefix = data.prefix end
	if type(data.keybinds)  == "table"  then State.keybinds = data.keybinds end
	if type(data.aliases)   == "table"  then State.aliases = data.aliases end
	if type(data.waypoints) == "table" then
		for name, m in data.waypoints do
			if type(m) == "table" and #m == 12 then
				local ok3, cf = pcall(CFrame.new,
					m[1], m[2], m[3], m[4], m[5], m[6], m[7], m[8], m[9], m[10], m[11], m[12])
				if ok3 then State.waypoints[name] = cf end
			end
		end
	end
	if type(data.toggleKey) == "string" then
		local n = data.toggleKey:match("Enum%.KeyCode%.(.+)")
		if n and Enum.KeyCode[n] then State.toggleKey = Enum.KeyCode[n] end
	end
end

-- =============================================================================
-- Output buffer (for the console pane)
-- =============================================================================
local UI = {}   -- forward-declared, filled in UI section

local function pushOutput(kind, text)
	table.insert(State.outputHistory, { kind = kind, text = tostring(text or ""), t = tick() })
	if #State.outputHistory > 400 then
		table.remove(State.outputHistory, 1)
	end
	if UI.renderOutput then UI.renderOutput() end
end

local function info(msg)  pushOutput("info",  msg) end
local function okMsg(msg) pushOutput("ok",    msg) end
local function warn(msg)  pushOutput("warn",  msg) end
local function err(msg)   pushOutput("err",   msg) end

-- =============================================================================
-- Notify (StarterGui best-effort)
-- =============================================================================
local function notify(title, text, duration)
	pcall(function()
		StarterGui:SetCore("SendNotification", {
			Title = tostring(title or "Admin"),
			Text  = tostring(text or ""),
			Duration = duration or 3,
		})
	end)
end

-- =============================================================================
-- Character helpers
-- =============================================================================
local function getChar(plr)
	plr = plr or LocalPlayer
	return plr.Character
end

local function getHRP(plr)
	local char = getChar(plr)
	return char and char:FindFirstChild("HumanoidRootPart")
end

local function getHumanoid(plr)
	local char = getChar(plr)
	return char and char:FindFirstChildOfClass("Humanoid")
end

-- =============================================================================
-- Player resolver
-- =============================================================================
-- Selectors supported (comma-separates multiple):
--   me / self
--   all / others / random
--   @<userid>
--   #<displayname-exact>
--   <partial name>  (case-insensitive prefix match on Name or DisplayName)
local function resolveTargets(input, requester)
	requester = requester or LocalPlayer
	input = tostring(input or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if input == "" then return {} end

	local seen, out = {}, {}
	local function add(plr)
		if plr and not seen[plr] then
			seen[plr] = true
			table.insert(out, plr)
		end
	end

	for raw in string.gmatch(input, "([^,]+)") do
		local token = raw:gsub("^%s+", ""):gsub("%s+$", "")
		if token ~= "" then
			local low = token:lower()
			if low == "me" or low == "self" then
				add(requester)
			elseif low == "all" or low == "*" then
				for _, p in Players:GetPlayers() do add(p) end
			elseif low == "others" then
				for _, p in Players:GetPlayers() do
					if p ~= requester then add(p) end
				end
			elseif low == "random" or low == "rnd" then
				local pool = Players:GetPlayers()
				if #pool > 0 then add(pool[math.random(1, #pool)]) end
			elseif token:sub(1,1) == "@" then
				local id = tonumber(token:sub(2))
				if id then
					for _, p in Players:GetPlayers() do
						if p.UserId == id then add(p) end
					end
				end
			elseif token:sub(1,1) == "#" then
				local dn = token:sub(2):lower()
				for _, p in Players:GetPlayers() do
					if p.DisplayName:lower() == dn then add(p) end
				end
			else
				local best, bestScore = nil, 999
				for _, p in Players:GetPlayers() do
					local n  = p.Name:lower()
					local dn = p.DisplayName:lower()
					if n == low or dn == low then
						add(p); best = nil; break
					elseif n:sub(1, #low) == low then
						if #n - #low < bestScore then best, bestScore = p, #n - #low end
					elseif dn:sub(1, #low) == low then
						if #dn - #low < bestScore then best, bestScore = p, #dn - #low end
					end
				end
				if best then add(best) end
			end
		end
	end
	return out
end

-- =============================================================================
-- Loop manager
-- =============================================================================
local function startLoop(label, fn, hz)
	if State.loops[label] then
		State.loops[label].stop()
	end
	local interval = 1 / (hz or 60)
	local running = true
	local thread = task.spawn(function()
		local acc = 0
		while running do
			local dt = task.wait(interval)
			if not running then break end
			acc += dt
			local ok, e = pcall(fn, dt, acc)
			if not ok then
				warn("loop " .. label .. " error: " .. tostring(e))
				running = false
				break
			end
		end
	end)
	State.loops[label] = {
		stop = function()
			if not running then return end
			running = false
		end,
	}
end

local function stopLoop(label)
	if State.loops[label] then
		State.loops[label].stop()
		State.loops[label] = nil
	end
end

local function stopAllLoops()
	for label in State.loops do stopLoop(label) end
end

-- =============================================================================
-- Command registry
-- =============================================================================
local Commands = {}   -- [primaryName] = { names = {...}, desc, usage, run }
local CommandByAlias = {}

local function registerCommand(def)
	assert(type(def.names) == "table" and def.names[1], "command needs names")
	assert(type(def.run) == "function", "command needs run")
	local primary = def.names[1]
	Commands[primary] = def
	for _, name in def.names do
		CommandByAlias[name:lower()] = def
	end
end

local function findCommand(name)
	if not name then return nil end
	local low = name:lower()
	-- user-defined alias first
	local userAlias = State.aliases[low]
	if userAlias then
		return nil, userAlias
	end
	return CommandByAlias[low], nil
end

-- Simple argument tokenizer. Supports quoted strings.
local function tokenize(line)
	local out = {}
	local i, n = 1, #line
	while i <= n do
		local c = line:sub(i, i)
		if c == " " or c == "\t" then
			i += 1
		elseif c == '"' or c == "'" then
			local quote = c
			local start = i + 1
			i += 1
			while i <= n and line:sub(i, i) ~= quote do i += 1 end
			table.insert(out, line:sub(start, i - 1))
			i += 1
		else
			local start = i
			while i <= n and line:sub(i, i) ~= " " and line:sub(i, i) ~= "\t" do i += 1 end
			table.insert(out, line:sub(start, i - 1))
		end
	end
	return out
end

local function runLine(line)
	line = tostring(line or "")
	line = line:gsub("^%s+", ""):gsub("%s+$", "")
	if line == "" then return end

	-- allow chaining with " && "
	if line:find(" && ", 1, true) then
		for sub in string.gmatch(line, "([^&]+)") do
			local s = sub:gsub("^%s+", ""):gsub("%s+$", "")
			if s ~= "" then runLine(s) end
		end
		return
	end

	local tokens = tokenize(line)
	if #tokens == 0 then return end
	local head = table.remove(tokens, 1)
	local cmd, aliasExpansion = findCommand(head)
	if aliasExpansion then
		runLine(aliasExpansion .. " " .. table.concat(tokens, " "))
		return
	end
	if not cmd then
		err("unknown command: " .. head)
		return
	end
	local ok, e = pcall(cmd.run, tokens, line)
	if not ok then
		err(cmd.names[1] .. ": " .. tostring(e))
	end
end

-- =============================================================================
-- Toggle helpers
-- =============================================================================
local function parseBool(s, fallback)
	if s == nil then return not fallback end  -- bare toggle flips
	s = tostring(s):lower()
	if s == "on" or s == "true" or s == "1" or s == "yes" then return true end
	if s == "off" or s == "false" or s == "0" or s == "no" then return false end
	return not fallback
end

local function stateReport(name, on)
	okMsg(name .. ": " .. (on and "on" or "off"))
end

-- =============================================================================
-- Movement: fly
-- =============================================================================
local function setFly(on)
	State.toggles.fly = on
	dropScope("fly")
	stopLoop("fly")
	if not on then
		local hum = getHumanoid()
		if hum then hum.PlatformStand = false end
		return stateReport("fly", false)
	end

	local hrp = getHRP()
	local hum = getHumanoid()
	if not (hrp and hum) then return err("fly: no character") end

	local bv = Instance.new("BodyVelocity")
	bv.Name = "__pa_fly_vel"
	bv.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
	bv.Velocity = Vector3.zero
	bv.Parent = hrp

	local bg = Instance.new("BodyGyro")
	bg.Name = "__pa_fly_gyro"
	bg.MaxTorque = Vector3.new(400000, 400000, 400000)
	bg.P = 9000
	bg.D = 500
	bg.CFrame = hrp.CFrame
	bg.Parent = hrp

	hum.PlatformStand = true

	local keys = {
		W = false, A = false, S = false, D = false,
		Space = false, LeftShift = false, LeftControl = false,
	}
	local function setKey(input, down)
		local k = input.KeyCode
		if k == Enum.KeyCode.W then keys.W = down
		elseif k == Enum.KeyCode.A then keys.A = down
		elseif k == Enum.KeyCode.S then keys.S = down
		elseif k == Enum.KeyCode.D then keys.D = down
		elseif k == Enum.KeyCode.Space then keys.Space = down
		elseif k == Enum.KeyCode.LeftShift then keys.LeftShift = down
		elseif k == Enum.KeyCode.LeftControl then keys.LeftControl = down
		end
	end
	trackScope("fly", UIS.InputBegan:Connect(function(i, gp) if not gp then setKey(i, true)  end end))
	trackScope("fly", UIS.InputEnded:Connect(function(i)        setKey(i, false) end))

	local function diedCleanup()
		setFly(false)
	end
	trackScope("fly", hum.Died:Connect(diedCleanup))

	startLoop("fly", function()
		if not (hrp.Parent and hum.Parent) then setFly(false) return end
		local cam = Workspace.CurrentCamera
		local look = cam and cam.CFrame.LookVector or Vector3.zero
		local right = cam and cam.CFrame.RightVector or Vector3.zero
		local move = Vector3.zero
		if keys.W then move += look end
		if keys.S then move -= look end
		if keys.D then move += right end
		if keys.A then move -= right end
		if keys.Space then move += Vector3.yAxis end
		if keys.LeftControl then move -= Vector3.yAxis end
		local speed = keys.LeftShift and State.numbers.flySpeed * 2 or State.numbers.flySpeed
		if move.Magnitude > 0 then
			bv.Velocity = move.Unit * speed
		else
			bv.Velocity = Vector3.zero
		end
		if cam then bg.CFrame = cam.CFrame end
	end, 60)

	trackScope("fly", game:GetService("RunService").Heartbeat:Connect(function()
		-- keep parts alive
		if not bv.Parent or not bg.Parent then setFly(false) end
	end))

	table.insert(Connections.scopes["fly"], {
		Disconnect = function()
			pcall(function() bv:Destroy() end)
			pcall(function() bg:Destroy() end)
		end,
	})
	stateReport("fly", true)
end

-- =============================================================================
-- Movement: noclip
-- =============================================================================
local function setNoclip(on)
	State.toggles.noclip = on
	dropScope("noclip")
	if not on then
		local char = getChar()
		if char then
			for _, part in char:GetDescendants() do
				if part:IsA("BasePart") then part.CanCollide = true end
			end
		end
		return stateReport("noclip", false)
	end
	trackScope("noclip", RunService.Stepped:Connect(function()
		local char = getChar()
		if not char then return end
		for _, part in char:GetDescendants() do
			if part:IsA("BasePart") and part.CanCollide then
				part.CanCollide = false
			end
		end
	end))
	stateReport("noclip", true)
end

-- =============================================================================
-- Movement: infinite jump
-- =============================================================================
local function setInfJump(on)
	State.toggles.infjump = on
	dropScope("infjump")
	if not on then return stateReport("infjump", false) end
	trackScope("infjump", UIS.JumpRequest:Connect(function()
		local hum = getHumanoid()
		if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
	end))
	stateReport("infjump", true)
end

-- =============================================================================
-- Movement: walkspeed / jumppower / gravity / hipheight / sit
-- =============================================================================
local function applyWalk()
	local hum = getHumanoid()
	if hum then hum.WalkSpeed = State.numbers.walkspeed end
end
local function applyJump()
	local hum = getHumanoid()
	if hum then
		if hum.UseJumpPower ~= nil then
			hum.UseJumpPower = true
			hum.JumpPower = State.numbers.jumppower
		else
			hum.JumpHeight = State.numbers.jumppower / 50 * 7.2
		end
	end
end
local function applyGravity() Workspace.Gravity = State.numbers.gravity end
local function applyHip()
	local hum = getHumanoid()
	if hum then hum.HipHeight = State.numbers.hipheight end
end

trackGlobal(LocalPlayer.CharacterAdded:Connect(function(ch)
	ch:WaitForChild("Humanoid", 5)
	task.wait(0.1)
	applyWalk(); applyJump(); applyHip()
	if State.toggles.noclip then setNoclip(true) end
	if State.toggles.infjump then setInfJump(true) end
end))

-- =============================================================================
-- Self: god, invisible, respawn, refresh, rejoin, hop
-- =============================================================================
local function setGod(on)
	State.toggles.god = on
	dropScope("god")
	if not on then return stateReport("god", false) end
	local hum = getHumanoid()
	if not hum then return err("god: no humanoid") end
	pcall(function() hum.MaxHealth = math.huge; hum.Health = math.huge end)
	trackScope("god", hum.HealthChanged:Connect(function(h)
		if h ~= math.huge then
			pcall(function() hum.MaxHealth = math.huge; hum.Health = math.huge end)
		end
	end))
	stateReport("god", true)
end

local function setInvisible(on)
	State.toggles.invisible = on
	dropScope("invisible")
	local char = getChar()
	if not char then return err("invisible: no character") end
	if not on then
		for _, p in char:GetDescendants() do
			if p:IsA("BasePart") then p.Transparency = p:GetAttribute("__pa_prevT") or 0 end
			if p:IsA("Decal") then p.Transparency = p:GetAttribute("__pa_prevT") or 0 end
		end
		return stateReport("invisible", false)
	end
	for _, p in char:GetDescendants() do
		if p:IsA("BasePart") or p:IsA("Decal") then
			p:SetAttribute("__pa_prevT", p.Transparency)
			p.Transparency = 1
		end
	end
	stateReport("invisible", true)
end

local function respawn()
	local hum = getHumanoid()
	if not hum then return err("respawn: no humanoid") end
	pcall(function() hum.Health = 0 end)
end

local function refresh()
	local hrp = getHRP()
	if not hrp then return respawn() end
	local pos = hrp.CFrame
	local hum = getHumanoid()
	if hum then
		pcall(function() hum.Health = 0 end)
	end
	trackGlobal(LocalPlayer.CharacterAdded:Once(function(ch)
		ch:WaitForChild("HumanoidRootPart", 5)
		task.wait(0.15)
		pcall(function() ch.HumanoidRootPart.CFrame = pos end)
	end))
end

local function rejoin()
	pcall(function()
		TeleportService:Teleport(game.PlaceId, LocalPlayer)
	end)
end

local function serverHop()
	local ok, servers = pcall(function()
		local url = "https://games.roblox.com/v1/games/" .. tostring(game.PlaceId)
			.. "/servers/Public?sortOrder=Asc&limit=100"
		return HttpService:JSONDecode(game:HttpGet(url))
	end)
	if not ok or type(servers) ~= "table" or type(servers.data) ~= "table" then
		return err("serverhop: list fetch failed")
	end
	local candidates = {}
	for _, s in servers.data do
		if type(s) == "table" and s.playing and s.maxPlayers
			and s.playing < s.maxPlayers and s.id ~= game.JobId then
			table.insert(candidates, s.id)
		end
	end
	if #candidates == 0 then return err("serverhop: no open servers") end
	local target = candidates[math.random(1, #candidates)]
	pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, target, LocalPlayer) end)
end

-- =============================================================================
-- Camera: freecam, fov, firstperson
-- =============================================================================
local Camera = Workspace.CurrentCamera

local function freecam(on)
	dropScope("freecam")
	if not on then
		local hum = getHumanoid()
		if hum then
			Camera.CameraType    = Enum.CameraType.Custom
			Camera.CameraSubject = hum
		end
		return stateReport("freecam", false)
	end
	Camera = Workspace.CurrentCamera
	Camera.CameraType = Enum.CameraType.Scriptable
	local keys = { W=false, A=false, S=false, D=false, E=false, Q=false, LeftShift=false }
	trackScope("freecam", UIS.InputBegan:Connect(function(i, gp)
		if gp then return end
		local m = {
			[Enum.KeyCode.W]="W",[Enum.KeyCode.A]="A",[Enum.KeyCode.S]="S",[Enum.KeyCode.D]="D",
			[Enum.KeyCode.E]="E",[Enum.KeyCode.Q]="Q",[Enum.KeyCode.LeftShift]="LeftShift",
		}
		if m[i.KeyCode] then keys[m[i.KeyCode]] = true end
	end))
	trackScope("freecam", UIS.InputEnded:Connect(function(i)
		local m = {
			[Enum.KeyCode.W]="W",[Enum.KeyCode.A]="A",[Enum.KeyCode.S]="S",[Enum.KeyCode.D]="D",
			[Enum.KeyCode.E]="E",[Enum.KeyCode.Q]="Q",[Enum.KeyCode.LeftShift]="LeftShift",
		}
		if m[i.KeyCode] then keys[m[i.KeyCode]] = false end
	end))
	local yaw, pitch = 0, 0
	do
		local cf = Camera.CFrame
		local _, y, _ = cf:ToOrientation()
		yaw = y
	end
	trackScope("freecam", UIS.InputChanged:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseMovement and UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
			yaw   -= math.rad(i.Delta.X) * 0.3
			pitch = math.clamp(pitch - math.rad(i.Delta.Y) * 0.3, -math.pi/2 + 0.05, math.pi/2 - 0.05)
		end
	end))
	trackScope("freecam", RunService.RenderStepped:Connect(function(dt)
		Camera = Workspace.CurrentCamera
		if Camera.CameraType ~= Enum.CameraType.Scriptable then return end
		local rot = CFrame.fromEulerAnglesYXZ(pitch, yaw, 0)
		local pos = Camera.CFrame.Position
		local look  = rot.LookVector
		local right = rot.RightVector
		local up    = Vector3.yAxis
		local speed = (keys.LeftShift and 120 or 40) * dt
		local move = Vector3.zero
		if keys.W then move += look  end
		if keys.S then move -= look  end
		if keys.D then move += right end
		if keys.A then move -= right end
		if keys.E then move += up    end
		if keys.Q then move -= up    end
		if move.Magnitude > 0 then pos += move.Unit * speed * 60 * dt end
		Camera.CFrame = CFrame.new(pos) * rot
	end))
	stateReport("freecam", true)
end

local function setFov(n)
	n = tonumber(n) or 70
	n = math.clamp(n, 1, 120)
	State.numbers.fov = n
	Camera = Workspace.CurrentCamera
	if Camera then Camera.FieldOfView = n end
	stateReport("fov " .. n, true)
end

local function firstPerson(on)
	LocalPlayer.CameraMode = on and Enum.CameraMode.LockFirstPerson or Enum.CameraMode.Classic
	stateReport("firstperson", on)
end

-- =============================================================================
-- Teleport: tp (self to pos), goto (self to player), bring (player to self)
-- =============================================================================
local function tpTo(pos)
	local hrp = getHRP()
	if not hrp then return err("tp: no character") end
	if typeof(pos) == "CFrame" then
		hrp.CFrame = pos
	elseif typeof(pos) == "Vector3" then
		hrp.CFrame = CFrame.new(pos)
	end
end

local function stashBack()
	local hrp = getHRP()
	if hrp then State.lastPos = hrp.CFrame end
end

local function goBack()
	if State.lastPos then
		tpTo(State.lastPos)
	else
		err("back: no previous position")
	end
end

-- =============================================================================
-- Interaction: spectate, view, follow
-- =============================================================================
local function spectate(plr)
	dropScope("spectate")
	if not plr then
		Camera.CameraSubject = getHumanoid()
		return stateReport("spectate", false)
	end
	trackScope("spectate", RunService.RenderStepped:Connect(function()
		local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			Workspace.CurrentCamera.CameraSubject = hum
		end
	end))
	okMsg("spectating " .. plr.Name)
end

local function follow(plr, distance)
	distance = tonumber(distance) or 4
	dropScope("follow")
	if not plr then return stateReport("follow", false) end
	trackScope("follow", RunService.Heartbeat:Connect(function()
		local meHRP = getHRP()
		local tgtHRP = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
		if not (meHRP and tgtHRP) then return end
		local dir = (tgtHRP.Position - meHRP.Position)
		if dir.Magnitude > distance then
			local hum = getHumanoid()
			if hum then hum:MoveTo(tgtHRP.Position - dir.Unit * distance) end
		end
	end))
	okMsg("following " .. plr.Name)
end

local function viewReset()
	Camera.CameraSubject = getHumanoid()
end

-- =============================================================================
-- Fling (contact velocity)
-- =============================================================================
local function flingOnce(target)
	local meHRP = getHRP()
	local tHRP  = target.Character and target.Character:FindFirstChild("HumanoidRootPart")
	if not (meHRP and tHRP) then return err("fling: missing roots") end
	local savedCF = meHRP.CFrame
	local savedAnchored = meHRP.Anchored

	local bv = Instance.new("BodyAngularVelocity")
	bv.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
	bv.AngularVelocity = Vector3.new(1e6, 1e6, 1e6)
	bv.Parent = meHRP

	meHRP.CFrame = tHRP.CFrame
	task.wait(0.25)
	pcall(function() bv:Destroy() end)
	meHRP.CFrame = savedCF
	meHRP.Anchored = savedAnchored
end

-- =============================================================================
-- Visual: fullbright, nofog, time
-- =============================================================================
local savedLighting
local function setFullbright(on)
	State.toggles.fullbright = on
	if on then
		if not savedLighting then
			savedLighting = {
				Ambient            = Lighting.Ambient,
				OutdoorAmbient     = Lighting.OutdoorAmbient,
				Brightness         = Lighting.Brightness,
				ColorShift_Top     = Lighting.ColorShift_Top,
				ColorShift_Bottom  = Lighting.ColorShift_Bottom,
				ClockTime          = Lighting.ClockTime,
				FogEnd             = Lighting.FogEnd,
				GlobalShadows      = Lighting.GlobalShadows,
			}
		end
		Lighting.Ambient        = Color3.new(1,1,1)
		Lighting.OutdoorAmbient = Color3.new(1,1,1)
		Lighting.Brightness     = 2
		Lighting.ColorShift_Top    = Color3.new(1,1,1)
		Lighting.ColorShift_Bottom = Color3.new(1,1,1)
		Lighting.GlobalShadows  = false
	elseif savedLighting then
		for k, v in savedLighting do Lighting[k] = v end
	end
	stateReport("fullbright", on)
end

local function setNoFog(on)
	State.toggles.nofog = on
	dropScope("nofog")
	if not on then
		if savedLighting then Lighting.FogEnd = savedLighting.FogEnd end
		return stateReport("nofog", false)
	end
	Lighting.FogEnd = 1e9
	trackScope("nofog", Lighting.Changed:Connect(function(prop)
		if prop == "FogEnd" and Lighting.FogEnd ~= 1e9 then Lighting.FogEnd = 1e9 end
	end))
	stateReport("nofog", true)
end

local function setTime(n)
	n = tonumber(n) or 14
	Lighting.ClockTime = n
	okMsg("time: " .. n)
end

-- =============================================================================
-- ESP (box, name, distance, health)
-- =============================================================================
local function clearEspFor(plr)
	local rig = State.espRigs[plr]
	if rig then
		for _, c in rig.conns do pcall(function() c:Disconnect() end) end
		pcall(function() rig.gui:Destroy() end)
		State.espRigs[plr] = nil
	end
end

local function clearAllEsp()
	for plr in State.espRigs do clearEspFor(plr) end
end

local function attachEsp(plr)
	if plr == LocalPlayer then return end
	if State.espRigs[plr] then return end
	local char = plr.Character
	local head = char and char:FindFirstChild("Head")
	if not head then return end

	local gui = Instance.new("BillboardGui")
	gui.Name = "__pa_esp"
	gui.AlwaysOnTop = true
	gui.Size = UDim2.fromOffset(180, 56)
	gui.StudsOffset = Vector3.new(0, 3.2, 0)
	gui.Adornee = head
	gui.Parent = head

	local nameLbl = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 20),
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextStrokeTransparency = 0.5,
		TextColor3 = Theme.accentBright,
		Text = plr.Name,
		Parent = gui,
	})
	local distLbl = make("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 20),
		Size = UDim2.new(1, 0, 0, 16),
		Font = Enum.Font.Gotham,
		TextSize = 11,
		TextStrokeTransparency = 0.6,
		TextColor3 = Theme.text,
		Text = "0 studs",
		Parent = gui,
	})
	local hpBg = make("Frame", {
		BackgroundColor3 = Color3.fromRGB(10, 10, 10),
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		Position = UDim2.new(0.5, -40, 0, 42),
		Size = UDim2.fromOffset(80, 6),
		Parent = gui,
	})
	corner(hpBg, 3)
	local hpBar = make("Frame", {
		BackgroundColor3 = Theme.success,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 1, 0),
		Parent = hpBg,
	})
	corner(hpBar, 3)

	local box = make("BoxHandleAdornment", {
		Name = "__pa_esp_box",
		Adornee = char,
		AlwaysOnTop = true,
		ZIndex = 5,
		Transparency = 0.6,
		Color3 = Theme.accent,
		Size = Vector3.new(4, 6, 2),
		Parent = gui,
	})

	local conns = {}
	local rig = { gui = gui, conns = conns }
	State.espRigs[plr] = rig

	table.insert(conns, plr.CharacterAdded:Connect(function()
		clearEspFor(plr)
		task.wait(0.2)
		if State.toggles.esp then attachEsp(plr) end
	end))
	table.insert(conns, RunService.Heartbeat:Connect(function()
		local meHRP = getHRP()
		local tHRP  = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
		local hum   = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
		if meHRP and tHRP then
			local d = (meHRP.Position - tHRP.Position).Magnitude
			distLbl.Text = string.format("%d studs", math.floor(d))
		end
		if hum and hum.MaxHealth > 0 then
			local frac = math.clamp(hum.Health / hum.MaxHealth, 0, 1)
			hpBar.Size = UDim2.new(frac, 0, 1, 0)
			hpBar.BackgroundColor3 = frac > 0.5 and Theme.success
				or frac > 0.25 and Theme.warn
				or Theme.danger
		end
	end))
end

local function setEsp(on)
	State.toggles.esp = on
	dropScope("esp")
	if not on then
		clearAllEsp()
		return stateReport("esp", false)
	end
	for _, p in Players:GetPlayers() do attachEsp(p) end
	trackScope("esp", Players.PlayerAdded:Connect(function(p)
		task.wait(0.5)
		if State.toggles.esp then
			local addedConn
			addedConn = p.CharacterAdded:Connect(function()
				task.wait(0.2)
				if State.toggles.esp then attachEsp(p) end
			end)
			table.insert(Connections.scopes["esp"], addedConn)
			if p.Character then attachEsp(p) end
		end
	end))
	trackScope("esp", Players.PlayerRemoving:Connect(function(p) clearEspFor(p) end))
	stateReport("esp", true)
end

-- =============================================================================
-- Chat helpers
-- =============================================================================
local function sendChat(message)
	message = tostring(message or "")
	if message == "" then return end
	local tcs = Services.TextChatService
	if tcs and tcs.ChatVersion == Enum.ChatVersion.TextChatService then
		local okChan, channel = pcall(function()
			return tcs:FindFirstChild("TextChannels") and tcs.TextChannels:FindFirstChild("RBXGeneral")
		end)
		if okChan and channel then
			pcall(function() channel:SendAsync(message) end)
			return
		end
	end
	pcall(function()
		local ev = Players:FindFirstChild("ReplicatedStorage")
		-- legacy chat path
		local rep = game:GetService("ReplicatedStorage")
		local evt = rep:FindFirstChild("DefaultChatSystemChatEvents")
		if evt then
			local say = evt:FindFirstChild("SayMessageRequest")
			if say then say:FireServer(message, "All") end
		end
	end)
end

local function spamChat(count, delay, message)
	count = math.clamp(tonumber(count) or 5, 1, 1000)
	delay = tonumber(delay) or 0.5
	stopLoop("spam")
	local remaining = count
	startLoop("spam", function()
		if remaining <= 0 then stopLoop("spam") return end
		sendChat(message)
		remaining -= 1
	end, 1 / math.max(delay, 0.05))
	okMsg(("spam: %dx \"%s\"" ):format(count, message))
end

-- =============================================================================
-- Server tools: antiafk, antikick
-- =============================================================================
local function setAntiAfk(on)
	State.toggles.antiafk = on
	dropScope("antiafk")
	if not on then return stateReport("antiafk", false) end
	local vu = VirtualInputManager
	trackScope("antiafk", LocalPlayer.Idled:Connect(function()
		pcall(function()
			vu:SendKeyEvent(true,  Enum.KeyCode.Space, false, game)
			task.wait(0.2)
			vu:SendKeyEvent(false, Enum.KeyCode.Space, false, game)
		end)
	end))
	stateReport("antiafk", true)
end

local function setAntiKick(on)
	State.toggles.antikick = on
	if type(hookmetamethod) ~= "function" or type(getrawmetatable) ~= "function" then
		return err("antikick: executor lacks metatable hooks")
	end
	if not on then
		if State.__akHookPrev then
			-- cannot fully unhook; best-effort flag
			State.__akActive = false
			return stateReport("antikick", false)
		end
		return stateReport("antikick", false)
	end
	if State.__akInstalled then
		State.__akActive = true
		return stateReport("antikick", true)
	end
	State.__akInstalled = true
	State.__akActive = true
	local nc = newcclosure or function(f) return f end
	State.__akHookPrev = hookmetamethod(game, "__namecall", nc(function(self, ...)
		local method = getnamecallmethod and getnamecallmethod() or ""
		if State.__akActive and self == LocalPlayer and (method == "Kick" or method == "kick") then
			return
		end
		return State.__akHookPrev(self, ...)
	end))
	stateReport("antikick", true)
end

-- =============================================================================
-- Server info
-- =============================================================================
local function showServerInfo()
	local ok, info = pcall(function()
		return MarketplaceService:GetProductInfo(game.PlaceId)
	end)
	okMsg("--- server ---")
	okMsg("PlaceId: " .. tostring(game.PlaceId))
	okMsg("JobId:   " .. tostring(game.JobId))
	okMsg("Players: " .. tostring(#Players:GetPlayers()) .. " / " .. tostring(Players.MaxPlayers))
	if ok and info then
		okMsg("Game:    " .. tostring(info.Name))
	end
end

-- =============================================================================
-- Hats / appearance
-- =============================================================================
local function copyAppearance(target)
	local hum = getHumanoid()
	local srcHum = target.Character and target.Character:FindFirstChildOfClass("Humanoid")
	if not (hum and srcHum) then return err("appearance: humanoid missing") end
	local okDesc, desc = pcall(function() return srcHum:GetAppliedDescription() end)
	if not okDesc then return err("appearance: description unavailable") end
	pcall(function() hum:ApplyDescription(desc) end)
	okMsg("appearance copied from " .. target.Name)
end

local function removeHats()
	local char = getChar()
	if not char then return end
	for _, c in char:GetChildren() do
		if c:IsA("Accessory") then pcall(function() c:Destroy() end) end
	end
	okMsg("hats removed")
end

-- =============================================================================
-- Command registrations
-- =============================================================================
registerCommand({
	names = { "help", "cmds", "commands" },
	desc = "list commands or show detail for one",
	usage = "help [command]",
	run = function(args)
		if args[1] then
			local c = findCommand(args[1])
			if not c then return err("no such command: " .. args[1]) end
			okMsg(table.concat(c.names, " / ") .. "  --  " .. (c.desc or ""))
			if c.usage then info("  usage: " .. c.usage) end
			return
		end
		local list = {}
		for primary, def in Commands do
			table.insert(list, primary)
		end
		table.sort(list)
		okMsg("commands (" .. #list .. "): " .. table.concat(list, ", "))
		info("prefix '" .. State.prefix .. "' in chat, or type here. 'help <cmd>' for detail.")
	end,
})

registerCommand({
	names = { "prefix" }, desc = "set command prefix", usage = "prefix <char>",
	run = function(args)
		if not args[1] or #args[1] == 0 then return err("prefix: missing char") end
		State.prefix = args[1]:sub(1, 2)
		configSave()
		okMsg("prefix: " .. State.prefix)
	end,
})

registerCommand({
	names = { "clear", "cls" }, desc = "clear output", run = function()
		State.outputHistory = {}
		if UI.renderOutput then UI.renderOutput() end
	end,
})

registerCommand({
	names = { "notify" }, desc = "send a notification", usage = "notify <title> <text>",
	run = function(args)
		notify(args[1] or "Admin", args[2] or "")
	end,
})

-- --- Movement -----------------------------------------------------------------
registerCommand({
	names = { "fly", "f" }, desc = "toggle fly", usage = "fly [on|off]",
	run = function(args) setFly(parseBool(args[1], State.toggles.fly)) end,
})
registerCommand({
	names = { "unfly" }, desc = "turn fly off", run = function() setFly(false) end,
})
registerCommand({
	names = { "flyspeed", "fs" }, desc = "set fly speed", usage = "flyspeed <n>",
	run = function(args)
		local n = tonumber(args[1]) or 60
		State.numbers.flySpeed = n
		okMsg("flyspeed: " .. n)
	end,
})
registerCommand({
	names = { "noclip", "nc" }, desc = "toggle noclip",
	run = function(args) setNoclip(parseBool(args[1], State.toggles.noclip)) end,
})
registerCommand({
	names = { "clip" }, desc = "turn noclip off", run = function() setNoclip(false) end,
})
registerCommand({
	names = { "speed", "ws", "walkspeed" }, desc = "set walkspeed", usage = "speed <n>",
	run = function(args)
		State.numbers.walkspeed = math.clamp(tonumber(args[1]) or 16, 0, 500)
		applyWalk()
		okMsg("speed: " .. State.numbers.walkspeed)
	end,
})
registerCommand({
	names = { "jump", "jp", "jumppower" }, desc = "set jump power", usage = "jump <n>",
	run = function(args)
		State.numbers.jumppower = math.clamp(tonumber(args[1]) or 50, 0, 500)
		applyJump()
		okMsg("jump: " .. State.numbers.jumppower)
	end,
})
registerCommand({
	names = { "gravity", "grav" }, desc = "set gravity", usage = "gravity <n>",
	run = function(args)
		State.numbers.gravity = math.clamp(tonumber(args[1]) or 196.2, 0, 1000)
		applyGravity()
		okMsg("gravity: " .. State.numbers.gravity)
	end,
})
registerCommand({
	names = { "hipheight", "hip" }, desc = "set hip height", usage = "hip <n>",
	run = function(args)
		State.numbers.hipheight = math.clamp(tonumber(args[1]) or 2, 0, 100)
		applyHip()
		okMsg("hip: " .. State.numbers.hipheight)
	end,
})
registerCommand({
	names = { "infjump", "ij" }, desc = "toggle infinite jump",
	run = function(args) setInfJump(parseBool(args[1], State.toggles.infjump)) end,
})
registerCommand({
	names = { "sit" }, desc = "sit character",
	run = function() local h = getHumanoid() if h then h.Sit = true end end,
})
registerCommand({
	names = { "unsit", "stand" }, desc = "stand up",
	run = function() local h = getHumanoid() if h then h.Sit = false end end,
})

-- --- Self ---------------------------------------------------------------------
registerCommand({
	names = { "god" }, desc = "toggle god mode (local)",
	run = function(args) setGod(parseBool(args[1], State.toggles.god)) end,
})
registerCommand({
	names = { "ungod" }, desc = "god off", run = function() setGod(false) end,
})
registerCommand({
	names = { "invisible", "invis" }, desc = "toggle invisibility (local)",
	run = function(args) setInvisible(parseBool(args[1], State.toggles.invisible)) end,
})
registerCommand({
	names = { "visible", "vis" }, desc = "become visible again", run = function() setInvisible(false) end,
})
registerCommand({
	names = { "respawn", "re" }, desc = "respawn character", run = respawn,
})
registerCommand({
	names = { "refresh", "refr" }, desc = "respawn without losing position", run = refresh,
})
registerCommand({
	names = { "rejoin", "rj" }, desc = "rejoin this server", run = rejoin,
})
registerCommand({
	names = { "serverhop", "hop" }, desc = "teleport to another public server", run = serverHop,
})

-- --- Camera -------------------------------------------------------------------
registerCommand({
	names = { "freecam", "fc" }, desc = "toggle freecam",
	run = function(args)
		local on = parseBool(args[1], Camera and Camera.CameraType == Enum.CameraType.Scriptable)
		freecam(on)
	end,
})
registerCommand({
	names = { "unfreecam", "unfc" }, desc = "exit freecam", run = function() freecam(false) end,
})
registerCommand({
	names = { "fov" }, desc = "set field of view", usage = "fov <n>",
	run = function(args) setFov(args[1]) end,
})
registerCommand({
	names = { "firstperson", "fp" }, desc = "lock first person",
	run = function(args) firstPerson(parseBool(args[1], true)) end,
})
registerCommand({
	names = { "thirdperson", "tp3" }, desc = "unlock first person",
	run = function() firstPerson(false) end,
})
registerCommand({
	names = { "view", "unview" }, desc = "reset camera subject", run = viewReset,
})

-- --- Teleport -----------------------------------------------------------------
local function parseVec3(args, start)
	local x = tonumber(args[start]); local y = tonumber(args[start + 1]); local z = tonumber(args[start + 2])
	if x and y and z then return Vector3.new(x, y, z) end
	return nil
end

registerCommand({
	names = { "tp" }, desc = "teleport self to pos or to player",
	usage = "tp <player> | tp <x> <y> <z>",
	run = function(args)
		if not args[1] then return err("tp: target required") end
		stashBack()
		local v = parseVec3(args, 1)
		if v then tpTo(v); okMsg("tp: " .. tostring(v)) return end
		local targets = resolveTargets(args[1])
		local t = targets[1]
		if not t then return err("tp: no match " .. args[1]) end
		local hrp = t.Character and t.Character:FindFirstChild("HumanoidRootPart")
		if not hrp then return err("tp: target has no root") end
		tpTo(hrp.CFrame + Vector3.new(0, 2, 2))
		okMsg("tp: " .. t.Name)
	end,
})
registerCommand({
	names = { "goto" }, desc = "alias of tp <player>",
	run = function(args)
		if not args[1] then return err("goto: target required") end
		runLine("tp " .. table.concat(args, " "))
	end,
})
registerCommand({
	names = { "back" }, desc = "return to previous position", run = goBack,
})
registerCommand({
	names = { "savepos", "swp" }, desc = "save a waypoint", usage = "savepos <name>",
	run = function(args)
		local name = args[1]
		if not name then return err("savepos: name required") end
		local hrp = getHRP()
		if not hrp then return err("savepos: no character") end
		State.waypoints[name] = hrp.CFrame
		configSave()
		okMsg("saved: " .. name)
	end,
})
registerCommand({
	names = { "loadpos", "lwp", "goto" }, desc = "teleport to a waypoint", usage = "loadpos <name>",
	run = function(args)
		local name = args[1]
		if not name then return err("loadpos: name required") end
		local cf = State.waypoints[name]
		if not cf then return err("loadpos: no such waypoint") end
		stashBack()
		tpTo(cf)
		okMsg("loaded: " .. name)
	end,
})
registerCommand({
	names = { "delpos", "dwp" }, desc = "delete a waypoint", usage = "delpos <name>",
	run = function(args)
		local name = args[1]
		if not name or not State.waypoints[name] then return err("delpos: no such waypoint") end
		State.waypoints[name] = nil
		configSave()
		okMsg("deleted: " .. name)
	end,
})
registerCommand({
	names = { "poslist", "wpl" }, desc = "list waypoints",
	run = function()
		local list = {}
		for n in State.waypoints do table.insert(list, n) end
		table.sort(list)
		okMsg("waypoints (" .. #list .. "): " .. table.concat(list, ", "))
	end,
})

-- --- Interaction --------------------------------------------------------------
registerCommand({
	names = { "spectate", "spec" }, desc = "spectate a player (bare = stop)",
	usage = "spectate <player>",
	run = function(args)
		if not args[1] then return spectate(nil) end
		local t = resolveTargets(args[1])[1]
		if not t then return err("spectate: no match") end
		spectate(t)
	end,
})
registerCommand({
	names = { "follow" }, desc = "walk toward a player (bare = stop)",
	usage = "follow <player> [dist]",
	run = function(args)
		if not args[1] then return follow(nil) end
		local t = resolveTargets(args[1])[1]
		if not t then return err("follow: no match") end
		follow(t, args[2])
	end,
})
registerCommand({
	names = { "unfollow" }, desc = "stop following", run = function() follow(nil) end,
})
registerCommand({
	names = { "fling" }, desc = "contact-fling a player (uses physics; may fling self too)",
	usage = "fling <player>",
	run = function(args)
		if not args[1] then return err("fling: target required") end
		for _, t in resolveTargets(args[1]) do flingOnce(t) end
	end,
})

-- --- Visual -------------------------------------------------------------------
registerCommand({
	names = { "esp" }, desc = "toggle player ESP",
	run = function(args) setEsp(parseBool(args[1], State.toggles.esp)) end,
})
registerCommand({
	names = { "unesp" }, desc = "esp off", run = function() setEsp(false) end,
})
registerCommand({
	names = { "fullbright", "fb" }, desc = "toggle full brightness",
	run = function(args) setFullbright(parseBool(args[1], State.toggles.fullbright)) end,
})
registerCommand({
	names = { "nofog" }, desc = "toggle no-fog",
	run = function(args) setNoFog(parseBool(args[1], State.toggles.nofog)) end,
})
registerCommand({
	names = { "time" }, desc = "set in-game clock time", usage = "time <0-24>",
	run = function(args) setTime(args[1]) end,
})

-- --- Chat ---------------------------------------------------------------------
registerCommand({
	names = { "chat", "say" }, desc = "send a chat message", usage = "chat <msg...>",
	run = function(args, raw)
		local msg = table.concat(args, " ")
		if msg == "" then return err("chat: message required") end
		sendChat(msg)
	end,
})
registerCommand({
	names = { "spam" }, desc = "spam a message", usage = "spam <count> <delay> <msg...>",
	run = function(args)
		if #args < 3 then return err("spam: need <count> <delay> <msg>") end
		local count = args[1]; local delay = args[2]
		local msg = table.concat(args, " ", 3)
		spamChat(count, delay, msg)
	end,
})
registerCommand({
	names = { "unspam" }, desc = "stop spam", run = function() stopLoop("spam") okMsg("spam stopped") end,
})

-- --- Server tools -------------------------------------------------------------
registerCommand({
	names = { "antiafk", "aa" }, desc = "toggle anti-afk",
	run = function(args) setAntiAfk(parseBool(args[1], State.toggles.antiafk)) end,
})
registerCommand({
	names = { "antikick", "ak" }, desc = "toggle local-side kick block (executor required)",
	run = function(args) setAntiKick(parseBool(args[1], State.toggles.antikick)) end,
})
registerCommand({
	names = { "serverinfo", "info" }, desc = "show server info", run = showServerInfo,
})
registerCommand({
	names = { "ping" }, desc = "report current network ping",
	run = function()
		local ok, stats = pcall(function()
			return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue()
		end)
		okMsg(ok and (string.format("ping: %d ms", math.floor(stats))) or "ping: unavailable")
	end,
})
registerCommand({
	names = { "fps" }, desc = "report current FPS",
	run = function()
		local t0 = tick()
		RunService.Heartbeat:Wait()
		okMsg(string.format("fps ~= %d", math.floor(1 / (tick() - t0))))
	end,
})

-- --- Appearance ---------------------------------------------------------------
registerCommand({
	names = { "copyappearance", "copyapp" }, desc = "copy a player's appearance",
	usage = "copyapp <player>",
	run = function(args)
		if not args[1] then return err("copyapp: target required") end
		local t = resolveTargets(args[1])[1]
		if not t then return err("copyapp: no match") end
		copyAppearance(t)
	end,
})
registerCommand({
	names = { "removehats", "rh" }, desc = "remove your accessories", run = removeHats,
})

-- --- Keybinds / aliases -------------------------------------------------------
registerCommand({
	names = { "bind", "keybind" }, desc = "bind a key to a command",
	usage = "bind <key> <command...>",
	run = function(args)
		if not args[1] or not args[2] then return err("bind: need <key> <command>") end
		local keyName = args[1]
		if not Enum.KeyCode[keyName] then return err("bind: unknown key " .. keyName) end
		local line = table.concat(args, " ", 2)
		State.keybinds[keyName] = line
		configSave()
		okMsg("bound " .. keyName .. " -> " .. line)
	end,
})
registerCommand({
	names = { "unbind" }, desc = "remove a key binding", usage = "unbind <key>",
	run = function(args)
		local k = args[1]
		if not k or not State.keybinds[k] then return err("unbind: no such binding") end
		State.keybinds[k] = nil
		configSave()
		okMsg("unbound " .. k)
	end,
})
registerCommand({
	names = { "binds" }, desc = "list keybinds",
	run = function()
		local any = false
		for k, line in State.keybinds do
			okMsg(k .. " -> " .. line); any = true
		end
		if not any then info("no keybinds") end
	end,
})
registerCommand({
	names = { "alias" }, desc = "define an alias", usage = "alias <name> <command...>",
	run = function(args)
		if not args[1] or not args[2] then return err("alias: need <name> <command>") end
		State.aliases[args[1]:lower()] = table.concat(args, " ", 2)
		configSave()
		okMsg("alias " .. args[1] .. " -> " .. table.concat(args, " ", 2))
	end,
})
registerCommand({
	names = { "unalias" }, desc = "remove an alias", usage = "unalias <name>",
	run = function(args)
		local a = args[1] and args[1]:lower()
		if not a or not State.aliases[a] then return err("unalias: no such alias") end
		State.aliases[a] = nil
		configSave()
		okMsg("alias removed")
	end,
})
registerCommand({
	names = { "aliases" }, desc = "list aliases",
	run = function()
		local any = false
		for k, v in State.aliases do okMsg(k .. " -> " .. v); any = true end
		if not any then info("no aliases") end
	end,
})

-- --- Session ------------------------------------------------------------------
registerCommand({
	names = { "hide", "toggleui" }, desc = "hide the admin window (toggle key still works)",
	run = function() if UI.setVisible then UI.setVisible(false) end end,
})
registerCommand({
	names = { "show" }, desc = "show the admin window",
	run = function() if UI.setVisible then UI.setVisible(true) end end,
})
registerCommand({
	names = { "quit", "exit", "unload" }, desc = "unload the admin script",
	run = function() if Env.__PA_ADMIN_SHUTDOWN then Env.__PA_ADMIN_SHUTDOWN() end end,
})

-- =============================================================================
-- UI build
-- =============================================================================
local function buildUI()
	local gui = make("ScreenGui", {
		Name = "PurpleAdmin",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Global,
	})
	protectGui(gui)
	UI.Gui = gui

	-- Lighting blur
	if Lighting then
		local existing = Lighting:FindFirstChild("PurpleAdmin_Blur")
		if existing then pcall(function() existing:Destroy() end) end
		local blur = make("BlurEffect", {
			Name = "PurpleAdmin_Blur", Size = 0, Parent = Lighting,
		})
		UI.Blur = blur
	end

	local root = make("CanvasGroup", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Theme.void,
		BackgroundTransparency = 0.04,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.fromOffset(640, 440),
		Parent = gui,
	})
	corner(root, 20)
	stroke(root, 0.1, Theme.accent, 1)
	-- purple ambient on top edge
	make("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0.0,  Theme.accentDeep),
			ColorSequenceKeypoint.new(0.35, Theme.void),
			ColorSequenceKeypoint.new(1.0,  Theme.void),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0.0, 0.55),
			NumberSequenceKeypoint.new(1.0, 1.0),
		}),
		Parent = root,
	})
	UI.Root = root
	local rootScale = make("UIScale", { Scale = 1, Parent = root })
	UI.RootScale = rootScale

	-- Topbar
	local topbar = make("Frame", {
		BackgroundColor3 = Theme.glass,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 56),
		Parent = root,
	})
	sheen(topbar, 0.76, 1.0, 90)
	make("Frame", {
		BackgroundColor3 = Theme.accent,
		BackgroundTransparency = 0.72,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 0, 1, -1),
		Size = UDim2.new(1, 0, 0, 1),
		Parent = topbar,
	})

	local logo = make("Frame", {
		BackgroundColor3 = Theme.accentDeep,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(12, 11),
		Size = UDim2.fromOffset(34, 34),
		Parent = topbar,
	})
	corner(logo, 10)
	stroke(logo, 0.25, Theme.accentBright)
	make("UIGradient", {
		Rotation = 135,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0.0, Theme.accentBright),
			ColorSequenceKeypoint.new(0.5, Theme.accent),
			ColorSequenceKeypoint.new(1.0, Theme.accentDark),
		}),
		Transparency = NumberSequence.new(0.45),
		Parent = logo,
	})
	local logoText = label(logo, "PA", 12, "bold", Theme.white)
	logoText.TextXAlignment = Enum.TextXAlignment.Center
	logoText.Size = UDim2.fromScale(1, 1)
	logoText.ZIndex = 2

	local title = label(topbar, "Admin Console", 14, "bold", Theme.white)
	title.Position = UDim2.fromOffset(56, 8)
	title.Size     = UDim2.fromOffset(240, 20)

	local sub = label(topbar, "purple glassmorphism build", 10, nil, Theme.muted)
	sub.Position = UDim2.fromOffset(56, 28)
	sub.Size     = UDim2.fromOffset(260, 18)

	-- HUD status row (toggles)
	local hudStrip = make("Frame", {
		BackgroundColor3 = Theme.glassHigh,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		Position = UDim2.new(1, -312, 0.5, -13),
		Size = UDim2.fromOffset(200, 26),
		Parent = topbar,
	})
	corner(hudStrip, 13)
	stroke(hudStrip, 0.55, Theme.stroke)
	sheen(hudStrip, 0.82, 1.0, 90)

	local hudLayout = make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = hudStrip,
	})
	padding(hudStrip, 8, 8, 0, 0)
	UI.hudStrip = hudStrip
	UI.hudChips = {}

	local function renderHud()
		for _, c in hudStrip:GetChildren() do
			if c:IsA("TextLabel") then c:Destroy() end
		end
		local active = {}
		for k, v in State.toggles do if v then table.insert(active, k) end end
		table.sort(active)
		if #active == 0 then
			local lbl = label(hudStrip, "idle", 10, "medium", Theme.muted)
			lbl.TextXAlignment = Enum.TextXAlignment.Center
			lbl.Size = UDim2.fromOffset(40, 20)
		else
			for _, k in active do
				local chip = label(hudStrip, k, 10, "bold", Theme.accentBright)
				chip.TextXAlignment = Enum.TextXAlignment.Center
				chip.Size = UDim2.fromOffset(math.max(40, #k * 7 + 8), 20)
			end
		end
	end
	UI.renderHud = renderHud
	renderHud()

	-- Topbar buttons
	local helpBtn, helpStroke, helpScale = button(topbar, "HELP", 10)
	helpBtn.Position = UDim2.new(1, -108, 0.5, -13)
	helpBtn.Size     = UDim2.fromOffset(60, 26)
	bindButtonMotion(helpBtn, helpStroke, helpScale)

	local minBtn, minStroke, minScale = button(topbar, "–", 10)
	minBtn.Position = UDim2.new(1, -44, 0.5, -13)
	minBtn.Size     = UDim2.fromOffset(26, 26)
	minBtn.TextSize = 15
	bindButtonMotion(minBtn, minStroke, minScale)

	local closeBtn, closeStroke, closeScale = button(topbar, "x", 10)
	closeBtn.Position = UDim2.new(1, -14, 0.5, -13)
	closeBtn.Size     = UDim2.fromOffset(0, 0) -- squeezed; close via unload cmd. hide via minimize
	closeBtn.Visible = false

	-- Body
	local body = make("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 0, 0, 56),
		Size = UDim2.new(1, 0, 1, -56),
		Parent = root,
	})
	UI.Body = body

	-- Output pane
	local output = make("ScrollingFrame", {
		BackgroundColor3 = Theme.void,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.fromOffset(0, 0),
		Position = UDim2.fromOffset(14, 8),
		Size = UDim2.new(1, -28, 1, -64),
		ScrollBarImageColor3 = Theme.accent,
		ScrollBarImageTransparency = 0.7,
		ScrollBarThickness = 2,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		TopImage = "", MidImage = "", BottomImage = "",
		Parent = body,
	})
	corner(output, 12)
	stroke(output, 0.55, Theme.stroke)
	padding(output, 10, 10, 8, 8)
	local outLayout = make("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 2),
		Parent = output,
	})
	UI.Output = output
	UI.OutputLayout = outLayout

	trackGlobal(outLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		output.CanvasSize = UDim2.fromOffset(0, outLayout.AbsoluteContentSize.Y + 8)
	end))

	local function kindColor(k)
		if k == "ok"   then return Theme.success end
		if k == "warn" then return Theme.warn    end
		if k == "err"  then return Theme.danger  end
		if k == "echo" then return Theme.accentBright end
		return Theme.text
	end

	local function renderOutput()
		for _, c in output:GetChildren() do
			if c:IsA("TextLabel") then c:Destroy() end
		end
		local start = math.max(1, #State.outputHistory - 200)
		local idx = 0
		for i = start, #State.outputHistory do
			idx += 1
			local entry = State.outputHistory[i]
			local row = label(output, entry.text, 12, "medium", kindColor(entry.kind))
			row.AutomaticSize = Enum.AutomaticSize.Y
			row.Size = UDim2.new(1, -4, 0, 16)
			row.TextWrapped = true
			row.TextYAlignment = Enum.TextYAlignment.Top
			row.LayoutOrder = idx
		end
		task.defer(function()
			output.CanvasPosition = Vector2.new(0, outLayout.AbsoluteContentSize.Y)
		end)
	end
	UI.renderOutput = renderOutput

	-- Input shell
	local inputShell = make("Frame", {
		BackgroundColor3 = Theme.glass,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 14, 1, -48),
		Size = UDim2.new(1, -28, 0, 40),
		Parent = body,
	})
	corner(inputShell, 12)
	local inputStroke = stroke(inputShell, 0.55, Theme.stroke)
	sheen(inputShell, 0.8, 1.0, 90)

	local prefixLbl = label(inputShell, State.prefix, 13, "bold", Theme.accentBright)
	prefixLbl.TextXAlignment = Enum.TextXAlignment.Center
	prefixLbl.Position = UDim2.fromOffset(10, 0)
	prefixLbl.Size     = UDim2.fromOffset(16, 40)
	UI.PrefixLabel = prefixLbl

	local input = make("TextBox", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ClearTextOnFocus = false,
		Font = Enum.Font.GothamMedium,
		PlaceholderColor3 = Theme.dim,
		PlaceholderText = "type a command and press Enter (help for list)",
		Position = UDim2.fromOffset(30, 0),
		Size = UDim2.new(1, -40, 1, 0),
		Text = "",
		TextColor3 = Theme.text,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = inputShell,
	})
	UI.Input = input

	trackGlobal(input.Focused:Connect(function()
		tween(inputStroke, 0.15, { Transparency = 0.15, Color = Theme.accentBright })
	end))
	trackGlobal(input.FocusLost:Connect(function(enterPressed)
		tween(inputStroke, 0.15, { Transparency = 0.55, Color = Theme.stroke })
		if enterPressed and input.Text ~= "" then
			local line = input.Text
			pushOutput("echo", "> " .. line)
			table.insert(State.commandHistory, line)
			if #State.commandHistory > 100 then table.remove(State.commandHistory, 1) end
			State.historyIndex = #State.commandHistory + 1
			input.Text = ""
			task.spawn(runLine, line)
		end
	end))

	-- Autocomplete popup
	local acPanel = make("Frame", {
		BackgroundColor3 = Theme.glassHigh,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 14, 1, -84),
		Size = UDim2.new(1, -28, 0, 0),
		Visible = false,
		ZIndex = 20,
		Parent = body,
	})
	corner(acPanel, 10)
	stroke(acPanel, 0.35, Theme.accent)
	sheen(acPanel, 0.78, 1.0, 90)
	local acLayout = make("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 2),
		Parent = acPanel,
	})
	padding(acPanel, 6, 6, 4, 4)

	local function refreshAutocomplete()
		local text = input.Text
		for _, c in acPanel:GetChildren() do
			if c:IsA("TextLabel") or c:IsA("TextButton") then c:Destroy() end
		end
		if text == "" or text:find(" ") then
			acPanel.Visible = false
			return
		end
		local low = text:lower()
		local matches = {}
		for name in CommandByAlias do
			if name:sub(1, #low) == low then table.insert(matches, name) end
		end
		for name in State.aliases do
			if name:sub(1, #low) == low then table.insert(matches, name .. " (alias)") end
		end
		table.sort(matches)
		if #matches == 0 then acPanel.Visible = false return end
		for i = 1, math.min(6, #matches) do
			local row = label(acPanel, matches[i], 11, "medium", Theme.text)
			row.Size = UDim2.new(1, 0, 0, 18)
			row.LayoutOrder = i
			row.ZIndex = 21
		end
		local h = math.min(6, #matches) * 20 + 10
		acPanel.Size = UDim2.new(1, -28, 0, h)
		acPanel.Position = UDim2.new(0, 14, 1, -48 - h - 4)
		acPanel.Visible = true
	end

	trackGlobal(input:GetPropertyChangedSignal("Text"):Connect(refreshAutocomplete))

	-- Command history (up/down) and Tab completion
	trackGlobal(UIS.InputBegan:Connect(function(i, gp)
		if gp then return end
		if not input:IsFocused() then return end
		if i.KeyCode == Enum.KeyCode.Up then
			if #State.commandHistory == 0 then return end
			State.historyIndex = math.max(1, State.historyIndex - 1)
			input.Text = State.commandHistory[State.historyIndex] or ""
			input.CursorPosition = #input.Text + 1
		elseif i.KeyCode == Enum.KeyCode.Down then
			if #State.commandHistory == 0 then return end
			State.historyIndex = math.min(#State.commandHistory + 1, State.historyIndex + 1)
			input.Text = State.commandHistory[State.historyIndex] or ""
			input.CursorPosition = #input.Text + 1
		elseif i.KeyCode == Enum.KeyCode.Tab then
			local text = input.Text
			if text ~= "" and not text:find(" ") then
				local low = text:lower()
				for name in CommandByAlias do
					if name:sub(1, #low) == low then
						input.Text = name .. " "
						input.CursorPosition = #input.Text + 1
						break
					end
				end
			end
		end
	end))

	-- Help overlay
	local helpOverlay = make("Frame", {
		BackgroundColor3 = Theme.void,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0, 0),
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 50,
		Parent = root,
	})
	corner(helpOverlay, 20)

	local helpTitle = label(helpOverlay, "Commands", 15, "bold", Theme.white)
	helpTitle.Position = UDim2.fromOffset(18, 14)
	helpTitle.Size     = UDim2.fromOffset(240, 22)
	helpTitle.ZIndex   = 51

	local helpSub = label(helpOverlay, "click a row to insert", 10, nil, Theme.muted)
	helpSub.Position = UDim2.fromOffset(18, 36)
	helpSub.Size     = UDim2.fromOffset(240, 16)
	helpSub.ZIndex   = 51

	local helpCloseBtn, helpCloseStroke, helpCloseScale = button(helpOverlay, "CLOSE", 10)
	helpCloseBtn.Position = UDim2.new(1, -78, 0, 12)
	helpCloseBtn.Size     = UDim2.fromOffset(64, 26)
	helpCloseBtn.ZIndex   = 52
	bindButtonMotion(helpCloseBtn, helpCloseStroke, helpCloseScale)

	local helpList = make("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.fromOffset(0, 0),
		Position = UDim2.fromOffset(14, 60),
		Size = UDim2.new(1, -28, 1, -74),
		ScrollBarImageColor3 = Theme.accent,
		ScrollBarImageTransparency = 0.7,
		ScrollBarThickness = 2,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		TopImage = "", MidImage = "", BottomImage = "",
		ZIndex = 51,
		Parent = helpOverlay,
	})
	padding(helpList, 2, 2, 2, 10)
	local helpLayout = make("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 4),
		Parent = helpList,
	})
	trackGlobal(helpLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		helpList.CanvasSize = UDim2.fromOffset(0, helpLayout.AbsoluteContentSize.Y + 8)
	end))

	local function populateHelp()
		for _, c in helpList:GetChildren() do
			if c:IsA("TextButton") then c:Destroy() end
		end
		local primaries = {}
		for primary, def in Commands do table.insert(primaries, { primary = primary, def = def }) end
		table.sort(primaries, function(a, b) return a.primary < b.primary end)
		for i, entry in primaries do
			local def = entry.def
			local row = make("TextButton", {
				AutoButtonColor = false,
				BackgroundColor3 = Theme.glass,
				BackgroundTransparency = 0.25,
				BorderSizePixel = 0,
				Font = Enum.Font.Gotham,
				Text = "",
				Size = UDim2.new(1, -4, 0, 36),
				LayoutOrder = i,
				ZIndex = 52,
				Parent = helpList,
			})
			corner(row, 10)
			stroke(row, 0.6, Theme.stroke)
			sheen(row, 0.84, 1.0, 90)
			local nameLbl = label(row, table.concat(def.names, " / "), 12, "bold", Theme.accentBright)
			nameLbl.Position = UDim2.fromOffset(10, 4)
			nameLbl.Size     = UDim2.new(1, -20, 0, 16)
			nameLbl.ZIndex   = 53
			local descLbl = label(row, def.desc or "", 10, nil, Theme.muted)
			descLbl.Position = UDim2.fromOffset(10, 20)
			descLbl.Size     = UDim2.new(1, -20, 0, 14)
			descLbl.ZIndex   = 53
			trackGlobal(row.MouseEnter:Connect(function()
				tween(row, 0.12, { BackgroundColor3 = Theme.glassHover })
			end))
			trackGlobal(row.MouseLeave:Connect(function()
				tween(row, 0.12, { BackgroundColor3 = Theme.glass })
			end))
			trackGlobal(row.MouseButton1Click:Connect(function()
				helpOverlay.Visible = false
				input.Text = def.names[1] .. " "
				input:CaptureFocus()
				input.CursorPosition = #input.Text + 1
			end))
		end
	end

	trackGlobal(helpBtn.MouseButton1Click:Connect(function()
		populateHelp()
		helpOverlay.Visible = true
	end))
	trackGlobal(helpCloseBtn.MouseButton1Click:Connect(function()
		helpOverlay.Visible = false
	end))

	-- Minimize behavior
	local prevSize = root.Size
	local minimized = false
	trackGlobal(minBtn.MouseButton1Click:Connect(function()
		if minimized then
			minimized = false
			minBtn.Text = "–"
			body.Visible = true
			tween(root, 0.22, { Size = prevSize }, Enum.EasingStyle.Back)
		else
			minimized = true
			prevSize = root.Size
			minBtn.Text = "+"
			tween(root, 0.22, { Size = UDim2.fromOffset(640, 56) }, Enum.EasingStyle.Quart)
			task.delay(0.22, function() if minimized then body.Visible = false end end)
		end
	end))

	UI.setVisible = function(v)
		gui.Enabled = v
		State.uiVisible = v
	end

	makeDraggable(root, topbar)

	-- Viewport scale
	local function updateScale()
		local cam = Workspace.CurrentCamera
		if not cam then return end
		local vp = cam.ViewportSize
		local s = math.min((vp.X - 24) / 640, (vp.Y - 24) / 440, 1)
		UI.RootScale.Scale = math.clamp(s, 0.6, 1)
	end
	updateScale()
	local camConn
	local function bindCam()
		if camConn then pcall(function() camConn:Disconnect() end) end
		local cam = Workspace.CurrentCamera
		if not cam then return end
		camConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
		trackGlobal(camConn)
	end
	bindCam()
	trackGlobal(Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindCam))

	-- Lighting blur toggle
	if UI.Blur then tween(UI.Blur, 0.3, { Size = 10 }) end
end

-- =============================================================================
-- Chat hook: run commands from chat with the prefix
-- =============================================================================
local function installChatHook()
	-- TextChatService modern path
	local tcs = Services.TextChatService
	if tcs and tcs.ChatVersion == Enum.ChatVersion.TextChatService then
		trackGlobal(tcs.SendingMessage:Connect(function(textChatMessage)
			local text = textChatMessage.Text or ""
			if text:sub(1, #State.prefix) == State.prefix then
				textChatMessage.Text = ""   -- swallow (best-effort; some engines ignore)
				local body = text:sub(#State.prefix + 1)
				task.spawn(runLine, body)
			end
		end))
	end

	-- Legacy chat
	pcall(function()
		local playerModule = LocalPlayer:WaitForChild("PlayerScripts", 3)
			and LocalPlayer.PlayerScripts:FindFirstChild("ChatScript")
		-- Fallback: hook PlayerChatted via Players.LocalPlayer.Chatted
	end)
	trackGlobal(LocalPlayer.Chatted:Connect(function(message)
		if message:sub(1, #State.prefix) == State.prefix then
			local body = message:sub(#State.prefix + 1)
			task.spawn(runLine, body)
		end
	end))
end

-- =============================================================================
-- Keybind listener
-- =============================================================================
local function installKeybinds()
	trackGlobal(UIS.InputBegan:Connect(function(i, gp)
		if gp then return end
		-- UI toggle
		if i.KeyCode == State.toggleKey then
			if UI.Gui then UI.setVisible(not State.uiVisible) end
			return
		end
		-- User keybinds
		local name = (i.KeyCode and i.KeyCode.Name) or nil
		if name and State.keybinds[name] then
			task.spawn(runLine, State.keybinds[name])
		end
	end))
end

-- =============================================================================
-- HUD refresh on toggle change
-- =============================================================================
do
	local proxy = setmetatable({}, { __index = State.toggles })
	for k in State.toggles do proxy[k] = State.toggles[k] end
	State.toggles = setmetatable({}, {
		__index = proxy,
		__newindex = function(_, k, v)
			rawset(proxy, k, v)
			if UI.renderHud then UI.renderHud() end
		end,
	})
end

-- =============================================================================
-- Shutdown
-- =============================================================================
local function shutdown()
	-- disable toggles
	if State.toggles.fly then setFly(false) end
	if State.toggles.noclip then setNoclip(false) end
	if State.toggles.infjump then setInfJump(false) end
	if State.toggles.god then setGod(false) end
	if State.toggles.invisible then setInvisible(false) end
	if State.toggles.esp then setEsp(false) end
	if State.toggles.fullbright then setFullbright(false) end
	if State.toggles.nofog then setNoFog(false) end
	if State.toggles.antiafk then setAntiAfk(false) end
	-- antikick stays installed (can't unhook metamethod); flip flag
	if State.toggles.antikick then
		State.__akActive = false
		State.toggles.antikick = false
	end
	stopAllLoops()
	dropAll()
	if UI.Gui then pcall(function() UI.Gui:Destroy() end) end
	if UI.Blur then pcall(function() UI.Blur:Destroy() end) end
	if Workspace.CurrentCamera and Workspace.CurrentCamera.CameraType == Enum.CameraType.Scriptable then
		Workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
		local hum = getHumanoid()
		if hum then Workspace.CurrentCamera.CameraSubject = hum end
	end
	if type(Env) == "table" then Env.__PA_ADMIN_SHUTDOWN = nil end
	okMsg("admin unloaded")
end
Env.__PA_ADMIN_SHUTDOWN = shutdown

-- =============================================================================
-- Boot
-- =============================================================================
configLoad()
buildUI()
installChatHook()
installKeybinds()
applyWalk(); applyJump(); applyHip()

okMsg("Purple Admin ready. prefix '" .. State.prefix .. "' | " .. tostring(State.toggleKey) .. " to toggle UI")
info("type 'help' or click HELP")
if UI.renderHud then UI.renderHud() end
