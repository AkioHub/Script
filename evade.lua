-- // AkioHub — Evade Companion (v5.5)
-- // Single-file Instance.new | Glassmorphism Dark Monochrome | Direct API UserData + Timer v5.4 + Shader FX + Hub 4-Tab

local env = (type(getgenv) == "function" and getgenv()) or _G
local STATE_KEY = "_EvadeWebhookState"
local RUN_ID_KEY = "_EvadeWebhookRunId"
local userCfg = (type(env.EvadeWebhookConfig) == "table" and env.EvadeWebhookConfig) or {}

local existingState = env[STATE_KEY]
local isReExecute = (existingState ~= nil)
if existingState and type(existingState.cleanup) == "function" then
	pcall(existingState.cleanup)
elseif type(env._EvadeWebhookCleanup) == "function" then
	pcall(env._EvadeWebhookCleanup)
end

local myRunId = (tonumber(env[RUN_ID_KEY]) or 0) + 1
env[RUN_ID_KEY] = myRunId

local state = {
	running = true,
	runId = myRunId,
	version = "5.5",
	startedAt = os.clock(),
	connections = {},
	toastGui = nil,
	timerGui = nil,
	shaderGui = nil,
	hubGui = nil,
	restoreShader = nil,
	cleanup = nil,
	notify = nil,
}
env[STATE_KEY] = state

local function isAlive()
	return state.running and env[STATE_KEY] == state and env[RUN_ID_KEY] == myRunId
end
local function addConnection(c)
	if c then table.insert(state.connections, c) end
	return c
end
local function log(...) print("[AkioHub]", ...) end
local function warnLog(...) warn("[AkioHub]", ...) end

state.cleanup = function()
	state.running = false
	if type(state.restoreShader) == "function" then
		pcall(state.restoreShader)
		state.restoreShader = nil
	end
	for _, c in ipairs(state.connections) do pcall(function() c:Disconnect() end) end
	table.clear(state.connections)
	for _, g in ipairs({ state.toastGui, state.timerGui, state.shaderGui, state.hubGui }) do
		if g then pcall(function() g:Destroy() end) end
	end
	state.toastGui, state.timerGui, state.shaderGui, state.hubGui = nil, nil, nil, nil
	if env[STATE_KEY] == state then env[STATE_KEY] = nil end
	log("Cleanup run #" .. tostring(myRunId) .. " selesai.")
end
env._EvadeWebhookCleanup = state.cleanup

