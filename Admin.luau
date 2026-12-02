-- luau Â· Admin.luau Â· Roblox executor Â· no external compile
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
-- =============================================================================
-- Extra toggles / utilities (v3 additions)
-- =============================================================================
State.toggles.tpclick    = false
State.toggles.specclick  = false
State.toggles.autoheal   = false
State.toggles.sprint     = false
State.toggles.noslip     = false
State.toggles.walkwater  = false
State.toggles.loopfling  = false
State.toggles.autoclick  = false
State.toggles.chatlog    = false
State.toggles.hidename   = false
State.numbers.sprintSpeed = State.numbers.sprintSpeed or 32
State.numbers.clickDelay  = State.numbers.clickDelay  or 100

-- Kill / heal / autoheal --------------------------------------------------
local function killSelf()
	local hum = getHumanoid()
	if not hum then err("no humanoid"); return end
	hum.Health = 0
	okMsg("killed self")
end

local function healSelf(amount)
	local hum = getHumanoid()
	if not hum then err("no humanoid"); return end
	if amount then
		hum.Health = math.clamp(tonumber(amount) or hum.MaxHealth, 0, hum.MaxHealth)
	else
		hum.Health = hum.MaxHealth
	end
	okMsg(("health set to %d"):format(math.floor(hum.Health)))
end

local function setAutoHeal(on)
	State.toggles.autoheal = on
	if on then
		startLoop("autoheal", function()
			local hum = getHumanoid()
			if hum and hum.Health < hum.MaxHealth then hum.Health = hum.MaxHealth end
		end, 4)
	else
		stopLoop("autoheal")
	end
end

-- tpclick: click anywhere in the world to teleport there -----------------
local function setTpClick(on)
	State.toggles.tpclick = on
	dropScope("tpclick")
	if on then
		local mouse = LocalPlayer:GetMouse()
		trackScope("tpclick", UIS.InputBegan:Connect(function(input, gp)
			if gp then return end
			if input.UserInputType ~= Enum.UserInputType.MouseButton1
			   and input.UserInputType ~= Enum.UserInputType.Touch then return end
			local hrp = getHRP()
			if not hrp or not mouse.Hit then return end
			local target = mouse.Hit.Position + Vector3.new(0, 3, 0)
			hrp.CFrame = CFrame.new(target)
		end))
		okMsg("tpclick on \u{00B7} click anywhere to teleport")
	else
		info("tpclick off")
	end
end

-- specclick: click a player to spectate them -----------------------------
local function setSpecClick(on)
	State.toggles.specclick = on
	dropScope("specclick")
	if on then
		local mouse = LocalPlayer:GetMouse()
		trackScope("specclick", UIS.InputBegan:Connect(function(input, gp)
			if gp then return end
			if input.UserInputType ~= Enum.UserInputType.MouseButton1
			   and input.UserInputType ~= Enum.UserInputType.Touch then return end
			local inst = mouse.Target
			if not inst then return end
			local model = inst:FindFirstAncestorOfClass("Model")
			if not model then return end
			local plr = Players:GetPlayerFromCharacter(model)
			if not plr or plr == LocalPlayer then return end
			local hum = model:FindFirstChildOfClass("Humanoid")
			if hum and Workspace.CurrentCamera then
				Workspace.CurrentCamera.CameraSubject = hum
				okMsg("spectating " .. plr.Name)
			end
		end))
		okMsg("specclick on \u{00B7} click a player to spectate")
	else
		info("specclick off")
	end
end

-- sprint: hold LShift to boost to sprintSpeed ----------------------------
local function setSprint(on)
	State.toggles.sprint = on
	dropScope("sprint")
	if on then
		local sprinting = false
		local function applySprint(active)
			local hum = getHumanoid()
			if not hum then return end
			if active then
				hum.WalkSpeed = State.numbers.sprintSpeed
			else
				hum.WalkSpeed = State.numbers.walkspeed
			end
		end
		trackScope("sprint", UIS.InputBegan:Connect(function(input, gp)
			if gp then return end
			if input.KeyCode == Enum.KeyCode.LeftShift then
				sprinting = true
				applySprint(true)
			end
		end))
		trackScope("sprint", UIS.InputEnded:Connect(function(input)
			if input.KeyCode == Enum.KeyCode.LeftShift then
				sprinting = false
				applySprint(false)
			end
		end))
		okMsg(("sprint on \u{00B7} hold LShift for %d"):format(State.numbers.sprintSpeed))
	else
		local hum = getHumanoid()
		if hum then hum.WalkSpeed = State.numbers.walkspeed end
		info("sprint off")
	end
end

-- noslip: anchor HRP when the character is idle --------------------------
local function setNoSlip(on)
	State.toggles.noslip = on
	if on then
		startLoop("noslip", function()
			local hrp = getHRP()
			local hum = getHumanoid()
			if not hrp or not hum then return end
			if hum.MoveDirection.Magnitude < 0.01
				and hum.FloorMaterial ~= Enum.Material.Air then
				hrp.AssemblyLinearVelocity = Vector3.zero
				hrp.Anchored = true
			else
				hrp.Anchored = false
			end
		end, 30)
	else
		stopLoop("noslip")
		local hrp = getHRP()
		if hrp then hrp.Anchored = false end
	end
end

-- walkwater: floating platform under the character when over water -------
local WaterPlatform
local function setWalkWater(on)
	State.toggles.walkwater = on
	if on then
		if not WaterPlatform or not WaterPlatform.Parent then
			WaterPlatform = make("Part", {
				Anchored      = true,
				CanCollide    = true,
				Transparency  = 1,
				Size          = Vector3.new(6, 1, 6),
				Material      = Enum.Material.SmoothPlastic,
				Parent        = Workspace,
			})
			WaterPlatform.Name = "\0"
		end
		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Include
		rayParams.FilterDescendantsInstances = { Workspace.Terrain }
		startLoop("walkwater", function()
			local hrp = getHRP()
			if not hrp or not WaterPlatform then return end
			local hit = Workspace:Raycast(hrp.Position, Vector3.new(0, -12, 0), rayParams)
			if hit and hit.Material == Enum.Material.Water then
				WaterPlatform.CFrame = CFrame.new(hrp.Position.X, hit.Position.Y - 0.5, hrp.Position.Z)
			else
				WaterPlatform.CFrame = CFrame.new(0, -5000, 0)
			end
		end, 30)
	else
		stopLoop("walkwater")
		if WaterPlatform then pcall(function() WaterPlatform:Destroy() end); WaterPlatform = nil end
	end
end

-- loopfling: spam fling every non-local player ---------------------------
local function setLoopFling(on)
	State.toggles.loopfling = on
	if on then
		startLoop("loopfling", function()
			for _, plr in Players:GetPlayers() do
				if plr ~= LocalPlayer then
					pcall(flingOnce, plr)
				end
			end
		end, 2)
	else
		stopLoop("loopfling")
	end
end

-- autoclick: auto left-click at delay_ms --------------------------------
local function setAutoClick(on, delayMs)
	State.toggles.autoclick = on
	dropScope("autoclick")
	if on then
		if delayMs then State.numbers.clickDelay = math.clamp(tonumber(delayMs) or 100, 1, 10000) end
		local delaySec = State.numbers.clickDelay / 1000
		local running = {}
		trackScope("autoclick", (function()
			local sentinel = { Disconnect = function() running.stop = true end }
			task.spawn(function()
				while not running.stop and State.toggles.autoclick do
					if type(mouse1click) == "function" then
						pcall(mouse1click)
					elseif VirtualInputManager then
						local mouse = LocalPlayer:GetMouse()
						pcall(function()
							VirtualInputManager:SendMouseButtonEvent(mouse.X, mouse.Y, 0, true, game, 0)
							VirtualInputManager:SendMouseButtonEvent(mouse.X, mouse.Y, 0, false, game, 0)
						end)
					end
					task.wait(delaySec)
				end
			end)
			return sentinel
		end)())
		okMsg(("autoclick on \u{00B7} every %dms"):format(State.numbers.clickDelay))
	else
		info("autoclick off")
	end
end

-- chatlog: mirror every chat message into the output console -------------
local function setChatLog(on)
	State.toggles.chatlog = on
	dropScope("chatlog")
	if on then
		local function hookPlayer(plr)
			trackScope("chatlog", plr.Chatted:Connect(function(msg)
				pushOutput("info", ("[chat] %s: %s"):format(plr.Name, msg))
			end))
		end
		for _, plr in Players:GetPlayers() do hookPlayer(plr) end
		trackScope("chatlog", Players.PlayerAdded:Connect(hookPlayer))
		local tcs = Services.TextChatService
		if tcs and tcs.ChatVersion == Enum.ChatVersion.TextChatService then
			trackScope("chatlog", tcs.MessageReceived:Connect(function(m)
				local who = (m.TextSource and Players:GetPlayerByUserId(m.TextSource.UserId))
				if who then
					pushOutput("info", ("[chat] %s: %s"):format(who.Name, m.Text or ""))
				end
			end))
		end
		okMsg("chatlog on")
	else
		info("chatlog off")
	end
end

-- hidename: hide local nametag + healthbar -------------------------------
local function setHideName(on)
	State.toggles.hidename = on
	local hum = getHumanoid()
	if not hum then return end
	if on then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Subject
		hum.NameDisplayDistance = 0
		hum.HealthDisplayDistance = 0
		okMsg("nametag hidden")
	else
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
		hum.NameDisplayDistance = 100
		hum.HealthDisplayDistance = 100
		info("nametag shown")
	end
end

-- Command registrations --------------------------------------------------
registerCommand({
	names = { "tpclick", "clicktp" }, desc = "toggle click-to-teleport",
	usage = "tpclick [on|off]",
	run = function(args) setTpClick(parseBool(args[1], State.toggles.tpclick)) end,
})
registerCommand({
	names = { "specclick", "spectateclick" }, desc = "click a player to spectate them",
	usage = "specclick [on|off]",
	run = function(args) setSpecClick(parseBool(args[1], State.toggles.specclick)) end,
})
registerCommand({
	names = { "killme", "die" }, desc = "kill yourself",
	run = function() killSelf() end,
})
registerCommand({
	names = { "heal" }, desc = "restore your health",
	usage = "heal [hp]",
	run = function(args) healSelf(args[1]) end,
})
registerCommand({
	names = { "autoheal" }, desc = "keep your health full",
	usage = "autoheal [on|off]",
	run = function(args) setAutoHeal(parseBool(args[1], State.toggles.autoheal)) end,
})
registerCommand({
	names = { "sprint" }, desc = "hold LShift to sprint at [speed]",
	usage = "sprint [speed]",
	run = function(args)
		if args[1] then
			local n = tonumber(args[1])
			if n then State.numbers.sprintSpeed = math.clamp(n, 0, 500) end
		end
		setSprint(true)
	end,
})
registerCommand({
	names = { "nosprint", "unsprint" }, desc = "stop sprint mode",
	run = function() setSprint(false) end,
})
registerCommand({
	names = { "noslip" }, desc = "no slope slip (anchor when idle)",
	usage = "noslip [on|off]",
	run = function(args) setNoSlip(parseBool(args[1], State.toggles.noslip)) end,
})
registerCommand({
	names = { "walkwater", "waterwalk" }, desc = "walk on top of water",
	usage = "walkwater [on|off]",
	run = function(args) setWalkWater(parseBool(args[1], State.toggles.walkwater)) end,
})
registerCommand({
	names = { "loopfling" }, desc = "continuously fling everyone else",
	usage = "loopfling [on|off]",
	run = function(args) setLoopFling(parseBool(args[1], State.toggles.loopfling)) end,
})
registerCommand({
	names = { "autoclick" }, desc = "auto left-click every [ms]",
	usage = "autoclick [delay_ms]",
	run = function(args) setAutoClick(true, args[1]) end,
})
registerCommand({
	names = { "stopclick", "noautoclick" }, desc = "stop autoclick",
	run = function() setAutoClick(false) end,
})
registerCommand({
	names = { "chatlog" }, desc = "log all chat messages to the console",
	usage = "chatlog [on|off]",
	run = function(args) setChatLog(parseBool(args[1], State.toggles.chatlog)) end,
})
registerCommand({
	names = { "hidename" }, desc = "hide your nametag + healthbar",
	usage = "hidename [on|off]",
	run = function(args) setHideName(parseBool(args[1], State.toggles.hidename)) end,
})
-- =============================================================================
-- v3.5 additions: dash, airjump, antivoid, nofall, tppart, chams, tracers,
-- aimline, clickdelete, playerlist, saveinstance, exec
-- =============================================================================
State.toggles.antivoid    = false
State.toggles.nofall      = false
State.toggles.chams       = false
State.toggles.tracers     = false
State.toggles.aimline     = false
State.toggles.clickdelete = false
State.toggles.airjump     = false
State.numbers.dashForce   = State.numbers.dashForce   or 120
State.numbers.airJumpMax  = State.numbers.airJumpMax  or 0
State.__airJumpsUsed      = 0
State.__lastSafeCFrame    = nil

-- Executor-level Drawing API test ----------------------------------------
local function hasDrawing()
	local ok = pcall(function() return Drawing and Drawing.new end)
	return ok and Drawing and Drawing.new ~= nil
end

-- dash: one-shot forward burst (bind to a key) ---------------------------
local function doDash()
	local hrp = getHRP()
	if not hrp then err("no HRP"); return end
	local cam = Workspace.CurrentCamera
	local dir = cam and cam.CFrame.LookVector or hrp.CFrame.LookVector
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if flat.Magnitude < 0.001 then flat = hrp.CFrame.LookVector end
	hrp.AssemblyLinearVelocity = flat.Unit * State.numbers.dashForce
end

-- airjump: allow extra jumps while airborne ------------------------------
local function setAirJump(on, count)
	if count ~= nil then
		State.numbers.airJumpMax = math.max(0, tonumber(count) or 0)
	end
	State.toggles.airjump = on
	dropScope("airjump")
	if on then
		trackScope("airjump", UIS.JumpRequest:Connect(function()
			local hum = getHumanoid()
			if not hum then return end
			local st = hum:GetState()
			if st == Enum.HumanoidStateType.Freefall or st == Enum.HumanoidStateType.Jumping then
				local maxN = State.numbers.airJumpMax
				if maxN == 0 or State.__airJumpsUsed < maxN then
					State.__airJumpsUsed = State.__airJumpsUsed + 1
					hum:ChangeState(Enum.HumanoidStateType.Jumping)
				end
			else
				State.__airJumpsUsed = 0
			end
		end))
		okMsg(("airjump on \u{00B7} %s"):format(
			State.numbers.airJumpMax == 0 and "infinite" or
			("max " .. tostring(State.numbers.airJumpMax))))
	else
		info("airjump off")
	end
end

-- antivoid: tp back to last safe spot if falling off map ----------------
local function setAntiVoid(on)
	State.toggles.antivoid = on
	if on then
		startLoop("antivoid", function()
			local hrp = getHRP()
			local hum = getHumanoid()
			if not hrp or not hum then return end
			if hum.FloorMaterial ~= Enum.Material.Air then
				State.__lastSafeCFrame = hrp.CFrame + Vector3.new(0, 3, 0)
			end
			if hrp.Position.Y < -500 then
				if State.__lastSafeCFrame then
					hrp.CFrame = State.__lastSafeCFrame
					hrp.AssemblyLinearVelocity = Vector3.zero
				else
					hum.Health = 0
				end
			end
		end, 15)
		okMsg("antivoid on")
	else
		stopLoop("antivoid")
		info("antivoid off")
	end
end

-- nofall: heal during freefall so landing never hurts -------------------
local function setNoFall(on)
	State.toggles.nofall = on
	if on then
		startLoop("nofall", function()
			local hum = getHumanoid()
			if not hum then return end
			if hum:GetState() == Enum.HumanoidStateType.Freefall then
				if hum.Health < hum.MaxHealth then
					hum.Health = hum.MaxHealth
				end
			end
		end, 30)
		okMsg("nofall on")
	else
		stopLoop("nofall")
		info("nofall off")
	end
end

-- tppart: tp to a part by its name --------------------------------------
local function tpPart(name)
	if not name or name == "" then err("usage: tppart <name>"); return end
	local hrp = getHRP()
	if not hrp then err("no HRP"); return end
	local lower = name:lower()
	local found
	for _, d in Workspace:GetDescendants() do
		if d:IsA("BasePart") and d.Name:lower() == lower then
			found = d
			break
		end
	end
	if not found then err("part not found: " .. name); return end
	hrp.CFrame = CFrame.new(found.Position + Vector3.new(0, 4, 0))
	okMsg(("tp -> part %s"):format(found.Name))
end

-- chams: Highlight-based ESP with LOS visibility coloring ---------------
-- Modes: "vis" = red when occluded, green when line-of-sight clear.
--        "solid" = purple (theme accent).
State.__chamsMode = State.__chamsMode or "vis"
local CHAMS_VIS_COLOR  = Color3.fromRGB(80, 240, 120)   -- green: line-of-sight clear
local CHAMS_OCC_COLOR  = Color3.fromRGB(255, 70, 70)    -- red:   behind cover
local chamsMap = {}

local function chamsColorsForMode()
	if State.__chamsMode == "solid" then
		return Theme.accent, Theme.accentBright
	end
	-- "vis" start neutral-red (updated by the loop per-frame)
	return CHAMS_OCC_COLOR, CHAMS_OCC_COLOR
end

local function clearChamsAll()
	for plr, data in pairs(chamsMap) do
		if data.highlight then pcall(function() data.highlight:Destroy() end) end
		if data.charConn then pcall(function() data.charConn:Disconnect() end) end
	end
	chamsMap = {}
end

local function buildHighlight(char)
	local fill, outline = chamsColorsForMode()
	local h = Instance.new("Highlight")
	h.Name                = "\0"
	h.FillColor           = fill
	h.FillTransparency    = 0.55
	h.OutlineColor        = outline
	h.OutlineTransparency = 0
	h.DepthMode           = Enum.HighlightDepthMode.AlwaysOnTop
	h.Adornee             = char
	h.Parent              = char
	return h
end

local function attachChams(plr)
	if plr == LocalPlayer then return end
	if chamsMap[plr] and chamsMap[plr].highlight and chamsMap[plr].highlight.Parent then return end
	local char = plr.Character
	if not char then return end
	local h = buildHighlight(char)
	chamsMap[plr] = chamsMap[plr] or {}
	chamsMap[plr].highlight = h
	if not chamsMap[plr].charConn then
		chamsMap[plr].charConn = plr.CharacterAdded:Connect(function(newChar)
			task.wait(0.3)
			if not State.toggles.chams then return end
			if chamsMap[plr] and chamsMap[plr].highlight then
				pcall(function() chamsMap[plr].highlight:Destroy() end)
			end
			chamsMap[plr].highlight = buildHighlight(newChar)
		end)
	end
end

local function repaintAllChams()
	local fill, outline = chamsColorsForMode()
	for _, data in pairs(chamsMap) do
		if data.highlight and data.highlight.Parent then
			data.highlight.FillColor    = fill
			data.highlight.OutlineColor = outline
		end
	end
end

-- Visibility loop: raycast from the camera to each tracked player and
-- color the highlight green when the ray hits nothing (or just that char),
-- red when something blocks the view.
local function startChamsVisLoop()
	stopLoop("chams_vis")
	if State.__chamsMode ~= "vis" then return end
	startLoop("chams_vis", function()
		local cam = Workspace.CurrentCamera
		if not cam then return end
		local origin = cam.CFrame.Position
		local myChar = LocalPlayer.Character
		for plr, data in pairs(chamsMap) do
			local char = plr.Character
			local hl   = data.highlight
			if char and hl and hl.Parent then
				local hrp = char:FindFirstChild("HumanoidRootPart")
					or char:FindFirstChild("UpperTorso")
					or char:FindFirstChild("Torso")
					or char.PrimaryPart
				if hrp then
					local params = RaycastParams.new()
					params.FilterType                 = Enum.RaycastFilterType.Exclude
					params.FilterDescendantsInstances = { myChar or {}, char }
					params.IgnoreWater                = true
					local dir = hrp.Position - origin
					local hit = Workspace:Raycast(origin, dir, params)
					local visible = (hit == nil)
					local color = visible and CHAMS_VIS_COLOR or CHAMS_OCC_COLOR
					hl.FillColor    = color
					hl.OutlineColor = color
				end
			end
		end
	end, 15)
end

local function setChams(on)
	State.toggles.chams = on
	dropScope("chams")
	stopLoop("chams_vis")
	if on then
		for _, plr in Players:GetPlayers() do attachChams(plr) end
		trackScope("chams", Players.PlayerAdded:Connect(function(plr)
			if plr.Character then
				attachChams(plr)
			else
				task.spawn(function()
					plr.CharacterAdded:Wait()
					task.wait(0.3)
					attachChams(plr)
				end)
			end
		end))
		trackScope("chams", Players.PlayerRemoving:Connect(function(plr)
			if chamsMap[plr] then
				if chamsMap[plr].highlight then
					pcall(function() chamsMap[plr].highlight:Destroy() end)
				end
				if chamsMap[plr].charConn then
					pcall(function() chamsMap[plr].charConn:Disconnect() end)
				end
				chamsMap[plr] = nil
			end
		end))
		startChamsVisLoop()
		okMsg(("chams on (%s)"):format(State.__chamsMode))
	else
		clearChamsAll()
		info("chams off")
	end
end

local function setChamsMode(mode)
	mode = (mode or ""):lower()
	if mode ~= "vis" and mode ~= "solid" then
		err("usage: chamsmode <vis|solid>")
		return
	end
	State.__chamsMode = mode
	repaintAllChams()
	if State.toggles.chams then startChamsVisLoop() end
	okMsg("chams mode: " .. mode)
end

-- tracers: Drawing lines from bottom-center to each player --------------
local tracerMap = {}
local function clearTracersAll()
	for _, line in pairs(tracerMap) do pcall(function() line:Remove() end) end
	tracerMap = {}
end
local function makeTracer(plr)
	if plr == LocalPlayer then return end
	if tracerMap[plr] then return end
	local l = Drawing.new("Line")
	l.Thickness   = 1
	l.Color       = Theme.accent
	l.Transparency = 1
	l.Visible     = false
	tracerMap[plr] = l
end
local function setTracers(on)
	State.toggles.tracers = on
	dropScope("tracers")
	if on then
		if not hasDrawing() then
			err("Drawing API not available in this executor")
			State.toggles.tracers = false
			return
		end
		for _, plr in Players:GetPlayers() do makeTracer(plr) end
		trackScope("tracers", Players.PlayerAdded:Connect(function(plr)
			task.wait(0.2)
			makeTracer(plr)
		end))
		trackScope("tracers", Players.PlayerRemoving:Connect(function(plr)
			if tracerMap[plr] then
				pcall(function() tracerMap[plr]:Remove() end)
				tracerMap[plr] = nil
			end
		end))
		startLoop("tracers", function()
			local cam = Workspace.CurrentCamera
			if not cam then return end
			local vp = cam.ViewportSize
			local anchor = Vector2.new(vp.X / 2, vp.Y)
			for plr, line in pairs(tracerMap) do
				if plr.Character and plr.Character.PrimaryPart then
					local vpoint, onscreen = cam:WorldToViewportPoint(plr.Character.PrimaryPart.Position)
					if onscreen then
						line.From    = anchor
						line.To      = Vector2.new(vpoint.X, vpoint.Y)
						line.Visible = true
					else
						line.Visible = false
					end
				else
					line.Visible = false
				end
			end
		end, 60)
		okMsg("tracers on")
	else
		stopLoop("tracers")
		clearTracersAll()
		info("tracers off")
	end
end

-- aimline: single line from viewport center to nearest player ----------
local aimLineDraw
local function setAimLine(on)
	State.toggles.aimline = on
	dropScope("aimline")
	if on then
		if not hasDrawing() then
			err("Drawing API not available in this executor")
			State.toggles.aimline = false
			return
		end
		if not aimLineDraw then
			aimLineDraw = Drawing.new("Line")
			aimLineDraw.Thickness    = 1.5
			aimLineDraw.Color        = Theme.danger
			aimLineDraw.Transparency = 1
			aimLineDraw.Visible      = false
		end
		startLoop("aimline", function()
			local cam = Workspace.CurrentCamera
			local myHRP = getHRP()
			if not cam or not myHRP then
				if aimLineDraw then aimLineDraw.Visible = false end
				return
			end
			local vp = cam.ViewportSize
			local center = Vector2.new(vp.X / 2, vp.Y / 2)
			local nearest, bestDist
			for _, plr in Players:GetPlayers() do
				if plr ~= LocalPlayer and plr.Character and plr.Character.PrimaryPart then
					local d = (plr.Character.PrimaryPart.Position - myHRP.Position).Magnitude
					if not bestDist or d < bestDist then
						bestDist = d
						nearest = plr
					end
				end
			end
			if nearest then
				local vpoint, onscreen = cam:WorldToViewportPoint(
					nearest.Character.PrimaryPart.Position)
				if onscreen then
					aimLineDraw.From    = center
					aimLineDraw.To      = Vector2.new(vpoint.X, vpoint.Y)
					aimLineDraw.Visible = true
				else
					aimLineDraw.Visible = false
				end
			else
				aimLineDraw.Visible = false
			end
		end, 60)
		okMsg("aimline on")
	else
		stopLoop("aimline")
		if aimLineDraw then
			pcall(function() aimLineDraw:Remove() end)
			aimLineDraw = nil
		end
		info("aimline off")
	end
end

-- clickdelete: click a part to destroy it (client-side) ----------------
local function setClickDelete(on)
	State.toggles.clickdelete = on
	dropScope("clickdelete")
	if on then
		local mouse = LocalPlayer:GetMouse()
		trackScope("clickdelete", UIS.InputBegan:Connect(function(input, gp)
			if gp then return end
			if input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
			local target = mouse.Target
			if not target then return end
			if target:IsDescendantOf(LocalPlayer.Character or {}) then return end
			local name = target.Name
			pcall(function() target:Destroy() end)
			okMsg("deleted: " .. name)
		end))
		okMsg("clickdelete on \u{00B7} click any part to remove it")
	else
		info("clickdelete off")
	end
end