local toastToken = 0
local okBoot, bootErr = xpcall(function()
	if not game:IsLoaded() then game.Loaded:Wait() end
	if not isAlive() then return end

	local Players = game:GetService("Players")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local HttpService = game:GetService("HttpService")
	local TweenService = game:GetService("TweenService")
	local UserInputService = game:GetService("UserInputService")
	local RunService = game:GetService("RunService")
	local Lighting = game:GetService("Lighting")
	local TeleportService = game:GetService("TeleportService")

	while not Players.LocalPlayer do
		if not isAlive() then return end
		task.wait(0.2)
	end
	local LocalPlayer = Players.LocalPlayer
	local PlayerGui = LocalPlayer:WaitForChild("PlayerGui", 15)
	if not PlayerGui or not isAlive() then error("PlayerGui tidak tersedia.") end

	local uCol = (type(userCfg.Colors) == "table" and userCfg.Colors) or {}
	local uShd = (type(userCfg.Shader) == "table" and userCfg.Shader) or {}
	local uHub = (type(userCfg.Hub) == "table" and userCfg.Hub) or {}

	local CONFIG = {
		WebhookURL = userCfg.WebhookURL or env.EvadeWebhook or "",
		TestOnStart = (userCfg.TestOnStart ~= false),
		ShowGameNotif = (userCfg.ShowGameNotif ~= false),
		ShowTimerGui = (userCfg.ShowTimerGui ~= false),
		ShowShaderBtn = (userCfg.ShowShaderBtn ~= false),
		ShowHubBtn = (userCfg.ShowHubBtn ~= false),
		TimerUpdateInterval = tonumber(userCfg.TimerUpdateInterval) or 0.5,
		TimerOffsetSeconds = tonumber(userCfg.TimerOffsetSeconds) or 0,
		DebugMode = (userCfg.DebugMode == true),
		CooldownSeconds = tonumber(userCfg.CooldownSeconds) or 20,
		MinRoundSeconds = tonumber(userCfg.MinRoundSeconds) or 15,
		RewardWaitSeconds = tonumber(userCfg.RewardWaitSeconds) or 2.5,
		ExpGraceSeconds = tonumber(userCfg.ExpGraceSeconds) or 3.5,
		MaskStyle = userCfg.MaskStyle or "edge",
		EventCurrency = userCfg.EventCurrency or "Tickets",
		PayloadMode = userCfg.PayloadMode or "Detailed", -- "Detailed" | "Compact"
		QuietMode = (userCfg.QuietMode == true),
		MuteWebhook = (userCfg.MuteWebhook == true),
		MilestoneLevelUp = (userCfg.MilestoneLevelUp ~= false),
		MilestoneStreak = tonumber(userCfg.MilestoneStreak) or 10,
		GoalExp = tonumber(uHub.GoalExp) or 50000,
		GoalRounds = tonumber(uHub.GoalRounds) or 10,
		AntiIdle = (uHub.AntiIdle == true),
		FpsGuard = (uHub.FpsGuard ~= false),
		Colors = {
			Running = uCol.Running or 0x34D399,
			Round = uCol.Round or 0xD4D4D8,
			LevelUp = uCol.LevelUp or 0xF5C542,
		},
		Shader = {
			AutoEnable = (uShd.AutoEnable == true),
			FloorGloss = uShd.FloorGloss or "Kaca",
			FloorFilter = uShd.FloorFilter or "All", -- "All" | "StudConcrete" | "NoProps"
			AvatarMirror = (uShd.AvatarMirror ~= false),
			MirrorOpacity = tonumber(uShd.MirrorOpacity) or 0.56,
			SkyPreset = uShd.SkyPreset or "Cerah",
			Weather = uShd.Weather or "Cerah",
			BlurLevel = uShd.BlurLevel or "Sedang",
			ClockTime = tonumber(uShd.ClockTime) or 14.5,
		},
	}

	local function findModule(parts)
		local cur = ReplicatedStorage
		for _, p in ipairs(parts) do
			if not cur then return nil end
			cur = cur:FindFirstChild(p)
		end
		return cur
	end
	local function safeRequire(parts)
		local m = findModule(parts)
		if not m or not m:IsA("ModuleScript") then return nil end
		local ok, res = pcall(require, m)
		return (ok and type(res) == "table") and res or nil
	end

	local MODS = {
		Progression = safeRequire({ "Client", "Services", "UserData", "Progression" }),
		Currency = safeRequire({ "Client", "Services", "UserData", "Currency" }),
		Counters = safeRequire({ "Client", "Services", "UserData", "Counters" }),
		Event = safeRequire({ "Client", "Services", "UserData", "Event" }),
		Multipliers = safeRequire({ "Client", "Services", "UserData", "Multipliers" }),
	}

	local PATHS = {
		Level = { "HomePage", "Root", "Bottom", "Level", "Level" },
		Experience = { "HomePage", "Root", "Bottom", "Level", "Experience" },
		Tokens = { "HomePage", "Root", "Bottom", "Left", "Tokens", "Pill", "Body", "Amount" },
		TokensFallback = { "ShopPage", "Currencies", "Tokens", "Pill", "Body", "Amount" },
		Points = { "HomePage", "Root", "Bottom", "Left", "Points", "Pill", "Body", "Amount" },
		PointsFallback = { "ShopPage", "Currencies", "Points", "Pill", "Body", "Amount" },
		Tickets = { "HomePage", "Root", "Bottom", "Left", "Tickets", "Pill", "Body", "Amount" },
		Vouchers = { "HomePage", "Root", "Bottom", "Left", "Vouchers", "Pill", "Body", "Amount" },
		Survivals = { "HomePage", "Root", "Bottom", "Left", "Survivals", "Pill", "Body", "Amount" },
		Streak = { "HomePage", "Root", "Bottom", "Left", "StreakRow", "Streak", "Pill", "Body", "Amount" },
		Version = { "Menu", "Version" },
		IntermissionAbout = { "Menu", "IntermissionTimer", "RoundTimer", "About" },
		IntermissionTimer = { "Menu", "IntermissionTimer", "RoundTimer", "Timer" },
		SpectateAbout = { "Menu", "Views", "Spectate", "Top", "RoundTimer", "About" },
		SpectateTimer = { "Menu", "Views", "Spectate", "Top", "RoundTimer", "Timer" },
		HudRoundAbout = { "GameHud", "Round", "RoundTimer", "RoundTimer", "About" },
		HudRoundTimer = { "GameHud", "Round", "RoundTimer", "RoundTimer", "Timer" },
		HudIngameTimer = { "GameHud", "Round", "RoundTimer", "IngameRoundTimer", "Timer" },
		NormalRoundTitle = { "GameHud", "Round", "NormalRound", "Title" },
		SpecialRoundTitle = { "GameHud", "Round", "SpecialRound", "Title" },
		VoteActiveRemaining = { "Shared", "Popups", "VoteActive", "Top", "Countdown", "Remaining" },
		VoteRemaining = { "Shared", "Popups", "Vote", "Countdown", "Remaining" },
	}

	local lastSentTime, roundStartTime, notInRoundTime, lastWatcherTick = 0, os.clock(), 0, 0
	local roundActive, processingRoundEnd = false, false
	local lastReportedStats, lastKnownTickets, lastRoundSig = nil, nil, nil
	local lastWebhookStatus = "READY"
	local lastTimerDiag = { phase = "IDLE", sec = nil, src = "-" }
	local cachedRoundTimerLbl, cachedInterTimerLbl, lastTimerScanAt = nil, nil, 0
	local voteTrack = { lastSec = nil, lastChangeAt = 0, everTicked = false }
	local timerState = { phase = "IDLE", maxSec = 0, lastSec = nil, lastSyncAt = 0, collapsed = false }
	local bookmarks = {} -- { name = CFrame }
	local webhookQueue, queueBusy = {}, false

	local session = {
		rounds = 0, expEarned = 0, tokensEarned = 0,
		ticketsEarned = 0, pointsEarned = 0, survivalsEarned = 0,
		totalRoundSec = 0, lastStreakMilestone = 0,
	}

	local function getHttpRequest()
		return request or http_request or (http and http.request) or (syn and syn.request) or (fluxus and fluxus.request)
	end

	local function mountGui(gui)
		local mounted = false
		if type(gethui) == "function" then
			local ok, hui = pcall(gethui)
			if ok and typeof(hui) == "Instance" then mounted = pcall(function() gui.Parent = hui end) end
		end
		if not mounted then
			local okC, core = pcall(function() return game:GetService("CoreGui") end)
			if okC and core then mounted = pcall(function() gui.Parent = core end) end
		end
		if not mounted then gui.Parent = PlayerGui end
	end

	local ACCENTS = {
		active = Color3.fromRGB(52, 211, 153), reload = Color3.fromRGB(96, 165, 250),
		success = Color3.fromRGB(52, 211, 153), round = Color3.fromRGB(229, 231, 235),
		levelup = Color3.fromRGB(245, 197, 66), error = Color3.fromRGB(248, 113, 113),
	}
	local BADGES = { active = "LIVE", reload = "RLD", success = "SENT", round = "DONE", levelup = "LVL+", error = "ERR" }
	local PHASE_META = {
		INTERMISSION = { label = "INTERMISSION", color = Color3.fromRGB(245, 197, 66) },
		ROUND = { label = "ROUND AKTIF", color = Color3.fromRGB(52, 211, 153) },
		SPECIAL = { label = "SPECIAL ROUND", color = Color3.fromRGB(248, 113, 113) },
		IDLE = { label = "LOBBY / MENU", color = Color3.fromRGB(161, 161, 170) },
	}

	local function ensureToastGui()
		if state.toastGui and state.toastGui.Parent then return state.toastGui end
		local gui = Instance.new("ScreenGui")
		gui.Name = "AkioHubToastUI"
		gui.ResetOnSpawn = false; gui.IgnoreGuiInset = true; gui.DisplayOrder = 1003
		mountGui(gui)
		state.toastGui = gui
		return gui
	end

	local function showToast(kind, title, subtitle, duration)
		if not CONFIG.ShowGameNotif or not isAlive() then return end
		duration = duration or 3.2
		task.spawn(function()
			pcall(function()
				local gui = ensureToastGui()
				for _, ch in ipairs(gui:GetChildren()) do ch:Destroy() end
				toastToken = toastToken + 1
				local myT = toastToken
				local cam = workspace.CurrentCamera
				local w = math.clamp(((cam and cam.ViewportSize.X) or 800) - 36, 220, 310)
				local acc = ACCENTS[kind] or ACCENTS.round
				local card = Instance.new("Frame")
				card.AnchorPoint = Vector2.new(0.5, 0); card.Size = UDim2.new(0, w, 0, 48)
				card.Position = UDim2.new(0.5, 0, 0, 56); card.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
				card.BackgroundTransparency = 0.12; card.BorderSizePixel = 0; card.Parent = gui
				Instance.new("UICorner", card).CornerRadius = UDim.new(0, 14)
				local st = Instance.new("UIStroke"); st.Color = Color3.fromRGB(255, 255, 255); st.Transparency = 0.86; st.Parent = card
				local dot = Instance.new("Frame"); dot.AnchorPoint = Vector2.new(0, 0.5); dot.Size = UDim2.new(0, 7, 0, 7)
				dot.Position = UDim2.new(0, 13, 0.5, 0); dot.BackgroundColor3 = acc; dot.BorderSizePixel = 0; dot.Parent = card
				Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)
				local tl = Instance.new("TextLabel"); tl.Size = UDim2.new(1, -86, 0, 16); tl.Position = UDim2.new(0, 28, 0, 8)
				tl.BackgroundTransparency = 1; tl.Font = Enum.Font.GothamBold; tl.Text = tostring(title); tl.TextSize = 12
				tl.TextColor3 = Color3.fromRGB(244, 244, 246); tl.TextXAlignment = Enum.TextXAlignment.Left; tl.Parent = card
				local sl = Instance.new("TextLabel"); sl.Size = UDim2.new(1, -86, 0, 14); sl.Position = UDim2.new(0, 28, 0, 25)
				sl.BackgroundTransparency = 1; sl.Font = Enum.Font.GothamMedium; sl.Text = tostring(subtitle or ""); sl.TextSize = 10
				sl.TextColor3 = Color3.fromRGB(161, 161, 170); sl.TextXAlignment = Enum.TextXAlignment.Left; sl.Parent = card
				local bl = Instance.new("TextLabel"); bl.AnchorPoint = Vector2.new(1, 0.5); bl.Size = UDim2.new(0, 42, 0, 20)
				bl.Position = UDim2.new(1, -10, 0.5, 0); bl.BackgroundColor3 = Color3.fromRGB(255, 255, 255); bl.BackgroundTransparency = 0.9
				bl.Font = Enum.Font.GothamBold; bl.Text = BADGES[kind] or "INFO"; bl.TextSize = 9; bl.TextColor3 = acc; bl.Parent = card
				Instance.new("UICorner", bl).CornerRadius = UDim.new(0, 6)
				task.wait(duration)
				if myT == toastToken and card.Parent then card:Destroy() end
			end)
		end)
	end
	state.notify = showToast

	local function findByPath(root, parts)
		local cur = root
		for _, p in ipairs(parts) do if not cur then return nil end; cur = cur:FindFirstChild(p) end
		return cur
	end
	local function getShortPath(obj)
		if not obj then return "nil" end
		local a, c = {}, obj
		while c and c ~= PlayerGui and c ~= game do table.insert(a, 1, c.Name); c = c.Parent end
		return table.concat(a, ".")
	end
	local function stripRichText(s) return type(s) == "string" and (s:gsub("<[^>]->", "")) or "" end
	local function getTextLabel(parts)
		local i = findByPath(PlayerGui, parts)
		return (i and (i:IsA("TextLabel") or i:IsA("TextButton"))) and i or nil
	end
	local function getText(parts, fb)
		local l = getTextLabel(parts)
		if l and stripRichText(l.Text) ~= "" then return stripRichText(l.Text) end
		if fb then l = getTextLabel(fb); if l and stripRichText(l.Text) ~= "" then return stripRichText(l.Text) end end
		return nil
	end
	local function isVisibleNow(obj)
		if not obj or not obj.Parent then return false end
		local c = obj
		while c and c ~= PlayerGui do
			if c:IsA("ScreenGui") then return c.Enabled elseif c:IsA("GuiObject") and not c.Visible then return false end
			c = c.Parent
		end
		return false
	end
	local function parseNumber(raw)
		if type(raw) == "number" then return math.floor(raw + 0.5) end
		if type(raw) ~= "string" then return nil end
		local cl = stripRichText(raw):gsub(",", "")
		local ns, sfx = cl:match("(%d+%.?%d*)%s*([KkMmBb])%f[^%a]")
		if not ns then ns, sfx = cl:match("(%d+%.?%d*)"), "" end
		local n = tonumber(ns); if not n then return nil end
		sfx = string.lower(sfx or "")
		if sfx == "k" then n *= 1e3 elseif sfx == "m" then n *= 1e6 elseif sfx == "b" then n *= 1e9 end
		return math.floor(n + 0.5)
	end
	local function parseExpPair(raw)
		if type(raw) ~= "string" then return nil, nil end
		local cl = stripRichText(raw)
		if cl:match("%d+:%d+") then return nil, nil end
		local a, b = cl:match("([%d,%.]+[KkMmBb]?)%s*/%s*([%d,%.]+[KkMmBb]?)")
		local c, m = parseNumber(a), parseNumber(b)
		return (c and m and m > 0 and c >= 0) and c or nil, m
	end
	local function parseTimerSeconds(raw, allowBare)
		if type(raw) ~= "string" then return nil end
		local cl = stripRichText(raw); if cl == "" then return nil end
		local h, m, s = cl:match("(%d+):(%d+):(%d+)")
		if h then local t = tonumber(h)*3600+tonumber(m)*60+tonumber(s); return t <= 3600 and t or nil end
		local m2, s2 = cl:match("(%d+):(%d+)")
		if m2 then local t = tonumber(m2)*60+tonumber(s2); return (tonumber(s2)<60 and t<=3600) and t or nil end
		local su = cl:match("^%s*(%d+%.?%d*)%s*[sS]%s*$")
		if su then return math.clamp(math.floor(tonumber(su)+0.5), 0, 3600) end
		if allowBare then local so = cl:match("^%s*(%d+)%s*$"); if so then return math.clamp(tonumber(so), 0, 900) end end
		return nil
	end
	local function formatNumber(n)
		if n == nil then return "N/A" end
		local sign = n < 0 and "-" or ""
		return sign .. tostring(math.floor(math.abs(n))):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
	end
	local function formatDelta(n)
		if n == nil then return "N/A" end
		return n > 0 and ("+" .. formatNumber(n)) or (n < 0 and (formatNumber(n) .. " (pakai)") or "+0")
	end
	local function formatDuration(sec)
		if not sec or sec < 0 then return "—" end
		sec = math.floor(sec + 0.5)
		local m, s = math.floor(sec/60), sec%60
		return m >= 60 and string.format("%dj %02dm %02ds", math.floor(m/60), m%60, s) or string.format("%02dm %02ds", m, s)
	end
	local function formatCountdown(sec)
		if sec == nil or sec < 0 then return "--:--" end
		sec = math.max(0, math.floor(sec + 0.5))
		return string.format("%02d:%02d", math.floor(sec/60), sec%60)
	end
	local function formatShortRemaining(sec)
		if sec == nil or sec < 0 then return "—" end
		sec = math.max(0, math.floor(sec + 0.5))
		return sec >= 60 and string.format("%dm %ds", math.floor(sec/60), sec%60) or (sec .. "s")
	end
	local function buildProgressBar(cur, mx, w)
		w = w or 10
		if not cur or not mx or mx <= 0 then return "`" .. string.rep("▱", w) .. "` **N/A**" end
		local r = math.clamp(cur/mx, 0, 1)
		local f = math.floor(r*w + 0.5)
		return "`" .. string.rep("▰", f) .. string.rep("▱", w-f) .. "` **" .. string.format("%.1f%%", r*100) .. "**"
	end
	local function censorDisplayName(raw)
		if type(raw) ~= "string" or raw == "" then return "***" end
		if CONFIG.MaskStyle == "full" then return "******" end
		local words = {}
		for word in raw:gmatch("%S+") do
			local wc = {}; for _, code in utf8.codes(word) do table.insert(wc, utf8.char(code)) end
			local n = #wc
			table.insert(words, n <= 2 and string.rep("*", n) or (wc[1] .. string.rep("*", n-2) .. wc[n]))
		end
		return table.concat(words, " ")
	end

	-- // UserData Reader
	local function callMod(m, fn, ...)
		if not m or type(m[fn]) ~= "function" then return false, nil end
		return pcall(m[fn], ...)
	end
	local function lookupCI(t, keys)
		if type(t) ~= "table" then return nil end
		for _, w in ipairs(keys) do
			local wl = w:lower()
			for k, v in pairs(t) do if type(v) == "number" and tostring(k):lower() == wl then return v end end
		end
		return nil
	end
	local function readStats()
		local s = { dataSource = "UI" }
		if MODS.Progression then
			local ok, pt = callMod(MODS.Progression, "Get")
			if ok and type(pt) == "table" then s.level, s.expCur, s.dataSource = pt.Level, pt.XP, "API" end
			local okR, req = callMod(MODS.Progression, "RequiredXP"); if okR and type(req) == "number" then s.expMax = req end
			local okN, nxt = callMod(MODS.Progression, "XPToNextLevel"); if okN and type(nxt) == "number" then s.xpToNext = nxt end
		end
		if MODS.Currency then
			local ok, ct = callMod(MODS.Currency, "All")
			if ok and type(ct) == "table" then
				s.tokens = lookupCI(ct, { "Tokens", "Cash" })
				s.points = lookupCI(ct, { "Points" })
				s.tickets = lookupCI(ct, { "Tickets", "Stars", "WinterStars", "EventCurrency" })
			end
		end
		if MODS.Counters then
			local ok, cnt = callMod(MODS.Counters, "All")
			if ok and type(cnt) == "table" then s.survivals, s.streak = lookupCI(cnt, { "Survivals" }), lookupCI(cnt, { "Streak" }) end
		end
		if MODS.Event then
			local okT, tier = callMod(MODS.Event, "GetProgressTier"); if okT and type(tier) == "number" then s.eventTier = tier end
		end
		if MODS.Multipliers then
			local okM, mt = callMod(MODS.Multipliers, "GetAll")
			if okM and type(mt) == "table" then
				if type(mt.Experience) == "table" then s.expMult = mt.Experience.total end
				if type(mt.Tokens) == "table" then s.tokensMult = mt.Tokens.total end
			end
		end
		if not s.expCur or not s.expMax then
			local c, m = parseExpPair(getText(PATHS.Experience))
			s.expCur, s.expMax = s.expCur or c, s.expMax or m
		end
		s.level = s.level or parseNumber(getText(PATHS.Level))
		s.tokens = s.tokens or parseNumber(getText(PATHS.Tokens, PATHS.TokensFallback))
		s.points = s.points or parseNumber(getText(PATHS.Points, PATHS.PointsFallback))
		local uit = parseNumber(getText(PATHS.Tickets))
		if s.tickets == nil or (s.tickets == 0 and uit and uit > 0) then s.tickets = uit end
		if s.tickets == 0 and (lastKnownTickets or 0) > 0 and uit == nil then s.tickets = lastKnownTickets elseif s.tickets ~= nil then lastKnownTickets = s.tickets end
		s.survivals = s.survivals or parseNumber(getText(PATHS.Survivals))
		s.streak = s.streak or parseNumber(getText(PATHS.Streak))
		local vr = getText(PATHS.Version); s.version = vr and (vr:match("([%d%.]+)") or vr) or nil
		return s
	end

	local function computeDelta(b, a)
		local d = { prevLevel = b and b.level, leveledUp = false }
		if not b or not a then return d end
		if b.tokens and a.tokens then d.tokens = a.tokens - b.tokens end
		if b.points and a.points then d.points = a.points - b.points end
		if b.tickets and a.tickets then d.tickets = a.tickets - b.tickets end
		if b.survivals and a.survivals then d.survivals = a.survivals - b.survivals end
		if b.level and a.level and a.level > b.level then
			d.leveledUp = true
			if (a.level - b.level == 1) and b.expCur and b.expMax and a.expCur then d.exp = (b.expMax - b.expCur) + a.expCur end
		elseif b.expCur and a.expCur then d.exp = a.expCur - b.expCur end
		return d
	end
	local function hasAnyChange(b, a)
		if not b or not a then return false end
		return (b.level ~= a.level) or (b.expCur ~= a.expCur) or (b.tokens ~= a.tokens) or (b.tickets ~= a.tickets) or (b.survivals ~= a.survivals)
	end
	local function hasAnyPositiveDelta(d)
		return d and (d.leveledUp or (d.exp and d.exp > 0) or (d.tokens and d.tokens > 0) or (d.tickets and d.tickets > 0) or (d.points and d.points > 0) or (d.survivals and d.survivals > 0))
	end

	-- // Strict Smart Timer v5.4 + Offset
	local IGNORE_TIMER_PATH = {
		"evadephasetimerui", "akiohubtoastui", "akiohubshaderui", "akiohubpanelui",
		"chat", "leaderboard", "rewards", "overview", "safespot", "fallen", "downed",
		"respawn", "specialround", "shop", "inventory", "eventpage", "homepage", "vote",
	}
	local function isBadTimerPath(lp, phase)
		if phase ~= "INTERMISSION" and lp:find("intermission", 1, true) then return true end
		for _, b in ipairs(IGNORE_TIMER_PATH) do if lp:find(b, 1, true) then return true end end
		return false
	end
	local function extractTimerFromNode(node)
		if not node or not node.Parent then return nil, nil end
		if node:IsA("TextLabel") or node:IsA("TextButton") then
			local sec = parseTimerSeconds(node.Text, false)
			return sec, sec and node or nil
		end
		for _, d in ipairs(node:GetDescendants()) do
			if d:IsA("TextLabel") or d:IsA("TextButton") then
				local sec = parseTimerSeconds(d.Text, false)
				if sec and sec > 0 then return sec, d end
			end
		end
		return nil, nil
	end
	local function pickVisibleTimerNodes(...)
		for _, node in ipairs({ ... }) do
			if node and isVisibleNow(node) then
				local sec, lbl = extractTimerFromNode(node)
				if sec and sec > 0 then return sec, lbl end
			end
		end
		return nil, nil
	end
	local function readVoteRemainingTimer(maxAllowed)
		for _, item in ipairs({
			{ PATHS.VoteActiveRemaining, "VoteActive.Remaining" },
			{ PATHS.VoteRemaining, "Vote.Remaining" },
		}) do
			local lbl = getTextLabel(item[1])
			if lbl then
				local s = parseTimerSeconds(lbl.Text, false)
				if s and s > 0 and s <= maxAllowed then
					if voteTrack.lastSec ~= nil and s ~= voteTrack.lastSec then voteTrack.everTicked = true end
					voteTrack.lastSec = s
					return s, item[2]
				end
			end
		end
		return nil, nil
	end
	local function scanGuiForTimer(phase)
		local gh, mn = PlayerGui:FindFirstChild("GameHud"), PlayerGui:FindFirstChild("Menu")
		local conts = {}
		if phase == "INTERMISSION" then
			local im = mn and mn:FindFirstChild("IntermissionTimer"); if im then table.insert(conts, im) end
		else
			if gh then table.insert(conts, gh) end
			local sp = mn and mn:FindFirstChild("Views") and mn.Views:FindFirstChild("Spectate"); if sp then table.insert(conts, sp) end
		end
		local bestSec, bestLbl, bestScore = nil, nil, -1
		for _, c in ipairs(conts) do
			local ok, descs = pcall(function() return c:GetDescendants() end)
			if ok and descs then
				for _, o in ipairs(descs) do
					if (o:IsA("TextLabel") or o:IsA("TextButton")) and isVisibleNow(o) then
						local lp = getShortPath(o):lower()
						if not isBadTimerPath(lp, phase) then
							local sec = parseTimerSeconds(o.Text, false)
							if sec and sec > 0 and sec <= 1200 then
								local sc = 100 + (o.Text:find(":", 1, true) and 60 or 0) + (lp:find("ingameround", 1, true) and 50 or 0)
								if sc > bestScore then bestScore, bestSec, bestLbl = sc, sec, o end
							end
						end
					end
				end
			end
		end
		return bestSec, bestLbl
	end

	local function readRoundState()
		local interAbout = getTextLabel(PATHS.IntermissionAbout)
		local interTimer = findByPath(PlayerGui, PATHS.IntermissionTimer)
		local specAbout = getTextLabel(PATHS.SpectateAbout)
		local specTimer = findByPath(PlayerGui, PATHS.SpectateTimer)
		local hudAbout = getTextLabel(PATHS.HudRoundAbout)
		local hudTimer = findByPath(PlayerGui, PATHS.HudRoundTimer)
		local ingameTimer = findByPath(PlayerGui, PATHS.HudIngameTimer)
		local normalTitle = getTextLabel(PATHS.NormalRoundTitle)
		local specialTitle = getTextLabel(PATHS.SpecialRoundTitle)
		local gameHudGui = PlayerGui:FindFirstChild("GameHud")
		local gameOverlayGui = PlayerGui:FindFirstChild("Game")
		local homeGui = PlayerGui:FindFirstChild("HomePage")

		local hudU = hudAbout and string.upper(stripRichText(hudAbout.Text)) or ""
		local specU = specAbout and string.upper(stripRichText(specAbout.Text)) or ""
		local interU = interAbout and string.upper(stripRichText(interAbout.Text)) or ""

		local isInter, interSrc = false, nil
		if interAbout and isVisibleNow(interAbout) and interU:find("INTERMISSION", 1, true) then isInter, interSrc = true, "Menu.Intermission"
		elseif hudAbout and isVisibleNow(hudAbout) and hudU:find("INTERMISSION", 1, true) then isInter, interSrc = true, "Hud.Intermission"
		elseif specAbout and isVisibleNow(specAbout) and specU:find("INTERMISSION", 1, true) then isInter, interSrc = true, "Spec.Intermission" end

		local inRound, isSpecial, roundSrc = false, false, nil
		if not isInter then
			if (ingameTimer and isVisibleNow(ingameTimer) and (extractTimerFromNode(ingameTimer) or 0) > 0)
				or (normalTitle and isVisibleNow(normalTitle))
				or (specialTitle and isVisibleNow(specialTitle))
				or (gameHudGui and gameHudGui:IsA("ScreenGui") and gameHudGui.Enabled)
				or (gameOverlayGui and gameOverlayGui:IsA("ScreenGui") and gameOverlayGui.Enabled)
			then
				inRound = true
				isSpecial = (specialTitle and isVisibleNow(specialTitle)) or specU:find("SPECIAL", 1, true) ~= nil
				roundSrc = "GameHud"
			end
		end

		local phase, timerSec, timerSrc = "IDLE", nil, nil
		if isInter then
			phase = "INTERMISSION"
			local lbl; timerSec, lbl = pickVisibleTimerNodes(interTimer, hudTimer, specTimer)
			timerSrc = lbl and getShortPath(lbl)
			if not timerSec then timerSec, timerSrc = readVoteRemainingTimer(60) end
		elseif inRound then
			phase = isSpecial and "SPECIAL" or "ROUND"
			local lbl; timerSec, lbl = pickVisibleTimerNodes(ingameTimer, hudTimer, specTimer)
			timerSrc = lbl and getShortPath(lbl)
			if not timerSec and cachedRoundTimerLbl and isVisibleNow(cachedRoundTimerLbl) then
				timerSec = parseTimerSeconds(cachedRoundTimerLbl.Text, false)
				timerSrc = timerSec and ("Cache:" .. getShortPath(cachedRoundTimerLbl))
			end
			if not timerSec then timerSec, timerSrc = readVoteRemainingTimer(600) end
			if not timerSec and (os.clock() - lastTimerScanAt) >= 2.0 then
				lastTimerScanAt = os.clock()
				local gs, gl = scanGuiForTimer(phase)
				if gs and gl then cachedRoundTimerLbl, timerSec, timerSrc = gl, gs, "Scan:" .. getShortPath(gl) end
			end
		end

		if timerSec ~= nil and CONFIG.TimerOffsetSeconds ~= 0 then
			timerSec = math.max(0, timerSec + CONFIG.TimerOffsetSeconds)
		end

		lastTimerDiag = { phase = phase, sec = timerSec, src = timerSrc or "-" }
		return {
			phase = phase, inRound = inRound, isIntermission = isInter, isSpecial = isSpecial,
			inHome = (homeGui and homeGui:IsA("ScreenGui") and homeGui.Enabled) == true,
			timerSec = timerSec, timerSrc = timerSrc, src = roundSrc or interSrc or "Idle",
		}
	end

	-- // Gameplay Helpers: Nextbot Proximity & Roster/Downed
	local function getNearestNextbot()
		local char = LocalPlayer.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if not hrp then return nil, nil end
		local bestDist, bestName = math.huge, nil
		local folders = {}
		for _, n in ipairs({ "Nextbots", "Bots", "NPCs", "Entities" }) do
			local f = workspace:FindFirstChild(n); if f then table.insert(folders, f) end
		end
		for _, f in ipairs(folders) do
			for _, m in ipairs(f:GetDescendants()) do
				if m:IsA("BasePart") and (m.Name == "HumanoidRootPart" or m.Name == "Root" or m.Parent == f) then
					local d = (m.Position - hrp.Position).Magnitude
					if d < bestDist then bestDist, bestName = d, (m.Parent and m.Parent.Name or m.Name) end
				end
			end
		end
		return bestName, (bestDist < math.huge and math.floor(bestDist + 0.5) or nil)
	end

	local function getRosterSummary()
		local total, downed = 0, 0
		for _, plr in ipairs(Players:GetPlayers()) do
			total += 1
			local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
			if hum and (hum.Health <= 0 or hum:GetState() == Enum.HumanoidStateType.Dead) then downed += 1 end
		end
		return total, downed
	end

	-- // Shader FX Engine + Material Filter + FPS Guard
	local FLOOR_PRESETS = {
		Off = { refl = 0, mat = nil, ltm = 0 },
		Halus = { refl = 0.24, mat = nil, ltm = 0.14 },
		Kaca = { refl = 0.45, mat = Enum.Material.SmoothPlastic, ltm = 0.22 },
		Cermin = { refl = 0.72, mat = Enum.Material.SmoothPlastic, ltm = 0.30 },
	}
	local SKY_PRESETS = {
		Asli = nil,
		Cerah = { brightness = 2.6, ambient = Color3.fromRGB(115,130,152), outdoor = Color3.fromRGB(145,168,198), exposure = 0.12, atmDensity = 0.26, atmHaze = 0.85, cloudCover = 0.42, ccSat = 0.12, ccCon = 0.08, bloomInt = 0.35 },
		Senja = { brightness = 2.1, ambient = Color3.fromRGB(128,92,86), outdoor = Color3.fromRGB(168,114,92), exposure = 0.15, atmDensity = 0.36, atmHaze = 1.65, cloudCover = 0.56, ccSat = 0.18, ccCon = 0.10, bloomInt = 0.55 },
		Malam = { brightness = 1.25, ambient = Color3.fromRGB(54,62,82), outdoor = Color3.fromRGB(72,84,114), exposure = 0.18, atmDensity = 0.34, atmHaze = 1.20, cloudCover = 0.35, ccSat = -0.04, ccCon = 0.14, bloomInt = 0.48 },
		Salju = { brightness = 2.4, ambient = Color3.fromRGB(126,138,156), outdoor = Color3.fromRGB(165,182,204), exposure = 0.10, atmDensity = 0.42, atmHaze = 1.75, cloudCover = 0.72, ccSat = -0.10, ccCon = 0.06, bloomInt = 0.42 },
		Mendung = { brightness = 1.55, ambient = Color3.fromRGB(92,98,108), outdoor = Color3.fromRGB(115,122,134), exposure = -0.04, atmDensity = 0.46, atmHaze = 2.05, cloudCover = 0.88, ccSat = -0.22, ccCon = 0.09, bloomInt = 0.22 },
	}
	local BLUR_PRESETS = {
		Off = { far = 0, focus = 45, radius = 35, atmAdd = 0 },
		Halus = { far = 0.30, focus = 38, radius = 34, atmAdd = 0.06 },
		Sedang = { far = 0.60, focus = 30, radius = 26, atmAdd = 0.14 },
		Kuat = { far = 0.88, focus = 22, radius = 18, atmAdd = 0.24 },
	}

	local shader = {
		enabled = CONFIG.Shader.AutoEnable,
		floorGloss = FLOOR_PRESETS[CONFIG.Shader.FloorGloss] and CONFIG.Shader.FloorGloss or "Kaca",
		floorFilter = CONFIG.Shader.FloorFilter or "All",
		avatarMirror = CONFIG.Shader.AvatarMirror,
		mirrorOpacity = math.clamp(CONFIG.Shader.MirrorOpacity, 0.15, 0.92),
		skyPreset = (CONFIG.Shader.SkyPreset == "Asli" or SKY_PRESETS[CONFIG.Shader.SkyPreset]) and CONFIG.Shader.SkyPreset or "Cerah",
		weather = CONFIG.Shader.Weather or "Cerah",
		blurLevel = BLUR_PRESETS[CONFIG.Shader.BlurLevel] and CONFIG.Shader.BlurLevel or "Sedang",
		clockTime = math.clamp(CONFIG.Shader.ClockTime, 0, 23.99),
		backup = nil, fxOwned = {}, modifiedFloors = {}, renderConn = nil,
		weatherFolder = nil, weatherParts = {}, weatherKind = "Cerah",
		mirrorFolder = nil, mirrorModel = nil, mirrorPairs = {}, lastMirrorChar = nil,
		frameSkip = 0, lastFps = 60,
	}

	local function captureBackup()
		if shader.backup then return end
		shader.backup = {
			ClockTime = Lighting.ClockTime, Brightness = Lighting.Brightness,
			Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient,
			ExposureCompensation = Lighting.ExposureCompensation, GlobalShadows = Lighting.GlobalShadows,
		}
	end
	local function getFx(cls, name, parent)
		parent = parent or Lighting
		local e = shader.fxOwned[name]; if e and e.Parent then return e end
		local i = Instance.new(cls); i.Name = name; i.Parent = parent; shader.fxOwned[name] = i; return i
	end
	local function isEligibleFloor(p)
		if not p or not p:IsA("BasePart") or p:IsA("Terrain") or not p.Anchored or p.Transparency >= 0.05 then return false end
		if shader.mirrorFolder and p:IsDescendantOf(shader.mirrorFolder) then return false end
		if shader.weatherFolder and p:IsDescendantOf(shader.weatherFolder) then return false end
		if workspace.CurrentCamera and p:IsDescendantOf(workspace.CurrentCamera) then return false end
		if shader.floorFilter == "StudConcrete" and p.Material ~= Enum.Material.Concrete and p.Material ~= Enum.Material.Plastic then return false end
		if shader.floorFilter == "NoProps" and (p.Size.X < 12 or p.Size.Z < 12) then return false end
		local sz = p.Size
		return sz.X >= 6 and sz.Z >= 6 and sz.Y <= 24
	end
	local function restoreFloors()
		for p, o in pairs(shader.modifiedFloors) do
			if p and p.Parent then pcall(function() p.Reflectance, p.Material, p.LocalTransparencyModifier = o.r, o.m, o.l end) end
		end
		table.clear(shader.modifiedFloors)
	end
	local function applyFloorsScan()
		if not shader.enabled or (shader.floorGloss == "Off" and not shader.avatarMirror) then restoreFloors(); return end
		local gp = FLOOR_PRESETS[shader.floorGloss] or FLOOR_PRESETS.Off
		local ok, descs = pcall(function() return workspace:GetDescendants() end)
		if not ok or not descs then return end
		local n = 0
		for _, p in ipairs(descs) do
			if p:IsA("BasePart") and isEligibleFloor(p) then
				if not shader.modifiedFloors[p] then shader.modifiedFloors[p] = { r = p.Reflectance, m = p.Material, l = p.LocalTransparencyModifier } end
				pcall(function()
					p.Reflectance = gp.refl
					if gp.mat then p.Material = gp.mat end
					p.LocalTransparencyModifier = math.max(gp.ltm, shader.avatarMirror and 0.24 or 0)
				end)
				n += 1; if n > 400 then break end
			end
		end
	end
	local function clearMirror()
		table.clear(shader.mirrorPairs); shader.lastMirrorChar, shader.mirrorModel = nil, nil
		if shader.mirrorFolder then pcall(function() shader.mirrorFolder:Destroy() end); shader.mirrorFolder = nil end
	end
	local function rebuildMirror()
		clearMirror()
		if not shader.enabled or not shader.avatarMirror then return end
		local char, cam = LocalPlayer.Character, workspace.CurrentCamera
		if not char or not cam then return end
		local folder = Instance.new("Folder"); folder.Name = "AkioShader_Mirror"; folder.Parent = cam; shader.mirrorFolder = folder
		local mModel = Instance.new("Model"); mModel.Name = "MirroredAvatar"; mModel.Parent = folder; shader.mirrorModel = mModel
		local hum = Instance.new("Humanoid"); hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None; hum.Parent = mModel
		for _, ch in ipairs(char:GetChildren()) do
			if ch:IsA("BasePart") and ch.Name ~= "HumanoidRootPart" then
				local ok, cp = pcall(function() return ch:Clone() end)
				if ok and cp then
					for _, d in ipairs(cp:GetChildren()) do if not d:IsA("SpecialMesh") and not d:IsA("Decal") then pcall(function() d:Destroy() end) end end
					cp.Anchored, cp.CanCollide, cp.CastShadow = true, false, false; cp.Parent = mModel
					table.insert(shader.mirrorPairs, { orig = ch, clone = cp })
				end
			end
		end
		shader.lastMirrorChar = char
	end
	local function clearWeather()
		table.clear(shader.weatherParts)
		if shader.weatherFolder then pcall(function() shader.weatherFolder:Destroy() end); shader.weatherFolder = nil end
	end
	local function rebuildWeather()
		clearWeather()
		if not shader.enabled then return end
		local w, cam = shader.weather, workspace.CurrentCamera
		if not cam or (w ~= "Hujan" and w ~= "Badai" and w ~= "Salju") then return end
		local folder = Instance.new("Folder"); folder.Name = "AkioShader_Weather"; folder.Parent = cam; shader.weatherFolder = folder; shader.weatherKind = w
		local count = (w == "Badai") and 64 or 42
		local rng = Random.new()
		for _ = 1, count do
			local p = Instance.new("Part"); p.Anchored, p.CanCollide, p.CastShadow = true, false, false; p.Material = Enum.Material.SmoothPlastic
			if w == "Salju" then p.Shape = Enum.PartType.Ball; local s = rng:NextNumber(0.11, 0.2); p.Size = Vector3.new(s,s,s); p.Color = Color3.fromRGB(244,248,255); p.Transparency = 0.25
			else p.Size = Vector3.new(0.035, (w=="Badai") and 2.6 or 1.8, 0.035); p.Color = Color3.fromRGB(210,228,255); p.Transparency = 0.52 end
			p.Parent = folder
			table.insert(shader.weatherParts, { part = p, off = Vector3.new(rng:NextNumber(-30,30), rng:NextNumber(-6,24), rng:NextNumber(-30,30)), speed = (w=="Salju") and 6 or 72 })
		end
	end
	local function applyLighting()
		if not shader.enabled then return end
		captureBackup()
		local sk = SKY_PRESETS[shader.skyPreset]
		local bl = BLUR_PRESETS[shader.blurLevel] or BLUR_PRESETS.Off
		pcall(function()
			Lighting.ClockTime = shader.clockTime; Lighting.GlobalShadows = true
			if sk then
				Lighting.Brightness, Lighting.Ambient, Lighting.OutdoorAmbient = sk.brightness, sk.ambient, sk.outdoor
				Lighting.ExposureCompensation = sk.exposure
				local atm = getFx("Atmosphere", "AkioShader_Atm"); atm.Density = math.clamp(sk.atmDensity + bl.atmAdd, 0, 0.78); atm.Haze = sk.atmHaze
				local cc = getFx("ColorCorrectionEffect", "AkioShader_CC"); cc.Saturation, cc.Contrast = sk.ccSat, sk.ccCon
				local b = getFx("BloomEffect", "AkioShader_Bloom"); b.Intensity = sk.bloomInt
			end
			if bl.far > 0 then
				local dof = getFx("DepthOfFieldEffect", "AkioShader_DOF"); dof.FarIntensity, dof.FocusDistance, dof.InFocusRadius = bl.far, bl.focus, bl.radius
			end
		end)
	end
	local function stopShaderLoop()
		if shader.renderConn then pcall(function() shader.renderConn:Disconnect() end); shader.renderConn = nil end
	end
	local function ensureShaderLoop()
		if not shader.enabled or (not shader.avatarMirror and #shader.weatherParts == 0) then stopShaderLoop(); return end
		if shader.renderConn then return end
		local rp = RaycastParams.new(); rp.FilterType = Enum.RaycastFilterType.Exclude; rp.IgnoreWater = true
		shader.renderConn = RunService.RenderStepped:Connect(function(dt)
			if not isAlive() or not shader.enabled then stopShaderLoop(); return end
			local fps = dt > 0 and (1 / dt) or 60
			shader.lastFps = shader.lastFps * 0.9 + fps * 0.1
			if CONFIG.FpsGuard and shader.lastFps < 25 then
				shader.frameSkip = (shader.frameSkip + 1) % 2
				if shader.frameSkip == 1 then return end
			end
			local cam = workspace.CurrentCamera; if not cam then return end
			if shader.avatarMirror then
				local char = LocalPlayer.Character
				local hrp = char and char:FindFirstChild("HumanoidRootPart")
				if char ~= shader.lastMirrorChar then rebuildMirror() end
				if hrp and #shader.mirrorPairs > 0 then
					rp.FilterDescendantsInstances = { char, shader.mirrorFolder, shader.weatherFolder }
					local hit = workspace:Raycast(hrp.Position, Vector3.new(0, -18, 0), rp)
					local fy = (hit and hit.Normal.Y >= 0.72) and hit.Position.Y or nil
					for _, pair in ipairs(shader.mirrorPairs) do
						local o, cp = pair.orig, pair.clone
						if o and o.Parent and cp and cp.Parent then
							if fy and o.Transparency < 0.96 then
								local cf, p, r, u = o.CFrame, o.CFrame.Position, o.CFrame.RightVector, o.CFrame.UpVector
								local mR = Vector3.new(-r.X, r.Y, -r.Z); local mU = Vector3.new(u.X, -u.Y, u.Z)
								cp.CFrame = CFrame.fromMatrix(Vector3.new(p.X, 2*fy - p.Y - 0.03, p.Z), mR, mU, mR:Cross(mU))
								cp.Transparency = math.clamp(o.Transparency + (1 - shader.mirrorOpacity), 0, 1)
							else cp.Transparency = 1 end
						end
					end
				end
			end
			if shader.weatherFolder and #shader.weatherParts > 0 then
				local cpos = cam.CFrame.Position
				for _, wp in ipairs(shader.weatherParts) do
					local y = wp.off.Y - wp.speed * dt
					if y < -10 then y = 24 end
					wp.off = Vector3.new(wp.off.X, y, wp.off.Z)
					wp.part.CFrame = CFrame.new(cpos + wp.off)
				end
			end
		end)
	end
	local function restoreAllShader()
		stopShaderLoop(); clearMirror(); clearWeather(); restoreFloors()
		for k, i in pairs(shader.fxOwned) do if i then pcall(function() i:Destroy() end) end; shader.fxOwned[k] = nil end
		if shader.backup then
			pcall(function()
				for k, v in pairs(shader.backup) do Lighting[k] = v end
			end)
		end
	end
	state.restoreShader = restoreAllShader
	local function refreshShader(rescan, reWeather)
		if not shader.enabled then restoreAllShader(); return end
		applyLighting()
		if rescan then applyFloorsScan() end
		if reWeather then rebuildWeather() end
		if shader.avatarMirror then rebuildMirror() else clearMirror() end
		ensureShaderLoop()
	end
	local function applyShaderPreset(name)
		shader.enabled = true
		if name == "Mirror Day" then
			shader.floorGloss, shader.avatarMirror, shader.skyPreset, shader.weather, shader.blurLevel, shader.clockTime = "Cermin", true, "Cerah", "Cerah", "Halus", 14.0
		elseif name == "Rain Noir" then
			shader.floorGloss, shader.avatarMirror, shader.skyPreset, shader.weather, shader.blurLevel, shader.clockTime = "Kaca", true, "Malam", "Hujan", "Sedang", 22.5
		elseif name == "Winter Fog" then
			shader.floorGloss, shader.avatarMirror, shader.skyPreset, shader.weather, shader.blurLevel, shader.clockTime = "Halus", false, "Salju", "Salju", "Sedang", 13.0
		end
		refreshShader(true, true)
		showToast("active", "Preset: " .. name, "Shader & cuaca diterapkan.", 2.4)
	end

	-- // Webhook Queue + Dedupe + Milestones
	local function sendWebhookNow(stats, delta, isTest, durationSec, roundNum, inRound)
		if CONFIG.MuteWebhook then lastWebhookStatus = "MUTED"; return true end
		if not CONFIG.WebhookURL:match("^https?://") then lastWebhookStatus = "NO_URL"; return false end
		local httpReq = getHttpRequest(); if not httpReq then lastWebhookStatus = "NO_HTTP"; return false end

		local leveled = (not isTest) and delta and delta.leveledUp
		local fields = {
			{ name = "Level & EXP", value = string.format("Lv.%s · %s/%s\nRound: `%s`", tostring(stats.level or "N/A"), formatNumber(stats.expCur), formatNumber(stats.expMax), isTest and "INIT" or formatDelta(delta and delta.exp)), inline = false },
			{ name = "Stars/Tickets", value = string.format("Total: `%s`\nRound: `%s`", formatNumber(stats.tickets), isTest and "INIT" or formatDelta(delta and delta.tickets)), inline = true },
			{ name = "Tokens", value = string.format("Total: `%s`\nRound: `%s`", formatNumber(stats.tokens), isTest and "INIT" or formatDelta(delta and delta.tokens)), inline = true },
		}
		if CONFIG.PayloadMode == "Detailed" then
			table.insert(fields, { name = "Sesi", value = string.format("Rounds: `%d` · +EXP: `%s` · Survivals: `%s`", session.rounds, formatNumber(session.expEarned), formatNumber(stats.survivals)), inline = false })
		end

		local payload = {
			username = "AkioHub Tracker",
			embeds = {{
				author = { name = "AKIOHUB · EVADE COMPANION" },
				title = isTest and ("SCRIPT AKTIF · v" .. state.version) or ((leveled and "LEVEL UP! · " or "ROUND SELESAI · #") .. tostring(roundNum)),
				description = "> Profil: `" .. censorDisplayName(LocalPlayer.DisplayName) .. "` · Source: `" .. stats.dataSource .. "` · Durasi: `" .. formatDuration(durationSec) .. "`",
				color = isTest and CONFIG.Colors.Running or (leveled and CONFIG.Colors.LevelUp or CONFIG.Colors.Round),
				fields = fields,
				footer = { text = "AkioHub v" .. state.version .. " · DisplayName disensor" },
			}},
		}
		local okJ, body = pcall(function() return HttpService:JSONEncode(payload) end)
		if not okJ then lastWebhookStatus = "JSON_ERR"; return false end

		for attempt = 1, 2 do
			local okR, res = pcall(function()
				return httpReq({ Url = CONFIG.WebhookURL, Method = "POST", Headers = { ["Content-Type"] = "application/json" }, Body = body })
			end)
			if not okR then lastWebhookStatus = "HTTP_ERR"; return false end
			local code = res and (res.StatusCode or res.status_code) or 0
			if code == 200 or code == 204 or (res and res.Success) then lastWebhookStatus = "200 OK"; return true
			elseif code == 429 and attempt == 1 then lastWebhookStatus = "429 RETRY"; task.wait(2.5)
			else lastWebhookStatus = tostring(code); return false end
		end
		return false
	end

	local function enqueueWebhook(fn)
		table.insert(webhookQueue, fn)
		if queueBusy then return end
		queueBusy = true
		task.spawn(function()
			while isAlive() and #webhookQueue > 0 do
				local job = table.remove(webhookQueue, 1)
				pcall(job)
				task.wait(0.8)
			end
			queueBusy = false
		end)
	end

	-- // Shader Panel & Hub 4-Tab
	local shaderVisible, hubVisible = false, false
	local hubRefresh = nil

	local function ensureShaderGui()
		if state.shaderGui and state.shaderGui.Parent then return state.shaderGui end
		local gui = Instance.new("ScreenGui"); gui.Name = "AkioHubShaderUI"; gui.ResetOnSpawn = false; gui.IgnoreGuiInset = true; gui.DisplayOrder = 1001; gui.Enabled = false; mountGui(gui)
		state.shaderGui = gui
		local p = Instance.new("Frame"); p.AnchorPoint = Vector2.new(0.5, 0); p.Size = UDim2.new(0, 290, 0, 296); p.Position = UDim2.new(0.5, 0, 0, 68)
		p.BackgroundColor3 = Color3.fromRGB(16,16,20); p.BackgroundTransparency = 0.08; p.BorderSizePixel = 0; p.Parent = gui
		Instance.new("UICorner", p).CornerRadius = UDim.new(0, 16)
		local st = Instance.new("UIStroke"); st.Color = Color3.fromRGB(255,255,255); st.Transparency = 0.85; st.Parent = p
		local tl = Instance.new("TextLabel"); tl.Size = UDim2.new(1,-44,0,34); tl.Position = UDim2.new(0,14,0,0); tl.BackgroundTransparency = 1
		tl.Font = Enum.Font.GothamBold; tl.Text = "AKIOHUB · SHADER FX"; tl.TextSize = 11; tl.TextColor3 = Color3.fromRGB(244,244,246); tl.TextXAlignment = Enum.TextXAlignment.Left; tl.Parent = p
		local xb = Instance.new("TextButton"); xb.Size = UDim2.new(0,24,0,24); xb.Position = UDim2.new(1,-34,0,5); xb.BackgroundColor3 = Color3.fromRGB(40,40,48)
		xb.Font = Enum.Font.GothamBold; xb.Text = "×"; xb.TextColor3 = Color3.fromRGB(240,240,245); xb.BorderSizePixel = 0; xb.Parent = p; Instance.new("UICorner", xb).CornerRadius = UDim.new(0,7)
		addConnection(xb.MouseButton1Click:Connect(function() shaderVisible = false; gui.Enabled = false end))

		local sc = Instance.new("ScrollingFrame"); sc.Size = UDim2.new(1,-16,1,-42); sc.Position = UDim2.new(0,8,0,38); sc.BackgroundTransparency = 1; sc.AutomaticCanvasSize = Enum.AutomaticSize.Y; sc.ScrollBarThickness = 2; sc.Parent = p
		local ll = Instance.new("UIListLayout"); ll.Padding = UDim.new(0,6); ll.Parent = sc
		local function rowBtn(txt, cb)
			local b = Instance.new("TextButton"); b.Size = UDim2.new(1,0,0,28); b.BackgroundColor3 = Color3.fromRGB(32,32,38); b.BorderSizePixel = 0
			b.Font = Enum.Font.GothamMedium; b.Text = txt; b.TextSize = 10; b.TextColor3 = Color3.fromRGB(224,224,230); b.Parent = sc
			Instance.new("UICorner", b).CornerRadius = UDim.new(0,8)
			addConnection(b.MouseButton1Click:Connect(cb))
		end
		rowBtn("Toggle Shader ON/OFF", function() shader.enabled = not shader.enabled; refreshShader(true, true) end)
		rowBtn("Preset: Mirror Day", function() applyShaderPreset("Mirror Day") end)
		rowBtn("Preset: Rain Noir", function() applyShaderPreset("Rain Noir") end)
		rowBtn("Preset: Winter Fog", function() applyShaderPreset("Winter Fog") end)
		rowBtn("Mirror Avatar ON/OFF", function() shader.avatarMirror = not shader.avatarMirror; shader.enabled = true; refreshShader(true, false) end)
		rowBtn("Floor Filter (All / StudConcrete / NoProps)", function()
			shader.floorFilter = (shader.floorFilter == "All") and "StudConcrete" or ((shader.floorFilter == "StudConcrete") and "NoProps" or "All")
			shader.enabled = true; refreshShader(true, false); showToast("active", "Filter: " .. shader.floorFilter, "", 2)
		end)
		rowBtn("Cuaca (Cerah / Hujan / Badai / Salju)", function()
			local order = { "Cerah", "Hujan", "Badai", "Salju" }
			local idx = table.find(order, shader.weather) or 1
			shader.weather = order[(idx % #order) + 1]; shader.enabled = true; refreshShader(false, true)
		end)
		rowBtn("Reset Grafik Asli", function() shader.enabled = false; restoreAllShader() end)
		return gui
	end

	local function ensureHubGui()
		if state.hubGui and state.hubGui.Parent then return state.hubGui end
		local gui = Instance.new("ScreenGui"); gui.Name = "AkioHubPanelUI"; gui.ResetOnSpawn = false; gui.IgnoreGuiInset = true; gui.DisplayOrder = 1002; gui.Enabled = false; mountGui(gui)
		state.hubGui = gui
		local p = Instance.new("Frame"); p.AnchorPoint = Vector2.new(0.5, 0); p.Size = UDim2.new(0, 324, 0, 260); p.Position = UDim2.new(0.5, 0, 0, 68)
		p.BackgroundColor3 = Color3.fromRGB(16,16,20); p.BackgroundTransparency = 0.08; p.BorderSizePixel = 0; p.Parent = gui
		Instance.new("UICorner", p).CornerRadius = UDim.new(0, 16)
		local st = Instance.new("UIStroke"); st.Color = Color3.fromRGB(255,255,255); st.Transparency = 0.85; st.Parent = p
		local tl = Instance.new("TextLabel"); tl.Size = UDim2.new(1,-44,0,30); tl.Position = UDim2.new(0,14,0,2); tl.BackgroundTransparency = 1
		tl.Font = Enum.Font.GothamBold; tl.Text = "AKIOHUB v5.5"; tl.TextSize = 11; tl.TextColor3 = Color3.fromRGB(244,244,246); tl.TextXAlignment = Enum.TextXAlignment.Left; tl.Parent = p
		local xb = Instance.new("TextButton"); xb.Size = UDim2.new(0,22,0,22); xb.Position = UDim2.new(1,-32,0,6); xb.BackgroundColor3 = Color3.fromRGB(40,40,48)
		xb.Font = Enum.Font.GothamBold; xb.Text = "×"; xb.TextColor3 = Color3.fromRGB(240,240,245); xb.BorderSizePixel = 0; xb.Parent = p; Instance.new("UICorner", xb).CornerRadius = UDim.new(0,7)
		addConnection(xb.MouseButton1Click:Connect(function() hubVisible = false; gui.Enabled = false end))

		local tabs = { "Overview", "Shader", "Webhook", "Diag" }
		local tabFrames, tabBtns = {}, {}
		local tabBar = Instance.new("Frame"); tabBar.Size = UDim2.new(1,-20,0,24); tabBar.Position = UDim2.new(0,10,0,34); tabBar.BackgroundTransparency = 1; tabBar.Parent = p
		local tgl = Instance.new("UIGridLayout"); tgl.CellSize = UDim2.new(0.25, -4, 1, 0); tgl.CellPadding = UDim2.new(0, 5, 0, 0); tgl.Parent = tabBar

		local body = Instance.new("Frame"); body.Size = UDim2.new(1,-20,1,-68); body.Position = UDim2.new(0,10,0,63); body.BackgroundTransparency = 1; body.Parent = p
		local function setTab(name)
			for k, f in pairs(tabFrames) do f.Visible = (k == name) end
			for k, b in pairs(tabBtns) do
				local on = (k == name)
				b.BackgroundColor3 = on and Color3.fromRGB(244,244,246) or Color3.fromRGB(32,32,38)
				b.TextColor3 = on and Color3.fromRGB(16,16,20) or Color3.fromRGB(210,210,216)
			end
			if hubRefresh then hubRefresh() end
		end
		for i, name in ipairs(tabs) do
			local b = Instance.new("TextButton"); b.LayoutOrder = i; b.BorderSizePixel = 0; b.Font = Enum.Font.GothamBold; b.Text = name; b.TextSize = 9; b.Parent = tabBar
			Instance.new("UICorner", b).CornerRadius = UDim.new(0, 7); tabBtns[name] = b
			local f = Instance.new("ScrollingFrame"); f.Size = UDim2.new(1,0,1,0); f.BackgroundTransparency = 1; f.AutomaticCanvasSize = Enum.AutomaticSize.Y; f.ScrollBarThickness = 2; f.Visible = (i == 1); f.Parent = body
			local ll = Instance.new("UIListLayout"); ll.Padding = UDim.new(0,5); ll.Parent = f; tabFrames[name] = f
			addConnection(b.MouseButton1Click:Connect(function() setTab(name) end))
		end

		local function addLbl(parent)
			local l = Instance.new("TextLabel"); l.Size = UDim2.new(1,0,0,82); l.BackgroundColor3 = Color3.fromRGB(24,24,29); l.BorderSizePixel = 0
			l.Font = Enum.Font.Code; l.TextSize = 9; l.TextColor3 = Color3.fromRGB(220,220,228); l.TextWrapped = true; l.TextXAlignment = Enum.TextXAlignment.Left; l.TextYAlignment = Enum.TextYAlignment.Top; l.Parent = parent
			Instance.new("UICorner", l).CornerRadius = UDim.new(0,8); return l
		end
		local function addBtn(parent, txt, cb)
			local b = Instance.new("TextButton"); b.Size = UDim2.new(1,0,0,26); b.BackgroundColor3 = Color3.fromRGB(36,36,44); b.BorderSizePixel = 0
			b.Font = Enum.Font.GothamMedium; b.Text = txt; b.TextSize = 10; b.TextColor3 = Color3.fromRGB(235,235,240); b.Parent = parent
			Instance.new("UICorner", b).CornerRadius = UDim.new(0,8); addConnection(b.MouseButton1Click:Connect(cb))
		end

		local ovLbl = addLbl(tabFrames.Overview)
		addBtn(tabFrames.Overview, "Save Bookmark", function()
			local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
			if hrp then bookmarks.spot = hrp.CFrame; showToast("success", "Bookmark Saved", "Koordinat sesi disimpan.", 2) end
		end)
		addBtn(tabFrames.Overview, "TP Bookmark", function()
			local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
			if hrp and bookmarks.spot then hrp.CFrame = bookmarks.spot; showToast("active", "TP Berhasil", "", 1.8) end
		end)
		addBtn(tabFrames.Overview, "Rejoin Server", function() pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer) end) end)

		local shLbl = addLbl(tabFrames.Shader)
		addBtn(tabFrames.Shader, "Buka Panel Shader Lengkap", function() ensureShaderGui().Enabled = true; shaderVisible = true end)
		addBtn(tabFrames.Shader, "FPS Guard: " .. (CONFIG.FpsGuard and "ON" or "OFF"), function() CONFIG.FpsGuard = not CONFIG.FpsGuard; hubRefresh() end)

		local whLbl = addLbl(tabFrames.Webhook)
		addBtn(tabFrames.Webhook, "Test Webhook", function()
			enqueueWebhook(function() sendWebhookNow(readStats(), nil, true, nil, 0, roundActive) end)
		end)
		addBtn(tabFrames.Webhook, "Mute / Unmute Webhook", function() CONFIG.MuteWebhook = not CONFIG.MuteWebhook; hubRefresh() end)
		addBtn(tabFrames.Webhook, "Quiet Mode Toggle", function() CONFIG.QuietMode = not CONFIG.QuietMode; hubRefresh() end)
		addBtn(tabFrames.Webhook, "Copy Config ke Clipboard", function()
			if type(setclipboard) == "function" then
				setclipboard(string.format("getgenv().EvadeWebhookConfig={TimerOffsetSeconds=%d,QuietMode=%s,MuteWebhook=%s}", CONFIG.TimerOffsetSeconds, tostring(CONFIG.QuietMode), tostring(CONFIG.MuteWebhook)))
				showToast("success", "Config Copied", "", 2)
			end
		end)

		local dgLbl = addLbl(tabFrames.Diag)
		addBtn(tabFrames.Diag, "Force Re-Scan Timer", function() cachedRoundTimerLbl = nil; lastTimerScanAt = 0; readRoundState(); hubRefresh() end)
		addBtn(tabFrames.Diag, "Cleanup & Unload AkioHub", function() state.cleanup() end)

		hubRefresh = function()
			local hrs = math.max((os.clock() - state.startedAt) / 3600, 1/3600)
			local totP, downP = getRosterSummary()
			local nbName, nbDist = getNearestNextbot()
			local etaRounds = session.rounds > 0 and math.max(0, CONFIG.GoalRounds - session.rounds) or CONFIG.GoalRounds
			ovLbl.Text = string.format("EXP/h: %s | Tok/h: %s\nGoal: %d/%d rnd (ETA %d)\nRoster: %d (Down: %d)\nNextbot: %s (%s)",
				formatNumber(math.floor(session.expEarned/hrs)), formatNumber(math.floor(session.tokensEarned/hrs)),
				session.rounds, CONFIG.GoalRounds, etaRounds, totP, downP, tostring(nbName or "None"), nbDist and (nbDist.."st") or "-")
			shLbl.Text = string.format("Shader: %s | FPS: %.0f\nFloor: %s (%s)\nMirror: %s | Sky: %s",
				shader.enabled and "ON" or "OFF", shader.lastFps, shader.floorGloss, shader.floorFilter, shader.avatarMirror and "ON" or "OFF", shader.skyPreset)
			whLbl.Text = string.format("Status: %s | Queue: %d\nMute: %s | Quiet: %s\nMode: %s | Offset: %ds",
				lastWebhookStatus, #webhookQueue, tostring(CONFIG.MuteWebhook), tostring(CONFIG.QuietMode), CONFIG.PayloadMode, CONFIG.TimerOffsetSeconds)
			dgLbl.Text = string.format("Phase: %s | Sec: %s\ntSrc: %s\nUserData API: %s",
				lastTimerDiag.phase, tostring(lastTimerDiag.sec), tostring(lastTimerDiag.src), MODS.Progression and "OK" or "UI")
		end
		setTab("Overview")
		return gui
	end

	-- // Top Pill AkioHub (FX + HUB + -)
	local timerRefs = nil
	local function createTimerGui()
		if not CONFIG.ShowTimerGui then return nil end
		if state.timerGui and state.timerGui.Parent and timerRefs then return timerRefs end
		local gui = Instance.new("ScreenGui"); gui.Name = "EvadePhaseTimerUI"; gui.ResetOnSpawn = false; gui.IgnoreGuiInset = true; gui.DisplayOrder = 998; mountGui(gui)
		state.timerGui = gui
		local w = math.clamp(((workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.X) or 800) - 100, 265, 312)
		local card = Instance.new("Frame"); card.AnchorPoint = Vector2.new(0.5, 0); card.Size = UDim2.new(0, w, 0, 46); card.Position = UDim2.new(0.5, 0, 0, 14)
		card.BackgroundColor3 = Color3.fromRGB(16,16,20); card.BackgroundTransparency = 0.14; card.BorderSizePixel = 0; card.Active = true; card.Parent = gui
		Instance.new("UICorner", card).CornerRadius = UDim.new(0, 14)
		local st = Instance.new("UIStroke"); st.Color = Color3.fromRGB(255,255,255); st.Transparency = 0.86; st.Parent = card
		local dot = Instance.new("Frame"); dot.AnchorPoint = Vector2.new(0,0.5); dot.Size = UDim2.new(0,7,0,7); dot.Position = UDim2.new(0,12,0.5,-2); dot.BorderSizePixel = 0; dot.Parent = card; Instance.new("UICorner", dot).CornerRadius = UDim.new(1,0)
		local phaseLbl = Instance.new("TextLabel"); phaseLbl.Size = UDim2.new(1,-168,0,15); phaseLbl.Position = UDim2.new(0,25,0,6); phaseLbl.BackgroundTransparency = 1; phaseLbl.Font = Enum.Font.GothamBold; phaseLbl.Text = "AKIOHUB"; phaseLbl.TextSize = 10; phaseLbl.TextColor3 = Color3.fromRGB(244,244,246); phaseLbl.TextXAlignment = Enum.TextXAlignment.Left; phaseLbl.Parent = card
		local subLbl = Instance.new("TextLabel"); subLbl.Size = UDim2.new(1,-168,0,13); subLbl.Position = UDim2.new(0,25,0,22); subLbl.BackgroundTransparency = 1; subLbl.Font = Enum.Font.GothamMedium; subLbl.Text = "Menunggu ronde..."; subLbl.TextSize = 9; subLbl.TextColor3 = Color3.fromRGB(161,161,170); subLbl.TextXAlignment = Enum.TextXAlignment.Left; subLbl.Parent = card
		local timeLbl = Instance.new("TextLabel"); timeLbl.AnchorPoint = Vector2.new(1,0.5); timeLbl.Size = UDim2.new(0,54,0,22); timeLbl.Position = UDim2.new(1,-84,0.5,-2); timeLbl.BackgroundTransparency = 1; timeLbl.Font = Enum.Font.Code; timeLbl.Text = "--:--"; timeLbl.TextSize = 14; timeLbl.TextColor3 = Color3.fromRGB(245,245,247); timeLbl.TextXAlignment = Enum.TextXAlignment.Right; timeLbl.Parent = card
		local fxBtn = Instance.new("TextButton"); fxBtn.AnchorPoint = Vector2.new(1,0.5); fxBtn.Size = UDim2.new(0,24,0,20); fxBtn.Position = UDim2.new(1,-56,0.5,-2); fxBtn.BackgroundColor3 = Color3.fromRGB(255,255,255); fxBtn.BackgroundTransparency = 0.9; fxBtn.Font = Enum.Font.GothamBold; fxBtn.Text = "FX"; fxBtn.TextSize = 9; fxBtn.TextColor3 = Color3.fromRGB(232,232,238); fxBtn.BorderSizePixel = 0; fxBtn.Parent = card; Instance.new("UICorner", fxBtn).CornerRadius = UDim.new(0,6)
		local hubBtn = Instance.new("TextButton"); hubBtn.AnchorPoint = Vector2.new(1,0.5); hubBtn.Size = UDim2.new(0,30,0,20); hubBtn.Position = UDim2.new(1,-24,0.5,-2); hubBtn.BackgroundColor3 = Color3.fromRGB(255,255,255); hubBtn.BackgroundTransparency = 0.9; hubBtn.Font = Enum.Font.GothamBold; hubBtn.Text = "HUB"; hubBtn.TextSize = 8; hubBtn.TextColor3 = Color3.fromRGB(232,232,238); hubBtn.BorderSizePixel = 0; hubBtn.Parent = card; Instance.new("UICorner", hubBtn).CornerRadius = UDim.new(0,6)
		local minBtn = Instance.new("TextButton"); minBtn.AnchorPoint = Vector2.new(1,0.5); minBtn.Size = UDim2.new(0,16,0,20); minBtn.Position = UDim2.new(1,-6,0.5,-2); minBtn.BackgroundTransparency = 1; minBtn.Font = Enum.Font.GothamBold; minBtn.Text = "–"; minBtn.TextSize = 12; minBtn.TextColor3 = Color3.fromRGB(200,200,208); minBtn.Parent = card
		local track = Instance.new("Frame"); track.AnchorPoint = Vector2.new(0.5,1); track.Size = UDim2.new(1,-24,0,2); track.Position = UDim2.new(0.5,0,1,-5); track.BackgroundColor3 = Color3.fromRGB(255,255,255); track.BackgroundTransparency = 0.9; track.BorderSizePixel = 0; track.Parent = card
		local fill = Instance.new("Frame"); fill.Size = UDim2.new(0,0,1,0); fill.BorderSizePixel = 0; fill.Parent = track

		addConnection(fxBtn.MouseButton1Click:Connect(function() shaderVisible = not shaderVisible; ensureShaderGui().Enabled = shaderVisible end))
		addConnection(hubBtn.MouseButton1Click:Connect(function() hubVisible = not hubVisible; ensureHubGui().Enabled = hubVisible; if hubVisible and hubRefresh then hubRefresh() end end))
		addConnection(minBtn.MouseButton1Click:Connect(function()
			timerState.collapsed = not timerState.collapsed
			phaseLbl.Visible, subLbl.Visible, track.Visible = not timerState.collapsed, not timerState.collapsed, not timerState.collapsed
			card.Size = UDim2.new(0, timerState.collapsed and 164 or w, 0, timerState.collapsed and 30 or 46)
			minBtn.Text = timerState.collapsed and "+" or "–"
		end))
		timerRefs = { dot = dot, phaseLbl = phaseLbl, subLbl = subLbl, timeLbl = timeLbl, fill = fill }
		return timerRefs
	end

	local function updateTimerGui(st)
		local r = timerRefs or createTimerGui(); if not r then return end
		local meta = PHASE_META[st.phase] or PHASE_META.IDLE
		if st.phase ~= timerState.phase then timerState.phase, timerState.maxSec = st.phase, 0 end
		if st.timerSec and st.timerSec > timerState.maxSec then timerState.maxSec = st.timerSec end
		r.dot.BackgroundColor3, r.fill.BackgroundColor3 = meta.color, meta.color
		r.phaseLbl.Text = meta.label
		r.timeLbl.Text = formatCountdown(st.timerSec)
		r.subLbl.Text = st.timerSec and ("Sisa " .. formatShortRemaining(st.timerSec)) or "Menunggu ronde..."
		local barMax = (st.phase == "ROUND" or st.phase == "SPECIAL") and math.max(timerState.maxSec, 180) or timerState.maxSec
		local ratio = (st.timerSec and barMax > 0) and math.clamp(st.timerSec / barMax, 0, 1) or 0
		TweenService:Create(r.fill, TweenInfo.new(0.25), { Size = UDim2.new(ratio, 0, 1, 0) }):Play()
	end

	local function triggerRoundEnded(reason, requireReward)
		if not isAlive() or processingRoundEnd then return end
		local now = os.clock()
		if (now - lastSentTime) < CONFIG.CooldownSeconds or (now - roundStartTime) < CONFIG.MinRoundSeconds then return end
		processingRoundEnd = true
		enqueueWebhook(function()
			local snapBefore = lastReportedStats
			task.wait(CONFIG.RewardWaitSeconds)
			local endStats = readStats()
			local t0, firstCh = os.clock(), nil
			while isAlive() and (os.clock() - t0) < 7.5 do
				local d = computeDelta(snapBefore, endStats)
				if d.leveledUp or (d.exp and d.exp > 0) then break end
				if hasAnyChange(snapBefore, endStats) then
					firstCh = firstCh or os.clock()
					if (os.clock() - firstCh) >= CONFIG.ExpGraceSeconds then break end
				end
				task.wait(0.6); endStats = readStats()
			end
			local delta = computeDelta(snapBefore, endStats)
			if requireReward and not hasAnyPositiveDelta(delta) then
				processingRoundEnd = false; return
			end
			local sig = tostring(endStats.level) .. ":" .. tostring(endStats.expCur) .. ":" .. tostring(endStats.tokens)
			if sig == lastRoundSig then processingRoundEnd = false; return end
			lastRoundSig = sig

			local dur = now - roundStartTime
			session.rounds += 1; session.totalRoundSec += dur
			if delta.exp and delta.exp > 0 then session.expEarned += delta.exp end
			if delta.tokens and delta.tokens > 0 then session.tokensEarned += delta.tokens end
			if delta.tickets and delta.tickets > 0 then session.ticketsEarned += delta.tickets end
			if delta.points and delta.points > 0 then session.pointsEarned += delta.points end
			if delta.survivals and delta.survivals > 0 then session.survivalsEarned += delta.survivals end

			local shouldSend = true
			if CONFIG.QuietMode and not delta.leveledUp and not hasAnyPositiveDelta(delta) then shouldSend = false end
			if shouldSend then
				local ok = sendWebhookNow(endStats, delta, false, dur, session.rounds, false)
				if ok then lastSentTime = os.clock(); lastReportedStats = endStats; showToast(delta.leveledUp and "levelup" or "success", "Round #" .. session.rounds .. " Selesai", "Laporan terkirim.", 3) end
			end
			processingRoundEnd = false
		end)
	end

	-- Init
	lastReportedStats = readStats()
	if shader.enabled then refreshShader(true, true) end
	createTimerGui()
	local initSt = readRoundState(); updateTimerGui(initSt)
	if initSt.inRound then roundActive, roundStartTime = true, os.clock() end
	showToast(isReExecute and "reload" or "active", "AkioHub v5.5 " .. (isReExecute and "Reload" or "Aktif"), "4-Tab Hub, Shader FX & Timer siap.", 3.5)
	if CONFIG.TestOnStart then enqueueWebhook(function() sendWebhookNow(lastReportedStats, nil, true, nil, 0, initSt.inRound) end) end

	-- Anti-idle opsional
	addConnection(LocalPlayer.Idled:Connect(function()
		if CONFIG.AntiIdle and isAlive() then
			local vu = game:GetService("VirtualUser")
			pcall(function() vu:CaptureController(); vu:ClickButton2(Vector2.new()) end)
		end
	end))

	-- Main loop
	task.spawn(function()
		local step = math.clamp(CONFIG.TimerUpdateInterval, 0.25, 1.0)
		while isAlive() do
			local st = readRoundState()
			updateTimerGui(st)
			local now = os.clock()
			if st.inRound then
				notInRoundTime = 0
				if not roundActive then roundActive, roundStartTime, cachedRoundTimerLbl = true, now, nil end
			elseif roundActive then
				notInRoundTime += step
				if st.isIntermission or notInRoundTime >= 2.0 then
					roundActive, notInRoundTime = false, 0
					triggerRoundEnded(st.src, not st.isIntermission)
				end
			elseif (now - lastWatcherTick) >= 1.0 then
				lastWatcherTick = now
				local d = computeDelta(lastReportedStats, readStats())
				if (d.survivals and d.survivals > 0) or (d.leveledUp and CONFIG.MilestoneLevelUp) then triggerRoundEnded("Watcher", false) end
			end
			if hubVisible and hubRefresh then pcall(hubRefresh) end
			task.wait(step)
		end
	end)
end, function(err) return debug.traceback(tostring(err), 2) end)

if not okBoot then warnLog("Boot gagal:", bootErr); pcall(state.cleanup) end