-- playerlist: dump every player's name / dist / hp / team to console ---
local function showPlayerList()
	local plrs = Players:GetPlayers()
	local myHRP = getHRP()
	pushOutput("info", ("players (%d):"):format(#plrs))
	table.sort(plrs, function(a, b) return a.Name < b.Name end)
	for _, plr in plrs do
		local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
		local hp  = hum and ("%d/%d"):format(math.floor(hum.Health), math.floor(hum.MaxHealth)) or "?"
		local dist = "?"
		if myHRP and plr.Character and plr.Character.PrimaryPart then
			dist = ("%d"):format(
				(plr.Character.PrimaryPart.Position - myHRP.Position).Magnitude)
		end
		local team = (plr.Team and plr.Team.Name) or "none"
		local self_marker = (plr == LocalPlayer) and " (you)" or ""
		pushOutput("info", ("  %s @%s%s \u{00B7} %s hp \u{00B7} %s studs \u{00B7} %s"):format(
			plr.DisplayName, plr.Name, self_marker, hp, dist, team))
	end
end

-- saveinstance: executor-provided -------------------------------------
local function doSaveInstance()
	if type(saveinstance) == "function" then
		local ok, e = pcall(saveinstance)
		if ok then okMsg("saveinstance started") else err("saveinstance: " .. tostring(e)) end
	elseif type(saveplace) == "function" then
		local ok, e = pcall(saveplace)
		if ok then okMsg("saveplace started") else err("saveplace: " .. tostring(e)) end
	else
		err("executor has no saveinstance / saveplace function")
	end
end

-- exec: run arbitrary Luau from the input bar -------------------------
local function doExec(code)
	if not code or code == "" then err("usage: exec <lua code>"); return end
	local fn, loadErr = loadstring(code)
	if not fn then err("parse: " .. tostring(loadErr)); return end
	local ok, runErr = pcall(fn)
	if ok then okMsg("exec ok") else err("runtime: " .. tostring(runErr)) end
end

-- Command registrations -----------------------------------------------
registerCommand({
	names = { "dash" }, desc = "burst forward (bind to a key)",
	usage = "dash  \u{00B7}  bind Q dash",
	run = function() doDash() end,
})
registerCommand({
	names = { "airjump", "doublejump" }, desc = "jump mid-air up to N times (0 = infinite)",
	usage = "airjump [N|off]",
	run = function(args)
		if args[1] == "off" or args[1] == "false" then setAirJump(false); return end
		setAirJump(true, args[1])
	end,
})
registerCommand({
	names = { "antivoid" }, desc = "tp back when you fall off the map",
	usage = "antivoid [on|off]",
	run = function(args) setAntiVoid(parseBool(args[1], State.toggles.antivoid)) end,
})
registerCommand({
	names = { "nofall" }, desc = "immune to fall damage",
	usage = "nofall [on|off]",
	run = function(args) setNoFall(parseBool(args[1], State.toggles.nofall)) end,
})
registerCommand({
	names = { "tppart", "part" }, desc = "tp to a part by name",
	usage = "tppart <name>",
	run = function(args) tpPart(args[1]) end,
})
registerCommand({
	names = { "chams" }, desc = "filled-color ESP; red=behind wall, green=visible",
	usage = "chams [on|off]",
	run = function(args) setChams(parseBool(args[1], State.toggles.chams)) end,
})
registerCommand({
	names = { "chamsmode" }, desc = "chams color scheme: vis (red/green) or solid (purple)",
	usage = "chamsmode <vis|solid>",
	run = function(args) setChamsMode(args[1]) end,
})
registerCommand({
	names = { "tracers" }, desc = "line from screen to each player",
	usage = "tracers [on|off]",
	run = function(args) setTracers(parseBool(args[1], State.toggles.tracers)) end,
})
registerCommand({
	names = { "aimline" }, desc = "line to nearest player",
	usage = "aimline [on|off]",
	run = function(args) setAimLine(parseBool(args[1], State.toggles.aimline)) end,
})
registerCommand({
	names = { "clickdelete", "clickdel" }, desc = "click a part to delete it (client-side)",
	usage = "clickdelete [on|off]",
	run = function(args) setClickDelete(parseBool(args[1], State.toggles.clickdelete)) end,
})
registerCommand({
	names = { "playerlist", "lsplr", "players" }, desc = "dump every player's info",
	run = function() showPlayerList() end,
})
registerCommand({
	names = { "saveinstance", "savemap" }, desc = "save the place as .rbxl (executor-dependent)",
	run = function() doSaveInstance() end,
})
registerCommand({
	names = { "exec", "lua" }, desc = "execute arbitrary Luau",
	usage = "exec <code>",
	run = function(args) doExec(table.concat(args, " ")) end,
})
-- =============================================================================
-- v4.5 additions: remote event logger / replay ("remote spy")
-- =============================================================================
State.toggles.remotespy  = false
State.remoteLog          = {}
State.remoteLogMax       = 250
State.__rsNextId         = 1
State.__rsHookInstalled  = false
State.__rsHookPrev       = nil
State.__rsFilter         = ""
State.__rsIgnoreOwnCalls = true

-- Safe one-line preview of any argument value ---------------------------
local function argPreview(v, depth)
	depth = depth or 0
	if depth > 2 then return "..." end
	local t = typeof(v)
	if t == "string" then
		local s = v
		if #s > 48 then s = s:sub(1, 46) .. ".." end
		return ('"%s"'):format(s)
	elseif t == "number" or t == "boolean" or t == "nil" then
		return tostring(v)
	elseif t == "Instance" then
		return ("%s(%s)"):format(v.ClassName, v.Name)
	elseif t == "Vector3" then
		return ("V3(%.1f, %.1f, %.1f)"):format(v.X, v.Y, v.Z)
	elseif t == "Vector2" then
		return ("V2(%.1f, %.1f)"):format(v.X, v.Y)
	elseif t == "CFrame" then
		local p = v.Position
		return ("CF(%.1f, %.1f, %.1f)"):format(p.X, p.Y, p.Z)
	elseif t == "Color3" then
		return ("rgb(%d,%d,%d)"):format(
			math.floor(v.R * 255), math.floor(v.G * 255), math.floor(v.B * 255))
	elseif t == "EnumItem" then
		return tostring(v)
	elseif t == "table" then
		local parts, n = {}, 0
		for k, vv in pairs(v) do
			n = n + 1
			if n > 4 then table.insert(parts, "..."); break end
			table.insert(parts, tostring(k) .. "=" .. argPreview(vv, depth + 1))
		end
		return "{" .. table.concat(parts, ", ") .. "}"
	end
	return "<" .. t .. ">"
end

local function fullPath(inst)
	if not inst or typeof(inst) ~= "Instance" then return tostring(inst) end
	local parts, p = {}, inst
	while p and p ~= game do
		table.insert(parts, 1, p.Name)
		p = p.Parent
	end
	return "game." .. table.concat(parts, ".")
end

local function formatCall(remote, method, args)
	local argStrs = {}
	for i = 1, select("#", table.unpack(args)) do
		table.insert(argStrs, argPreview(args[i]))
	end
	return ("%s:%s(%s)"):format(fullPath(remote), method, table.concat(argStrs, ", "))
end

-- Core: install the __namecall hook once --------------------------------
local function installRemoteHook()
	if State.__rsHookInstalled then return true end
	if type(hookmetamethod) ~= "function"
		or type(getrawmetatable) ~= "function"
		or type(getnamecallmethod) ~= "function" then
		return false, "executor lacks hookmetamethod / getrawmetatable / getnamecallmethod"
	end
	local nc = newcclosure or function(f) return f end
	State.__rsHookPrev = hookmetamethod(game, "__namecall", nc(function(self, ...)
		local method = getnamecallmethod()
		if State.toggles.remotespy
			and (method == "FireServer" or method == "InvokeServer")
			and typeof(self) == "Instance" then
			local fromExploit = (type(checkcaller) == "function") and checkcaller() or false
			if not (fromExploit and State.__rsIgnoreOwnCalls) then
				local filt = State.__rsFilter
				local nameOK = (filt == "" or self.Name:lower():find(filt:lower(), 1, true))
				if nameOK then
					local args = { ... }
					args.n = select("#", ...)
					local entry = {
						id     = State.__rsNextId,
						remote = self,
						method = method,
						args   = args,
						time   = tick(),
					}
					State.__rsNextId = State.__rsNextId + 1
					entry.text = formatCall(self, method, args)
					table.insert(State.remoteLog, entry)
					while #State.remoteLog > State.remoteLogMax do
						table.remove(State.remoteLog, 1)
					end
					if UI.markRemoteLogDirty then UI.markRemoteLogDirty() end
				end
			end
		end
		return State.__rsHookPrev(self, ...)
	end))
	State.__rsHookInstalled = true
	return true
end

local function setRemoteSpy(on)
	if on and not State.__rsHookInstalled then
		local ok, why = installRemoteHook()
		if not ok then
			err("remotespy: " .. tostring(why))
			State.toggles.remotespy = false
			return
		end
	end
	State.toggles.remotespy = on
	if on then
		okMsg("remotespy on \u{00B7} open the REMOTES tab to see calls")
	else
		info("remotespy off (hook remains; just not logging)")
	end
end

local function replayLog(idArg, times)
	local id = tonumber(idArg)
	if not id then err("usage: replay <id> [times]"); return end
	local n = math.max(1, math.min(50, tonumber(times) or 1))
	local entry
	for _, e in State.remoteLog do
		if e.id == id then entry = e; break end
	end
	if not entry then err("no log entry with id " .. id); return end
	if not entry.remote or not entry.remote.Parent then
		err("the remote no longer exists")
		return
	end
	local args = entry.args
	local argN = args.n or #args
	local succ, failcount = 0, 0
	for i = 1, n do
		local ok, resp = pcall(function()
			if entry.method == "FireServer" then
				entry.remote:FireServer(table.unpack(args, 1, argN))
				return nil
			else
				return entry.remote:InvokeServer(table.unpack(args, 1, argN))
			end
		end)
		if ok then
			succ = succ + 1
			if resp ~= nil and n == 1 then
				pushOutput("info", "  -> " .. argPreview(resp))
			end
		else
			failcount = failcount + 1
			if n == 1 then err("replay failed: " .. tostring(resp)) end
		end
		if n > 1 then task.wait(0.05) end
	end
	if n > 1 then
		okMsg(("replayed #%d x%d \u{00B7} %d ok, %d fail"):format(id, n, succ, failcount))
	elseif succ == 1 then
		okMsg(("replayed #%d (%s)"):format(id, entry.method))
	end
end

local function clearRemoteLog()
	State.remoteLog = {}
	if UI.renderRemoteLog then UI.renderRemoteLog() end
	okMsg("remote log cleared")
end

local function setLogFilter(text)
	State.__rsFilter = text or ""
	if State.__rsFilter == "" then
		info("log filter cleared")
	else
		okMsg("log filter: " .. State.__rsFilter)
	end
	if UI.renderRemoteLog then UI.renderRemoteLog() end
end

-- Command registrations --------------------------------------------------
registerCommand({
	names = { "remotespy", "rspy", "eventlog" },
	desc  = "log every FireServer / InvokeServer call",
	usage = "remotespy [on|off]",
	run = function(args) setRemoteSpy(parseBool(args[1], State.toggles.remotespy)) end,
})
registerCommand({
	names = { "replay", "fire" },
	desc  = "replay a logged remote call by id (optionally N times)",
	usage = "replay <id> [times]",
	run = function(args) replayLog(args[1], args[2]) end,
})
registerCommand({
	names = { "clearlog", "clearspy" },
	desc  = "clear the remote log",
	run = function() clearRemoteLog() end,
})
registerCommand({
	names = { "logfilter", "spyfilter" },
	desc  = "only log remotes whose name matches <text> (blank = all)",
	usage = "logfilter [text]",
	run = function(args) setLogFilter(table.concat(args, " ")) end,
})
-- =============================================================================
-- v6 additions: ESP+ (box, skeleton, names, HP, team colors, offscreen arrows),
-- aimbot (camera, FOV circle), crosshair
-- =============================================================================
State.toggles.esp_box       = false
State.toggles.esp_corner    = false
State.toggles.esp_skeleton  = false
State.toggles.esp_name      = false
State.toggles.esp_dist      = false
State.toggles.esp_hp        = false
State.toggles.esp_offscreen = false
State.toggles.esp_teamonly  = false  -- only draw enemies
State.toggles.aimbot        = false
State.toggles.aim_fovcircle = false
State.toggles.crosshair     = false

State.numbers.espMaxDist      = State.numbers.espMaxDist      or 2000
State.numbers.espHz           = State.numbers.espHz           or 30
State.numbers.aimFOV          = State.numbers.aimFOV          or 160
State.numbers.aimSmoothness   = State.numbers.aimSmoothness   or 0.12
State.numbers.aimTurnSpeed    = State.numbers.aimTurnSpeed    or 240
State.numbers.crosshairSize   = State.numbers.crosshairSize   or 6
State.numbers.skeletonThickness = State.numbers.skeletonThickness or 1

State.aimActivation  = State.aimActivation  or "rightclick"  -- rightclick | hold | toggle
State.aimTargetPart  = State.aimTargetPart  or "Head"
State.aimKey         = State.aimKey         or Enum.KeyCode.E

State.espColors = State.espColors or {
	enemy   = Color3.fromRGB(255, 80, 100),
	team    = Color3.fromRGB(100, 170, 255),
	target  = Color3.fromRGB(100, 250, 150),
	name    = Color3.fromRGB(255, 255, 255),
	skeleton= Color3.fromRGB(255, 255, 255),
	cross   = Color3.fromRGB(255, 255, 255),
}

local function hasDraw()
	return type(Drawing) == "table" and type(Drawing.new) == "function"
end

-- =============================================================================
-- Skeleton bone definitions (R15 + R6 fallback)
-- =============================================================================
local BONES_R15 = {
	{ "Head", "UpperTorso" },
	{ "UpperTorso", "LowerTorso" },
	{ "UpperTorso", "LeftUpperArm" },  { "LeftUpperArm", "LeftLowerArm" },  { "LeftLowerArm", "LeftHand" },
	{ "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" },{ "RightLowerArm", "RightHand" },
	{ "LowerTorso", "LeftUpperLeg" },  { "LeftUpperLeg", "LeftLowerLeg" },  { "LeftLowerLeg", "LeftFoot" },
	{ "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" },{ "RightLowerLeg", "RightFoot" },
}
local BONES_R6 = {
	{ "Head", "Torso" },
	{ "Torso", "Left Arm" }, { "Torso", "Right Arm" },
	{ "Torso", "Left Leg" }, { "Torso", "Right Leg" },
}
local function bonesFor(char)
	if char:FindFirstChild("UpperTorso") then return BONES_R15 end
	return BONES_R6
end

-- =============================================================================
-- ESP bundle per player
-- =============================================================================
local espBundle = {}

-- Clean up a departing player's drawings so they don't leak across sessions.
-- (destroyBundle is defined a few lines below; trackGlobal ties this to the
--  script's dropAll on shutdown.)

local function mkDraw(kind)
	if not hasDraw() then return nil end
	local d = Drawing.new(kind)
	d.Visible = false
	d.Transparency = 1
	return d
end

local function newBundle()
	if not hasDraw() then return nil end
	local b = {
		box         = mkDraw("Square"),
		cornerLines = {},  -- 8 small segments
		skeleton    = {},  -- lazy, one Line per bone
		nameText    = mkDraw("Text"),
		distText    = mkDraw("Text"),
		hpBg        = mkDraw("Square"),
		hpFg        = mkDraw("Square"),
		offscreen   = mkDraw("Triangle"),
	}
	if b.box then b.box.Thickness = 1; b.box.Filled = false end
	if b.nameText then
		b.nameText.Size   = 13
		b.nameText.Center = true
		b.nameText.Outline= true
		b.nameText.Font   = 2
	end
	if b.distText then
		b.distText.Size   = 12
		b.distText.Center = true
		b.distText.Outline= true
		b.distText.Font   = 2
	end
	if b.hpBg then b.hpBg.Filled = true end
	if b.hpFg then b.hpFg.Filled = true end
	if b.offscreen then b.offscreen.Filled = true end
	for i = 1, 8 do
		b.cornerLines[i] = mkDraw("Line")
		if b.cornerLines[i] then b.cornerLines[i].Thickness = 1 end
	end
	return b
end

local function hideBundle(b)
	if not b then return end
	if b.box then b.box.Visible = false end
	for _, l in ipairs(b.cornerLines or {}) do if l then l.Visible = false end end
	for _, l in ipairs(b.skeleton  or {}) do if l then l.Visible = false end end
	if b.nameText  then b.nameText.Visible  = false end
	if b.distText  then b.distText.Visible  = false end
	if b.hpBg      then b.hpBg.Visible      = false end
	if b.hpFg      then b.hpFg.Visible      = false end
	if b.offscreen then b.offscreen.Visible = false end
end

local function destroyBundle(b)
	if not b then return end
	local function kill(x) if x then pcall(function() x:Remove() end) end end
	kill(b.box); kill(b.nameText); kill(b.distText)
	kill(b.hpBg); kill(b.hpFg); kill(b.offscreen)
	for _, l in ipairs(b.cornerLines or {}) do kill(l) end
	for _, l in ipairs(b.skeleton  or {}) do kill(l) end
end

local function clearAllBundles()
	for plr, b in pairs(espBundle) do destroyBundle(b) end
	espBundle = {}
end

local function ensureBundle(plr)
	if espBundle[plr] then return espBundle[plr] end
	espBundle[plr] = newBundle()
	return espBundle[plr]
end

-- Free a departing player's drawings so they don't accumulate across joins.
trackGlobal(Players.PlayerRemoving:Connect(function(plr)
	local b = espBundle[plr]
	if b then
		destroyBundle(b)
		espBundle[plr] = nil
	end
end))

-- =============================================================================
-- Per-player color: enemy / team / target
-- =============================================================================
local function colorFor(plr)
	local myTeam = LocalPlayer.Team
	if myTeam and plr.Team and plr.Team == myTeam then
		return State.espColors.team
	end
	return State.espColors.enemy
end

-- =============================================================================
-- Skeleton drawing
-- =============================================================================
local function drawSkeleton(bundle, char, cam, color)
	local bones = bonesFor(char)
	local need = #bones
	-- lazily build lines
	for i = 1, need do
		if not bundle.skeleton[i] then
			bundle.skeleton[i] = mkDraw("Line")
			if bundle.skeleton[i] then
				bundle.skeleton[i].Thickness = State.numbers.skeletonThickness
			end
		end
	end
	-- hide extras
	for i = need + 1, #bundle.skeleton do
		if bundle.skeleton[i] then bundle.skeleton[i].Visible = false end
	end
	for i, pair in ipairs(bones) do
		local p1 = char:FindFirstChild(pair[1])
		local p2 = char:FindFirstChild(pair[2])
		local line = bundle.skeleton[i]
		if line and p1 and p2 then
			local v1 = cam:WorldToViewportPoint(p1.Position)
			local v2 = cam:WorldToViewportPoint(p2.Position)
			if v1.Z > 0 and v2.Z > 0 then
				line.From      = Vector2.new(v1.X, v1.Y)
				line.To        = Vector2.new(v2.X, v2.Y)
				line.Color     = color
				line.Thickness = State.numbers.skeletonThickness
				line.Visible   = true
			else
				line.Visible = false
			end
		elseif line then
			line.Visible = false
		end
	end
end

-- =============================================================================
-- Corner-box (4 L-shaped corners instead of full rectangle)
-- =============================================================================
local function drawCornerBox(bundle, x, y, w, h, color)
	local cl = w * 0.22 -- corner leg length
	-- 8 lines: 2 per corner (horizontal + vertical leg)
	local segs = {
		{ Vector2.new(x,     y),     Vector2.new(x+cl,  y) },     -- TL horiz
		{ Vector2.new(x,     y),     Vector2.new(x,     y+cl) },  -- TL vert
		{ Vector2.new(x+w,   y),     Vector2.new(x+w-cl,y) },     -- TR horiz
		{ Vector2.new(x+w,   y),     Vector2.new(x+w,   y+cl) },  -- TR vert
		{ Vector2.new(x,     y+h),   Vector2.new(x+cl,  y+h) },   -- BL horiz
		{ Vector2.new(x,     y+h),   Vector2.new(x,     y+h-cl) },-- BL vert
		{ Vector2.new(x+w,   y+h),   Vector2.new(x+w-cl,y+h) },   -- BR horiz
		{ Vector2.new(x+w,   y+h),   Vector2.new(x+w,   y+h-cl) },-- BR vert
	}
	for i, s in ipairs(segs) do
		local ln = bundle.cornerLines[i]
		if ln then
			ln.From      = s[1]
			ln.To        = s[2]
			ln.Color     = color
			ln.Thickness = 1
			ln.Visible   = true
		end
	end
end

-- =============================================================================
-- Off-screen arrow (triangle at viewport edge pointing toward player)
-- =============================================================================
local function drawOffscreenArrow(bundle, cam, worldPos, color)
	if not bundle.offscreen then return end
	local vp = cam.ViewportSize
	local cx, cy = vp.X / 2, vp.Y / 2
	local sp = cam:WorldToViewportPoint(worldPos)
	-- sp.Z is the signed depth: positive in front of the camera, negative behind.
	local dx, dy
	if sp.Z > 0 then
		dx = sp.X - cx; dy = sp.Y - cy
	else
		-- behind camera: flip direction
		dx = cx - sp.X; dy = cy - sp.Y
	end
	local len = math.sqrt(dx*dx + dy*dy)
	if len < 0.001 then return end
	local nx, ny = dx / len, dy / len
	local r = math.min(cx, cy) - 40
	local ax, ay = cx + nx * r, cy + ny * r
	-- triangle pointing outward
	local size = 10
	local perpX, perpY = -ny, nx
	bundle.offscreen.PointA = Vector2.new(ax + nx * size,        ay + ny * size)
	bundle.offscreen.PointB = Vector2.new(ax - nx * size + perpX * size * 0.7,
	                                      ay - ny * size + perpY * size * 0.7)
	bundle.offscreen.PointC = Vector2.new(ax - nx * size - perpX * size * 0.7,
	                                      ay - ny * size - perpY * size * 0.7)
	bundle.offscreen.Color  = color
	bundle.offscreen.Visible = true
end

-- =============================================================================
-- Central ESP update loop
-- =============================================================================
local function anyEspOn()
	return State.toggles.esp_box or State.toggles.esp_corner
	    or State.toggles.esp_skeleton or State.toggles.esp_name
	    or State.toggles.esp_dist or State.toggles.esp_hp
	    or State.toggles.esp_offscreen
end

local function startEspPlusLoop()
	stopLoop("esp_plus")
	startLoop("esp_plus", function()
		if not hasDraw() then return end
		local cam = Workspace.CurrentCamera
		if not cam then return end
		local myHRP = getHRP()
		for _, plr in Players:GetPlayers() do
			if plr == LocalPlayer then continue end
			local b = ensureBundle(plr)
			if not b then continue end
			local char = plr.Character
			if not char then hideBundle(b); continue end
			local hrp = char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart
			if not hrp then hideBundle(b); continue end

			-- dead-player filter: don't draw ESP on corpses
			local hum0 = char:FindFirstChildOfClass("Humanoid")
			if hum0 and hum0.Health <= 0 then hideBundle(b); continue end

			-- team filter
			if State.toggles.esp_teamonly and plr.Team
				and LocalPlayer.Team and plr.Team == LocalPlayer.Team then
				hideBundle(b); continue
			end

			-- distance filter
			local dist = 0
			if myHRP then
				dist = (hrp.Position - myHRP.Position).Magnitude
				if dist > State.numbers.espMaxDist then
					hideBundle(b); continue
				end
			end

			local color = colorFor(plr)

			-- bounding box: screen-project head top and foot bottom
			local head = char:FindFirstChild("Head")
			local foot = char:FindFirstChild("LeftFoot") or char:FindFirstChild("RightFoot")
			           or char:FindFirstChild("Left Leg") or char:FindFirstChild("Right Leg")
			           or char:FindFirstChild("HumanoidRootPart")
			local onScreen = false
			local cx, cy, boxW, boxH, screenTopY
			if head and foot then
				local topWorld = head.Position + Vector3.new(0, 0.8, 0)
				local botWorld = foot.Position - Vector3.new(0, 1.0, 0)
				local topS = cam:WorldToViewportPoint(topWorld)
				local botS = cam:WorldToViewportPoint(botWorld)
				-- Use Z > 0 (in front of camera) instead of the OnScreen flag:
				-- the projected X/Y stays valid even when the point lies outside
				-- the viewport rectangle, so partially-visible players still get
				-- drawn instead of being wrongly flagged off-screen.
				onScreen = topS.Z > 0 and botS.Z > 0
				if onScreen then
					boxH    = math.abs(botS.Y - topS.Y)
					boxW    = boxH * 0.55
					cx      = (topS.X + botS.X) * 0.5
					cy      = (topS.Y + botS.Y) * 0.5
					screenTopY = math.min(topS.Y, botS.Y)
				end
			end

			-- box
			if State.toggles.esp_box and onScreen then
				b.box.Position  = Vector2.new(cx - boxW / 2, screenTopY)
				b.box.Size      = Vector2.new(boxW, boxH)
				b.box.Color     = color
				b.box.Thickness = 1
				b.box.Filled    = false
				b.box.Visible   = true
			else
				if b.box then b.box.Visible = false end
			end

			-- corner box
			if State.toggles.esp_corner and onScreen then
				drawCornerBox(b, cx - boxW / 2, screenTopY, boxW, boxH, color)
			else
				for _, ln in ipairs(b.cornerLines) do
					if ln then ln.Visible = false end
				end
			end

			-- name label
			if State.toggles.esp_name and onScreen then
				b.nameText.Position = Vector2.new(cx, screenTopY - 16)
				b.nameText.Color    = State.espColors.name
				b.nameText.Text     = plr.DisplayName
				b.nameText.Visible  = true
			else
				if b.nameText then b.nameText.Visible = false end
			end

			-- distance label
			if State.toggles.esp_dist and onScreen then
				b.distText.Position = Vector2.new(cx, screenTopY + boxH + 2)
				b.distText.Color    = State.espColors.name
				b.distText.Text     = ("%d studs"):format(math.floor(dist))
				b.distText.Visible  = true
			else
				if b.distText then b.distText.Visible = false end
			end

			-- health bar (vertical, left side of box)
			if State.toggles.esp_hp and onScreen then
				local hum = char:FindFirstChildOfClass("Humanoid")
				if hum then
					local pct = math.clamp(hum.Health / math.max(1, hum.MaxHealth), 0, 1)
					local bx  = cx - boxW / 2 - 6
					b.hpBg.Position = Vector2.new(bx, screenTopY)
					b.hpBg.Size     = Vector2.new(3, boxH)
					b.hpBg.Color    = Color3.fromRGB(0, 0, 0)
					b.hpBg.Visible  = true
					b.hpFg.Position = Vector2.new(bx, screenTopY + boxH * (1 - pct))
					b.hpFg.Size     = Vector2.new(3, boxH * pct)
					b.hpFg.Color    = Color3.fromRGB(255, 70, 70):Lerp(Color3.fromRGB(100, 255, 120), pct)
					b.hpFg.Visible  = true
				else
					b.hpBg.Visible = false; b.hpFg.Visible = false
				end
			else
				if b.hpBg then b.hpBg.Visible = false end
				if b.hpFg then b.hpFg.Visible = false end
			end

			-- skeleton
			if State.toggles.esp_skeleton then
				drawSkeleton(b, char, cam, State.espColors.skeleton)
			else
				for _, ln in ipairs(b.skeleton or {}) do
					if ln then ln.Visible = false end
				end
			end

			-- offscreen arrow
			if State.toggles.esp_offscreen and not onScreen then
				drawOffscreenArrow(b, cam, hrp.Position, color)
			else
				if b.offscreen then b.offscreen.Visible = false end
			end
		end
	end, State.numbers.espHz)
end

-- =============================================================================
-- Toggle helpers
-- =============================================================================
local function espPlusEnsure()
	if anyEspOn() then startEspPlusLoop() else stopLoop("esp_plus") end
	if not anyEspOn() then
		for _, b in pairs(espBundle) do hideBundle(b) end
	end
end

local function setEspBox(on)       State.toggles.esp_box = on;       espPlusEnsure() end
local function setEspCorner(on)    State.toggles.esp_corner = on;    espPlusEnsure() end
local function setEspSkel(on)      State.toggles.esp_skeleton = on;  espPlusEnsure() end
local function setEspName(on)      State.toggles.esp_name = on;      espPlusEnsure() end
local function setEspDist(on)      State.toggles.esp_dist = on;      espPlusEnsure() end
local function setEspHp(on)        State.toggles.esp_hp = on;        espPlusEnsure() end
local function setEspOffscreen(on) State.toggles.esp_offscreen = on; espPlusEnsure() end
local function setEspTeamOnly(on)  State.toggles.esp_teamonly = on end

-- =============================================================================
-- Crosshair (center-of-screen cross or dot)
-- =============================================================================
local crossLines  -- { up, down, left, right }
local function clearCrosshair()
	if crossLines then
		for _, l in pairs(crossLines) do pcall(function() l:Remove() end) end
		crossLines = nil
	end
end
local function setCrosshair(on)
	State.toggles.crosshair = on
	stopLoop("crosshair")
	clearCrosshair()
	if not on then return end
	if not hasDraw() then
		err("crosshair: Drawing API not available")
		State.toggles.crosshair = false
		return
	end
	crossLines = { up = Drawing.new("Line"), down = Drawing.new("Line"),
	               left = Drawing.new("Line"), right = Drawing.new("Line") }
	for _, l in pairs(crossLines) do
		l.Thickness   = 1
		l.Transparency = 1
		l.Color       = State.espColors.cross
		l.Visible     = true
	end
	startLoop("crosshair", function()
		local cam = Workspace.CurrentCamera
		if not cam then return end
		local vp = cam.ViewportSize
		local cx, cy = vp.X / 2, vp.Y / 2
		local s = State.numbers.crosshairSize
		crossLines.up.From    = Vector2.new(cx, cy - s - 2); crossLines.up.To    = Vector2.new(cx, cy - 2)
		crossLines.down.From  = Vector2.new(cx, cy + 2);     crossLines.down.To  = Vector2.new(cx, cy + s + 2)
		crossLines.left.From  = Vector2.new(cx - s - 2, cy); crossLines.left.To  = Vector2.new(cx - 2, cy)
		crossLines.right.From = Vector2.new(cx + 2, cy);     crossLines.right.To = Vector2.new(cx + s + 2, cy)
		for _, l in pairs(crossLines) do l.Color = State.espColors.cross end
	end, 60)
end

-- =============================================================================
-- Aimbot (camera-based, FOV-limited)
-- =============================================================================
local aimFovCircle
local function clearFovCircle()
	if aimFovCircle then pcall(function() aimFovCircle:Remove() end); aimFovCircle = nil end
end
local function setFovCircle(on)
	State.toggles.aim_fovcircle = on
	stopLoop("aim_fov")
	clearFovCircle()
	if not on then return end
	if not hasDraw() then
		err("fov circle: Drawing API not available")
		State.toggles.aim_fovcircle = false
		return
	end
	aimFovCircle = Drawing.new("Circle")
	aimFovCircle.Thickness    = 1
	aimFovCircle.NumSides     = 64
	aimFovCircle.Filled       = false
	aimFovCircle.Color        = Color3.fromRGB(190, 160, 250)
	aimFovCircle.Transparency = 0.6
	aimFovCircle.Visible      = true
	startLoop("aim_fov", function()
		local cam = Workspace.CurrentCamera
		if not cam or not aimFovCircle then return end
		local vp = cam.ViewportSize
		aimFovCircle.Position = Vector2.new(vp.X / 2, vp.Y / 2)
		aimFovCircle.Radius   = State.numbers.aimFOV
	end, 60)
end

local function aimIsActive()
	local mode = State.aimActivation
	if mode == "rightclick" then
		return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
	elseif mode == "hold" then
		return UIS:IsKeyDown(State.aimKey)
	elseif mode == "toggle" then
		return true
	end
	return false
end

local function aimGetTargetPart(char)
	return char:FindFirstChild(State.aimTargetPart or "Head")
		or char:FindFirstChild("Head")
		or char:FindFirstChild("HumanoidRootPart")
		or char.PrimaryPart
end

local function aimFindTarget()
	local cam = Workspace.CurrentCamera
	if not cam then return nil end
	local vp = cam.ViewportSize
	local cx, cy = vp.X / 2, vp.Y / 2
	local myTeam = LocalPlayer.Team
	local best, bestScore
	for _, plr in Players:GetPlayers() do
		if plr == LocalPlayer then continue end
		local char = plr.Character
		if not char then continue end
		local hum = char:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health <= 0 then continue end
		if State.toggles.esp_teamonly and myTeam and plr.Team and plr.Team == myTeam then continue end
		local part = aimGetTargetPart(char)
		if not part then continue end
		local sp = cam:WorldToViewportPoint(part.Position)
		-- sp.Z > 0 means in front of camera; the OnScreen flag is too strict
		-- because the FOV radius check below handles "within FOV but outside
		-- viewport rect" correctly on its own.
		if sp.Z <= 0 then continue end
		local dx, dy = sp.X - cx, sp.Y - cy
		local d = math.sqrt(dx * dx + dy * dy)
		if d > State.numbers.aimFOV then continue end
		-- max distance filter
		local myHRP = getHRP()
		if myHRP then
			local worldDist = (part.Position - myHRP.Position).Magnitude
			if worldDist > State.numbers.espMaxDist then continue end
		end
		if not bestScore or d < bestScore then
			bestScore = d
			best = { plr = plr, part = part }
		end
	end
	return best
end

local function setAimbot(on)
	State.toggles.aimbot = on
	dropScope("aimbot")
	if not on then
		info("aimbot off")
		return
	end
	local heartbeat = (RunService.RenderStepped or RunService.Heartbeat)
	trackScope("aimbot", heartbeat:Connect(function(dt)
		if not State.toggles.aimbot then return end
		if not aimIsActive() then return end
		local target = aimFindTarget()
		if not target then return end
		local cam = Workspace.CurrentCamera
		if not cam then return end
		local pos  = cam.CFrame.Position
		local look = CFrame.lookAt(pos, target.part.Position)
		local s    = math.max(0.001, State.numbers.aimSmoothness)
		local alpha = math.clamp(dt / s, 0, 1)
		cam.CFrame = cam.CFrame:Lerp(look, alpha)
	end))
	okMsg(("aimbot on (%s, fov=%d, smooth=%.2fs)"):format(
		State.aimActivation, State.numbers.aimFOV, State.numbers.aimSmoothness))
end

local function setAimActivation(mode)
	mode = (mode or ""):lower()
	if mode ~= "rightclick" and mode ~= "hold" and mode ~= "toggle" then
		err("usage: aimmode <rightclick|hold|toggle>")
		return
	end
	State.aimActivation = mode
	okMsg("aim activation: " .. mode)
end

local function setAimTargetPart(name)
	if not name or name == "" then err("usage: aimpart <PartName>"); return end
	State.aimTargetPart = name
	okMsg("aim target part: " .. name)
end

local function setEspColor(which, r, g, b)
	if not State.espColors[which] then
		err("unknown color: " .. tostring(which) ..
			" (valid: enemy / team / target / name / skeleton / cross)")
		return
	end
	local rn, gn, bn = tonumber(r), tonumber(g), tonumber(b)
	if not (rn and gn and bn) then
		err("usage: espcolor <which> <r> <g> <b>  (0-255)")
		return
	end
	State.espColors[which] = Color3.fromRGB(
		math.clamp(rn, 0, 255), math.clamp(gn, 0, 255), math.clamp(bn, 0, 255))
	okMsg(("%s color: rgb(%d, %d, %d)"):format(which, rn, gn, bn))
end

-- =============================================================================
-- Command registrations
-- =============================================================================
registerCommand({ names = { "espbox" },      desc = "2D bounding box ESP",     usage = "espbox [on/off]",
	run = function(a) setEspBox(parseBool(a[1], State.toggles.esp_box)) end })
registerCommand({ names = { "espcorner", "espcorners" }, desc = "corner-only box ESP", usage = "espcorner [on/off]",
	run = function(a) setEspCorner(parseBool(a[1], State.toggles.esp_corner)) end })
registerCommand({ names = { "espskel", "espskeleton" }, desc = "skeleton ESP (R6 + R15)", usage = "espskel [on/off]",
	run = function(a) setEspSkel(parseBool(a[1], State.toggles.esp_skeleton)) end })
registerCommand({ names = { "espname" },  desc = "name label above each player", usage = "espname [on/off]",
	run = function(a) setEspName(parseBool(a[1], State.toggles.esp_name)) end })
registerCommand({ names = { "espdist" },  desc = "distance label below each player", usage = "espdist [on/off]",
	run = function(a) setEspDist(parseBool(a[1], State.toggles.esp_dist)) end })
registerCommand({ names = { "esphp", "esphealth" }, desc = "vertical health bar beside each player", usage = "esphp [on/off]",
	run = function(a) setEspHp(parseBool(a[1], State.toggles.esp_hp)) end })
registerCommand({ names = { "espoffscreen", "espoff" }, desc = "arrows for off-screen players", usage = "espoffscreen [on/off]",
	run = function(a) setEspOffscreen(parseBool(a[1], State.toggles.esp_offscreen)) end })
registerCommand({ names = { "espteamonly", "enemiesonly" }, desc = "hide teammates from ESP + aimbot", usage = "espteamonly [on/off]",
	run = function(a) setEspTeamOnly(parseBool(a[1], State.toggles.esp_teamonly)) end })
registerCommand({ names = { "espdist_max", "espdistance" }, desc = "set ESP max distance (studs)", usage = "espdist_max <n>",
	run = function(a)
		local n = tonumber(a[1]); if not n then err("usage: espdist_max <n>"); return end
		State.numbers.espMaxDist = math.max(50, n); okMsg("espMaxDist=" .. State.numbers.espMaxDist)
	end })
registerCommand({ names = { "esphz" }, desc = "ESP update rate (Hz)", usage = "esphz <n>",
	run = function(a)
		local n = tonumber(a[1]); if not n then err("usage: esphz <n>"); return end
		State.numbers.espHz = math.clamp(n, 1, 240); okMsg("esphz=" .. State.numbers.espHz)
		if anyEspOn() then startEspPlusLoop() end
	end })
registerCommand({ names = { "espcolor" }, desc = "set an ESP color",
	usage = "espcolor <enemy|team|target|name|skeleton|cross> <r> <g> <b>",
	run = function(a) setEspColor(a[1], a[2], a[3], a[4]) end })
registerCommand({ names = { "crosshair" }, desc = "center-of-screen crosshair",
	usage = "crosshair [on/off]",
	run = function(a) setCrosshair(parseBool(a[1], State.toggles.crosshair)) end })
registerCommand({ names = { "crosshairsize", "crosssize" }, desc = "crosshair arm length (px)",
	usage = "crosshairsize <n>",
	run = function(a)
		local n = tonumber(a[1]); if not n then err("usage: crosshairsize <n>"); return end
		State.numbers.crosshairSize = math.clamp(n, 1, 100); okMsg("crosshairSize=" .. State.numbers.crosshairSize)
	end })
registerCommand({ names = { "aimbot" }, desc = "camera aim assist within FOV",
	usage = "aimbot [on/off]",
	run = function(a) setAimbot(parseBool(a[1], State.toggles.aimbot)) end })
registerCommand({ names = { "aimfov" }, desc = "aimbot FOV radius (px)",
	usage = "aimfov <n>",
	run = function(a)
		local n = tonumber(a[1]); if not n then err("usage: aimfov <n>"); return end
		State.numbers.aimFOV = math.clamp(n, 10, 1000); okMsg("aimFOV=" .. State.numbers.aimFOV)
	end })
registerCommand({ names = { "aimsmooth", "smoothness" }, desc = "aimbot smoothness (seconds, lower = snappier)",
	usage = "aimsmooth <n>",
	run = function(a)
		local n = tonumber(a[1]); if not n then err("usage: aimsmooth <n>"); return end
		State.numbers.aimSmoothness = math.clamp(n, 0.001, 2); okMsg("aimSmoothness=" .. State.numbers.aimSmoothness)
	end })
registerCommand({ names = { "aimmode" }, desc = "aimbot activation: rightclick / hold / toggle",
	usage = "aimmode <rightclick|hold|toggle>",
	run = function(a) setAimActivation(a[1]) end })
registerCommand({ names = { "aimpart" }, desc = "which part of the character to aim at",
	usage = "aimpart <Head|HumanoidRootPart|...>",
	run = function(a) setAimTargetPart(a[1]) end })
registerCommand({ names = { "aimkey" }, desc = "set the hold key for aimbot hold-mode",
	usage = "aimkey <KeyCodeName>",
	run = function(a)
		local n = a[1]; if not n or not Enum.KeyCode[n] then err("unknown key: " .. tostring(n)); return end
		State.aimKey = Enum.KeyCode[n]; okMsg("aimKey=" .. n)
	end })
registerCommand({ names = { "fovcircle", "aimfovshow" }, desc = "draw the FOV circle on screen",
	usage = "fovcircle [on/off]",
	run = function(a) setFovCircle(parseBool(a[1], State.toggles.aim_fovcircle)) end })
registerCommand({
	names = { "quit", "exit", "unload" }, desc = "unload the admin script",
	run = function() if Env.__PA_ADMIN_SHUTDOWN then Env.__PA_ADMIN_SHUTDOWN() end end,
})

-- =============================================================================
-- UI build  (sidebar tabs: Commands / Keybinds / Toggles / Console)
-- =============================================================================
local renderCommands, renderKeybinds, renderOutput, renderHud

local function buildUI()
	-- ScreenGui -----------------------------------------------------------
	local gui = make("ScreenGui", {
		Name           = "PurpleAdmin",
		IgnoreGuiInset = true,
		ResetOnSpawn   = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Global,
	})
	protectGui(gui)
	UI.Gui = gui

	-- Lighting blur (soft focus when the panel is up) --------------------
	if Lighting then
		local existing = Lighting:FindFirstChild("PurpleAdmin_Blur")
		if existing then pcall(function() existing:Destroy() end) end
		local blur = make("BlurEffect", {
			Name = "PurpleAdmin_Blur", Size = 0, Parent = Lighting,
		})
		UI.Blur = blur
	end

	-- Floating minimized chip --------------------------------------------
	local chip = make("TextButton", {
		AnchorPoint             = Vector2.new(0.5, 0),
		AutoButtonColor         = false,
		BackgroundColor3        = Color3.fromRGB(0, 0, 0),
		BackgroundTransparency  = 0.5,
		BorderSizePixel         = 0,
		Font                    = Enum.Font.GothamBold,
		Position                = UDim2.new(0.5, 0, 0, 14),
		Size                    = UDim2.fromOffset(180, 34),
		Text                    = "\u{25C8}  PURPLE ADMIN",
		TextColor3              = Theme.accentBright,
		TextSize                = 12,
		Visible                 = false,
		ZIndex                  = 60,
		Parent                  = gui,
	})
	corner(chip, 10)
	stroke(chip, 0.25, Theme.accent, 1)
	makeDraggable(chip)

	-- Root window --------------------------------------------------------
	local root = make("Frame", {
		AnchorPoint            = Vector2.new(0.5, 0.5),
		BackgroundColor3       = Color3.fromRGB(0, 0, 0),
		BackgroundTransparency = 0.5,
		BorderSizePixel        = 0,
		ClipsDescendants       = true,
		Position               = UDim2.new(0.5, 0, 0.5, 0),
		Size                   = UDim2.fromOffset(720, 500),
		ZIndex                 = 10,
		Parent                 = gui,
	})
	corner(root, 14)
	stroke(root, 0.1, Theme.accent, 1)
	UI.Root = root
	local rootScale = make("UIScale", { Scale = 1, Parent = root })
	UI.RootScale = rootScale

	-- Mobile: bigger, finger-friendly ------------------------------------
	local isTouchOnly = UIS.TouchEnabled and not UIS.KeyboardEnabled and not UIS.MouseEnabled
	if isTouchOnly then
		rootScale.Scale = 1.2
		-- also enlarge the floating minimized chip
		chip.Size = UDim2.fromOffset(210, 42)
		chip.TextSize = 14
	end
	UI.isTouchOnly = isTouchOnly

	-- Top accent hairline ------------------------------------------------
	local topGlow = make("Frame", {
		BackgroundColor3 = Theme.accentBright,
		BorderSizePixel  = 0,
		Position         = UDim2.fromOffset(0, 0),
		Size             = UDim2.new(1, 0, 0, 2),
		ZIndex           = 11,
		Parent           = root,
	})
	make("UIGradient", {
		Color        = ColorSequence.new(Theme.accentBright),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0.0, 1.0),
			NumberSequenceKeypoint.new(0.2, 0.4),
			NumberSequenceKeypoint.new(0.5, 0.0),
			NumberSequenceKeypoint.new(0.8, 0.4),
			NumberSequenceKeypoint.new(1.0, 1.0),
		}),
		Parent       = topGlow,
	})

	-- Topbar -------------------------------------------------------------
	local topbar = make("Frame", {
		BackgroundTransparency = 1,
		BorderSizePixel        = 0,
		Size                   = UDim2.new(1, 0, 0, 48),
		ZIndex                 = 12,
		Parent                 = root,
	})
	padding(topbar, 18, 14, 0, 0)
	local brand = label(topbar, "\u{25C8}  PURPLE ADMIN", 14, "bold", Theme.accentBright)
	brand.Size   = UDim2.new(0, 190, 1, 0)
	brand.ZIndex = 13
	local ver = label(topbar, "v2 \u{00B7} glass", 10, nil, Theme.muted)
	ver.Position = UDim2.fromOffset(180, 0)
	ver.Size     = UDim2.new(0, 120, 1, 0)
	ver.ZIndex   = 13

	local function topBtn(text, hoverColor, xOff)
		local b = make("TextButton", {
			AutoButtonColor        = false,
			BackgroundColor3       = Color3.fromRGB(0, 0, 0),
			BackgroundTransparency = 0.5,
			BorderSizePixel        = 0,
			Font                   = Enum.Font.GothamBold,
			Text                   = text,
			TextColor3             = Theme.text,
			TextSize               = 14,
			AnchorPoint            = Vector2.new(1, 0.5),
			Position               = UDim2.new(1, xOff, 0.5, 0),
			Size                   = UDim2.fromOffset(28, 28),
			ZIndex                 = 14,
			Parent                 = topbar,
		})
		corner(b, 8)
		local s = stroke(b, 0.4, Theme.stroke, 1)
		trackGlobal(b.MouseEnter:Connect(function()
			tween(b, 0.1, { BackgroundTransparency = 0.2 })
			tween(s, 0.1, { Color = hoverColor, Transparency = 0.1 })
			b.TextColor3 = hoverColor
		end))
		trackGlobal(b.MouseLeave:Connect(function()
			tween(b, 0.1, { BackgroundTransparency = 0.5 })
			tween(s, 0.1, { Color = Theme.stroke, Transparency = 0.4 })
			b.TextColor3 = Theme.text
		end))
		return b
	end
	local closeBtn = topBtn("\u{00D7}", Theme.danger, 0)
	local minBtn   = topBtn("\u{2013}", Theme.accentBright, -34)

	makeDraggable(root, topbar)

	-- Body wrapper -------------------------------------------------------
	local body = make("Frame", {
		BackgroundTransparency = 1,
		Position               = UDim2.fromOffset(0, 48),
		Size                   = UDim2.new(1, 0, 1, -48 - 54),
		ZIndex                 = 11,
		Parent                 = root,
	})

	-- Sidebar ------------------------------------------------------------
	local sidebar = make("Frame", {
		BackgroundColor3       = Color3.fromRGB(0, 0, 0),
		BackgroundTransparency = 0.6,
		BorderSizePixel        = 0,
		Size                   = UDim2.new(0, 156, 1, 0),
		ZIndex                 = 12,
		Parent                 = body,
	})
	padding(sidebar, 12, 12, 10, 10)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		SortOrder     = Enum.SortOrder.LayoutOrder,
		Padding       = UDim.new(0, 6),
		Parent        = sidebar,
	})

	local tabs       = {}
	local currentTab = "commands"
	local tabOrder   = { "commands", "keybinds", "toggles", "players", "remotes", "console" }
	local tabInfo    = {
		commands = { "COMMANDS", "\u{25BA}" },
		keybinds = { "KEYBINDS", "\u{229E}" },
		toggles  = { "TOGGLES",  "\u{25C9}" },
		players  = { "PLAYERS",  "\u{2318}" },
		remotes  = { "REMOTES",  "\u{21AA}" },
		console  = { "CONSOLE",  "\u{25B8}" },
	}

	local function showTab(key)
		currentTab = key
		for name, data in pairs(tabs) do
			local active = (name == key)
			data.page.Visible = active
			tween(data.btn, 0.15, {
				BackgroundTransparency = active and 0.15 or 0.7,
				BackgroundColor3       = active and Theme.accentDeep or Color3.fromRGB(0, 0, 0),
			})
			data.textLbl.TextColor3 = active and Theme.white or Theme.muted
			data.iconLbl.TextColor3 = active and Theme.accentBright or Theme.dim
		end
		if key == "players" and UI.renderPlayers then UI.renderPlayers() end
		if key == "remotes" then
			if UI.renderRemoteLog then UI.renderRemoteLog() end
			if UI.__paintSpyBtn    then UI.__paintSpyBtn() end
		end
	end
	UI.showTab = showTab

	for i, key in tabOrder do
		local info = tabInfo[key]
		local btn = make("TextButton", {
			AutoButtonColor        = false,
			BackgroundColor3       = Color3.fromRGB(0, 0, 0),
			BackgroundTransparency = 0.7,
			BorderSizePixel        = 0,
			Font                   = Enum.Font.Gotham,
			Text                   = "",
			Size                   = UDim2.new(1, 0, 0, 36),
			LayoutOrder            = i,
			ZIndex                 = 13,
			Parent                 = sidebar,
		})
		corner(btn, 8)
		stroke(btn, 0.5, Theme.stroke, 1)
		local icon = label(btn, info[2], 14, "bold", Theme.dim)
		icon.Position       = UDim2.fromOffset(12, 0)
		icon.Size           = UDim2.new(0, 18, 1, 0)
		icon.TextXAlignment = Enum.TextXAlignment.Center
		icon.ZIndex         = 14
		local txt = label(btn, info[1], 11, "semi", Theme.muted)
		txt.Position = UDim2.fromOffset(36, 0)
		txt.Size     = UDim2.new(1, -40, 1, 0)
		txt.ZIndex   = 14
		tabs[key] = { btn = btn, textLbl = txt, iconLbl = icon }
		trackGlobal(btn.MouseButton1Click:Connect(function() showTab(key) end))
		trackGlobal(btn.MouseEnter:Connect(function()
			if currentTab ~= key then
				tween(btn, 0.12, { BackgroundTransparency = 0.5 })
			end
		end))
		trackGlobal(btn.MouseLeave:Connect(function()
			if currentTab ~= key then
				tween(btn, 0.12, { BackgroundTransparency = 0.7 })
			end
		end))
	end

	-- Content area -------------------------------------------------------
	local content = make("Frame", {
		BackgroundTransparency = 1,
		Position               = UDim2.fromOffset(156, 0),
		Size                   = UDim2.new(1, -156, 1, 0),
		ZIndex                 = 12,
		Parent                 = body,
	})

	local function newPage()
		local p = make("Frame", {
			BackgroundTransparency = 1,
			Size                   = UDim2.new(1, 0, 1, 0),
			Position               = UDim2.fromOffset(0, 0),
			Visible                = false,
			ZIndex                 = 13,
			Parent                 = content,
		})
		padding(p, 16, 16, 12, 12)
		return p
	end

	local function makeList(parent, topOff)
		local sf = make("ScrollingFrame", {
			AutomaticCanvasSize        = Enum.AutomaticSize.Y,
			BackgroundTransparency     = 1,
			BorderSizePixel            = 0,
			CanvasSize                 = UDim2.new(0, 0, 0, 0),
			ScrollBarThickness         = 3,
			ScrollBarImageColor3       = Theme.accent,
			ScrollBarImageTransparency = 0.3,
			ScrollingDirection         = Enum.ScrollingDirection.Y,
			Position                   = UDim2.fromOffset(0, topOff or 0),
			Size                       = UDim2.new(1, 0, 1, -(topOff or 0)),
			ZIndex                     = 14,
			Parent                     = parent,
		})
		make("UIListLayout", {
			Padding   = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent    = sf,
		})
		padding(sf, 2, 10, 0, 8)
		return sf
	end

	local function makeRow(parent, height, order)
		local row = make("Frame", {
			BackgroundColor3       = Color3.fromRGB(0, 0, 0),
			BackgroundTransparency = 0.55,
			BorderSizePixel        = 0,
			Size                   = UDim2.new(1, -6, 0, height),
			LayoutOrder            = order,
			ZIndex                 = 15,
			Parent                 = parent,
		})
		corner(row, 8)
		stroke(row, 0.65, Theme.stroke, 1)
		padding(row, 14, 12, 8, 8)
		return row
	end

	-- =================== COMMANDS PAGE ===================
	local pageCmd = newPage()
	tabs.commands.page = pageCmd
	local searchFrame = make("Frame", {
		BackgroundColor3       = Color3.fromRGB(0, 0, 0),
		BackgroundTransparency = 0.4,
		BorderSizePixel        = 0,
		Size                   = UDim2.new(1, 0, 0, 34),
		ZIndex                 = 14,
		Parent                 = pageCmd,
	})
	corner(searchFrame, 8)
	local searchStroke = stroke(searchFrame, 0.4, Theme.stroke, 1)
	padding(searchFrame, 12, 12, 0, 0)
	local searchIcon = label(searchFrame, "\u{2315}", 13, "semi", Theme.accentBright)
	searchIcon.Size   = UDim2.new(0, 16, 1, 0)
	searchIcon.ZIndex = 15
	local searchBox = make("TextBox", {
		BackgroundTransparency = 1,
		BorderSizePixel        = 0,
		ClearTextOnFocus       = false,
		Font                   = Enum.Font.Gotham,
		PlaceholderColor3      = Theme.dim,
		PlaceholderText        = "search commands...",
		Text                   = "",
		TextColor3             = Theme.text,
		TextSize               = 12,
		TextXAlignment         = Enum.TextXAlignment.Left,
		Position               = UDim2.fromOffset(24, 0),
		Size                   = UDim2.new(1, -24, 1, 0),
		ZIndex                 = 15,
		Parent                 = searchFrame,
	})
	trackGlobal(searchBox.Focused:Connect(function()
		tween(searchStroke, 0.1, { Color = Theme.accentBright, Transparency = 0.1 })
	end))
	trackGlobal(searchBox.FocusLost:Connect(function()
		tween(searchStroke, 0.1, { Color = Theme.stroke, Transparency = 0.4 })
	end))
	local cmdList = makeList(pageCmd, 44)

	renderCommands = function()
		for _, c in cmdList:GetChildren() do
			if c:IsA("Frame") or c:IsA("TextButton") then c:Destroy() end
		end
		local q = (searchBox.Text or ""):lower()
		local sorted = {}
		for _, def in Commands do
			if not def.hidden then table.insert(sorted, def) end
		end
		table.sort(sorted, function(a, b) return a.names[1] < b.names[1] end)
		local idx = 0
		for _, def in sorted do
			local primary = def.names[1]
			local joined  = (table.concat(def.names, " ") .. " " .. (def.desc or "")):lower()
			if q == "" or joined:find(q, 1, true) then
				idx = idx + 1
				local row = makeRow(cmdList, 54, idx)
				local nameText = primary
				if #def.names > 1 then
					nameText = primary .. "  \u{00B7}  " .. table.concat(def.names, " / ", 2)
				end
				local nameLbl = label(row, nameText, 13, "bold", Theme.accentBright)
				nameLbl.Size   = UDim2.new(1, -72, 0, 16)
				nameLbl.ZIndex = 16
				local descLbl = label(row, def.desc or "", 10, nil, Theme.dim)
				descLbl.Position = UDim2.fromOffset(0, 20)
				descLbl.Size     = UDim2.new(1, -72, 0, 14)
				descLbl.ZIndex   = 16
				if def.usage then
					local usageLbl = label(row, def.usage, 9, nil, Theme.muted)
					usageLbl.Font     = Enum.Font.Code
					usageLbl.Position = UDim2.fromOffset(0, 34)
					usageLbl.Size     = UDim2.new(1, -72, 0, 12)
					usageLbl.ZIndex   = 16
				end
				local runBtn = make("TextButton", {
					AutoButtonColor        = false,
					BackgroundColor3       = Theme.accentDeep,
					BackgroundTransparency = 0.25,
					BorderSizePixel        = 0,
					Font                   = Enum.Font.GothamBold,
					Text                   = "RUN",
					TextColor3             = Theme.white,
					TextSize               = 10,
					AnchorPoint            = Vector2.new(1, 0.5),
					Position               = UDim2.new(1, 0, 0.5, 0),
					Size                   = UDim2.fromOffset(52, 26),
					ZIndex                 = 17,
					Parent                 = row,
				})
				corner(runBtn, 6)
				stroke(runBtn, 0.2, Theme.accentBright, 1)
				trackGlobal(runBtn.MouseEnter:Connect(function()
					tween(runBtn, 0.1, { BackgroundTransparency = 0.05 })
				end))
				trackGlobal(runBtn.MouseLeave:Connect(function()
					tween(runBtn, 0.1, { BackgroundTransparency = 0.25 })
				end))
				trackGlobal(runBtn.MouseButton1Click:Connect(function()
					pushOutput("cmd", primary)
					task.spawn(runLine, primary)
				end))
				local overlay = make("TextButton", {
					AutoButtonColor        = false,
					BackgroundTransparency = 1,
					Text                   = "",
					Size                   = UDim2.new(1, -64, 1, 0),
					ZIndex                 = 16,
					Parent                 = row,
				})
				trackGlobal(overlay.MouseEnter:Connect(function()
					tween(row, 0.1, { BackgroundTransparency = 0.3 })
				end))
				trackGlobal(overlay.MouseLeave:Connect(function()
					tween(row, 0.1, { BackgroundTransparency = 0.55 })
				end))
				trackGlobal(overlay.MouseButton1Click:Connect(function()
					if UI.Input then
						UI.Input.Text = (def.usage and def.usage ~= primary) and (primary .. " ") or primary
						UI.Input:CaptureFocus()
						UI.Input.CursorPosition = #UI.Input.Text + 1
					end
				end))
			end
		end
	end
	UI.renderCommands = renderCommands
	trackGlobal(searchBox:GetPropertyChangedSignal("Text"):Connect(renderCommands))

	-- =================== KEYBINDS PAGE ===================
	local pageKb = newPage()
	tabs.keybinds.page = pageKb
	local kbHeader = make("Frame", {
		BackgroundTransparency = 1,
		Size                   = UDim2.new(1, 0, 0, 36),
		ZIndex                 = 14,
		Parent                 = pageKb,
	})
	local kbHint = label(kbHeader,
		"click a chip to bind \u{00B7} press Escape to cancel",
		11, nil, Theme.muted)
	kbHint.Size   = UDim2.new(1, -120, 1, 0)
	kbHint.ZIndex = 15
	local kbClear = make("TextButton", {
		AutoButtonColor        = false,
		BackgroundColor3       = Color3.fromRGB(0, 0, 0),
		BackgroundTransparency = 0.4,
		BorderSizePixel        = 0,
		Font                   = Enum.Font.GothamBold,
		Text                   = "CLEAR ALL",
		TextColor3             = Theme.danger,
		TextSize               = 10,
		AnchorPoint            = Vector2.new(1, 0.5),
		Position               = UDim2.new(1, 0, 0.5, 0),
		Size                   = UDim2.fromOffset(100, 24),
		ZIndex                 = 15,
		Parent                 = kbHeader,
	})
	corner(kbClear, 6)
	stroke(kbClear, 0.35, Theme.danger, 1)
	trackGlobal(kbClear.MouseButton1Click:Connect(function()
		State.keybinds = {}
		configSave()
		okMsg("all keybinds cleared")
		if renderKeybinds then renderKeybinds() end
	end))

	local kbList = makeList(pageKb, 46)

	UI.keybind = { pending = nil }
	local chipStrokes = {}

	local function findKeyFor(cmd)
		for k, v in pairs(State.keybinds) do
			if v == cmd then return k end
		end
		return nil
	end

	local function paintChip(chip, keyName)
		local sstroke = chipStrokes[chip]
		if keyName then
			chip.Text                   = keyName
			chip.TextColor3             = Theme.accentBright
			chip.BackgroundColor3       = Theme.accentDeep
			chip.BackgroundTransparency = 0.5
			if sstroke then sstroke.Color = Theme.accent end
		else
			chip.Text                   = "\u{2014} set key \u{2014}"
			chip.TextColor3             = Theme.dim
			chip.BackgroundColor3       = Color3.fromRGB(0, 0, 0)
			chip.BackgroundTransparency = 0.4
			if sstroke then sstroke.Color = Theme.stroke end
		end
	end

	local function startCapture(cmd, chip)
		if UI.keybind.pending and UI.keybind.pending.chip and UI.keybind.pending.chip.Parent then
			paintChip(UI.keybind.pending.chip, findKeyFor(UI.keybind.pending.cmd))
		end
		UI.keybind.pending = { cmd = cmd, chip = chip }
		chip.Text                   = "press any key..."
		chip.TextColor3             = Theme.white
		chip.BackgroundColor3       = Theme.accentDeep
		chip.BackgroundTransparency = 0.1
	end

	local function isModifierKC(kc)
		return kc == Enum.KeyCode.LeftControl  or kc == Enum.KeyCode.RightControl
			or kc == Enum.KeyCode.LeftShift    or kc == Enum.KeyCode.RightShift
			or kc == Enum.KeyCode.LeftAlt      or kc == Enum.KeyCode.RightAlt
	end
	local function buildChord(kc)
		local parts = {}
		if UIS:IsKeyDown(Enum.KeyCode.LeftControl) or UIS:IsKeyDown(Enum.KeyCode.RightControl) then
			table.insert(parts, "Ctrl")
		end
		if UIS:IsKeyDown(Enum.KeyCode.LeftShift) or UIS:IsKeyDown(Enum.KeyCode.RightShift) then
			table.insert(parts, "Shift")
		end
		if UIS:IsKeyDown(Enum.KeyCode.LeftAlt) or UIS:IsKeyDown(Enum.KeyCode.RightAlt) then
			table.insert(parts, "Alt")
		end
		table.insert(parts, kc.Name)
		return table.concat(parts, "+")
	end
	UI.isModifierKC = isModifierKC
	UI.buildChord   = buildChord

	function UI.consumeKey(kc)
		if not UI.keybind.pending then return false end
		local pending = UI.keybind.pending
		if kc == Enum.KeyCode.Escape then
			paintChip(pending.chip, findKeyFor(pending.cmd))
			UI.keybind.pending = nil
			return true
		end
		if not kc or kc == Enum.KeyCode.Unknown then return true end
		-- modifier alone: keep waiting for a real key
		if isModifierKC(kc) then return true end
		local chord = buildChord(kc)
		-- drop any prior bind for this command
		for k, v in pairs(State.keybinds) do
			if v == pending.cmd then State.keybinds[k] = nil end
		end
		State.keybinds[chord] = pending.cmd
		UI.keybind.pending = nil
		configSave()
		okMsg(("bound %s -> %s"):format(chord, pending.cmd))
		if renderKeybinds then renderKeybinds() end
		return true
	end

	renderKeybinds = function()
		for _, c in kbList:GetChildren() do
			if c:IsA("Frame") then c:Destroy() end
		end
		chipStrokes = {}
		local sorted = {}
		for _, def in Commands do
			if not def.hidden then table.insert(sorted, def) end
		end
		table.sort(sorted, function(a, b) return a.names[1] < b.names[1] end)
		for i, def in sorted do
			local primary = def.names[1]
			local row = makeRow(kbList, 42, i)
			local nameLbl = label(row, primary, 12, "semi", Theme.text)
			nameLbl.Size   = UDim2.new(0, 110, 1, 0)
			nameLbl.ZIndex = 16
			local descLbl = label(row, def.desc or "", 10, nil, Theme.dim)
			descLbl.Position = UDim2.fromOffset(116, 0)
			descLbl.Size     = UDim2.new(1, -116 - 160, 1, 0)
			descLbl.ZIndex   = 16
			local chip = make("TextButton", {
				AutoButtonColor        = false,
				BackgroundColor3       = Color3.fromRGB(0, 0, 0),
				BackgroundTransparency = 0.4,
				BorderSizePixel        = 0,
				Font                   = Enum.Font.GothamSemibold,
				Text                   = "",
				TextSize               = 11,
				AnchorPoint            = Vector2.new(1, 0.5),
				Position               = UDim2.new(1, -32, 0.5, 0),
				Size                   = UDim2.fromOffset(110, 26),
				ZIndex                 = 16,
				Parent                 = row,
			})
			corner(chip, 6)
			local chipStroke = stroke(chip, 0.3, Theme.stroke, 1)
			chipStrokes[chip] = chipStroke
			paintChip(chip, findKeyFor(primary))
			trackGlobal(chip.MouseButton1Click:Connect(function()
				startCapture(primary, chip)
			end))
			local clearX = make("TextButton", {
				AutoButtonColor        = false,
				BackgroundTransparency = 1,
				Font                   = Enum.Font.GothamBold,
				Text                   = "\u{00D7}",
				TextColor3             = Theme.danger,
				TextSize               = 18,
				AnchorPoint            = Vector2.new(1, 0.5),
				Position               = UDim2.new(1, -4, 0.5, 0),
				Size                   = UDim2.fromOffset(22, 22),
				ZIndex                 = 16,
				Parent                 = row,
			})
			trackGlobal(clearX.MouseButton1Click:Connect(function()
				for k, v in pairs(State.keybinds) do
					if v == primary then State.keybinds[k] = nil end
				end
				configSave()
				paintChip(chip, nil)
			end))
		end
	end
	UI.renderKeybinds = renderKeybinds

	-- =================== TOGGLES PAGE ===================
	local pageTg = newPage()
	tabs.toggles.page = pageTg
	local tgList = makeList(pageTg, 0)

	local TOGGLE_LIST = {
		{ key = "fly",         text = "Fly",            on = "fly on",         off = "fly off" },
		{ key = "noclip",      text = "Noclip",         on = "noclip on",      off = "noclip off" },
		{ key = "god",         text = "Godmode",        on = "god on",         off = "god off" },
		{ key = "invisible",   text = "Invisible",      on = "invisible on",   off = "invisible off" },
		{ key = "infjump",     text = "Infinite Jump",  on = "infjump on",     off = "infjump off" },
		{ key = "sprint",      text = "Sprint (LShift)", on = "sprint",        off = "nosprint" },
		{ key = "noslip",      text = "No Slip",        on = "noslip on",      off = "noslip off" },
		{ key = "walkwater",   text = "Walk on Water",  on = "walkwater on",   off = "walkwater off" },
		{ key = "autoheal",    text = "Auto Heal",      on = "autoheal on",    off = "autoheal off" },
		{ key = "hidename",    text = "Hide Name",      on = "hidename on",    off = "hidename off" },
		{ key = "fullbright",  text = "Fullbright",     on = "fullbright on",  off = "fullbright off" },
		{ key = "nofog",       text = "No Fog",         on = "nofog on",       off = "nofog off" },
		{ key = "esp",         text = "ESP",            on = "esp on",         off = "esp off" },
		{ key = "tpclick",     text = "Click to TP",    on = "tpclick on",     off = "tpclick off" },
		{ key = "specclick",   text = "Click Spectate", on = "specclick on",   off = "specclick off" },
		{ key = "clickdelete", text = "Click Delete",   on = "clickdelete on", off = "clickdelete off" },
		{ key = "loopfling",   text = "Loop Fling",     on = "loopfling on",   off = "loopfling off" },
		{ key = "autoclick",   text = "Auto Click",     on = "autoclick",      off = "stopclick" },
		{ key = "chams",       text = "Chams",          on = "chams on",       off = "chams off" },
		{ key = "tracers",     text = "Tracers",        on = "tracers on",     off = "tracers off" },
		{ key = "aimline",     text = "Aim Line",       on = "aimline on",     off = "aimline off" },
		{ key = "antivoid",    text = "Anti Void",      on = "antivoid on",    off = "antivoid off" },
		{ key = "nofall",      text = "No Fall Damage", on = "nofall on",      off = "nofall off" },
		{ key = "airjump",     text = "Air Jump",       on = "airjump",        off = "airjump off" },
		{ key = "chatlog",     text = "Chat Log",       on = "chatlog on",     off = "chatlog off" },
		{ key = "antiafk",     text = "Anti AFK",       on = "antiafk on",     off = "antiafk off" },
		{ key = "antikick",    text = "Anti Kick",      on = "antikick on",    off = "antikick off" },
	}
	local NUMBER_LIST = {
		{ key = "walkspeed",   text = "Walk Speed",   cmd = "speed",     min = 0,  max = 500 },
		{ key = "jumppower",   text = "Jump Power",   cmd = "jump",      min = 0,  max = 500 },
		{ key = "gravity",     text = "Gravity",      cmd = "gravity",   min = 0,  max = 1000 },
		{ key = "hipheight",   text = "Hip Height",   cmd = "hipheight", min = 0,  max = 50 },
		{ key = "flySpeed",    text = "Fly Speed",    cmd = "flyspeed",  min = 0,  max = 500 },
		{ key = "sprintSpeed", text = "Sprint Speed", cmd = "sprint",    min = 0,  max = 500 },
		{ key = "dashForce",   text = "Dash Force",   cmd = "dash",      min = 10, max = 500 },
		{ key = "airJumpMax",  text = "Air Jump Max", cmd = "airjump",   min = 0,  max = 50 },
		{ key = "clickDelay",  text = "Click Delay",  cmd = "autoclick", min = 1,  max = 5000 },
		{ key = "fov",         text = "FOV",          cmd = "fov",       min = 20, max = 120 },
	}

	local toggleWidgets = {}
	local function paintSwitch(sw, dot, on)
		if on then
			tween(sw,  0.15, { BackgroundColor3 = Theme.accentDeep, BackgroundTransparency = 0.1 })
			tween(dot, 0.18, { Position = UDim2.new(1, -18, 0.5, 0), BackgroundColor3 = Theme.white })
		else
			tween(sw,  0.15, { BackgroundColor3 = Color3.fromRGB(0, 0, 0), BackgroundTransparency = 0.4 })
			tween(dot, 0.18, { Position = UDim2.new(0, 4, 0.5, 0), BackgroundColor3 = Theme.muted })
		end
	end

	local order = 0
	-- section: toggles
	do
		order = order + 1
		local hdr = make("TextLabel", {
			BackgroundTransparency = 1,
			Font                   = Enum.Font.GothamBold,
			Text                   = "TOGGLES",
			TextColor3             = Theme.accentBright,
			TextSize               = 10,
			TextXAlignment         = Enum.TextXAlignment.Left,
			Size                   = UDim2.new(1, 0, 0, 18),
			LayoutOrder            = order,
			ZIndex                 = 15,
			Parent                 = tgList,
		})
	end
	for _, def in TOGGLE_LIST do
		order = order + 1
		local row = makeRow(tgList, 42, order)
		local lbl = label(row, def.text, 12, "semi", Theme.text)
		lbl.Size   = UDim2.new(1, -70, 1, 0)
		lbl.ZIndex = 16

		local sw = make("TextButton", {
			AutoButtonColor        = false,
			BackgroundColor3       = Color3.fromRGB(0, 0, 0),
			BackgroundTransparency = 0.4,
			BorderSizePixel        = 0,
			Text                   = "",
			AnchorPoint            = Vector2.new(1, 0.5),
			Position               = UDim2.new(1, 0, 0.5, 0),
			Size                   = UDim2.fromOffset(40, 22),
			ZIndex                 = 16,
			Parent                 = row,
		})
		corner(sw, 11)
		stroke(sw, 0.35, Theme.stroke, 1)
		local dot = make("Frame", {
			AnchorPoint      = Vector2.new(0, 0.5),
			BackgroundColor3 = Theme.muted,
			BorderSizePixel  = 0,
			Position         = UDim2.new(0, 4, 0.5, 0),
			Size             = UDim2.fromOffset(14, 14),
			ZIndex           = 17,
			Parent           = sw,
		})
		corner(dot, 7)
		paintSwitch(sw, dot, State.toggles[def.key] == true)
		trackGlobal(sw.MouseButton1Click:Connect(function()
			local current = State.toggles[def.key] == true
			task.spawn(runLine, current and def.off or def.on)
		end))
		toggleWidgets[def.key] = { sw = sw, dot = dot }
	end
	-- section: numbers
	do
		order = order + 1
		local hdr = make("TextLabel", {
			BackgroundTransparency = 1,
			Font                   = Enum.Font.GothamBold,
			Text                   = "VALUES",
			TextColor3             = Theme.accentBright,
			TextSize               = 10,
			TextXAlignment         = Enum.TextXAlignment.Left,
			Size                   = UDim2.new(1, 0, 0, 22),
			LayoutOrder            = order,
			ZIndex                 = 15,
			Parent                 = tgList,
		})
		local p = make("UIPadding", { PaddingTop = UDim.new(0, 8), Parent = hdr })
	end
	for _, def in NUMBER_LIST do
		order = order + 1
		local row = makeRow(tgList, 42, order)
		local lbl = label(row, def.text, 12, "semi", Theme.text)
		lbl.Size   = UDim2.new(1, -140, 1, 0)
		lbl.ZIndex = 16
		local field = make("TextBox", {
			BackgroundColor3       = Color3.fromRGB(0, 0, 0),
			BackgroundTransparency = 0.3,
			BorderSizePixel        = 0,
			ClearTextOnFocus       = false,
			Font                   = Enum.Font.GothamSemibold,
			Text                   = tostring(State.numbers[def.key] or 0),
			TextColor3             = Theme.accentBright,
			TextSize               = 11,
			TextXAlignment         = Enum.TextXAlignment.Center,
			AnchorPoint            = Vector2.new(1, 0.5),
			Position               = UDim2.new(1, -48, 0.5, 0),
			Size                   = UDim2.fromOffset(78, 26),
			ZIndex                 = 16,
			Parent                 = row,
		})
		corner(field, 6)
		stroke(field, 0.3, Theme.stroke, 1)
		local apply = make("TextButton", {
			AutoButtonColor        = false,
			BackgroundColor3       = Theme.accentDeep,
			BackgroundTransparency = 0.3,
			BorderSizePixel        = 0,
			Font                   = Enum.Font.GothamBold,
			Text                   = "SET",
			TextColor3             = Theme.white,
			TextSize               = 10,
			AnchorPoint            = Vector2.new(1, 0.5),
			Position               = UDim2.new(1, 0, 0.5, 0),
			Size                   = UDim2.fromOffset(42, 26),
			ZIndex                 = 16,
			Parent                 = row,
		})
		corner(apply, 6)
		stroke(apply, 0.2, Theme.accentBright, 1)
		local function fire()
			local n = tonumber(field.Text)
			if not n then
				err("invalid number: " .. tostring(field.Text))
				field.Text = tostring(State.numbers[def.key] or 0)
				return
			end
			n = math.clamp(n, def.min, def.max)
			field.Text = tostring(n)
			task.spawn(runLine, def.cmd .. " " .. tostring(n))
		end
		trackGlobal(apply.MouseButton1Click:Connect(fire))
		trackGlobal(field.FocusLost:Connect(function(enter) if enter then fire() end end))
		toggleWidgets["_num_" .. def.key] = { field = field, def = def }
	end

	-- =================== PLAYERS PAGE ===================
	local pagePl = newPage()
	tabs.players.page = pagePl
	local plHeader = make("Frame", {
		BackgroundTransparency = 1,
		Size                   = UDim2.new(1, 0, 0, 32),
		ZIndex                 = 14,
		Parent                 = pagePl,
	})
	local plTitle = label(plHeader, "players in this server", 11, "semi", Theme.muted)
	plTitle.Size   = UDim2.new(1, -90, 1, 0)
	plTitle.ZIndex = 15
	local plRefresh = make("TextButton", {
		AutoButtonColor        = false,
		BackgroundColor3       = Color3.fromRGB(0, 0, 0),
		BackgroundTransparency = 0.4,
		BorderSizePixel        = 0,
		Font                   = Enum.Font.GothamBold,
		Text                   = "REFRESH",
		TextColor3             = Theme.accentBright,
		TextSize               = 10,
		AnchorPoint            = Vector2.new(1, 0.5),
		Position               = UDim2.new(1, 0, 0.5, 0),
		Size                   = UDim2.fromOffset(80, 24),
		ZIndex                 = 15,
		Parent                 = plHeader,
	})
	corner(plRefresh, 6)
	stroke(plRefresh, 0.35, Theme.accent, 1)
	local plList = makeList(pagePl, 38)
	local renderPlayers
	renderPlayers = function()
		for _, c in plList:GetChildren() do
			if c:IsA("Frame") then c:Destroy() end
		end
		local plrs = {}
		for _, plr in Players:GetPlayers() do
			if plr ~= LocalPlayer then table.insert(plrs, plr) end
		end
		local myHRP = getHRP()
		table.sort(plrs, function(a, b)
			if myHRP and a.Character and a.Character.PrimaryPart
				and b.Character and b.Character.PrimaryPart then
				local da = (a.Character.PrimaryPart.Position - myHRP.Position).Magnitude
				local db = (b.Character.PrimaryPart.Position - myHRP.Position).Magnitude
				return da < db
			end
			return a.Name < b.Name
		end)
		for i, plr in plrs do
			local row = makeRow(plList, 54, i)
			local nameLbl = label(row, plr.DisplayName, 13, "bold", Theme.accentBright)
			nameLbl.Size   = UDim2.new(0, 170, 0, 16)
			nameLbl.ZIndex = 16
			local userLbl = label(row, "@" .. plr.Name, 10, nil, Theme.muted)
			userLbl.Position = UDim2.fromOffset(0, 18)
			userLbl.Size     = UDim2.new(0, 170, 0, 14)
			userLbl.ZIndex   = 16
			local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
			local infoText
			if myHRP and plr.Character and plr.Character.PrimaryPart then
				local dist = (plr.Character.PrimaryPart.Position - myHRP.Position).Magnitude
				local hp = hum and ("%d hp"):format(math.floor(hum.Health)) or "? hp"
				infoText = ("%s \u{00B7} %d studs"):format(hp, math.floor(dist))
			else
				infoText = "offscreen"
			end
			local infoLbl = label(row, infoText, 10, nil, Theme.dim)
			infoLbl.Position = UDim2.fromOffset(0, 34)
			infoLbl.Size     = UDim2.new(0, 220, 0, 14)
			infoLbl.ZIndex   = 16
			local function actBtn(text, xOff, cmd)
				local b = make("TextButton", {
					AutoButtonColor        = false,
					BackgroundColor3       = Theme.accentDeep,
					BackgroundTransparency = 0.3,
					BorderSizePixel        = 0,
					Font                   = Enum.Font.GothamBold,
					Text                   = text,
					TextColor3             = Theme.white,
					TextSize               = 10,
					AnchorPoint            = Vector2.new(1, 0.5),
					Position               = UDim2.new(1, xOff, 0.5, 0),
					Size                   = UDim2.fromOffset(44, 26),
					ZIndex                 = 17,
					Parent                 = row,
				})
				corner(b, 6)
				stroke(b, 0.2, Theme.accentBright, 1)
				trackGlobal(b.MouseEnter:Connect(function()
					tween(b, 0.1, { BackgroundTransparency = 0.05 })
				end))
				trackGlobal(b.MouseLeave:Connect(function()
					tween(b, 0.1, { BackgroundTransparency = 0.3 })
				end))
				trackGlobal(b.MouseButton1Click:Connect(function()
					task.spawn(runLine, cmd .. " @" .. plr.UserId)
				end))
				return b
			end
			actBtn("TP",    -192, "tp")
			actBtn("GOTO",  -144, "goto")
			actBtn("SPEC",   -96, "spectate")
			actBtn("FOLL",   -48, "follow")
			actBtn("FLING",    0, "fling")
		end
	end
	UI.renderPlayers = renderPlayers
	trackGlobal(plRefresh.MouseButton1Click:Connect(renderPlayers))
	trackGlobal(Players.PlayerAdded:Connect(function() task.wait(0.5); renderPlayers() end))
	trackGlobal(Players.PlayerRemoving:Connect(function() task.defer(renderPlayers) end))

	-- =================== REMOTES PAGE ===================
	local pageRs = newPage()
	tabs.remotes.page = pageRs
	local rsHeader = make("Frame", {
		BackgroundTransparency = 1,
		Size                   = UDim2.new(1, 0, 0, 68),
		ZIndex                 = 14,
		Parent                 = pageRs,
	})
	-- top row: toggle + clear
	local rsToggleBtn = make("TextButton", {
		AutoButtonColor        = false,
		BackgroundColor3       = Color3.fromRGB(0, 0, 0),
		BackgroundTransparency = 0.4,
		BorderSizePixel        = 0,
		Font                   = Enum.Font.GothamBold,
		Text                   = "SPY: OFF",
		TextColor3             = Theme.muted,
		TextSize               = 10,
		Position               = UDim2.fromOffset(0, 0),
		Size                   = UDim2.fromOffset(110, 28),
		ZIndex                 = 15,
		Parent                 = rsHeader,
	})
	corner(rsToggleBtn, 6)
	local rsToggleStroke = stroke(rsToggleBtn, 0.4, Theme.stroke, 1)
	local function paintSpyBtn()
		if State.toggles.remotespy then
			rsToggleBtn.Text = "SPY: ON"
			rsToggleBtn.TextColor3 = Theme.white
			rsToggleBtn.BackgroundColor3 = Theme.accentDeep
			rsToggleBtn.BackgroundTransparency = 0.1
			rsToggleStroke.Color = Theme.accent
		else
			rsToggleBtn.Text = "SPY: OFF"
			rsToggleBtn.TextColor3 = Theme.muted
			rsToggleBtn.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
			rsToggleBtn.BackgroundTransparency = 0.4
			rsToggleStroke.Color = Theme.stroke
		end
	end
	paintSpyBtn()
	trackGlobal(rsToggleBtn.MouseButton1Click:Connect(function()
		task.spawn(runLine, State.toggles.remotespy and "remotespy off" or "remotespy on")
		task.wait(0.05)
		paintSpyBtn()
	end))

	local rsClearBtn = make("TextButton", {
		AutoButtonColor        = false,
		BackgroundColor3       = Color3.fromRGB(0, 0, 0),
		BackgroundTransparency = 0.4,
		BorderSizePixel        = 0,
		Font                   = Enum.Font.GothamBold,
		Text                   = "CLEAR",
		TextColor3             = Theme.danger,
		TextSize               = 10,
		AnchorPoint            = Vector2.new(1, 0),
		Position               = UDim2.new(1, 0, 0, 0),
		Size                   = UDim2.fromOffset(90, 28),
		ZIndex                 = 15,
		Parent                 = rsHeader,
	})
	corner(rsClearBtn, 6)
	stroke(rsClearBtn, 0.35, Theme.danger, 1)
	trackGlobal(rsClearBtn.MouseButton1Click:Connect(function()
		task.spawn(runLine, "clearlog")
	end))

	-- filter row
	local rsFilterFrame = make("Frame", {
		BackgroundColor3       = Color3.fromRGB(0, 0, 0),
		BackgroundTransparency = 0.4,
		BorderSizePixel        = 0,
		Position               = UDim2.fromOffset(0, 36),
		Size                   = UDim2.new(1, 0, 0, 28),
		ZIndex                 = 15,
		Parent                 = rsHeader,
	})
	corner(rsFilterFrame, 6)
	local rsFilterStroke = stroke(rsFilterFrame, 0.4, Theme.stroke, 1)
	padding(rsFilterFrame, 10, 10, 0, 0)
	local rsFilterIcon = label(rsFilterFrame, "\u{2315}", 12, "semi", Theme.accentBright)
	rsFilterIcon.Size   = UDim2.new(0, 16, 1, 0)
	rsFilterIcon.ZIndex = 16
	local rsFilterBox = make("TextBox", {
		BackgroundTransparency = 1,
		BorderSizePixel        = 0,
		ClearTextOnFocus       = false,
		Font                   = Enum.Font.Gotham,
		PlaceholderColor3      = Theme.dim,
		PlaceholderText        = "filter by remote name (blank = all)...",
		Text                   = "",
		TextColor3             = Theme.text,
		TextSize               = 11,
		TextXAlignment         = Enum.TextXAlignment.Left,
		Position               = UDim2.fromOffset(24, 0),
		Size                   = UDim2.new(1, -24, 1, 0),
		ZIndex                 = 16,
		Parent                 = rsFilterFrame,
	})
	trackGlobal(rsFilterBox.Focused:Connect(function()
		tween(rsFilterStroke, 0.1, { Color = Theme.accentBright, Transparency = 0.1 })
	end))
	trackGlobal(rsFilterBox.FocusLost:Connect(function()
		tween(rsFilterStroke, 0.1, { Color = Theme.stroke, Transparency = 0.4 })
		State.__rsFilter = rsFilterBox.Text or ""
		if UI.renderRemoteLog then UI.renderRemoteLog() end
	end))

	local rsList = makeList(pageRs, 74)
	local rsDirty = false
	function UI.markRemoteLogDirty()
		if rsDirty then return end
		rsDirty = true
		task.delay(0.15, function()
			rsDirty = false
			if UI.renderRemoteLog and currentTab == "remotes" then UI.renderRemoteLog() end
		end)
	end

	local function makeReplayBtn(parent, text, xOff, width, id, times)
		local b = make("TextButton", {
			AutoButtonColor        = false,
			BackgroundColor3       = Theme.accentDeep,
			BackgroundTransparency = 0.25,
			BorderSizePixel        = 0,
			Font                   = Enum.Font.GothamBold,
			Text                   = text,
			TextColor3             = Theme.white,
			TextSize               = 10,
			AnchorPoint            = Vector2.new(1, 0.5),
			Position               = UDim2.new(1, xOff, 0.5, 0),
			Size                   = UDim2.fromOffset(width, 26),
			ZIndex                 = 17,
			Parent                 = parent,
		})
		corner(b, 6)
		stroke(b, 0.2, Theme.accentBright, 1)
		trackGlobal(b.MouseEnter:Connect(function()
			tween(b, 0.1, { BackgroundTransparency = 0.05 })
		end))
		trackGlobal(b.MouseLeave:Connect(function()
			tween(b, 0.1, { BackgroundTransparency = 0.25 })
		end))
		trackGlobal(b.MouseButton1Click:Connect(function()
			task.spawn(runLine, ("replay %d %d"):format(id, times))
		end))
		return b
	end

	function UI.renderRemoteLog()
		for _, c in rsList:GetChildren() do
			if c:IsA("Frame") then c:Destroy() end
		end
		if #State.remoteLog == 0 then
			local empty = make("TextLabel", {
				BackgroundTransparency = 1,
				Font                   = Enum.Font.Gotham,
				Text                   = "(no remote calls logged yet \u{2014} toggle SPY on, then do the quest once)",
				TextColor3             = Theme.dim,
				TextSize               = 11,
				TextXAlignment         = Enum.TextXAlignment.Center,
				Size                   = UDim2.new(1, -6, 0, 40),
				LayoutOrder            = 1,
				ZIndex                 = 15,
				Parent                 = rsList,
			})
			-- TextLabels inside rsList aren't Frame-type; they survive the next clear.
			-- Clean them up on next render by filtering TextLabels too:
			-- (handled by also destroying TextLabels at top of this function)
			return
		end
		-- show newest first
		local total = #State.remoteLog
		for i = total, 1, -1 do
			local entry = State.remoteLog[i]
			local order = total - i + 1
			local row = makeRow(rsList, 56, order)
			local idLbl = label(row,
				("#%d \u{00B7} %s \u{00B7} %s"):format(
					entry.id, entry.method,
					entry.remote and entry.remote.Parent and entry.remote.Name or "<gone>"),
				12, "bold", Theme.accentBright)
			idLbl.Size   = UDim2.new(1, -170, 0, 16)
			idLbl.ZIndex = 16
			local bodyLbl = label(row, entry.text or "", 10, nil, Theme.muted)
			bodyLbl.Font     = Enum.Font.Code
			bodyLbl.Position = UDim2.fromOffset(0, 20)
			bodyLbl.Size     = UDim2.new(1, -170, 0, 30)
			bodyLbl.ZIndex   = 16
			bodyLbl.TextWrapped = true
			bodyLbl.TextYAlignment = Enum.TextYAlignment.Top
			makeReplayBtn(row, "x5",     0, 36, entry.id, 5)
			makeReplayBtn(row, "REPLAY", -40, 84, entry.id, 1)
		end
	end

	-- Also wipe stray labels from the empty-state render:
	local baseRender = UI.renderRemoteLog
	function UI.renderRemoteLog()
		for _, c in rsList:GetChildren() do
			if c:IsA("Frame") or c:IsA("TextLabel") then c:Destroy() end
		end
		baseRender()
	end
	UI.__paintSpyBtn = paintSpyBtn
	paintSpyBtn()

	-- =================== CONSOLE PAGE ===================
	local pageCon = newPage()
	tabs.console.page = pageCon
	local conHeader = make("Frame", {
		BackgroundTransparency = 1,
		Size                   = UDim2.new(1, 0, 0, 32),
		ZIndex                 = 14,
		Parent                 = pageCon,
	})
	local conTitle = label(conHeader, "output log", 11, "semi", Theme.muted)
	conTitle.Size   = UDim2.new(1, -90, 1, 0)
	conTitle.ZIndex = 15
	local clearBtn = make("TextButton", {
		AutoButtonColor        = false,
		BackgroundColor3       = Color3.fromRGB(0, 0, 0),
		BackgroundTransparency = 0.4,
		BorderSizePixel        = 0,
		Font                   = Enum.Font.GothamBold,
		Text                   = "CLEAR",
		TextColor3             = Theme.muted,
		TextSize               = 10,
		AnchorPoint            = Vector2.new(1, 0.5),
		Position               = UDim2.new(1, 0, 0.5, 0),
		Size                   = UDim2.fromOffset(80, 24),
		ZIndex                 = 15,
		Parent                 = conHeader,
	})
	corner(clearBtn, 6)
	stroke(clearBtn, 0.4, Theme.stroke, 1)
	trackGlobal(clearBtn.MouseButton1Click:Connect(function()
		State.outputHistory = {}
		if UI.renderOutput then UI.renderOutput() end
	end))

	local output = make("ScrollingFrame", {
		AutomaticCanvasSize        = Enum.AutomaticSize.Y,
		BackgroundTransparency     = 1,
		BorderSizePixel            = 0,
		CanvasSize                 = UDim2.new(0, 0, 0, 0),
		ScrollBarThickness         = 3,
		ScrollBarImageColor3       = Theme.accent,
		ScrollBarImageTransparency = 0.3,
		ScrollingDirection         = Enum.ScrollingDirection.Y,
		Position                   = UDim2.fromOffset(0, 38),
		Size                       = UDim2.new(1, 0, 1, -38),
		ZIndex                     = 14,
		Parent                     = pageCon,
	})
	make("UIListLayout", {
		Padding   = UDim.new(0, 3),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent    = output,
	})
	padding(output, 4, 8, 0, 8)
	UI.Output = output

	local function colorOf(kind)
		if kind == "ok"   then return Theme.success end
		if kind == "warn" then return Theme.warn end
		if kind == "err"  then return Theme.danger end
		if kind == "cmd"  then return Theme.accentBright end
		return Theme.text
	end
	local function prefixOf(kind)
		if kind == "ok"   then return "\u{2713} " end
		if kind == "warn" then return "\u{26A0} " end
		if kind == "err"  then return "\u{00D7} " end
		if kind == "cmd"  then return "\u{203A} " end
		return "  "
	end

	renderOutput = function()
		for _, c in output:GetChildren() do
			if c:IsA("TextLabel") then c:Destroy() end
		end
		for i, entry in State.outputHistory do
			local l = make("TextLabel", {
				AutomaticSize          = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				BorderSizePixel        = 0,
				Font                   = Enum.Font.Code,
				Text                   = prefixOf(entry.kind) .. entry.text,
				TextColor3             = colorOf(entry.kind),
				TextSize               = 11,
				TextXAlignment         = Enum.TextXAlignment.Left,
				TextYAlignment         = Enum.TextYAlignment.Top,
				TextWrapped            = true,
				Size                   = UDim2.new(1, -4, 0, 14),
				LayoutOrder            = i,
				ZIndex                 = 15,
				Parent                 = output,
			})
		end
		task.defer(function()
			if output and output.Parent then
				output.CanvasPosition = Vector2.new(0, 1e6)
			end
		end)
	end
	UI.renderOutput = renderOutput

	-- =================== BOTTOM INPUT BAR ===================
	local bottom = make("Frame", {
		BackgroundColor3       = Color3.fromRGB(0, 0, 0),
		BackgroundTransparency = 0.45,
		BorderSizePixel        = 0,
		Position               = UDim2.new(0, 0, 1, -54),
		Size                   = UDim2.new(1, 0, 0, 54),
		ZIndex                 = 12,
		Parent                 = root,
	})
	padding(bottom, 16, 16, 10, 10)
	local prefixBubble = make("Frame", {
		BackgroundColor3       = Theme.accentDeep,
		BackgroundTransparency = 0.4,
		BorderSizePixel        = 0,
		Size                   = UDim2.fromOffset(34, 34),
		ZIndex                 = 13,
		Parent                 = bottom,
	})
	corner(prefixBubble, 8)
	stroke(prefixBubble, 0.3, Theme.accent, 1)
	local prefixLabel = label(prefixBubble, State.prefix, 14, "bold", Theme.white)
	prefixLabel.TextXAlignment = Enum.TextXAlignment.Center
	prefixLabel.Size           = UDim2.new(1, 0, 1, 0)
	prefixLabel.ZIndex         = 14
	UI.PrefixLabel = prefixLabel

	local inputFrame = make("Frame", {
		BackgroundColor3       = Color3.fromRGB(0, 0, 0),
		BackgroundTransparency = 0.3,
		BorderSizePixel        = 0,
		Position               = UDim2.fromOffset(42, 0),
		Size                   = UDim2.new(1, -94, 0, 34),
		ZIndex                 = 13,
		Parent                 = bottom,
	})
	corner(inputFrame, 8)
	local inputStroke = stroke(inputFrame, 0.4, Theme.stroke, 1)
	padding(inputFrame, 12, 12, 0, 0)
	local inputBox = make("TextBox", {
		BackgroundTransparency = 1,
		BorderSizePixel        = 0,
		ClearTextOnFocus       = false,
		Font                   = Enum.Font.Code,
		PlaceholderColor3      = Theme.dim,
		PlaceholderText        = "type a command (or click one on the left)...",
		Text                   = "",
		TextColor3             = Theme.text,
		TextSize               = 12,
		TextXAlignment         = Enum.TextXAlignment.Left,
		Size                   = UDim2.new(1, 0, 1, 0),
		ZIndex                 = 14,
		Parent                 = inputFrame,
	})
	UI.Input = inputBox
	trackGlobal(inputBox.Focused:Connect(function()
		tween(inputStroke, 0.1, { Color = Theme.accentBright, Transparency = 0.1 })
	end))
	trackGlobal(inputBox.FocusLost:Connect(function(enter)
		tween(inputStroke, 0.1, { Color = Theme.stroke, Transparency = 0.4 })
		if enter then
			local text = inputBox.Text
			if text and text ~= "" then
				table.insert(State.commandHistory, text)
				if #State.commandHistory > 100 then
					table.remove(State.commandHistory, 1)
				end
				State.historyIndex = 0
				inputBox.Text = ""
				pushOutput("cmd", text)
				task.spawn(runLine, text)
			end
		end
	end))
	local runAll = make("TextButton", {
		AutoButtonColor        = false,
		BackgroundColor3       = Theme.accentDeep,
		BackgroundTransparency = 0.2,
		BorderSizePixel        = 0,
		Font                   = Enum.Font.GothamBold,
		Text                   = "RUN",
		TextColor3             = Theme.white,
		TextSize               = 11,
		AnchorPoint            = Vector2.new(1, 0),
		Position               = UDim2.new(1, 0, 0, 0),
		Size                   = UDim2.fromOffset(44, 34),
		ZIndex                 = 13,
		Parent                 = bottom,
	})
	corner(runAll, 8)
	stroke(runAll, 0.2, Theme.accentBright, 1)
	trackGlobal(runAll.MouseEnter:Connect(function()
		tween(runAll, 0.1, { BackgroundTransparency = 0.05 })
	end))
	trackGlobal(runAll.MouseLeave:Connect(function()
		tween(runAll, 0.1, { BackgroundTransparency = 0.2 })
	end))
	trackGlobal(runAll.MouseButton1Click:Connect(function()
		local text = inputBox.Text
		if text and text ~= "" then
			table.insert(State.commandHistory, text)
			State.historyIndex = 0
			inputBox.Text = ""
			pushOutput("cmd", text)
			task.spawn(runLine, text)
		end
	end))

	-- Command history (Up / Down) ----------------------------------------
	trackGlobal(UIS.InputBegan:Connect(function(input, gp)
		if not inputBox:IsFocused() then return end
		if input.KeyCode == Enum.KeyCode.Up then
			if #State.commandHistory == 0 then return end
			State.historyIndex = math.min(State.historyIndex + 1, #State.commandHistory)
			local idx = #State.commandHistory - State.historyIndex + 1
			inputBox.Text = State.commandHistory[idx] or ""
			inputBox.CursorPosition = #inputBox.Text + 1
		elseif input.KeyCode == Enum.KeyCode.Down then
			if #State.commandHistory == 0 then return end
			State.historyIndex = math.max(0, State.historyIndex - 1)
			if State.historyIndex == 0 then
				inputBox.Text = ""
			else
				local idx = #State.commandHistory - State.historyIndex + 1
				inputBox.Text = State.commandHistory[idx] or ""
			end
			inputBox.CursorPosition = #inputBox.Text + 1
		end
	end))

	-- =================== FLOATING HUD CHIP STRIP ===================
	local hud = make("Frame", {
		AnchorPoint            = Vector2.new(0.5, 0),
		BackgroundColor3       = Color3.fromRGB(0, 0, 0),
		BackgroundTransparency = 0.5,
		BorderSizePixel        = 0,
		Position               = UDim2.new(0.5, 0, 0, 58),
		Size                   = UDim2.new(0, 0, 0, 24),
		AutomaticSize          = Enum.AutomaticSize.X,
		Visible                = false,
		ZIndex                 = 50,
		Parent                 = gui,
	})
	corner(hud, 10)
	stroke(hud, 0.3, Theme.accent, 1)
	padding(hud, 10, 10, 2, 2)
	make("UIListLayout", {
		FillDirection     = Enum.FillDirection.Horizontal,
		Padding           = UDim.new(0, 8),
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Parent            = hud,
	})
	UI.hudStrip = hud

	renderHud = function()
		for _, c in hud:GetChildren() do
			if c:IsA("TextLabel") then c:Destroy() end
		end
		local any = false
		for _, def in TOGGLE_LIST do
			if State.toggles[def.key] then
				any = true
				local chipLbl = make("TextLabel", {
					AutomaticSize          = Enum.AutomaticSize.X,
					BackgroundTransparency = 1,
					Font                   = Enum.Font.GothamSemibold,
					Text                   = def.text:lower(),
					TextColor3             = Theme.accentBright,
					TextSize               = 11,
					Size                   = UDim2.new(0, 0, 1, 0),
					ZIndex                 = 51,
					Parent                 = hud,
				})
			end
		end
		hud.Visible = any
		for key, widget in pairs(toggleWidgets) do
			if widget.sw and widget.dot then
				paintSwitch(widget.sw, widget.dot, State.toggles[key] == true)
			end
		end
	end
	UI.renderHud = renderHud

	-- =================== MINIMIZE / CLOSE ===================
	local function setMinimized(on)
		State.minimized = on
		if on then
			root.Visible = false
			chip.Visible = true
			if UI.Blur then tween(UI.Blur, 0.2, { Size = 0 }) end
		else
			root.Visible = true
			chip.Visible = false
			if UI.Blur then tween(UI.Blur, 0.3, { Size = 8 }) end
		end
	end
	trackGlobal(minBtn.MouseButton1Click:Connect(function() setMinimized(true) end))
	trackGlobal(chip.MouseButton1Click:Connect(function() setMinimized(false) end))

	function UI.setVisible(v)
		State.uiVisible = v
		gui.Enabled = v
		if v then
			if UI.Blur then tween(UI.Blur, 0.3, { Size = State.minimized and 0 or 8 }) end
		else
			if UI.Blur then tween(UI.Blur, 0.2, { Size = 0 }) end
		end
	end
	trackGlobal(closeBtn.MouseButton1Click:Connect(function()
		UI.setVisible(false)
	end))

	-- Initial paint + first tab ------------------------------------------
	renderCommands()
	renderKeybinds()
	renderOutput()
	renderHud()
	showTab("commands")

	if UI.Blur then tween(UI.Blur, 0.5, { Size = 8 }) end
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
		-- Keybind-capture mode: steal the first key for the pending chip.
		if UI.consumeKey and UI.consumeKey(i.KeyCode) then return end
		if gp then return end
		-- UI toggle
		if i.KeyCode == State.toggleKey then
			if UI.Gui then UI.setVisible(not State.uiVisible) end
			return
		end
		-- modifier alone -> not a bound key
		if UI.isModifierKC and UI.isModifierKC(i.KeyCode) then return end
		-- Chord lookup (Ctrl/Shift/Alt+Key) then fall back to bare key
		local chord = UI.buildChord and UI.buildChord(i.KeyCode)
		if chord and State.keybinds[chord] then
			task.spawn(runLine, State.keybinds[chord])
			return
		end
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
