-- // AkioHub — Evade Companion (v5.6 Final Single-File)
-- // Direct API : ReplicatedStorage.Client.Services.UserData (Progression, Currency, Counters, Event, Multipliers)
-- // Features   : iOS Dark Glassmorphism Hub (5 Tabs) + Rich Discord Embeds + Auto Vote Map (Expert/Hard)
-- //              Auto Close Rewards (AFK) + Webhook Queue/Dedupe/Retry + Shader FX/Mirror/FPS Guard + Radar/Roster

local env = (type(getgenv) == "function" and getgenv()) or _G
local STATE_KEY = "_EvadeWebhookState"
local RUN_ID_KEY = "_EvadeWebhookRunId"

local userCfg = {}
if type(env.EvadeWebhookConfig) == "table" then
	for k, v in pairs(env.EvadeWebhookConfig) do userCfg[k] = v end
end
if type(env.AkioHubConfig) == "table" then
	for k, v in pairs(env.AkioHubConfig) do userCfg[k] = v end
end

-- // Auto Re-Execute Cleanup
local oldState = env[STATE_KEY]
local isReExecute = (oldState ~= nil)
if oldState and type(oldState.cleanup) == "function" then
	pcall(oldState.cleanup)
elseif type(env._EvadeWebhookCleanup) == "function" then
	pcall(env._EvadeWebhookCleanup)
end

local myRunId = (tonumber(env[RUN_ID_KEY]) or 0) + 1
env[RUN_ID_KEY] = myRunId

local state = {
	running = true,
	runId = myRunId,
	version = "5.6",
	startedAt = os.clock(),
	connections = {},
	guis = {},
	restoreShader = nil,
	cleanup = nil,
	notify = nil,
}
env[STATE_KEY] = state

local function isAlive()
	return state.running and env[STATE_KEY] == state and env[RUN_ID_KEY] == myRunId
end

local function addConn(conn)
	if conn then table.insert(state.connections, conn) end
	return conn
end

local function log(...) print("[AkioHub]", ...) end
local function warnLog(...) warn("[AkioHub]", ...) end

state.cleanup = function()
	state.running = false
	if type(state.restoreShader) == "function" then
		pcall(state.restoreShader)
		state.restoreShader = nil
	end
	for _, conn in ipairs(state.connections) do
		pcall(function() conn:Disconnect() end)
	end
	table.clear(state.connections)
	for key, gui in pairs(state.guis) do
		if gui then pcall(function() gui:Destroy() end) end
		state.guis[key] = nil
	end
	if env[STATE_KEY] == state then env[STATE_KEY] = nil end
	log("Instance lama (run #" .. tostring(myRunId) .. ") dibersihkan.")
end
env._EvadeWebhookCleanup = state.cleanup

if isReExecute then
	log("Re-execute -> reload AkioHub v5.6 (run #" .. tostring(myRunId) .. ")...")
end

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
	local GuiService = game:GetService("GuiService")
	local okVU, VirtualUser = pcall(function() return game:GetService("VirtualUser") end)
	local okVIM, VirtualInputManager = pcall(function() return game:GetService("VirtualInputManager") end)

	while not Players.LocalPlayer do
		if not isAlive() then return end
		task.wait(0.2)
	end

	local LocalPlayer = Players.LocalPlayer
	local PlayerGui = LocalPlayer:WaitForChild("PlayerGui", 15)
	if not PlayerGui or not isAlive() then error("PlayerGui tidak tersedia.") end

	-- // Konfigurasi AkioHub
	local uColors = (type(userCfg.Colors) == "table" and userCfg.Colors) or {}
	local uShader = (type(userCfg.Shader) == "table" and userCfg.Shader) or {}

	local CONFIG = {
		WebhookURL = userCfg.WebhookURL or env.EvadeWebhook or "",
		TestOnStart = (userCfg.TestOnStart ~= false),
		ShowGameNotif = (userCfg.ShowGameNotif ~= false),
		ShowTimerGui = (userCfg.ShowTimerGui ~= false),
		TimerUpdateInterval = tonumber(userCfg.TimerUpdateInterval) or 0.5,
		TimerOffsetSeconds = tonumber(userCfg.TimerOffsetSeconds) or 0,
		DebugMode = (userCfg.DebugMode == true),
		CooldownSeconds = tonumber(userCfg.CooldownSeconds) or 20,
		MinRoundSeconds = tonumber(userCfg.MinRoundSeconds) or 15,
		RewardWaitSeconds = tonumber(userCfg.RewardWaitSeconds) or 2.5,
		ExpGraceSeconds = tonumber(userCfg.ExpGraceSeconds) or 3.5,
		MaskStyle = userCfg.MaskStyle or "edge",
		EventCurrency = userCfg.EventCurrency or "Tickets",
		QuietMode = (userCfg.QuietMode == true),
		MuteWebhook = (userCfg.MuteWebhook == true),
		MilestoneAlerts = (userCfg.MilestoneAlerts ~= false),
		ShowTotalCash = (userCfg.ShowTotalCash ~= false),
		ShowRoundDuration = (userCfg.ShowRoundDuration ~= false),
		ShowProgressBar = (userCfg.ShowProgressBar ~= false),
		ShowExtraStats = (userCfg.ShowExtraStats ~= false),
		AutoCloseRewards = (userCfg.AutoCloseRewards ~= false),
		AutoCloseDelay = tonumber(userCfg.AutoCloseDelay) or 3.0,
		AutoVoteMode = userCfg.AutoVoteMode or "ExpertOrHard", -- OFF | ExpertOrHard | ExpertOnly | HardOnly
		AutoVoteDelay = tonumber(userCfg.AutoVoteDelay) or 1.4,
		AntiIdle = (userCfg.AntiIdle ~= false),
		ShowRadarHud = (userCfg.ShowRadarHud == true),
		GoalType = userCfg.GoalType or "EXP",
		GoalTarget = tonumber(userCfg.GoalTarget) or 50000,
		DockAlign = userCfg.DockAlign or "Center",
		HubKeybind = userCfg.HubKeybind or "RightControl",
		Colors = {
			Running = uColors.Running or 0x34D399,
			Round = uColors.Round or 0xE5E7EB,
			LevelUp = uColors.LevelUp or 0xF5C542,
			Milestone = uColors.Milestone or 0x60A5FA,
		},
		Shader = {
			AutoEnable = (uShader.AutoEnable == true),
			FloorGloss = uShader.FloorGloss or "Kaca",
			MaterialFilter = uShader.MaterialFilter or "All",
			AvatarMirror = (uShader.AvatarMirror ~= false),
			MirrorOpacity = tonumber(uShader.MirrorOpacity) or 0.56,
			SkyPreset = uShader.SkyPreset or "Cerah",
			Weather = uShader.Weather or "Cerah",
			BlurLevel = uShader.BlurLevel or "Sedang",
			FocusDistance = tonumber(uShader.FocusDistance) or 30,
			ClockTime = tonumber(uShader.ClockTime) or 14.5,
			FpsGuard = (uShader.FpsGuard ~= false),
			FpsThreshold = tonumber(uShader.FpsThreshold) or 25,
		},
	}

	-- // Load Modul Resmi Evade (UserData)
	local MODS = {}
	do
		local function safeReq(parts)
			local cur = ReplicatedStorage
			for i = 1, #parts do
				if not cur then return nil end
				cur = cur:FindFirstChild(parts[i])
			end
			if not cur or not cur:IsA("ModuleScript") then return nil end
			local ok, res = pcall(require, cur)
			return (ok and type(res) == "table") and res or nil
		end
		MODS.Progression = safeReq({ "Client", "Services", "UserData", "Progression" })
		MODS.Currency = safeReq({ "Client", "Services", "UserData", "Currency" })
		MODS.Counters = safeReq({ "Client", "Services", "UserData", "Counters" })
		MODS.Event = safeReq({ "Client", "Services", "UserData", "Event" })
		MODS.Multipliers = safeReq({ "Client", "Services", "UserData", "Multipliers" })
	end

	-- // Locked UI Paths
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

		VoteActivePopup = { "Shared", "Popups", "VoteActive" },
		VotePopup = { "Shared", "Popups", "Vote" },
		VoteActiveRemaining = { "Shared", "Popups", "VoteActive", "Top", "Countdown", "Remaining" },
		VoteRemaining = { "Shared", "Popups", "Vote", "Countdown", "Remaining" },
		RewardsPopup = { "Shared", "Popups", "Rewards" },
	}

	-- // Shared Runtime State
	local RT = {
		lastSentTime = 0,
		roundActive = false,
		roundStartTime = os.clock(),
		notInRoundTime = 0,
		processingRoundEnd = false,
		lastReportedStats = nil,
		lastKnownTickets = nil,
		lastWatcherTick = 0,
		lastSentRoundKey = nil,
		roundSeq = 0,

		cachedRoundTimerLbl = nil,
		cachedInterTimerLbl = nil,
		lastTimerScanAt = 0,
		voteLastSec = nil,
		voteEverTicked = false,
		lastRoundState = { phase = "IDLE", inRound = false, timerSec = nil, timerSrc = nil, src = "Idle" },

		timerState = { phase = "IDLE", maxSec = 0, lastSec = nil, lastSyncAt = 0, collapsed = false },
		session = {
			rounds = 0,
			expEarned = 0,
			tokensEarned = 0,
			ticketsEarned = 0,
			pointsEarned = 0,
			survivalsEarned = 0,
			totalDuration = 0,
			lastDelta = nil,
			lastTier = nil,
			lastStreakMilestone = 0,
		},
		fps = 60,
		fpsFrames = 0,
		fpsLastSample = os.clock(),
		toastToken = 0,
		hubVisible = false,
		activeTab = "Home",
		rejoinConfirmAt = 0,

		-- Rewards Auto-Close State
		lastPopupStatus = "Hidden",
		lastClosedBtnName = "-",
		closedPopupCount = 0,
		rewardsVisibleSince = nil,
		rewardsCloseAttempts = 0,
		lastRewardsCloseTry = 0,

		-- Auto-Vote State
		voteWindowId = 0,
		voteWindowActive = false,
		voteSeenAt = nil,
		votedInWindow = false,
		lastVoteResult = "Idle",
		lastVoteDiff = "-",
		voteCount = 0,

		bookmarks = {},
		threats = {},
		roster = { alive = 0, downed = 0, total = 0, downedNames = {} },
		lastToolsTick = 0,
		webhookQueue = {},
		webhookWorkerBusy = false,
		lastWebhookStatus = "Idle",
		lastWebhookCode = "-",
	}

	-- // iOS Dark Glassmorphism Palette
	local C = {
		Bg = Color3.fromRGB(16, 16, 20),
		Surface = Color3.fromRGB(24, 24, 30),
		Chip = Color3.fromRGB(34, 34, 42),
		ChipActive = Color3.fromRGB(244, 244, 246),
		Text = Color3.fromRGB(244, 244, 246),
		Sub = Color3.fromRGB(161, 161, 170),
		Dim = Color3.fromRGB(115, 115, 126),
		Dark = Color3.fromRGB(16, 16, 20),
		White = Color3.fromRGB(255, 255, 255),
		Green = Color3.fromRGB(52, 211, 153),
		Blue = Color3.fromRGB(96, 165, 250),
		Amber = Color3.fromRGB(245, 197, 66),
		Red = Color3.fromRGB(248, 113, 113),
		DangerBg = Color3.fromRGB(44, 28, 32),
	}

	local ACCENTS = {
		active = C.Green, reload = C.Blue, success = C.Green,
		round = Color3.fromRGB(229, 231, 235), levelup = C.Amber,
		milestone = C.Blue, error = C.Red,
	}
	local BADGES = {
		active = "LIVE", reload = "RLD", success = "OK",
		round = "INFO", levelup = "LVL+", milestone = "GOAL", error = "ERR",
	}
	local PHASE_META = {
		INTERMISSION = { label = "INTERMISSION", color = C.Amber },
		ROUND = { label = "ROUND AKTIF", color = C.Green },
		SPECIAL = { label = "SPECIAL ROUND", color = C.Red },
		IDLE = { label = "LOBBY / MENU", color = C.Sub },
	}

	-- // Helpers
	local Util = {}

	function Util.mountGui(gui)
		local mounted = false
		if type(gethui) == "function" then
			local ok, hui = pcall(gethui)
			if ok and typeof(hui) == "Instance" then
				mounted = pcall(function() gui.Parent = hui end)
			end
		end
		if not mounted then
			local okCore, coreGui = pcall(function() return game:GetService("CoreGui") end)
			if okCore and coreGui then mounted = pcall(function() gui.Parent = coreGui end) end
		end
		if not mounted then gui.Parent = PlayerGui end
	end

	function Util.findByPath(root, parts)
		local cur = root
		for i = 1, #parts do
			if not cur then return nil end
			cur = cur:FindFirstChild(parts[i])
		end
		return cur
	end

	function Util.getShortPath(obj)
		if not obj then return "nil" end
		local parts = {}
		local cur = obj
		while cur and cur ~= PlayerGui and cur ~= game do
			table.insert(parts, 1, cur.Name)
			cur = cur.Parent
		end
		return table.concat(parts, ".")
	end

	function Util.stripRichText(raw)
		if type(raw) ~= "string" then return "" end
		return (raw:gsub("<[^>]->", ""))
	end

	function Util.getTextLabel(parts)
		local inst = Util.findByPath(PlayerGui, parts)
		if inst and (inst:IsA("TextLabel") or inst:IsA("TextButton")) then return inst end
		return nil
	end

	function Util.getText(parts, fbParts)
		local lbl = Util.getTextLabel(parts)
		if lbl then
			local t = Util.stripRichText(lbl.Text)
			if t ~= "" then return t end
		end
		if fbParts then
			local fb = Util.getTextLabel(fbParts)
			if fb then
				local t = Util.stripRichText(fb.Text)
				if t ~= "" then return t end
			end
		end
		return nil
	end

	function Util.isVisibleNow(obj)
		if not obj or not obj.Parent then return false end
		local cur = obj
		while cur and cur ~= PlayerGui do
			if cur:IsA("ScreenGui") then return cur.Enabled
			elseif cur:IsA("GuiObject") and not cur.Visible then return false end
			cur = cur.Parent
		end
		return false
	end

	function Util.parseNumber(raw)
		if type(raw) == "number" then return math.floor(raw + 0.5) end
		if type(raw) ~= "string" then return nil end
		local cleaned = Util.stripRichText(raw):gsub(",", "")
		local numStr, suffix = cleaned:match("(%d+%.?%d*)%s*([KkMmBb])%f[^%a]")
		if not numStr then numStr = cleaned:match("(%d+%.?%d*)"); suffix = "" end
		if not numStr then return nil end
		local n = tonumber(numStr)
		if not n then return nil end
		suffix = string.lower(suffix or "")
		if suffix == "k" then n = n * 1000
		elseif suffix == "m" then n = n * 1000000
		elseif suffix == "b" then n = n * 1000000000 end
		return math.floor(n + 0.5)
	end

	function Util.parseExpPair(raw)
		if type(raw) ~= "string" then return nil, nil end
		local clean = Util.stripRichText(raw)
		if clean:match("%d+:%d+") then return nil, nil end
		local cStr, mStr = clean:match("([%d,%.]+[KkMmBb]?)%s*/%s*([%d,%.]+[KkMmBb]?)")
		if not cStr or not mStr then return nil, nil end
		local c, m = Util.parseNumber(cStr), Util.parseNumber(mStr)
		if c and m and m > 0 and c >= 0 then return c, m end
		return nil, nil
	end

	function Util.parseTimerSeconds(raw, allowBare)
		if type(raw) ~= "string" then return nil end
		local clean = Util.stripRichText(raw)
		if clean == "" then return nil end
		local h, m, s = clean:match("(%d+):(%d+):(%d+)")
		if h then
			local tot = tonumber(h) * 3600 + tonumber(m) * 60 + tonumber(s)
			if tot and tot <= 3600 then return tot end
		end
		local m2, s2 = clean:match("(%d+):(%d+)")
		if m2 then
			local tot = tonumber(m2) * 60 + tonumber(s2)
			if tot and tonumber(s2) < 60 and tot <= 3600 then return tot end
		end
		local m3, s3 = clean:match("(%d+)%s*[mM]%s*(%d+)%s*[sS]?")
		if m3 then return tonumber(m3) * 60 + tonumber(s3) end
		local sUnit = clean:match("^%s*(%d+%.?%d*)%s*[sS]%s*$")
		if sUnit then
			local n = tonumber(sUnit)
			if n and n <= 3600 then return math.floor(n + 0.5) end
		end
		if allowBare then
			local sOnly = clean:match("^%s*(%d+)%s*$")
			if sOnly then
				local n = tonumber(sOnly)
				if n and n <= 900 then return n end
			end
		end
		return nil
	end

	function Util.formatNumber(n)
		if n == nil then return "N/A" end
		local sign = n < 0 and "-" or ""
		local s = tostring(math.floor(math.abs(n)))
		return sign .. s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
	end

	function Util.formatCompact(n)
		if n == nil then return "0" end
		local a = math.abs(n)
		if a >= 1000000 then return string.format("%.1fM", n / 1000000) end
		if a >= 1000 then return string.format("%.1fk", n / 1000) end
		return tostring(math.floor(n + 0.5))
	end

	function Util.formatDelta(n)
		if n == nil then return "N/A" end
		if n > 0 then return "+" .. Util.formatNumber(n)
		elseif n < 0 then return Util.formatNumber(n) .. " (pakai)"
		else return "+0" end
	end

	function Util.formatInlineDelta(n)
		if n == nil or n == 0 then return "" end
		return (n > 0) and (" *(+" .. Util.formatNumber(n) .. ")*") or (" *(" .. Util.formatNumber(n) .. ")*")
	end

	function Util.formatDuration(sec)
		if not sec or sec < 0 then return "-" end
		sec = math.floor(sec + 0.5)
		local m, s = math.floor(sec / 60), sec % 60
		if m >= 60 then return string.format("%dj %02dm %02ds", math.floor(m / 60), m % 60, s) end
		return string.format("%02dm %02ds", m, s)
	end

	function Util.formatCountdown(sec)
		if sec == nil or sec < 0 then return "--:--" end
		sec = math.max(0, math.floor(sec + 0.5))
		local h = math.floor(sec / 3600)
		local m = math.floor((sec % 3600) / 60)
		local s = sec % 60
		if h > 0 then return string.format("%d:%02d:%02d", h, m, s) end
		return string.format("%02d:%02d", m, s)
	end

	function Util.formatShortRemaining(sec)
		if sec == nil or sec < 0 then return "-" end
		sec = math.max(0, math.floor(sec + 0.5))
		local h = math.floor(sec / 3600)
		local m = math.floor((sec % 3600) / 60)
		local s = sec % 60
		if h > 0 then return string.format("%dj %dm %ds", h, m, s)
		elseif m > 0 then return string.format("%dm %ds", m, s)
		else return string.format("%ds", s) end
	end

	function Util.buildProgressBar(cur, mx, width)
		width = width or 10
		if not cur or not mx or mx <= 0 then return "`" .. string.rep("▱", width) .. "`  **N/A**" end
		local ratio = math.clamp(cur / mx, 0, 1)
		local filled = math.floor(ratio * width + 0.5)
		local pct = math.floor(ratio * 1000 + 0.5) / 10
		return "`" .. string.rep("▰", filled) .. string.rep("▱", width - filled) .. "`  **" .. string.format("%.1f%%", pct) .. "**"
	end

	function Util.censorDisplayName(rawName)
		if type(rawName) ~= "string" or rawName == "" then return "***" end
		local ok, result = pcall(function()
			if CONFIG.MaskStyle == "full" then return string.rep("*", math.min(utf8.len(rawName) or #rawName, 6)) end
			if CONFIG.MaskStyle == "half" then
				local chars = {}
				for _, code in utf8.codes(rawName) do table.insert(chars, utf8.char(code)) end
				local keep = math.max(1, math.floor(#chars * 0.4))
				for i = 1, #chars do if i > keep and chars[i] ~= " " then chars[i] = "*" end end
				return table.concat(chars)
			end
			local words = {}
			for word in rawName:gmatch("%S+") do
				local wc = {}
				for _, code in utf8.codes(word) do table.insert(wc, utf8.char(code)) end
				if #wc <= 2 then table.insert(words, string.rep("*", #wc))
				else table.insert(words, wc[1] .. string.rep("*", #wc - 2) .. wc[#wc]) end
			end
			return table.concat(words, " ")
		end)
		return (ok and result) or "***"
	end

	function Util.copyText(text)
		if type(setclipboard) == "function" then return pcall(setclipboard, text)
		elseif type(toclipboard) == "function" then return pcall(toclipboard, text)
		elseif type(Clipboard) == "table" and type(Clipboard.set) == "function" then return pcall(Clipboard.set, text) end
		return false
	end

	function Util.getHttpRequest()
		return request or http_request or (http and http.request) or (syn and syn.request) or (fluxus and fluxus.request)
	end

	function Util.fireGuiButton(btn)
		if not btn or not btn.Parent then return false end
		local fired = false
		if type(firesignal) == "function" then
			local ok1 = pcall(firesignal, btn.Activated)
			local ok2 = pcall(firesignal, btn.MouseButton1Click)
			fired = ok1 or ok2
		end
		if not fired and type(getconnections) == "function" then
			for _, sig in ipairs({ btn.Activated, btn.MouseButton1Click }) do
				local okC, conns = pcall(getconnections, sig)
				if okC and type(conns) == "table" then
					for _, cn in ipairs(conns) do
						if cn and type(cn.Fire) == "function" then
							pcall(function() cn:Fire() end)
							fired = true
						end
					end
				end
			end
		end
		if not fired and okVIM and VirtualInputManager then
			local sg = btn:FindFirstAncestorOfClass("ScreenGui")
			local inset = Vector2.zero
			if sg and not sg.IgnoreGuiInset then
				local okI, ins = pcall(function() return GuiService:GetGuiInset() end)
				if okI and typeof(ins) == "Vector2" then inset = ins end
			end
			local x = btn.AbsolutePosition.X + btn.AbsoluteSize.X * 0.5 + inset.X
			local y = btn.AbsolutePosition.Y + btn.AbsoluteSize.Y * 0.5 + inset.Y
			pcall(function()
				VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
				task.wait(0.05)
				VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1)
			end)
			fired = true
		end
		return fired
	end

	-- // Toast Notification
	local function showToast(kind, title, subtitle, duration)
		if not CONFIG.ShowGameNotif or not isAlive() then return end
		duration = duration or 3.2
		task.spawn(function()
			pcall(function()
				local gui = state.guis.toast
				if not gui or not gui.Parent then
					gui = Instance.new("ScreenGui")
					gui.Name = "AkioHubToastUI"; gui.ResetOnSpawn = false; gui.IgnoreGuiInset = true
					gui.DisplayOrder = 1002; gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
					Util.mountGui(gui); state.guis.toast = gui
				end
				for _, ch in ipairs(gui:GetChildren()) do ch:Destroy() end
				RT.toastToken = RT.toastToken + 1
				local myTok = RT.toastToken

				local cam = workspace.CurrentCamera
				local vpW = (cam and cam.ViewportSize.X) or 800
				local cardW = math.clamp(vpW - 36, 220, 310)
				local accent = ACCENTS[kind] or ACCENTS.round
				local startY = CONFIG.ShowTimerGui and 56 or 22
				local targetY = CONFIG.ShowTimerGui and 68 or 50

				local card = Instance.new("Frame")
				card.AnchorPoint = Vector2.new(0.5, 0); card.Size = UDim2.new(0, cardW, 0, 48)
				card.Position = UDim2.new(0.5, 0, 0, startY); card.BackgroundColor3 = C.Bg
				card.BackgroundTransparency = 1; card.BorderSizePixel = 0; card.Parent = gui
				Instance.new("UICorner", card).CornerRadius = UDim.new(0, 14)

				local st = Instance.new("UIStroke", card); st.Color = C.White; st.Thickness = 1; st.Transparency = 1
				local dot = Instance.new("Frame", card)
				dot.AnchorPoint = Vector2.new(0, 0.5); dot.Size = UDim2.new(0, 7, 0, 7); dot.Position = UDim2.new(0, 13, 0.5, 0)
				dot.BackgroundColor3 = accent; dot.BackgroundTransparency = 1; dot.BorderSizePixel = 0
				Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)

				local badge = Instance.new("Frame", card)
				badge.AnchorPoint = Vector2.new(1, 0.5); badge.Size = UDim2.new(0, 40, 0, 19); badge.Position = UDim2.new(1, -11, 0.5, 0)
				badge.BackgroundColor3 = C.White; badge.BackgroundTransparency = 1; badge.BorderSizePixel = 0
				Instance.new("UICorner", badge).CornerRadius = UDim.new(0, 6)

				local bLbl = Instance.new("TextLabel", badge)
				bLbl.Size = UDim2.new(1, 0, 1, 0); bLbl.BackgroundTransparency = 1; bLbl.Font = Enum.Font.GothamBold
				bLbl.Text = BADGES[kind] or "INFO"; bLbl.TextSize = 9; bLbl.TextColor3 = accent; bLbl.TextTransparency = 1

				local tLbl = Instance.new("TextLabel", card)
				tLbl.Size = UDim2.new(1, -88, 0, 16); tLbl.Position = UDim2.new(0, 28, 0, 8); tLbl.BackgroundTransparency = 1
				tLbl.Font = Enum.Font.GothamBold; tLbl.Text = tostring(title or "AkioHub"); tLbl.TextSize = 11
				tLbl.TextColor3 = C.Text; tLbl.TextTransparency = 1; tLbl.TextXAlignment = Enum.TextXAlignment.Left; tLbl.TextTruncate = Enum.TextTruncate.AtEnd

				local sLbl = Instance.new("TextLabel", card)
				sLbl.Size = UDim2.new(1, -88, 0, 14); sLbl.Position = UDim2.new(0, 28, 0, 25); sLbl.BackgroundTransparency = 1
				sLbl.Font = Enum.Font.GothamMedium; sLbl.Text = tostring(subtitle or ""); sLbl.TextSize = 10
				sLbl.TextColor3 = C.Sub; sLbl.TextTransparency = 1; sLbl.TextXAlignment = Enum.TextXAlignment.Left; sLbl.TextTruncate = Enum.TextTruncate.AtEnd

				local inInfo = TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
				TweenService:Create(card, inInfo, { Position = UDim2.new(0.5, 0, 0, targetY), BackgroundTransparency = 0.12 }):Play()
				TweenService:Create(st, inInfo, { Transparency = 0.85 }):Play()
				TweenService:Create(dot, inInfo, { BackgroundTransparency = 0 }):Play()
				TweenService:Create(badge, inInfo, { BackgroundTransparency = 0.9 }):Play()
				TweenService:Create(bLbl, inInfo, { TextTransparency = 0 }):Play()
				TweenService:Create(tLbl, inInfo, { TextTransparency = 0 }):Play()
				TweenService:Create(sLbl, inInfo, { TextTransparency = 0 }):Play()

				task.wait(duration)
				if myTok ~= RT.toastToken or not card.Parent or not isAlive() then return end

				local outInfo = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
				TweenService:Create(card, outInfo, { Position = UDim2.new(0.5, 0, 0, startY), BackgroundTransparency = 1 }):Play()
				TweenService:Create(st, outInfo, { Transparency = 1 }):Play()
				TweenService:Create(dot, outInfo, { BackgroundTransparency = 1 }):Play()
				TweenService:Create(badge, outInfo, { BackgroundTransparency = 1 }):Play()
				TweenService:Create(bLbl, outInfo, { TextTransparency = 1 }):Play()
				TweenService:Create(tLbl, outInfo, { TextTransparency = 1 }):Play()
				TweenService:Create(sLbl, outInfo, { TextTransparency = 1 }):Play()
				task.wait(0.25)
				if myTok == RT.toastToken and card.Parent then card:Destroy() end
			end)
		end)
	end
	state.notify = showToast

	-- // Stats Engine
	local Stats = {}
	do
		local function callMod(mod, fnName, ...)
			if not mod or type(mod[fnName]) ~= "function" then return false, nil end
			local ok, res = pcall(mod[fnName], ...)
			return ok, ok and res or nil
		end

		local function lookupCI(tbl, keys)
			if type(tbl) ~= "table" then return nil end
			for _, w in ipairs(keys) do
				local wl = string.lower(w)
				for k, v in pairs(tbl) do
					if type(v) == "number" and string.lower(tostring(k)) == wl then return v end
				end
			end
			return nil
		end

		local function lookupEvCurr(tbl)
			if type(tbl) ~= "table" then return nil end
			local ex = lookupCI(tbl, { "Tickets", "Stars", "WinterStars", "EventCurrency", "Snowflakes", "Candy", "Emblems" })
			if ex ~= nil then return ex end
			for k, v in pairs(tbl) do
				if type(v) == "number" then
					local kl = string.lower(tostring(k))
					if (kl:find("star") or kl:find("ticket") or kl:find("winter") or kl:find("event"))
						and not kl:find("token") and not kl:find("point") and not kl:find("cash") and not kl:find("voucher")
					then return v end
				end
			end
			return nil
		end

		function Stats.read()
			local s = { dataSource = "UI" }
			local prog = MODS.Progression
			if prog then
				local ok, pTbl = callMod(prog, "Get")
				if ok and type(pTbl) == "table" then
					if type(pTbl.XP) == "number" then s.expCur = math.floor(pTbl.XP + 0.5); s.dataSource = "API" end
					if type(pTbl.Level) == "number" then s.level = math.floor(pTbl.Level + 0.5); s.dataSource = "API" end
				end
				if s.expCur == nil then local o, v = callMod(prog, "XP"); if o and type(v) == "number" then s.expCur = math.floor(v + 0.5); s.dataSource = "API" end end
				if s.level == nil then local o, v = callMod(prog, "Level"); if o and type(v) == "number" then s.level = math.floor(v + 0.5); s.dataSource = "API" end end
				local oR, req = callMod(prog, "RequiredXP"); if oR and type(req) == "number" and req > 0 then s.expMax = math.floor(req + 0.5) end
				local oN, nxt = callMod(prog, "XPToNextLevel"); if oN and type(nxt) == "number" and nxt >= 0 then s.xpToNext = math.floor(nxt + 0.5) end
			end

			local curr = MODS.Currency
			if curr then
				local ok, cTbl = callMod(curr, "All")
				if ok and type(cTbl) == "table" then
					s.tokens = lookupCI(cTbl, { "Tokens", "Cash", "Money" })
					s.points = lookupCI(cTbl, { "Points", "Point" })
					s.tickets = lookupEvCurr(cTbl)
					s.vouchers = lookupCI(cTbl, { "Vouchers", "Voucher" })
				end
				if s.tokens == nil then local o, v = callMod(curr, "Balance", "Tokens"); if o and type(v) == "number" then s.tokens = math.floor(v + 0.5) end end
				if s.points == nil then local o, v = callMod(curr, "Balance", "Points"); if o and type(v) == "number" then s.points = math.floor(v + 0.5) end end
				if s.tickets == nil then
					for _, bk in ipairs({ "Tickets", "Stars", "WinterStars", "EventCurrency" }) do
						local o, v = callMod(curr, "Balance", bk)
						if o and type(v) == "number" and (v > 0 or RT.lastKnownTickets == nil) then s.tickets = math.floor(v + 0.5); break end
					end
				end
			end

			if MODS.Counters then
				local ok, cntTbl = callMod(MODS.Counters, "All")
				if ok and type(cntTbl) == "table" then
					s.survivals = lookupCI(cntTbl, { "Survivals", "Survival" })
					s.streak = lookupCI(cntTbl, { "Streak", "WinStreak", "SurvivalStreak" })
				end
			end

			if MODS.Event then
				local oT, tier = callMod(MODS.Event, "GetProgressTier"); if oT and type(tier) == "number" then s.eventTier = tier end
				if s.tickets == nil or (s.tickets == 0 and (RT.lastKnownTickets or 0) > 0) then
					local oB, eb = callMod(MODS.Event, "Balance")
					if oB and type(eb) == "number" and eb > 0 then s.tickets = math.floor(eb + 0.5)
					else
						local oM, mtr = callMod(MODS.Event, "GetMeter")
						if oM and type(mtr) == "table" and type(mtr.Value) == "number" and mtr.Value > 0 then s.tickets = math.floor(mtr.Value + 0.5) end
					end
				end
			end

			if MODS.Multipliers then
				local ok, mTbl = callMod(MODS.Multipliers, "GetAll")
				if ok and type(mTbl) == "table" then
					if type(mTbl.Experience) == "table" and type(mTbl.Experience.total) == "number" then s.expMult = mTbl.Experience.total end
					if type(mTbl.Tokens) == "table" and type(mTbl.Tokens.total) == "number" then s.tokensMult = mTbl.Tokens.total end
				end
			end

			if s.expCur == nil or s.expMax == nil then
				local c, m = Util.parseExpPair(Util.getText(PATHS.Experience))
				if s.expCur == nil and c ~= nil then s.expCur = c end
				if s.expMax == nil and m ~= nil then s.expMax = m end
			end
			if s.level == nil then s.level = Util.parseNumber(Util.getText(PATHS.Level)) end
			if s.tokens == nil then s.tokens = Util.parseNumber(Util.getText(PATHS.Tokens, PATHS.TokensFallback)) end
			if s.points == nil then s.points = Util.parseNumber(Util.getText(PATHS.Points, PATHS.PointsFallback)) end

			local uiTk = Util.parseNumber(Util.getText(PATHS.Tickets))
			if s.tickets == nil or (s.tickets == 0 and uiTk ~= nil and uiTk > 0) then s.tickets = uiTk end
			if s.tickets == 0 and RT.lastKnownTickets and RT.lastKnownTickets > 0 and uiTk == nil then s.tickets = RT.lastKnownTickets
			elseif s.tickets ~= nil then RT.lastKnownTickets = s.tickets end

			if s.vouchers == nil then s.vouchers = Util.parseNumber(Util.getText(PATHS.Vouchers)) end
			if s.survivals == nil then s.survivals = Util.parseNumber(Util.getText(PATHS.Survivals)) end
			if s.streak == nil then s.streak = Util.parseNumber(Util.getText(PATHS.Streak)) end

			local vr = Util.getText(PATHS.Version)
			s.version = vr and (vr:match("([%d%.]+)") or vr) or nil
			return s
		end

		function Stats.delta(before, after)
			local d = { prevLevel = before and before.level or nil, leveledUp = false }
			if not before or not after then return d end
			if before.tokens ~= nil and after.tokens ~= nil then d.tokens = after.tokens - before.tokens end
			if before.points ~= nil and after.points ~= nil then d.points = after.points - before.points end
			if before.tickets ~= nil and after.tickets ~= nil then d.tickets = after.tickets - before.tickets end
			if before.survivals ~= nil and after.survivals ~= nil then d.survivals = after.survivals - before.survivals end

			if before.level ~= nil and after.level ~= nil and after.level > before.level then
				d.leveledUp = true
				if (after.level - before.level == 1) and before.expCur ~= nil and before.expMax ~= nil and after.expCur ~= nil then
					d.exp = (before.expMax - before.expCur) + after.expCur
				end
			elseif before.expMax ~= nil and after.expMax ~= nil and after.expMax > before.expMax then
				d.leveledUp = true
				if before.expCur ~= nil and after.expCur ~= nil then d.exp = (before.expMax - before.expCur) + after.expCur end
			elseif before.expCur ~= nil and after.expCur ~= nil then
				d.exp = after.expCur - before.expCur
			end
			return d
		end

		function Stats.hasChange(b, a)
			if not b or not a then return false end
			return (b.level ~= nil and a.level ~= nil and a.level ~= b.level)
				or (b.expCur ~= nil and a.expCur ~= nil and a.expCur ~= b.expCur)
				or (b.tokens ~= nil and a.tokens ~= nil and a.tokens ~= b.tokens)
				or (b.tickets ~= nil and a.tickets ~= nil and a.tickets ~= b.tickets)
				or (b.points ~= nil and a.points ~= nil and a.points ~= b.points)
				or (b.survivals ~= nil and a.survivals ~= nil and a.survivals ~= b.survivals)
		end

		function Stats.hasPositive(d)
			if not d then return false end
			return d.leveledUp or (d.exp and d.exp > 0) or (d.tokens and d.tokens > 0)
				or (d.tickets and d.tickets > 0) or (d.points and d.points > 0) or (d.survivals and d.survivals > 0)
		end
	end

	-- // Strict Smart Timer Engine
	local Timer = {}
	do
		local BAD_PATHS = {
			"akiohub", "evadephasetimerui", "evadewebhooktoastui", "evadeshaderpanelui",
			"chat", "leaderboard", "rewards", "overview", "safespot",
			"fallen", "downed", "respawn", "specialround",
			"shop", "inventory", "eventpage", "homepage",
			"missionspage", "medalpage", "settings", "toast", "touchgui",
			"cooldown", "ability", "perk", "item", "deploy", "spawn",
			"boost", "revive", "vote", "cola", "emote",
		}
		local BAD_WORDS = { "/", "%", "$", "xp", "exp", "lvl", "lv.", "hp", "fps", "ping", "stud", "ends in" }

		local function isBadPath(lp, phase)
			if phase ~= "INTERMISSION" and lp:find("intermission", 1, true) then return true end
			for _, b in ipairs(BAD_PATHS) do if lp:find(b, 1, true) then return true end end
			return false
		end

		local function extractNode(node)
			if not node or not node.Parent then return nil, nil end
			if node:IsA("TextLabel") or node:IsA("TextButton") then return Util.parseTimerSeconds(node.Text, false), node end
			for _, d in ipairs(node:GetDescendants()) do
				if d:IsA("TextLabel") or d:IsA("TextButton") then
					local sec = Util.parseTimerSeconds(d.Text, false)
					if sec and sec > 0 then return sec, d end
				end
			end
			return nil, nil
		end

		local function pickVisible(...)
			local nodes = { ... }
			for i = 1, #nodes do
				local n = nodes[i]
				if n and Util.isVisibleNow(n) then local s, l = extractNode(n); if s and s > 0 then return s, l end end
			end
			for i = 1, #nodes do
				local n = nodes[i]
				if n and Util.isVisibleNow(n) then local s, l = extractNode(n); if s ~= nil then return s, l end end
			end
			return nil, nil
		end

		local function readVoteRemaining(maxAllowed)
			local aLbl = Util.getTextLabel(PATHS.VoteActiveRemaining)
			local vLbl = Util.getTextLabel(PATHS.VoteRemaining)
			local sec, src = nil, nil
			if aLbl and Util.isVisibleNow(aLbl) then local s = Util.parseTimerSeconds(aLbl.Text, false); if s and s > 0 and s <= maxAllowed then sec, src = s, "VoteActive.Remaining" end end
			if not sec and vLbl and Util.isVisibleNow(vLbl) then local s = Util.parseTimerSeconds(vLbl.Text, false); if s and s > 0 and s <= maxAllowed then sec, src = s, "Vote.Remaining" end end
			if not sec and aLbl then local s = Util.parseTimerSeconds(aLbl.Text, false); if s and s > 0 and s <= maxAllowed then sec, src = s, "VoteActive.Remaining[H]" end end
			if not sec and vLbl then local s = Util.parseTimerSeconds(vLbl.Text, false); if s and s > 0 and s <= maxAllowed then sec, src = s, "Vote.Remaining[H]" end end
			if sec then
				if RT.voteLastSec and sec ~= RT.voteLastSec then RT.voteEverTicked = true end
				RT.voteLastSec = sec
				return sec, src
			end
			return nil, nil
		end

		local function scanGui(phase)
			local conts = {}
			local gh, gm, mn = PlayerGui:FindFirstChild("GameHud"), PlayerGui:FindFirstChild("Game"), PlayerGui:FindFirstChild("Menu")
			local sp = mn and mn:FindFirstChild("Views") and mn.Views:FindFirstChild("Spectate")
			local im = mn and mn:FindFirstChild("IntermissionTimer")
			if phase == "INTERMISSION" then
				if im then table.insert(conts, im) end
				if gh and gh:FindFirstChild("Round") then table.insert(conts, gh.Round) end
				if sp then table.insert(conts, sp) end
			else
				if gh and gh:FindFirstChild("Round") then table.insert(conts, gh.Round) end
				if gh then table.insert(conts, gh) end
				if gm then table.insert(conts, gm) end
				if sp then table.insert(conts, sp) end
			end
			local bestLbl, bestSec, bestScore = nil, nil, -1
			local seen = {}
			for _, cont in ipairs(conts) do
				local ok, descs = pcall(function() return cont:GetDescendants() end)
				if ok and descs then
					for _, obj in ipairs(descs) do
						if not seen[obj] and (obj:IsA("TextLabel") or obj:IsA("TextButton")) and Util.isVisibleNow(obj) then
							seen[obj] = true
							local raw = Util.stripRichText(obj.Text)
							if #raw > 0 and #raw <= 24 then
								local lr, bad = raw:lower(), false
								for _, w in ipairs(BAD_WORDS) do if lr:find(w, 1, true) then bad = true; break end end
								if not bad and not isBadPath(Util.getShortPath(obj):lower(), phase) then
									local oName = obj.Name:lower()
									local pName = (obj.Parent and obj.Parent.Name or ""):lower()
									local exact = (oName == "timer" or oName == "timeleft" or oName == "roundtimer")
									local sec = Util.parseTimerSeconds(raw, exact)
									if sec and sec > 0 and sec <= 1200 then
										local spath = Util.getShortPath(obj):lower()
										local sc = 100
										if raw:find(":", 1, true) then sc = sc + 60 end
										if spath:find("ingameround", 1, true) then sc = sc + 50 end
										if spath:find("roundtimer", 1, true) then sc = sc + 40 end
										if pName:find("timer", 1, true) or oName:find("timer", 1, true) then sc = sc + 25 end
										if phase ~= "INTERMISSION" and sec >= 30 then sc = sc + 25 end
										if sc > bestScore then bestScore, bestLbl, bestSec = sc, obj, sec end
									end
								end
							end
						end
					end
				end
			end
			return bestSec, bestLbl
		end

		local function checkNum(keyName, val, phase)
			if type(val) ~= "number" then return nil end
			local kl = tostring(keyName):lower()
			if not (kl:find("timer", 1, true) or kl:find("timeleft", 1, true) or kl:find("roundtime", 1, true) or kl:find("remaining", 1, true) or kl:find("roundend", 1, true)) then return nil end
			for _, bad in ipairs({ "servergametime", "gametime", "elapsed", "uptime", "event", "week", "season", "daily", "shop", "xp", "boost", "streak", "spawn", "prep", "grace", "delay", "cooldown", "vote", "revive", "nextbot" }) do
				if kl:find(bad, 1, true) then return nil end
			end
			if phase ~= "INTERMISSION" and kl:find("intermission", 1, true) then return nil end
			if val > 1700000000 then
				local okT, sNow = pcall(function() return workspace:GetServerTimeNow() end)
				local rem = val - (okT and sNow or os.time())
				if rem > 0 and rem <= 1200 then return math.floor(rem + 0.5) end
			elseif val > 0 and val <= 1200 then
				return math.floor(val + 0.5)
			end
			return nil
		end

		local function scanData(phase)
			local roots = { workspace, ReplicatedStorage }
			local wg = workspace:FindFirstChild("Game")
			if wg then table.insert(roots, wg); if wg:FindFirstChild("Stats") then table.insert(roots, wg.Stats) end end
			for _, r in ipairs(roots) do
				local ok, attrs = pcall(function() return r:GetAttributes() end)
				if ok and attrs then
					for k, v in pairs(attrs) do local sec = checkNum(k, v, phase); if sec then return sec, "Attr:" .. r.Name .. "." .. tostring(k) end end
				end
				if r ~= workspace and r ~= ReplicatedStorage then
					for _, ch in ipairs(r:GetChildren()) do
						if ch:IsA("NumberValue") or ch:IsA("IntValue") then
							local sec = checkNum(ch.Name, ch.Value, phase); if sec then return sec, "Val:" .. ch.Name end
						elseif ch:IsA("StringValue") then
							local kl = ch.Name:lower()
							if (kl:find("timer", 1, true) or kl:find("roundtime", 1, true)) and not kl:find("servergametime", 1, true) and not (phase ~= "INTERMISSION" and kl:find("intermission", 1, true)) then
								local sec = Util.parseTimerSeconds(ch.Value, false); if sec and sec > 0 and sec <= 1200 then return sec, "StrVal:" .. ch.Name end
							end
						end
					end
				end
			end
			return nil, nil
		end

		function Timer.readRoundState()
			local interAbout = Util.getTextLabel(PATHS.IntermissionAbout)
			local interTimer = Util.findByPath(PlayerGui, PATHS.IntermissionTimer)
			local specAbout = Util.getTextLabel(PATHS.SpectateAbout)
			local specTimer = Util.findByPath(PlayerGui, PATHS.SpectateTimer)
			local hudAbout = Util.getTextLabel(PATHS.HudRoundAbout)
			local hudTimer = Util.findByPath(PlayerGui, PATHS.HudRoundTimer)
			local ingameTimer = Util.findByPath(PlayerGui, PATHS.HudIngameTimer)
			local normalTitle = Util.getTextLabel(PATHS.NormalRoundTitle)
			local specialTitle = Util.getTextLabel(PATHS.SpecialRoundTitle)
			local gameHud, gameGui = PlayerGui:FindFirstChild("GameHud"), PlayerGui:FindFirstChild("Game")

			local hudUp = hudAbout and string.upper(Util.stripRichText(hudAbout.Text)) or ""
			local specUp = specAbout and string.upper(Util.stripRichText(specAbout.Text)) or ""
			local interUp = interAbout and string.upper(Util.stripRichText(interAbout.Text)) or ""

			local isInter, interSrc = false, nil
			if interAbout and Util.isVisibleNow(interAbout) and interUp:find("INTERMISSION", 1, true) then isInter, interSrc = true, "Menu.IntermissionTimer"
			elseif hudAbout and Util.isVisibleNow(hudAbout) and hudUp:find("INTERMISSION", 1, true) then isInter, interSrc = true, "GameHud.RoundTimer"
			elseif specAbout and Util.isVisibleNow(specAbout) and specUp:find("INTERMISSION", 1, true) then isInter, interSrc = true, "Spectate.RoundTimer"
			elseif interTimer and Util.isVisibleNow(interTimer) and (extractNode(interTimer) or 0) > 0 then isInter, interSrc = true, "Menu.IntermissionTimer.Timer" end

			local validHud = (not hudUp:find("INTERMISSION", 1, true)) and hudTimer or nil
			local validSpec = (not specUp:find("INTERMISSION", 1, true)) and specTimer or nil

			local inRound, isSpecial, roundSrc = false, false, nil
			if not isInter then
				if specAbout and Util.isVisibleNow(specAbout) and (specUp:find("ROUND ACTIVE", 1, true) or specUp:find("SPECIAL ROUND", 1, true)) then
					inRound, isSpecial, roundSrc = true, (specUp:find("SPECIAL ROUND", 1, true) ~= nil), "Spectate.RoundTimer"
				elseif ingameTimer and Util.isVisibleNow(ingameTimer) and (extractNode(ingameTimer) or 0) > 0 then inRound, roundSrc = true, "GameHud.IngameRoundTimer"
				elseif validHud and Util.isVisibleNow(validHud) and (extractNode(validHud) or 0) > 0 then inRound, roundSrc = true, "GameHud.RoundTimer.Timer"
				elseif (normalTitle and Util.isVisibleNow(normalTitle)) or (specialTitle and Util.isVisibleNow(specialTitle)) then inRound, isSpecial, roundSrc = true, (specialTitle ~= nil and Util.isVisibleNow(specialTitle)), "GameHud.RoundBanner"
				elseif (gameHud and gameHud:IsA("ScreenGui") and gameHud.Enabled) or (gameGui and gameGui:IsA("ScreenGui") and gameGui.Enabled) then inRound, roundSrc = true, "GameHud.Enabled" end
				if inRound and not isSpecial and specialTitle and Util.isVisibleNow(specialTitle) then isSpecial = true end
			end

			local phase, sec, tSrc = "IDLE", nil, nil
			if isInter then
				phase = "INTERMISSION"
				local lbl; sec, lbl = pickVisible(interTimer, hudTimer, specTimer)
				if lbl then tSrc = Util.getShortPath(lbl) end
				if (not sec or sec <= 0) and RT.cachedInterTimerLbl and Util.isVisibleNow(RT.cachedInterTimerLbl) then
					local cs = Util.parseTimerSeconds(RT.cachedInterTimerLbl.Text, false)
					if cs and cs > 0 and cs <= 1200 then sec, tSrc = cs, "Cache:" .. Util.getShortPath(RT.cachedInterTimerLbl) end
				end
				if not sec or sec <= 0 then local vs, vsrc = readVoteRemaining(60); if vs then sec, tSrc = vs, vsrc end end
			elseif inRound then
				phase = isSpecial and "SPECIAL" or "ROUND"
				local lbl; sec, lbl = pickVisible(ingameTimer, validHud, validSpec)
				if lbl then tSrc = Util.getShortPath(lbl) end
				if (not sec or sec <= 0) and RT.cachedRoundTimerLbl and Util.isVisibleNow(RT.cachedRoundTimerLbl) then
					local cs = Util.parseTimerSeconds(RT.cachedRoundTimerLbl.Text, false)
					if cs and cs > 0 and cs <= 1200 then sec, tSrc = cs, "Cache:" .. Util.getShortPath(RT.cachedRoundTimerLbl) end
				end
				if not sec or sec <= 0 then local vs, vsrc = readVoteRemaining(600); if vs then sec, tSrc = vs, vsrc end end
			end

			if phase ~= "IDLE" and (not sec or sec <= 0) then
				local now = os.clock()
				if (now - RT.lastTimerScanAt) >= 2.0 then
					RT.lastTimerScanAt = now
					local gs, gl = scanGui(phase)
					if gs and gl then sec, tSrc = gs, "Scan:" .. Util.getShortPath(gl)
						if phase == "INTERMISSION" then RT.cachedInterTimerLbl = gl else RT.cachedRoundTimerLbl = gl end
					else local ds, dsrc = scanData(phase); if ds then sec, tSrc = ds, dsrc end end
				end
			end

			local rawSec = sec
			if sec ~= nil then sec = math.max(0, sec + (CONFIG.TimerOffsetSeconds or 0)) end
			return { phase = phase, inRound = inRound, isIntermission = isInter, isSpecial = isSpecial, timerSec = sec, rawTimerSec = rawSec, timerSrc = tSrc, src = roundSrc or interSrc or "Idle" }
		end

		function Timer.forceRescan() RT.cachedRoundTimerLbl = nil; RT.cachedInterTimerLbl = nil; RT.lastTimerScanAt = 0 end
	end

	-- // Shader FX Engine
	local Shader = {
		enabled = CONFIG.Shader.AutoEnable, floorGloss = CONFIG.Shader.FloorGloss, materialFilter = CONFIG.Shader.MaterialFilter,
		avatarMirror = CONFIG.Shader.AvatarMirror, mirrorOpacity = math.clamp(CONFIG.Shader.MirrorOpacity, 0.25, 0.90),
		skyPreset = CONFIG.Shader.SkyPreset, weather = CONFIG.Shader.Weather, blurLevel = CONFIG.Shader.BlurLevel,
		focusDistance = math.clamp(CONFIG.Shader.FocusDistance, 14, 70), clockTime = math.clamp(CONFIG.Shader.ClockTime, 0, 23.99),
		fpsGuard = CONFIG.Shader.FpsGuard, fpsThreshold = CONFIG.Shader.FpsThreshold,
		backup = nil, fxOwned = {}, origDof = {}, origCc = {}, origBloom = {}, origAtm = nil, origSky = nil, origClouds = nil,
		modifiedFloors = {}, renderConn = nil, weatherFolder = nil, weatherParts = {}, weatherKind = "Cerah",
		mirrorFolder = nil, mirrorModel = nil, mirrorPairs = {}, lastMirrorChar = nil, nextLightningAt = 0, lightningUntil = 0,
		baseExposure = 0, frameParity = 0,
	}
	do
		local FLOOR_PRESETS = {
			Off = { refl = 0, mat = nil, ltm = 0 }, Halus = { refl = 0.24, mat = nil, ltm = 0.14 },
			Kaca = { refl = 0.45, mat = Enum.Material.SmoothPlastic, ltm = 0.22 }, Cermin = { refl = 0.72, mat = Enum.Material.SmoothPlastic, ltm = 0.30 },
		}
		local SKY_PRESETS = {
			Asli = nil,
			Cerah = { br = 2.6, amb = Color3.fromRGB(115, 130, 152), out = Color3.fromRGB(145, 168, 198), top = Color3.fromRGB(230, 240, 255), bot = Color3.fromRGB(170, 190, 210), exp = 0.12, atmC = Color3.fromRGB(185, 212, 245), atmD = Color3.fromRGB(130, 165, 215), den = 0.26, haze = 0.85, glare = 0.25, cCov = 0.42, cDen = 0.55, cCol = Color3.fromRGB(248, 250, 255), stars = 200, sun = 18, moon = 10, sat = 0.12, con = 0.08, tint = Color3.fromRGB(255, 255, 255), blm = 0.35 },
			Senja = { br = 2.1, amb = Color3.fromRGB(128, 92, 86), out = Color3.fromRGB(168, 114, 92), top = Color3.fromRGB(255, 192, 135), bot = Color3.fromRGB(120, 88, 98), exp = 0.15, atmC = Color3.fromRGB(248, 168, 116), atmD = Color3.fromRGB(150, 92, 115), den = 0.36, haze = 1.65, glare = 0.65, cCov = 0.56, cDen = 0.65, cCol = Color3.fromRGB(255, 200, 165), stars = 500, sun = 26, moon = 10, sat = 0.18, con = 0.10, tint = Color3.fromRGB(255, 232, 214), blm = 0.55 },
			Malam = { br = 1.25, amb = Color3.fromRGB(54, 62, 82), out = Color3.fromRGB(72, 84, 114), top = Color3.fromRGB(128, 152, 205), bot = Color3.fromRGB(45, 52, 72), exp = 0.18, atmC = Color3.fromRGB(64, 82, 122), atmD = Color3.fromRGB(32, 42, 68), den = 0.34, haze = 1.20, glare = 0.10, cCov = 0.35, cDen = 0.48, cCol = Color3.fromRGB(125, 140, 175), stars = 3500, sun = 12, moon = 18, sat = -0.04, con = 0.14, tint = Color3.fromRGB(220, 230, 255), blm = 0.48 },
			Salju = { br = 2.4, amb = Color3.fromRGB(126, 138, 156), out = Color3.fromRGB(165, 182, 204), top = Color3.fromRGB(232, 244, 255), bot = Color3.fromRGB(158, 178, 200), exp = 0.10, atmC = Color3.fromRGB(205, 222, 240), atmD = Color3.fromRGB(150, 174, 205), den = 0.42, haze = 1.75, glare = 0.18, cCov = 0.72, cDen = 0.72, cCol = Color3.fromRGB(238, 244, 252), stars = 0, sun = 16, moon = 12, sat = -0.10, con = 0.06, tint = Color3.fromRGB(238, 246, 255), blm = 0.42 },
			Mendung = { br = 1.55, amb = Color3.fromRGB(92, 98, 108), out = Color3.fromRGB(115, 122, 134), top = Color3.fromRGB(185, 192, 205), bot = Color3.fromRGB(108, 114, 124), exp = -0.04, atmC = Color3.fromRGB(142, 150, 162), atmD = Color3.fromRGB(98, 106, 120), den = 0.46, haze = 2.05, glare = 0.05, cCov = 0.88, cDen = 0.86, cCol = Color3.fromRGB(168, 174, 184), stars = 0, sun = 10, moon = 10, sat = -0.22, con = 0.09, tint = Color3.fromRGB(236, 240, 245), blm = 0.22 },
		}
		local BLUR_PRESETS = { Off = { far = 0, rad = 35, atmAdd = 0 }, Halus = { far = 0.30, rad = 34, atmAdd = 0.06 }, Sedang = { far = 0.60, rad = 26, atmAdd = 0.14 }, Kuat = { far = 0.88, rad = 18, atmAdd = 0.24 } }
		local SHADER_SLOTS = {
			["Mirror Day"] = { floorGloss = "Cermin", avatarMirror = true, mirrorOpacity = 0.62, skyPreset = "Cerah", weather = "Cerah", blurLevel = "Halus", focusDistance = 36, clockTime = 14.0, materialFilter = "All" },
			["Rain Noir"]  = { floorGloss = "Kaca", avatarMirror = true, mirrorOpacity = 0.56, skyPreset = "Malam", weather = "Hujan", blurLevel = "Sedang", focusDistance = 26, clockTime = 0.5, materialFilter = "Simple" },
			["Winter Fog"] = { floorGloss = "Halus", avatarMirror = false, mirrorOpacity = 0.45, skyPreset = "Salju", weather = "Salju", blurLevel = "Kuat", focusDistance = 22, clockTime = 15.2, materialFilter = "NoProps" },
		}
		Shader.SLOT_NAMES = { "Mirror Day", "Rain Noir", "Winter Fog" }
		local KEEP_CLONE = { SpecialMesh = true, Decal = true, Texture = true, SurfaceAppearance = true, CharacterMesh = true }

		local function captureBackup()
			if Shader.backup then return end
			local b = {}
			for _, p in ipairs({ "ClockTime", "Brightness", "Ambient", "OutdoorAmbient", "ColorShift_Top", "ColorShift_Bottom", "EnvironmentDiffuseScale", "EnvironmentSpecularScale", "ExposureCompensation", "GlobalShadows", "ShadowSoftness" }) do
				pcall(function() b[p] = Lighting[p] end)
			end
			Shader.backup = b
			local atm = Lighting:FindFirstChildOfClass("Atmosphere")
			if atm and not atm.Name:match("^AkioShader_") then Shader.origAtm = { inst = atm, Density = atm.Density, Offset = atm.Offset, Color = atm.Color, Decay = atm.Decay, Glare = atm.Glare, Haze = atm.Haze } end
			local sky = Lighting:FindFirstChildOfClass("Sky")
			if sky then Shader.origSky = { inst = sky, CelestialBodiesShown = sky.CelestialBodiesShown, StarCount = sky.StarCount, SunAngularSize = sky.SunAngularSize, MoonAngularSize = sky.MoonAngularSize } end
			pcall(function()
				local cl = workspace.Terrain:FindFirstChildOfClass("Clouds")
				if cl and not cl.Name:match("^AkioShader_") then Shader.origClouds = { inst = cl, Enabled = cl.Enabled, Cover = cl.Cover, Density = cl.Density, Color = cl.Color } end
			end)
			for _, ch in ipairs(Lighting:GetChildren()) do
				if not ch.Name:match("^AkioShader_") then
					if ch:IsA("DepthOfFieldEffect") then Shader.origDof[ch] = ch.Enabled
					elseif ch:IsA("ColorCorrectionEffect") then Shader.origCc[ch] = ch.Enabled
					elseif ch:IsA("BloomEffect") then Shader.origBloom[ch] = ch.Enabled end
				end
			end
		end

		local function getOrCreateFx(cls, tag, parent)
			parent = parent or Lighting
			local ex = Shader.fxOwned[tag]; if ex and ex.Parent then return ex end
			local inst = Instance.new(cls); inst.Name = tag; inst.Parent = parent; Shader.fxOwned[tag] = inst; return inst
		end
		local function killFx(tag) local inst = Shader.fxOwned[tag]; if inst then pcall(function() inst:Destroy() end); Shader.fxOwned[tag] = nil end end

		local function isCharOrEntity(obj)
			for _, plr in ipairs(Players:GetPlayers()) do if plr.Character and obj:IsDescendantOf(plr.Character) then return true end end
			local cur = obj
			while cur and cur ~= workspace do
				local nl = cur.Name:lower()
				if nl == "nextbots" or nl == "bots" or nl == "npcs" or nl == "entities" or nl == "players" then return true end
				cur = cur.Parent
			end
			return false
		end

		local function isEligibleFloor(part)
			if not part or not part:IsA("BasePart") or part:IsA("Terrain") then return false end
			if not part.Anchored or part.Transparency >= 0.05 then return false end
			if (Shader.mirrorFolder and part:IsDescendantOf(Shader.mirrorFolder)) or (Shader.weatherFolder and part:IsDescendantOf(Shader.weatherFolder)) then return false end
			if workspace.CurrentCamera and part:IsDescendantOf(workspace.CurrentCamera) then return false end
			if isCharOrEntity(part) then return false end
			local sz = part.Size
			if not (sz.X >= 6 and sz.Z >= 6 and sz.Y <= 24 and sz.Y <= math.max(sz.X, sz.Z) * 0.72) then return false end
			if Shader.materialFilter == "Simple" then
				local m = part.Material
				return (m == Enum.Material.Concrete or m == Enum.Material.Plastic or m == Enum.Material.SmoothPlastic or m == Enum.Material.Slate or m == Enum.Material.Marble or m == Enum.Material.Ice or m == Enum.Material.Snow)
			elseif Shader.materialFilter == "NoProps" then
				local pl = (part.Parent and part.Parent.Name or ""):lower()
				if pl:find("prop") or pl:find("decor") or pl:find("furn") or pl:find("tree") then return false end
				return sz.X >= 14 and sz.Z >= 14
			end
			return true
		end

		local function applyFloorPart(part)
			if not isEligibleFloor(part) then return end
			if not Shader.modifiedFloors[part] then Shader.modifiedFloors[part] = { Reflectance = part.Reflectance, Material = part.Material, LTM = part.LocalTransparencyModifier } end
			local gp = FLOOR_PRESETS[Shader.floorGloss] or FLOOR_PRESETS.Off
			pcall(function()
				part.Reflectance = gp.refl; part.Material = gp.mat or Shader.modifiedFloors[part].Material
				local ltm = gp.ltm; if Shader.avatarMirror and ltm < 0.24 then ltm = 0.24 end
				part.LocalTransparencyModifier = ltm
			end)
		end

		function Shader.restoreFloors()
			for part, orig in pairs(Shader.modifiedFloors) do
				if part and part.Parent then pcall(function() part.Reflectance = orig.Reflectance; part.Material = orig.Material; part.LocalTransparencyModifier = orig.LTM end) end
			end
			table.clear(Shader.modifiedFloors)
		end

		function Shader.scanFloors()
			Shader.restoreFloors()
			if not Shader.enabled or (Shader.floorGloss == "Off" and not Shader.avatarMirror) then return end
			local ok, descs = pcall(function() return workspace:GetDescendants() end)
			if not ok or not descs then return end
			local cnt = 0
			for _, inst in ipairs(descs) do
				if inst:IsA("BasePart") and isEligibleFloor(inst) then applyFloorPart(inst); cnt = cnt + 1; if cnt > 420 then break end end
			end
		end

		local function clearMirror() table.clear(Shader.mirrorPairs); Shader.lastMirrorChar, Shader.mirrorModel = nil, nil; if Shader.mirrorFolder then pcall(function() Shader.mirrorFolder:Destroy() end); Shader.mirrorFolder = nil end end

		function Shader.rebuildMirror()
			clearMirror()
			if not Shader.enabled or not Shader.avatarMirror then return end
			local char, cam = LocalPlayer.Character, workspace.CurrentCamera
			if not char or not cam then return end
			local folder = Instance.new("Folder"); folder.Name = "AkioShader_Mirror"; folder.Parent = cam; Shader.mirrorFolder = folder
			local model = Instance.new("Model"); model.Name = "MirroredAvatar"; model.Parent = folder; Shader.mirrorModel = model
			local hum = Instance.new("Humanoid"); hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None; hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
			pcall(function() hum.EvaluateStateMachine = false; hum.RequiresNeck = false; hum.BreakJointsOnDeath = false end); hum.Parent = model
			local function sanitize(p)
				for _, ch in ipairs(p:GetChildren()) do if not KEEP_CLONE[ch.ClassName] then pcall(function() ch:Destroy() end) end end
				p.Anchored = true; p.CanCollide = false; p.CanTouch = false; p.CanQuery = false; p.CastShadow = false
			end
			for _, ch in ipairs(char:GetChildren()) do
				if ch:IsA("Shirt") or ch:IsA("Pants") or ch:IsA("BodyColors") or ch:IsA("ShirtGraphic") then pcall(function() ch:Clone().Parent = model end)
				elseif ch:IsA("BasePart") and ch.Name ~= "HumanoidRootPart" then
					local ok, cp = pcall(function() return ch:Clone() end)
					if ok and cp then sanitize(cp); cp.Parent = model; table.insert(Shader.mirrorPairs, { orig = ch, clone = cp }) end
				elseif ch:IsA("Accessory") then
					local h = ch:FindFirstChild("Handle")
					if h and h:IsA("BasePart") then
						local ok, cp = pcall(function() return h:Clone() end)
						if ok and cp then sanitize(cp); cp.Name = "Acc_" .. ch.Name; cp.Parent = model; table.insert(Shader.mirrorPairs, { orig = h, clone = cp }) end
					end
				end
			end
			Shader.lastMirrorChar = char
		end

		local function clearWeather() table.clear(Shader.weatherParts); if Shader.weatherFolder then pcall(function() Shader.weatherFolder:Destroy() end); Shader.weatherFolder = nil end; Shader.weatherKind = "Cerah" end

		function Shader.rebuildWeather()
			clearWeather()
			if not Shader.enabled then return end
			local w, cam = Shader.weather, workspace.CurrentCamera
			if not cam or (w ~= "Hujan" and w ~= "Badai" and w ~= "Salju") then return end
			local folder = Instance.new("Folder"); folder.Name = "AkioShader_Weather"; folder.Parent = cam; Shader.weatherFolder = folder; Shader.weatherKind = w
			local count = (w == "Badai") and 68 or ((w == "Salju") and 48 or 40)
			if Shader.fpsGuard and RT.fps < Shader.fpsThreshold then count = math.floor(count * 0.5) end
			local rng = Random.new()
			for _ = 1, count do
				local p = Instance.new("Part"); p.Anchored = true; p.CanCollide = false; p.CanTouch = false; p.CanQuery = false; p.CastShadow = false; p.Material = Enum.Material.SmoothPlastic
				if w == "Salju" then p.Shape = Enum.PartType.Ball; local s = rng:NextNumber(0.11, 0.21); p.Size = Vector3.new(s, s, s); p.Color = Color3.fromRGB(244, 248, 255); p.Transparency = rng:NextNumber(0.18, 0.42)
				else local len = (w == "Badai") and rng:NextNumber(2.0, 3.2) or rng:NextNumber(1.4, 2.3); p.Size = Vector3.new(0.035, len, 0.035); p.Color = Color3.fromRGB(210, 228, 255); p.Transparency = (w == "Badai") and 0.48 or 0.56 end
				p.Parent = folder
				table.insert(Shader.weatherParts, { part = p, off = Vector3.new(rng:NextNumber(-32, 32), rng:NextNumber(-6, 26), rng:NextNumber(-32, 32)), speed = (w == "Salju") and rng:NextNumber(4.5, 7.5) or ((w == "Badai") and rng:NextNumber(78, 98) or rng:NextNumber(60, 78)), phase = rng:NextNumber(0, math.pi * 2) })
			end
			if w == "Badai" then Shader.nextLightningAt = os.clock() + math.random(6, 12) end
		end

		function Shader.applyLighting()
			if not Shader.enabled then return end
			captureBackup()
			local sky, blur, w = SKY_PRESETS[Shader.skyPreset], BLUR_PRESETS[Shader.blurLevel] or BLUR_PRESETS.Off, Shader.weather
			local br = sky and sky.br or (Shader.backup.Brightness or 2)
			local exp = sky and sky.exp or (Shader.backup.ExposureCompensation or 0)
			local den = sky and sky.den or (Shader.origAtm and Shader.origAtm.Density or 0.22)
			local haze = sky and sky.haze or (Shader.origAtm and Shader.origAtm.Haze or 0.5)
			local atmC = sky and sky.atmC or (Shader.origAtm and Shader.origAtm.Color or Color3.fromRGB(195, 210, 230))
			local atmD = sky and sky.atmD or (Shader.origAtm and Shader.origAtm.Decay or Color3.fromRGB(120, 140, 175))
			local cCov, cDen, cCol = sky and sky.cCov or 0.45, sky and sky.cDen or 0.55, sky and sky.cCol or Color3.fromRGB(235, 240, 248)
			if w == "Hujan" then br = br * 0.78; den = math.max(den, 0.42); haze = math.max(haze, 1.85); cCov = math.max(cCov, 0.80); cCol = Color3.fromRGB(152, 162, 176); exp = exp - 0.08
			elseif w == "Badai" then br = br * 0.58; den = math.max(den, 0.52); haze = math.max(haze, 2.35); atmC = Color3.fromRGB(108, 118, 136); cCov = 0.96; cDen = 0.92; cCol = Color3.fromRGB(98, 106, 120); exp = exp - 0.16
			elseif w == "Salju" then den = math.max(den, 0.44); haze = math.max(haze, 1.85); cCov = math.max(cCov, 0.76); cCol = Color3.fromRGB(235, 242, 250)
			elseif w == "Kabut" then den = math.max(den, 0.64); haze = math.max(haze, 2.85); exp = exp - 0.05 end
			den = math.clamp(den + blur.atmAdd, 0, 0.78); Shader.baseExposure = exp
			pcall(function()
				Lighting.ClockTime = Shader.clockTime; Lighting.GlobalShadows = true; Lighting.ShadowSoftness = 0.25; Lighting.Brightness = br
				Lighting.Ambient = sky and sky.amb or (Shader.backup.Ambient or Color3.fromRGB(110, 110, 110))
				Lighting.OutdoorAmbient = sky and sky.out or (Shader.backup.OutdoorAmbient or Color3.fromRGB(130, 130, 130))
				Lighting.ExposureCompensation = exp
				if sky then Lighting.ColorShift_Top = sky.top; Lighting.ColorShift_Bottom = sky.bot; Lighting.EnvironmentDiffuseScale = 1.0; Lighting.EnvironmentSpecularScale = 1.0
				elseif Shader.floorGloss ~= "Off" then Lighting.EnvironmentDiffuseScale = 1.0; Lighting.EnvironmentSpecularScale = 1.0 end
			end)
			if Shader.origSky and Shader.origSky.inst and Shader.origSky.inst.Parent then
				pcall(function() local s = Shader.origSky.inst; if sky then s.CelestialBodiesShown = true; s.StarCount = sky.stars; s.SunAngularSize = sky.sun; s.MoonAngularSize = sky.moon else s.CelestialBodiesShown = Shader.origSky.CelestialBodiesShown; s.StarCount = Shader.origSky.StarCount; s.SunAngularSize = Shader.origSky.SunAngularSize; s.MoonAngularSize = Shader.origSky.MoonAngularSize end end)
			end
			local atm = (Shader.origAtm and Shader.origAtm.inst and Shader.origAtm.inst.Parent) and Shader.origAtm.inst or getOrCreateFx("Atmosphere", "AkioShader_Atm", Lighting)
			pcall(function() atm.Color = atmC; atm.Decay = atmD; atm.Density = den; atm.Haze = haze; atm.Glare = sky and sky.glare or 0.15 end)
			pcall(function() local cl = (Shader.origClouds and Shader.origClouds.inst and Shader.origClouds.inst.Parent) and Shader.origClouds.inst or getOrCreateFx("Clouds", "AkioShader_Clouds", workspace.Terrain); cl.Enabled = true; cl.Cover = cCov; cl.Density = cDen; cl.Color = cCol end)
			for i in pairs(Shader.origCc) do if i and i.Parent then pcall(function() i.Enabled = (sky == nil) and Shader.origCc[i] or false end) end end
			for i in pairs(Shader.origBloom) do if i and i.Parent then pcall(function() i.Enabled = (sky == nil) and Shader.origBloom[i] or false end) end end
			if sky then
				local cc = getOrCreateFx("ColorCorrectionEffect", "AkioShader_CC", Lighting); pcall(function() cc.Enabled = true; cc.Saturation = sky.sat; cc.Contrast = sky.con; cc.TintColor = sky.tint end)
				local bl = getOrCreateFx("BloomEffect", "AkioShader_Bloom", Lighting); pcall(function() bl.Enabled = true; bl.Intensity = sky.blm; bl.Size = 24; bl.Threshold = 1.6 end)
			else killFx("AkioShader_CC"); killFx("AkioShader_Bloom") end
			for i in pairs(Shader.origDof) do if i and i.Parent then pcall(function() i.Enabled = (blur.far <= 0) and Shader.origDof[i] or false end) end end
			if blur.far > 0 then local dof = getOrCreateFx("DepthOfFieldEffect", "AkioShader_DOF", Lighting); pcall(function() dof.Enabled = true; dof.NearIntensity = 0; dof.FarIntensity = blur.far; dof.FocusDistance = Shader.focusDistance; dof.InFocusRadius = blur.rad end)
			else killFx("AkioShader_DOF") end
		end

		local function ensureLoop()
			local need = Shader.enabled and (Shader.avatarMirror or Shader.weather == "Hujan" or Shader.weather == "Badai" or Shader.weather == "Salju")
			if not need then if Shader.renderConn then pcall(function() Shader.renderConn:Disconnect() end); Shader.renderConn = nil end; return end
			if Shader.renderConn then return end
			local rayP = RaycastParams.new(); rayP.FilterType = Enum.RaycastFilterType.Exclude; rayP.IgnoreWater = true
			Shader.renderConn = RunService.RenderStepped:Connect(function(dt)
				if not isAlive() or not Shader.enabled then if Shader.renderConn then pcall(function() Shader.renderConn:Disconnect() end); Shader.renderConn = nil end; return end
				local cam = workspace.CurrentCamera; if not cam then return end
				Shader.frameParity = (Shader.frameParity + 1) % 2
				local lowFps = Shader.fpsGuard and RT.fps < Shader.fpsThreshold
				if Shader.avatarMirror and (not lowFps or Shader.frameParity == 0) then
					local char = LocalPlayer.Character; local hrp = char and char:FindFirstChild("HumanoidRootPart")
					if char ~= Shader.lastMirrorChar or (char and not Shader.mirrorModel) then Shader.rebuildMirror() end
					if Shader.mirrorFolder and Shader.mirrorFolder.Parent ~= cam then Shader.mirrorFolder.Parent = cam end
					if hrp and #Shader.mirrorPairs > 0 then
						local filt = { char }; if Shader.mirrorFolder then table.insert(filt, Shader.mirrorFolder) end; if Shader.weatherFolder then table.insert(filt, Shader.weatherFolder) end
						rayP.FilterDescendantsInstances = filt
						local hit = workspace:Raycast(hrp.Position, Vector3.new(0, -18, 0), rayP)
						if hit and hit.Normal.Y >= 0.72 then
							if not Shader.modifiedFloors[hit.Instance] and isEligibleFloor(hit.Instance) then applyFloorPart(hit.Instance) end
							local fy, op = hit.Position.Y, Shader.mirrorOpacity
							for _, pair in ipairs(Shader.mirrorPairs) do
								local o, cp = pair.orig, pair.clone
								if o and o.Parent and cp and cp.Parent then
									if o.Transparency >= 0.96 then cp.Transparency = 1
									else
										local cf = o.CFrame; local p, r, u = cf.Position, cf.RightVector, cf.UpVector
										local mr = Vector3.new(-r.X, r.Y, -r.Z); local mu = Vector3.new(u.X, -u.Y, u.Z)
										cp.CFrame = CFrame.fromMatrix(Vector3.new(p.X, 2 * fy - p.Y - 0.03, p.Z), mr, mu, mr:Cross(mu))
										cp.Transparency = math.clamp(o.Transparency + (1 - op), 0, 1)
									end
								end
							end
						else for _, pair in ipairs(Shader.mirrorPairs) do if pair.clone and pair.clone.Parent then pair.clone.Transparency = 1 end end end
					end
				end
				if Shader.weatherFolder and #Shader.weatherParts > 0 then
					if Shader.weatherFolder.Parent ~= cam then Shader.weatherFolder.Parent = cam end
					local camPos, now = cam.CFrame.Position, os.clock()
					local isSnow, isStorm = (Shader.weatherKind == "Salju"), (Shader.weatherKind == "Badai")
					local windX = isStorm and 16 or (isSnow and 2.2 or 3.5)
					for idx, wp in ipairs(Shader.weatherParts) do
						if lowFps and (idx % 2 == 0) then wp.part.Transparency = 1
						else
							wp.part.Transparency = isSnow and 0.30 or (isStorm and 0.48 or 0.56)
							local off = wp.off; local x = off.X + (isSnow and math.sin(now * 1.4 + wp.phase) * 2.4 or (windX * dt)); local y = off.Y - wp.speed * dt; local z = off.Z + (isSnow and math.cos(now * 1.1 + wp.phase) * 1.8 or 0)
							if y < -10 then y = 26; x = math.random(-32, 32); z = math.random(-32, 32) end
							if x > 32 then x = x - 64 elseif x < -32 then x = x + 64 end
							wp.off = Vector3.new(x, y, z); wp.part.CFrame = isSnow and CFrame.new(camPos + wp.off) or (CFrame.new(camPos + wp.off) * CFrame.Angles(0, 0, isStorm and -0.22 or -0.06))
						end
					end
					if isStorm then
						if now >= Shader.nextLightningAt and now >= Shader.lightningUntil then Shader.lightningUntil = now + 0.11; Shader.nextLightningAt = now + math.random(7, 15); pcall(function() Lighting.ExposureCompensation = Shader.baseExposure + 1.15 end)
						elseif Shader.lightningUntil > 0 and now >= Shader.lightningUntil then Shader.lightningUntil = 0; pcall(function() Lighting.ExposureCompensation = Shader.baseExposure end) end
					end
				end
			end)
		end

		function Shader.restoreAll()
			if Shader.renderConn then pcall(function() Shader.renderConn:Disconnect() end); Shader.renderConn = nil end
			clearMirror(); clearWeather(); Shader.restoreFloors()
			for tag, inst in pairs(Shader.fxOwned) do if inst then pcall(function() inst:Destroy() end) end; Shader.fxOwned[tag] = nil end
			if Shader.origAtm and Shader.origAtm.inst and Shader.origAtm.inst.Parent then pcall(function() local a = Shader.origAtm.inst; a.Density = Shader.origAtm.Density; a.Offset = Shader.origAtm.Offset; a.Color = Shader.origAtm.Color; a.Decay = Shader.origAtm.Decay; a.Glare = Shader.origAtm.Glare; a.Haze = Shader.origAtm.Haze end) end
			if Shader.origSky and Shader.origSky.inst and Shader.origSky.inst.Parent then pcall(function() local s = Shader.origSky.inst; s.CelestialBodiesShown = Shader.origSky.CelestialBodiesShown; s.StarCount = Shader.origSky.StarCount; s.SunAngularSize = Shader.origSky.SunAngularSize; s.MoonAngularSize = Shader.origSky.MoonAngularSize end) end
			if Shader.origClouds and Shader.origClouds.inst and Shader.origClouds.inst.Parent then pcall(function() local cl = Shader.origClouds.inst; cl.Enabled = Shader.origClouds.Enabled; cl.Cover = Shader.origClouds.Cover; cl.Density = Shader.origClouds.Density; cl.Color = Shader.origClouds.Color end) end
			for i, e in pairs(Shader.origDof) do if i and i.Parent then pcall(function() i.Enabled = e end) end end
			for i, e in pairs(Shader.origCc) do if i and i.Parent then pcall(function() i.Enabled = e end) end end
			for i, e in pairs(Shader.origBloom) do if i and i.Parent then pcall(function() i.Enabled = e end) end end
			if Shader.backup then pcall(function() for k, v in pairs(Shader.backup) do Lighting[k] = v end end) end
		end

		function Shader.refresh(rescanFloors, rebuildParticles)
			if not Shader.enabled then Shader.restoreAll(); return end
			Shader.applyLighting(); if rescanFloors then Shader.scanFloors() end; if rebuildParticles then Shader.rebuildWeather() end
			if Shader.avatarMirror then if not Shader.mirrorModel or Shader.lastMirrorChar ~= LocalPlayer.Character then Shader.rebuildMirror() end else clearMirror() end
			ensureLoop()
		end

		function Shader.applySlot(slotName)
			local s = SHADER_SLOTS[slotName]; if not s then return end
			for k, v in pairs(s) do Shader[k] = v end
			Shader.enabled = true; Shader.refresh(true, true)
			showToast("active", "Preset: " .. slotName, "Shader & atmosfer diterapkan.", 2.2)
		end

		state.restoreShader = Shader.restoreAll
		addConn(LocalPlayer.CharacterAdded:Connect(function() task.delay(0.8, function() if isAlive() and Shader.enabled and Shader.avatarMirror then Shader.rebuildMirror() end end) end))
	end

	-- // Rich Discord Embed Webhook Engine
	local Webhook = {}
	do
		local function processQueue()
			if RT.webhookWorkerBusy then return end
			RT.webhookWorkerBusy = true
			task.spawn(function()
				while isAlive() and #RT.webhookQueue > 0 do
					local job = table.remove(RT.webhookQueue, 1)
					if CONFIG.MuteWebhook then RT.lastWebhookStatus = "Muted"
					elseif not CONFIG.WebhookURL or not CONFIG.WebhookURL:match("^https?://") then RT.lastWebhookStatus = "No URL"
					else
						local httpReq = Util.getHttpRequest()
						if not httpReq then RT.lastWebhookStatus = "No HTTP"
						else
							local okSend = false
							for attempt = 1, 2 do
								if not isAlive() then break end
								local okR, res = pcall(function() return httpReq({ Url = CONFIG.WebhookURL, Method = "POST", Headers = { ["Content-Type"] = "application/json" }, Body = job.body }) end)
								if not okR then RT.lastWebhookStatus = "ERR"; RT.lastWebhookCode = "REQ"; break end
								local code = res and (res.StatusCode or res.status_code) or 0
								RT.lastWebhookCode = tostring(code)
								if code == 200 or code == 204 or (res and res.Success) then RT.lastWebhookStatus = "OK (" .. code .. ")"; okSend = true; break
								elseif code == 429 and attempt == 1 then RT.lastWebhookStatus = "429 Retry"; task.wait(2.5)
								else RT.lastWebhookStatus = "Fail (" .. code .. ")"; break end
							end
							if job.onDone then pcall(job.onDone, okSend) end
						end
					end
					task.wait(0.35)
				end
				RT.webhookWorkerBusy = false
			end)
		end

		local function enqueue(payload, onDone)
			local okJ, body = pcall(function() return HttpService:JSONEncode(payload) end)
			if not okJ then RT.lastWebhookStatus = "JSON ERR"; return false end
			table.insert(RT.webhookQueue, { body = body, onDone = onDone })
			processQueue()
			return true
		end

		function Webhook.sendRound(stats, delta, isTest, durSec, roundNo, initInRound, dedupeKey, onDone)
			if not isTest and dedupeKey and RT.lastSentRoundKey == dedupeKey then return false end
			if not isTest and dedupeKey then RT.lastSentRoundKey = dedupeKey end

			local masked = Util.censorDisplayName(LocalPlayer.DisplayName)
			local usePts = string.lower(CONFIG.EventCurrency) == "points"
			local evTot = usePts and stats.points or stats.tickets
			local evDel = delta and (usePts and delta.points or delta.tickets) or nil
			local evSes = usePts and RT.session.pointsEarned or RT.session.ticketsEarned
			local evLbl = usePts and "Points" or "Tickets/Stars"
			local leveledUp = (not isTest) and delta and delta.leveledUp
			local okT, iso = pcall(os.date, "!%Y-%m-%dT%H:%M:%SZ")

			local title, col
			if isTest then
				title = isReExecute and ("〔 🔄 〕 AKIOHUB RELOAD  •  v" .. state.version) or ("〔 🟢 〕 AKIOHUB AKTIF  •  v" .. state.version)
				col = CONFIG.Colors.Running
			elseif leveledUp then
				title = "〔 🎉 〕 LEVEL UP!  •  ROUND #" .. tostring(roundNo)
				col = CONFIG.Colors.LevelUp
			else
				title = "〔 🏁 〕 ROUND SELESAI  •  #" .. tostring(roundNo)
				col = CONFIG.Colors.Round
			end

			local desc = {
				"> **Profil** · 〔 `" .. masked .. "` 〕  •  **Source** · `" .. (stats.dataSource == "API" and "⚡ Direct API" or "UI Fallback") .. "`",
			}
			if isTest then
				table.insert(desc, "> **Status** · `Aktif · " .. (initInRound and "Di Round" or "Lobby") .. "`  •  **AFK Close** · `" .. (CONFIG.AutoCloseRewards and ("ON (" .. CONFIG.AutoCloseDelay .. "s)") or "OFF") .. "`")
				table.insert(desc, "> **Vote**   · `" .. CONFIG.AutoVoteMode .. "`  •  **Game** · `" .. (stats.version and ("Evade v" .. stats.version) or "Evade") .. "`")
			else
				table.insert(desc, "> **Durasi** · `" .. (CONFIG.ShowRoundDuration and Util.formatDuration(durSec) or "-") .. "`  •  **Uptime** · `" .. Util.formatDuration(os.clock() - state.startedAt) .. "`")
			end
			table.insert(desc, "━━━━━━━━━━━━━━━━━━━━")

			local lvlStr = (leveledUp and delta.prevLevel and stats.level) and ("`Lv. " .. delta.prevLevel .. "` ➔ `Lv. " .. stats.level .. "` 🔼") or (stats.level and ("`Lv. " .. stats.level .. "`") or "`N/A`")
			local expLines = { "▸ **Level** : " .. lvlStr }
			if not isTest then table.insert(expLines, "▸ **EXP Round** : `" .. Util.formatDelta(delta and delta.exp) .. "`") end
			local expTot = (stats.expCur and stats.expMax) and ("`" .. Util.formatNumber(stats.expCur) .. " / " .. Util.formatNumber(stats.expMax) .. "`") or ("`" .. Util.formatNumber(stats.expCur) .. "`")
			table.insert(expLines, "▸ **EXP Total** : " .. expTot)
			if CONFIG.ShowProgressBar then table.insert(expLines, "▸ **Progress** : " .. Util.buildProgressBar(stats.expCur, stats.expMax, 10)) end

			local starsLines = isTest
				and { "▸ **Total** : `" .. Util.formatNumber(evTot) .. "`", "▸ **Tier** : `" .. (stats.eventTier and ("Tier " .. stats.eventTier) or "Siap") .. "`" }
				or { "▸ **Round** : `" .. Util.formatDelta(evDel) .. "`", "▸ **Total** : `" .. Util.formatNumber(evTot) .. "`", "▸ **Sesi** : `+" .. Util.formatNumber(evSes) .. "`" }
			local cashLines = isTest
				and { "▸ **Total** : `" .. Util.formatNumber(stats.tokens) .. "`", "▸ **Status** : `Siap`" }
				or { "▸ **Round** : `" .. Util.formatDelta(delta and delta.tokens) .. "`", "▸ **Total** : `" .. Util.formatNumber(stats.tokens) .. "`", "▸ **Sesi** : `+" .. Util.formatNumber(RT.session.tokensEarned) .. "`" }

			local fields = {
				{ name = isTest and "⚡ DATA AWAL · LEVEL & EXP" or "⚡ LEVEL & EXP", value = table.concat(expLines, "\n"), inline = false },
				{ name = "⭐ " .. evLbl:upper(), value = table.concat(starsLines, "\n"), inline = true },
				{ name = "💵 TOKENS (CASH)", value = table.concat(cashLines, "\n"), inline = true },
			}

			if CONFIG.ShowExtraStats then
				local exLines = {
					string.format("▸ **Survivals** : `%s`%s  •  **Streak** : `%s`  •  **Boost** : `EXP x%.2f / Tok x%.2f`",
						Util.formatNumber(stats.survivals), isTest and "" or Util.formatInlineDelta(delta and delta.survivals),
						Util.formatNumber(stats.streak), stats.expMult or 1, stats.tokensMult or 1),
				}
				if not isTest and RT.session.rounds > 0 then
					local upHr = math.max((os.clock() - state.startedAt) / 3600, 1 / 3600)
					table.insert(exLines, string.format("▸ **Sesi** : `+%s EXP` · `%d Round` · `EXP/j: %s` · `Close: %dx` · `Vote: %dx`",
						Util.formatNumber(RT.session.expEarned), RT.session.rounds, Util.formatCompact(RT.session.expEarned / upHr), RT.closedPopupCount, RT.voteCount))
				end
				table.insert(fields, { name = "📊 RINGKASAN & TELEMETRY", value = table.concat(exLines, "\n"), inline = false })
			end

			return enqueue({
				username = "AkioHub",
				embeds = {{
					author = { name = "AKIOHUB  ·  EVADE COMPANION" },
					title = title, description = table.concat(desc, "\n"), color = col, fields = fields,
					footer = { text = "🔒 DisplayName disensor · Tanpa Username/UserId · v" .. state.version },
					timestamp = okT and iso or nil,
				}},
			}, onDone)
		end

		function Webhook.sendMilestone(label, detail)
			if not CONFIG.MilestoneAlerts or CONFIG.MuteWebhook then return end
			local okT, iso = pcall(os.date, "!%Y-%m-%dT%H:%M:%SZ")
			enqueue({
				username = "AkioHub",
				embeds = {{
					author = { name = "AKIOHUB  ·  MILESTONE" },
					title = "〔 🏆 〕 " .. label,
					description = "> " .. detail,
					color = CONFIG.Colors.Milestone,
					footer = { text = "AkioHub v" .. state.version },
					timestamp = okT and iso or nil,
				}},
			})
		end

		function Webhook.sendDebug()
			local st = RT.lastRoundState
			local lines = {
				"AkioHub v" .. state.version .. " | FPS: " .. tostring(math.floor(RT.fps)),
				"Phase: " .. tostring(st.phase) .. " | sec: " .. tostring(st.timerSec) .. " (raw " .. tostring(st.rawTimerSec) .. ", off " .. tostring(CONFIG.TimerOffsetSeconds) .. ")",
				"tSrc: " .. tostring(st.timerSrc) .. " | src: " .. tostring(st.src),
				"Rewards: " .. RT.lastPopupStatus .. " | Last Btn: " .. RT.lastClosedBtnName .. " | Closed: " .. tostring(RT.closedPopupCount),
				"Vote: " .. CONFIG.AutoVoteMode .. " | Last: " .. RT.lastVoteResult .. " (" .. RT.lastVoteDiff .. ") | Count: " .. tostring(RT.voteCount),
			}
			enqueue({ username = "AkioHub Diag", content = "**AKIOHUB DIAGNOSTICS**\n```text\n" .. table.concat(lines, "\n") .. "\n```" }, function(ok)
				showToast(ok and "success" or "error", ok and "Diag Terkirim" or "Gagal Kirim Diag", RT.lastWebhookStatus, 2.5)
			end)
		end
	end

	-- // AFK Tools: Auto-Close Rewards + Auto-Vote Map (Expert/Hard) + Radar + Roster + Bookmarks
	local Tools = {}
	do
		local CLOSE_KW = {
			{ "close", 100 }, { "exit", 96 }, { "dismiss", 92 }, { "continue", 90 },
			{ "done", 86 }, { "finish", 82 }, { "confirm", 78 }, { "claim", 76 },
			{ "skip", 74 }, { "return", 70 }, { "back", 65 }, { "ok", 60 },
			{ "tutup", 95 }, { "keluar", 92 }, { "lanjut", 88 },
		}
		local AVOID_PARENTS = { "tabs", "mover", "scrollingframe", "leaderboard", "overview" }
		local AVOID_TEXT = { "overview", "leaderboard", "stats", "missions", "rewards", "summary" }

		local function getButtonText(btn)
			local txt = ""
			if btn:IsA("TextButton") then txt = Util.stripRichText(btn.Text) end
			if txt == "" then
				local tl = btn:FindFirstChildOfClass("TextLabel")
				if tl then txt = Util.stripRichText(tl.Text) end
			end
			return txt:lower():gsub("^%s+", ""):gsub("%s+$", "")
		end

		function Tools.getRewardsTarget()
			local root = Util.findByPath(PlayerGui, PATHS.RewardsPopup)
			if not root then return nil, nil end
			local frame = root:FindFirstChild("Frame")
			if frame and frame:IsA("GuiObject") then return root, frame end
			return root, root
		end

		function Tools.findBestCloseButton(root, frame)
			local best, bestScore = nil, 0
			local fPos = (frame and frame:IsA("GuiObject")) and frame.AbsolutePosition or Vector2.zero
			local fSize = (frame and frame:IsA("GuiObject")) and frame.AbsoluteSize or Vector2.new(800, 600)
			for _, obj in ipairs(root:GetDescendants()) do
				if (obj:IsA("TextButton") or obj:IsA("ImageButton")) and Util.isVisibleNow(obj) then
					local sz = obj.AbsoluteSize
					if sz.X >= 10 and sz.Y >= 10 then
						local pLow = Util.getShortPath(obj):lower()
						local skip = false
						for _, av in ipairs(AVOID_PARENTS) do if pLow:find("." .. av .. ".", 1, true) then skip = true; break end end
						local txt, nLow = getButtonText(obj), obj.Name:lower()
						for _, av in ipairs(AVOID_TEXT) do if txt == av or nLow == av then skip = true; break end end
						if not skip then
							local sc = 0
							if txt == "x" or txt == "×" or txt == "✕" or nLow == "x" then sc = math.max(sc, 98) end
							for _, pair in ipairs(CLOSE_KW) do
								local kw, val = pair[1], pair[2]
								if nLow == kw or txt == kw then sc = math.max(sc, val + 10)
								elseif nLow:find(kw, 1, true) or txt:find(kw, 1, true) then sc = math.max(sc, val) end
							end
							if sc == 0 and fSize.X > 120 and fSize.Y > 80 then
								local cx, cy = obj.AbsolutePosition.X + sz.X * 0.5, obj.AbsolutePosition.Y + sz.Y * 0.5
								local rx, ry = (cx - fPos.X) / fSize.X, (cy - fPos.Y) / fSize.Y
								if rx >= 0.78 and rx <= 1.05 and ry >= -0.05 and ry <= 0.25 and sz.X <= 86 and sz.Y <= 86 then sc = 45 end
							end
							if sc > bestScore then bestScore, best = sc, obj end
						end
					end
				end
			end
			return best, bestScore
		end

		function Tools.closeRewardsNow(isAuto)
			local root, target = Tools.getRewardsTarget()
			if not root or not target or not Util.isVisibleNow(target) then RT.lastPopupStatus = "Hidden"; return false end
			local btn, sc = Tools.findBestCloseButton(root, target)
			if btn and sc >= 45 and RT.rewardsCloseAttempts < 2 then
				RT.rewardsCloseAttempts = RT.rewardsCloseAttempts + 1; RT.lastRewardsCloseTry = os.clock()
				Util.fireGuiButton(btn)
				RT.lastClosedBtnName = btn.Name .. " (" .. tostring(sc) .. ")"
				task.delay(0.6, function()
					if not isAlive() then return end
					local _, t2 = Tools.getRewardsTarget()
					if not t2 or not Util.isVisibleNow(t2) then
						RT.closedPopupCount = RT.closedPopupCount + 1; RT.rewardsVisibleSince = nil; RT.rewardsCloseAttempts = 0
						if isAuto then showToast("round", "Rewards Ditutup", "Auto-close via " .. btn.Name, 2.0) end
					end
				end)
				return true
			end
			if target:IsA("GuiObject") then
				target.Visible = false
				if root:IsA("GuiObject") and root ~= target then root.Visible = false end
				RT.lastClosedBtnName = "Fallback:HideFrame"; RT.closedPopupCount = RT.closedPopupCount + 1; RT.rewardsVisibleSince = nil; RT.rewardsCloseAttempts = 0
				if isAuto then showToast("round", "Rewards Ditutup", "Auto-close fallback hide.", 2.0) end
				return true
			end
			return false
		end

		function Tools.tickAutoCloseRewards()
			local root, target = Tools.getRewardsTarget()
			local isVis = (root ~= nil and target ~= nil and Util.isVisibleNow(target))
			if not isVis then RT.lastPopupStatus = "Hidden"; RT.rewardsVisibleSince = nil; RT.rewardsCloseAttempts = 0; return end
			RT.lastPopupStatus = "VISIBLE"
			if not CONFIG.AutoCloseRewards then return end
			local now = os.clock()
			if not RT.rewardsVisibleSince then RT.rewardsVisibleSince = now end
			local elapsed = now - RT.rewardsVisibleSince
			if elapsed < CONFIG.AutoCloseDelay then return end
			if RT.processingRoundEnd and elapsed < (CONFIG.AutoCloseDelay + 5.0) then return end
			if (now - RT.lastRewardsCloseTry) < 1.2 then return end
			Tools.closeRewardsNow(true)
		end

		-- // Auto Vote Map (Expert / Hard)
		local function collectCardText(card)
			local parts = { card.Name }
			for _, attr in ipairs({ "Difficulty", "Mode", "Map", "Tier", "Name" }) do
				local v = card:GetAttribute(attr)
				if v ~= nil then table.insert(parts, tostring(v)) end
			end
			for _, d in ipairs(card:GetDescendants()) do
				if d:IsA("TextLabel") or d:IsA("TextButton") then
					local t = Util.stripRichText(d.Text)
					if t ~= "" then table.insert(parts, t) end
				end
			end
			return table.concat(parts, " "):lower()
		end

		local function findVoteButton(card)
			if card:IsA("GuiButton") then return card end
			local best, bestSc = nil, -1
			for _, d in ipairs(card:GetDescendants()) do
				if d:IsA("GuiButton") and Util.isVisibleNow(d) then
					local nl = d.Name:lower()
					local sc = 10
					if nl:find("vote", 1, true) or nl:find("select", 1, true) or nl:find("pick", 1, true) then sc = 60 end
					local sz = d.AbsoluteSize
					if sz.X * sz.Y > bestSc then bestSc, best = sz.X * sz.Y + sc, d end
				end
			end
			return best
		end

		function Tools.findVoteCandidate(mode)
			local popups = { Util.findByPath(PlayerGui, PATHS.VoteActivePopup), Util.findByPath(PlayerGui, PATHS.VotePopup) }
			local candidates = {}
			for _, root in ipairs(popups) do
				if root and Util.isVisibleNow(root) then
					for _, d in ipairs(root:GetDescendants()) do
						if (d:IsA("Frame") or d:IsA("ImageButton") or d:IsA("TextButton")) and Util.isVisibleNow(d) then
							local txt = collectCardText(d)
							local isExp = txt:find("expert", 1, true) ~= nil or txt:find("extreme", 1, true) ~= nil
							local isHard = txt:find("hard", 1, true) ~= nil
							if isExp or isHard then
								local btn = findVoteButton(d)
								if btn then
									table.insert(candidates, { btn = btn, diff = isExp and "EXPERT" or "HARD", score = isExp and 2 or 1 })
								end
							end
						end
					end
				end
			end
			table.sort(candidates, function(a, b) return a.score > b.score end)
			for _, c in ipairs(candidates) do
				if mode == "ExpertOnly" and c.diff == "EXPERT" then return c end
				if mode == "HardOnly" and c.diff == "HARD" then return c end
				if mode == "ExpertOrHard" then return c end
			end
			return nil
		end

		function Tools.tickAutoVote()
			local rootA = Util.findByPath(PlayerGui, PATHS.VoteActivePopup)
			local rootV = Util.findByPath(PlayerGui, PATHS.VotePopup)
			local isOpen = (rootA and Util.isVisibleNow(rootA)) or (rootV and Util.isVisibleNow(rootV))
			if not isOpen then
				RT.voteWindowActive = false; RT.voteSeenAt = nil
				return
			end
			if not RT.voteWindowActive then
				RT.voteWindowActive = true; RT.voteWindowId = RT.voteWindowId + 1; RT.voteSeenAt = os.clock(); RT.votedInWindow = false
			end
			if CONFIG.AutoVoteMode == "OFF" or RT.votedInWindow then return end
			if (os.clock() - RT.voteSeenAt) < CONFIG.AutoVoteDelay then return end

			local cand = Tools.findVoteCandidate(CONFIG.AutoVoteMode)
			if cand then
				Util.fireGuiButton(cand.btn)
				RT.votedInWindow = true; RT.voteCount = RT.voteCount + 1
				RT.lastVoteResult = "Voted " .. cand.diff; RT.lastVoteDiff = cand.diff
				showToast("active", "Auto Vote: " .. cand.diff, "Map difficulty dipilih.", 2.2)
			else
				RT.lastVoteResult = "No Match"
			end
		end

		-- Anti-Idle
		addConn(LocalPlayer.Idled:Connect(function()
			if not isAlive() or not CONFIG.AntiIdle or not okVU or not VirtualUser then return end
			pcall(function() VirtualUser:CaptureController(); VirtualUser:ClickButton2(Vector2.new()) end)
		end))

		local function getRelDir(cam, fromPos, toPos)
			if not cam then return "" end
			local delta = Vector3.new(toPos.X - fromPos.X, 0, toPos.Z - fromPos.Z)
			if delta.Magnitude < 0.1 then return "Dekat" end
			local dir = delta.Unit
			local look = Vector3.new(cam.CFrame.LookVector.X, 0, cam.CFrame.LookVector.Z)
			local right = Vector3.new(cam.CFrame.RightVector.X, 0, cam.CFrame.RightVector.Z)
			if look.Magnitude < 0.01 then return "" end
			local f, r = dir:Dot(look.Unit), dir:Dot(right.Unit)
			if math.abs(f) >= math.abs(r) then return (f >= 0) and "Depan" or "Belakang" else return (r >= 0) and "Kanan" or "Kiri" end
		end

		function Tools.scanThreatsAndRoster()
			local char = LocalPlayer.Character; local hrp = char and char:FindFirstChild("HumanoidRootPart"); local cam = workspace.CurrentCamera
			local alive, downed, dNames, plrChars = 0, 0, {}, {}
			for _, p in ipairs(Players:GetPlayers()) do
				if p.Character then
					plrChars[p.Character] = true
					local isD = (p.Character:GetAttribute("Downed") == true) or (p.Character:GetAttribute("IsDowned") == true) or (p:GetAttribute("Downed") == true)
					local hum = p.Character:FindFirstChildOfClass("Humanoid")
					if not isD and hum and hum.Health <= 0 then isD = true end
					if isD then downed = downed + 1; table.insert(dNames, p.DisplayName) else alive = alive + 1 end
				end
			end
			RT.roster = { alive = alive, downed = downed, total = #Players:GetPlayers(), downedNames = dNames }

			local threats = {}
			if hrp then
				local containers = {}; local wg = workspace:FindFirstChild("Game")
				if wg then if wg:FindFirstChild("Players") then table.insert(containers, wg.Players) end; if wg:FindFirstChild("Nextbots") then table.insert(containers, wg.Nextbots) end end
				if workspace:FindFirstChild("Nextbots") then table.insert(containers, workspace.Nextbots) end
				local seen = {}
				for _, cont in ipairs(containers) do
					for _, m in ipairs(cont:GetChildren()) do
						if m:IsA("Model") and not seen[m] and not plrChars[m] and m.Name ~= "MirroredAvatar" then
							seen[m] = true
							local isBot = (m:GetAttribute("AI") == true) or (cont.Name:lower():find("nextbot", 1, true) ~= nil) or (Players:FindFirstChild(m.Name) == nil and m:FindFirstChildOfClass("Humanoid") ~= nil)
							if isBot then
								local p = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart")
								if p then
									local dist = (p.Position - hrp.Position).Magnitude
									if dist <= 320 then table.insert(threats, { name = m.Name, dist = math.floor(dist + 0.5), dir = getRelDir(cam, hrp.Position, p.Position) }) end
								end
							end
						end
					end
				end
				table.sort(threats, function(a, b) return a.dist < b.dist end)
			end
			RT.threats = threats
		end

		function Tools.saveBookmark(slotIdx)
			local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
			if not hrp then showToast("error", "Karakter Belum Siap", "Tunggu spawn selesai.", 2.0); return end
			RT.bookmarks[slotIdx] = hrp.Position
			showToast("success", "Spot #" .. slotIdx .. " Disimpan", string.format("%.0f, %.0f, %.0f", hrp.Position.X, hrp.Position.Y, hrp.Position.Z), 2.0)
		end

		function Tools.rejoinServer()
			local now = os.clock()
			if (now - RT.rejoinConfirmAt) > 4.0 then RT.rejoinConfirmAt = now; showToast("round", "Konfirmasi Rejoin", "Tekan Rejoin sekali lagi dalam 4 detik.", 3.0); return end
			showToast("active", "Rejoining...", "Memuat ulang server ini.", 2.5)
			pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer) end)
		end
	end

	-- // iOS Dark Glassmorphism UI
	local UI = { dock = nil, hub = nil, radar = nil, refreshers = {} }
	do
		local function mkBtn(parent, txt, size, pos, bg, tc, fnt, tSz, rad)
			local b = Instance.new("TextButton", parent); b.Size = size; if pos then b.Position = pos end
			b.BackgroundColor3 = bg or C.Chip; b.BorderSizePixel = 0; b.Font = fnt or Enum.Font.GothamMedium
			b.Text = txt; b.TextSize = tSz or 10; b.TextColor3 = tc or C.Text; b.AutoButtonColor = true
			Instance.new("UICorner", b).CornerRadius = UDim.new(0, rad or 8); return b
		end
		local function mkLbl(parent, txt, size, pos, tc, fnt, tSz, align)
			local l = Instance.new("TextLabel", parent); l.Size = size; if pos then l.Position = pos end
			l.BackgroundTransparency = 1; l.Font = fnt or Enum.Font.GothamMedium; l.Text = txt; l.TextSize = tSz or 10
			l.TextColor3 = tc or C.Text; l.TextXAlignment = align or Enum.TextXAlignment.Left; l.TextTruncate = Enum.TextTruncate.AtEnd; return l
		end
		local function mkSection(parent, txt, order) local l = mkLbl(parent, txt, UDim2.new(1, 0, 0, 14), nil, C.Sub, Enum.Font.GothamBold, 9); l.LayoutOrder = order; return l end
		local function mkRow(parent, h, order) local f = Instance.new("Frame", parent); f.Size = UDim2.new(1, 0, 0, h); f.BackgroundTransparency = 1; f.LayoutOrder = order; return f end
		local function styleChip(btn, active) btn.BackgroundColor3 = active and C.ChipActive or C.Chip; btn.TextColor3 = active and C.Dark or Color3.fromRGB(205, 205, 212); btn.Font = active and Enum.Font.GothamBold or Enum.Font.GothamMedium end
		local function mkCardBox(parent, h, order)
			local f = Instance.new("Frame", parent); f.Size = UDim2.new(1, 0, 0, h); f.BackgroundColor3 = C.Surface; f.BorderSizePixel = 0; f.LayoutOrder = order
			Instance.new("UICorner", f).CornerRadius = UDim.new(0, 10); local s = Instance.new("UIStroke", f); s.Color = C.White; s.Transparency = 0.92; s.Thickness = 1; return f
		end

		function UI.applyDockSnap(align)
			CONFIG.DockAlign = align; if not UI.dock then return end
			local card = UI.dock.card; local cam = workspace.CurrentCamera; local vpW = (cam and cam.ViewportSize.X) or 800; local w = card.Size.X.Offset
			local x = (align == "Left") and (w * 0.5 + 10) or ((align == "Right") and (vpW - w * 0.5 - 10) or (vpW * 0.5))
			card.Position = UDim2.new(0, x, 0, 12)
		end

		function UI.toggleHub(forceState)
			if not UI.hub then UI.buildHub() end
			if forceState ~= nil then RT.hubVisible = forceState else RT.hubVisible = not RT.hubVisible end
			UI.hub.gui.Enabled = RT.hubVisible; if RT.hubVisible then UI.refreshHub() end
		end

		function UI.buildDock()
			if not CONFIG.ShowTimerGui then return end
			local gui = Instance.new("ScreenGui"); gui.Name = "AkioHubDockUI"; gui.ResetOnSpawn = false; gui.IgnoreGuiInset = true; gui.DisplayOrder = 999; gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
			Util.mountGui(gui); state.guis.dock = gui
			local cam = workspace.CurrentCamera; local vpW = (cam and cam.ViewportSize.X) or 800
			local expW, colW = math.clamp(vpW - 84, 272, 326), 166
			local card = Instance.new("Frame", gui); card.AnchorPoint = Vector2.new(0.5, 0); card.Size = UDim2.new(0, expW, 0, 46); card.Position = UDim2.new(0.5, 0, 0, 12)
			card.BackgroundColor3 = C.Bg; card.BackgroundTransparency = 0.14; card.BorderSizePixel = 0; card.Active = true
			Instance.new("UICorner", card).CornerRadius = UDim.new(0, 14); local st = Instance.new("UIStroke", card); st.Color = C.White; st.Transparency = 0.86; st.Thickness = 1

			local dot = Instance.new("Frame", card); dot.AnchorPoint = Vector2.new(0, 0.5); dot.Size = UDim2.new(0, 7, 0, 7); dot.Position = UDim2.new(0, 12, 0.5, -2); dot.BackgroundColor3 = C.Sub; dot.BorderSizePixel = 0; Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)
			local phaseLbl = mkLbl(card, "LOBBY / MENU", UDim2.new(1, -182, 0, 15), UDim2.new(0, 24, 0, 6), C.Text, Enum.Font.GothamBold, 10)
			local subLbl = mkLbl(card, "AkioHub · Siap", UDim2.new(1, -182, 0, 13), UDim2.new(0, 24, 0, 22), C.Sub, Enum.Font.GothamMedium, 9)
			local timeLbl = mkLbl(card, "--:--", UDim2.new(0, 52, 0, 22), nil, C.Text, Enum.Font.Code, 14, Enum.TextXAlignment.Right); timeLbl.AnchorPoint = Vector2.new(1, 0.5); timeLbl.Position = UDim2.new(1, -96, 0.5, -2)
			local fxBtn = mkBtn(card, "FX", UDim2.new(0, 26, 0, 21), nil, C.White, C.Text, Enum.Font.GothamBold, 9, 6); fxBtn.AnchorPoint = Vector2.new(1, 0.5); fxBtn.Position = UDim2.new(1, -66, 0.5, -2); fxBtn.BackgroundTransparency = 0.90
			local hubBtn = mkBtn(card, "HUB", UDim2.new(0, 32, 0, 21), nil, C.White, C.Text, Enum.Font.GothamBold, 9, 6); hubBtn.AnchorPoint = Vector2.new(1, 0.5); hubBtn.Position = UDim2.new(1, -31, 0.5, -2); hubBtn.BackgroundTransparency = 0.88
			local minBtn = mkBtn(card, "–", UDim2.new(0, 20, 0, 21), nil, C.White, C.Sub, Enum.Font.GothamBold, 12, 6); minBtn.AnchorPoint = Vector2.new(1, 0.5); minBtn.Position = UDim2.new(1, -8, 0.5, -2); minBtn.BackgroundTransparency = 0.92

			local track = Instance.new("Frame", card); track.AnchorPoint = Vector2.new(0.5, 1); track.Size = UDim2.new(1, -24, 0, 2); track.Position = UDim2.new(0.5, 0, 1, -5); track.BackgroundColor3 = C.White; track.BackgroundTransparency = 0.90; track.BorderSizePixel = 0; Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)
			local fill = Instance.new("Frame", track); fill.Size = UDim2.new(0, 0, 1, 0); fill.BackgroundColor3 = C.Sub; fill.BorderSizePixel = 0; Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

			addConn(fxBtn.MouseButton1Click:Connect(function() RT.activeTab = "Shader"; UI.toggleHub(true) end))
			addConn(hubBtn.MouseButton1Click:Connect(function() UI.toggleHub() end))
			addConn(minBtn.MouseButton1Click:Connect(function()
				RT.timerState.collapsed = not RT.timerState.collapsed; local col = RT.timerState.collapsed
				phaseLbl.Visible = not col; subLbl.Visible = not col; track.Visible = not col
				dot.Position = col and UDim2.new(0, 10, 0.5, 0) or UDim2.new(0, 12, 0.5, -2)
				timeLbl.Position = col and UDim2.new(1, -92, 0.5, 0) or UDim2.new(1, -96, 0.5, -2)
				fxBtn.Position = col and UDim2.new(1, -64, 0.5, 0) or UDim2.new(1, -66, 0.5, -2)
				hubBtn.Position = col and UDim2.new(1, -29, 0.5, 0) or UDim2.new(1, -31, 0.5, -2)
				minBtn.Position = col and UDim2.new(1, -6, 0.5, 0) or UDim2.new(1, -8, 0.5, -2)
				minBtn.Text = col and "+" or "–"
				TweenService:Create(card, TweenInfo.new(0.16), { Size = col and UDim2.new(0, colW, 0, 30) or UDim2.new(0, expW, 0, 46) }):Play()
			end))

			local dragIn, dStart, sPos
			addConn(card.InputBegan:Connect(function(inp) if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then dragIn, dStart, sPos = inp, inp.Position, card.Position end end))
			addConn(UserInputService.InputChanged:Connect(function(inp)
				if not dragIn then return end
				if (dragIn.UserInputType == Enum.UserInputType.Touch and inp == dragIn) or (dragIn.UserInputType == Enum.UserInputType.MouseButton1 and inp.UserInputType == Enum.UserInputType.MouseMovement) then
					local c = workspace.CurrentCamera; local vp = (c and c.ViewportSize) or Vector2.new(800, 600); local d = inp.Position - dStart; local cw = card.Size.X.Offset
					card.Position = UDim2.new(0, math.clamp(sPos.X.Scale * vp.X + sPos.X.Offset + d.X, cw * 0.5 + 6, math.max(cw * 0.5 + 6, vp.X - cw * 0.5 - 6)), 0, math.clamp(sPos.Y.Scale * vp.Y + sPos.Y.Offset + d.Y, 6, math.max(6, vp.Y - 48)))
				end
			end))
			addConn(UserInputService.InputEnded:Connect(function(inp) if inp == dragIn then dragIn = nil end end))

			UI.dock = { card = card, dot = dot, phaseLbl = phaseLbl, subLbl = subLbl, timeLbl = timeLbl, fill = fill, fxBtn = fxBtn, hubBtn = hubBtn }
			UI.applyDockSnap(CONFIG.DockAlign)
		end

		function UI.updateDock(st)
			if not UI.dock then return end
			local d, now = UI.dock, os.clock(); local phase = st.phase or "IDLE"; local meta = PHASE_META[phase] or PHASE_META.IDLE; local ts = RT.timerState
			if phase ~= ts.phase then ts.phase, ts.maxSec, ts.lastSec, ts.lastSyncAt = phase, 0, nil, 0 end
			local disp, est = nil, false
			if st.timerSec ~= nil then disp, ts.lastSec, ts.lastSyncAt = st.timerSec, st.timerSec, now; if st.timerSec > ts.maxSec then ts.maxSec = st.timerSec end
			elseif phase ~= "IDLE" and ts.lastSec ~= nil and (now - ts.lastSyncAt) <= 4.0 then disp, est = math.max(0, ts.lastSec - (now - ts.lastSyncAt)), true end
			d.dot.BackgroundColor3 = meta.color; d.fill.BackgroundColor3 = meta.color; d.phaseLbl.Text = meta.label; d.timeLbl.Text = Util.formatCountdown(disp)
			d.fxBtn.BackgroundColor3 = Shader.enabled and C.ChipActive or C.White; d.fxBtn.BackgroundTransparency = Shader.enabled and 0.06 or 0.90; d.fxBtn.TextColor3 = Shader.enabled and C.Dark or C.Text
			d.hubBtn.BackgroundColor3 = RT.hubVisible and C.ChipActive or C.White; d.hubBtn.BackgroundTransparency = RT.hubVisible and 0.08 or 0.88; d.hubBtn.TextColor3 = RT.hubVisible and C.Dark or C.Text
			if phase == "INTERMISSION" then d.subLbl.Text = disp and ("Mulai " .. Util.formatShortRemaining(disp) .. (est and " (~)" or "")) or "Persiapan ronde..."
			elseif phase == "ROUND" or phase == "SPECIAL" then d.subLbl.Text = disp and ("Sisa " .. Util.formatShortRemaining(disp) .. (est and " (~)" or "")) or "Ronde berlangsung..."
			else d.subLbl.Text = "AkioHub v" .. state.version .. (CONFIG.AutoCloseRewards and " · AFK" or "") end
			local barMax = (phase == "ROUND" or phase == "SPECIAL") and math.max(ts.maxSec, 180) or ts.maxSec
			local ratio = (disp and barMax > 0) and math.clamp(disp / barMax, 0, 1) or 0
			TweenService:Create(d.fill, TweenInfo.new(0.24), { Size = UDim2.new(ratio, 0, 1, 0) }):Play()
		end

		function UI.updateRadarHud()
			if not CONFIG.ShowRadarHud then if state.guis.radar then state.guis.radar.Enabled = false end; return end
			local gui = state.guis.radar
			if not gui or not gui.Parent then
				gui = Instance.new("ScreenGui"); gui.Name = "AkioHubRadarUI"; gui.ResetOnSpawn = false; gui.IgnoreGuiInset = true; gui.DisplayOrder = 997; gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
				Util.mountGui(gui); state.guis.radar = gui
				local pill = Instance.new("Frame", gui); pill.AnchorPoint = Vector2.new(0, 1); pill.Size = UDim2.new(0, 176, 0, 34); pill.Position = UDim2.new(0, 12, 1, -14); pill.BackgroundColor3 = C.Bg; pill.BackgroundTransparency = 0.16; pill.BorderSizePixel = 0
				Instance.new("UICorner", pill).CornerRadius = UDim.new(0, 10); Instance.new("UIStroke", pill).Transparency = 0.88
				UI.radar = { lbl = mkLbl(pill, "Radar: Aman", UDim2.new(1, -16, 1, 0), UDim2.new(0, 8, 0, 0), C.Sub, Enum.Font.GothamBold, 10) }
			end
			gui.Enabled = true
			local top = RT.threats[1]
			if top then UI.radar.lbl.TextColor3 = (top.dist <= 35) and C.Red or ((top.dist <= 80) and C.Amber or C.Text); UI.radar.lbl.Text = string.format("%s · %dst (%s)", top.name, top.dist, top.dir)
			else UI.radar.lbl.TextColor3 = C.Sub; UI.radar.lbl.Text = "Radar: Aman (" .. RT.roster.alive .. " hidup)" end
		end

		function UI.buildHub()
			local gui = Instance.new("ScreenGui"); gui.Name = "AkioHubPanelUI"; gui.ResetOnSpawn = false; gui.IgnoreGuiInset = true; gui.DisplayOrder = 1001; gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling; gui.Enabled = false
			Util.mountGui(gui); state.guis.hub = gui
			local cam = workspace.CurrentCamera; local vp = (cam and cam.ViewportSize) or Vector2.new(800, 440)
			local pW, pH = math.clamp(vp.X - 30, 290, 356), math.clamp(vp.Y - 82, 240, 386)
			local panel = Instance.new("Frame", gui); panel.AnchorPoint = Vector2.new(0.5, 0); panel.Size = UDim2.new(0, pW, 0, pH); panel.Position = UDim2.new(0.5, 0, 0, 66); panel.BackgroundColor3 = C.Bg; panel.BackgroundTransparency = 0.06; panel.BorderSizePixel = 0; panel.Active = true
			Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 16); local pst = Instance.new("UIStroke", panel); pst.Color = C.White; pst.Transparency = 0.86; pst.Thickness = 1

			local header = Instance.new("Frame", panel); header.Size = UDim2.new(1, 0, 0, 38); header.BackgroundTransparency = 1; header.Active = true
			mkLbl(header, "AKIOHUB  ·  EVADE v" .. state.version, UDim2.new(1, -60, 1, 0), UDim2.new(0, 14, 0, 0), C.Text, Enum.Font.GothamBold, 11)
			local closeBtn = mkBtn(header, "×", UDim2.new(0, 24, 0, 22), nil, C.White, C.Text, Enum.Font.GothamBold, 14, 7); closeBtn.AnchorPoint = Vector2.new(1, 0.5); closeBtn.Position = UDim2.new(1, -10, 0.5, 0); closeBtn.BackgroundTransparency = 0.90
			addConn(closeBtn.MouseButton1Click:Connect(function() UI.toggleHub(false) end))

			local tabBar = Instance.new("Frame", panel); tabBar.Size = UDim2.new(1, -20, 0, 28); tabBar.Position = UDim2.new(0, 10, 0, 38); tabBar.BackgroundTransparency = 1
			local tabGrid = Instance.new("UIGridLayout", tabBar); tabGrid.SortOrder = Enum.SortOrder.LayoutOrder; tabGrid.CellPadding = UDim2.new(0, 4, 0, 0); tabGrid.CellSize = UDim2.new(0.2, -4, 1, 0)

			local TAB_LIST = { "Home", "Shader", "Hook", "AFK", "Diag" }
			local tabBtns, tabPages = {}, {}
			local function makeScrollPage(name)
				local sc = Instance.new("ScrollingFrame", panel); sc.Name = "Tab_" .. name; sc.Size = UDim2.new(1, -12, 1, -78); sc.Position = UDim2.new(0, 6, 0, 72); sc.BackgroundTransparency = 1; sc.BorderSizePixel = 0; sc.CanvasSize = UDim2.new(0, 0, 0, 0); sc.AutomaticCanvasSize = Enum.AutomaticSize.Y; sc.ScrollBarThickness = 2; sc.ScrollBarImageColor3 = C.Sub; sc.ScrollBarImageTransparency = 0.5; sc.Visible = false
				local pd = Instance.new("UIPadding", sc); pd.PaddingLeft = UDim.new(0, 8); pd.PaddingRight = UDim.new(0, 8); pd.PaddingTop = UDim.new(0, 4); pd.PaddingBottom = UDim.new(0, 10)
				local ll = Instance.new("UIListLayout", sc); ll.SortOrder = Enum.SortOrder.LayoutOrder; ll.Padding = UDim.new(0, 7)
				tabPages[name] = sc; return sc
			end
			for idx, tName in ipairs(TAB_LIST) do
				local b = mkBtn(tabBar, tName, UDim2.new(0, 50, 1, 0), nil, C.Chip, C.Sub, Enum.Font.GothamBold, 10, 8); b.LayoutOrder = idx; tabBtns[tName] = b; makeScrollPage(tName)
				addConn(b.MouseButton1Click:Connect(function() RT.activeTab = tName; UI.refreshHub() end))
			end

			-- TAB 1: HOME
			do
				local p = tabPages.Home
				local statusBox = mkCardBox(p, 58, 1)
				local sPhase = mkLbl(statusBox, "LOBBY / MENU", UDim2.new(0.6, -12, 0, 16), UDim2.new(0, 10, 0, 8), C.Text, Enum.Font.GothamBold, 11)
				local sTime = mkLbl(statusBox, "--:--", UDim2.new(0.4, -10, 0, 20), UDim2.new(0.6, 0, 0, 6), C.Green, Enum.Font.Code, 15, Enum.TextXAlignment.Right)
				local sSrc = mkLbl(statusBox, "Sumber: Idle", UDim2.new(1, -20, 0, 14), UDim2.new(0, 10, 0, 26), C.Sub, Enum.Font.GothamMedium, 9)
				local sLast = mkLbl(statusBox, "Round terakhir: belum ada", UDim2.new(1, -20, 0, 13), UDim2.new(0, 10, 0, 41), C.Dim, Enum.Font.GothamMedium, 9)

				local rateBox = mkCardBox(p, 54, 2)
				mkLbl(rateBox, "TELEMETRY SESI (RATE / JAM)", UDim2.new(1, -20, 0, 14), UDim2.new(0, 10, 0, 6), C.Sub, Enum.Font.GothamBold, 8)
				local rLine1 = mkLbl(rateBox, "EXP/j: 0  ·  Tok/j: 0  ·  Tk/j: 0", UDim2.new(1, -20, 0, 15), UDim2.new(0, 10, 0, 21), C.Text, Enum.Font.Code, 10)
				local rLine2 = mkLbl(rateBox, "Round: 0  ·  Avg: -  ·  Uptime: 00m", UDim2.new(1, -20, 0, 13), UDim2.new(0, 10, 0, 36), C.Sub, Enum.Font.GothamMedium, 9)

				local goalBox = mkCardBox(p, 50, 3)
				local gLbl = mkLbl(goalBox, "GOAL: +50k EXP", UDim2.new(0.62, -10, 0, 14), UDim2.new(0, 10, 0, 7), C.Text, Enum.Font.GothamBold, 9)
				local gEta = mkLbl(goalBox, "ETA: -", UDim2.new(0.38, -10, 0, 14), UDim2.new(0.62, 0, 0, 7), C.Sub, Enum.Font.Code, 9, Enum.TextXAlignment.Right)
				local gTrk = Instance.new("Frame", goalBox); gTrk.Size = UDim2.new(1, -20, 0, 5); gTrk.Position = UDim2.new(0, 10, 0, 26); gTrk.BackgroundColor3 = C.Chip; gTrk.BorderSizePixel = 0; Instance.new("UICorner", gTrk).CornerRadius = UDim.new(1, 0)
				local gFill = Instance.new("Frame", gTrk); gFill.Size = UDim2.new(0, 0, 1, 0); gFill.BackgroundColor3 = C.Green; gFill.BorderSizePixel = 0; Instance.new("UICorner", gFill).CornerRadius = UDim.new(1, 0)
				local gSub = mkLbl(goalBox, "0 / 50,000 (0.0%)", UDim2.new(1, -20, 0, 12), UDim2.new(0, 10, 0, 34), C.Dim, Enum.Font.GothamMedium, 9)

				local gRow = mkRow(p, 24, 4); local gl = Instance.new("UIGridLayout", gRow); gl.CellPadding = UDim2.new(0, 5, 0, 0); gl.CellSize = UDim2.new(0.333, -4, 1, 0)
				local bGType = mkBtn(gRow, "Target: EXP", UDim2.new(0, 80, 1, 0)); local bGMinus = mkBtn(gRow, "Goal -", UDim2.new(0, 80, 1, 0)); local bGPlus = mkBtn(gRow, "Goal +", UDim2.new(0, 80, 1, 0))
				addConn(bGType.MouseButton1Click:Connect(function() if CONFIG.GoalType == "EXP" then CONFIG.GoalType = "Rounds"; CONFIG.GoalTarget = 10 elseif CONFIG.GoalType == "Rounds" then CONFIG.GoalType = "Tokens"; CONFIG.GoalTarget = 2500 else CONFIG.GoalType = "EXP"; CONFIG.GoalTarget = 50000 end; UI.refreshHub() end))
				addConn(bGMinus.MouseButton1Click:Connect(function() local step = (CONFIG.GoalType == "Rounds") and 5 or ((CONFIG.GoalType == "Tokens") and 500 or 10000); CONFIG.GoalTarget = math.max(step, CONFIG.GoalTarget - step); UI.refreshHub() end))
				addConn(bGPlus.MouseButton1Click:Connect(function() local step = (CONFIG.GoalType == "Rounds") and 5 or ((CONFIG.GoalType == "Tokens") and 500 or 10000); CONFIG.GoalTarget = CONFIG.GoalTarget + step; UI.refreshHub() end))

				local actRow = mkRow(p, 26, 5); local al = Instance.new("UIGridLayout", actRow); al.CellPadding = UDim2.new(0, 5, 0, 0); al.CellSize = UDim2.new(0.333, -4, 1, 0)
				local bTest = mkBtn(actRow, "Test Hook", UDim2.new(0, 80, 1, 0)); local bSync = mkBtn(actRow, "Force Sync", UDim2.new(0, 80, 1, 0)); local bCloseR = mkBtn(actRow, "Close Rwd", UDim2.new(0, 80, 1, 0))
				addConn(bTest.MouseButton1Click:Connect(function() Webhook.sendRound(Stats.read(), nil, true, nil, 0, RT.lastRoundState.inRound, nil, function(ok) showToast(ok and "success" or "error", ok and "Test Terkirim" or "Gagal Kirim", RT.lastWebhookStatus, 2.5) end) end))
				addConn(bSync.MouseButton1Click:Connect(function() RT.lastReportedStats = Stats.read(); Timer.forceRescan(); showToast("active", "Sync Selesai", "Stats & timer scan di-refresh.", 2.0); UI.refreshHub() end))
				addConn(bCloseR.MouseButton1Click:Connect(function() local ok = Tools.closeRewardsNow(false); showToast(ok and "round" or "error", ok and "Menutup Rewards" or "Popup Tidak Terlihat", RT.lastClosedBtnName, 2.0) end))

				UI.refreshers.Home = function()
					local st = RT.lastRoundState; local meta = PHASE_META[st.phase] or PHASE_META.IDLE
					sPhase.Text = meta.label; sTime.Text = Util.formatCountdown(st.timerSec); sTime.TextColor3 = meta.color
					sSrc.Text = "tSrc: " .. tostring(st.timerSrc or "-") .. "  |  Off: " .. tostring(CONFIG.TimerOffsetSeconds) .. "s"
					local ld = RT.session.lastDelta
					sLast.Text = ld and string.format("Last: EXP %s · Tok %s · Ev %s", Util.formatDelta(ld.exp), Util.formatDelta(ld.tokens), Util.formatDelta(ld.tickets)) or "Round terakhir: belum ada data"
					local upHr = math.max((os.clock() - state.startedAt) / 3600, 1 / 3600)
					local eRate, tRate, kRate = RT.session.expEarned / upHr, RT.session.tokensEarned / upHr, RT.session.ticketsEarned / upHr
					rLine1.Text = string.format("EXP/j: %s  ·  Tok/j: %s  ·  Tk/j: %s", Util.formatCompact(eRate), Util.formatCompact(tRate), Util.formatCompact(kRate))
					local avg = (RT.session.rounds > 0) and Util.formatDuration(RT.session.totalDuration / RT.session.rounds) or "-"
					rLine2.Text = string.format("Round: %d  ·  Avg: %s  ·  Up: %s", RT.session.rounds, avg, Util.formatDuration(os.clock() - state.startedAt))
					local curVal, ratePerHr = RT.session.expEarned, eRate
					if CONFIG.GoalType == "Rounds" then curVal = RT.session.rounds; ratePerHr = RT.session.rounds / upHr elseif CONFIG.GoalType == "Tokens" then curVal = RT.session.tokensEarned; ratePerHr = tRate end
					local pct = math.clamp(curVal / math.max(CONFIG.GoalTarget, 1), 0, 1)
					gLbl.Text = "GOAL: +" .. Util.formatCompact(CONFIG.GoalTarget) .. " " .. CONFIG.GoalType; gFill.Size = UDim2.new(pct, 0, 1, 0)
					gSub.Text = string.format("%s / %s (%.1f%%)", Util.formatNumber(curVal), Util.formatNumber(CONFIG.GoalTarget), pct * 100)
					gEta.Text = (curVal >= CONFIG.GoalTarget) and "TERCAPAI" or ((ratePerHr > 0) and ("ETA: " .. Util.formatDuration(((CONFIG.GoalTarget - curVal) / ratePerHr) * 3600)) or "ETA: -")
					bGType.Text = "Target: " .. CONFIG.GoalType
				end
			end

			-- TAB 2: SHADER
			do
				local p = tabPages.Shader
				local mRow = mkRow(p, 26, 1)
				local masterBtn = mkBtn(mRow, "Shader FX: OFF", UDim2.new(0.58, -3, 1, 0), nil, C.Chip, C.Text, Enum.Font.GothamBold, 10)
				local fpsBtn = mkBtn(mRow, "FPS Guard: ON", UDim2.new(0.42, -2, 1, 0), UDim2.new(0.58, 2, 0, 0), C.Chip, C.Text, Enum.Font.GothamBold, 10)
				addConn(masterBtn.MouseButton1Click:Connect(function() Shader.enabled = not Shader.enabled; Shader.refresh(true, true); UI.refreshHub() end))
				addConn(fpsBtn.MouseButton1Click:Connect(function() Shader.fpsGuard = not Shader.fpsGuard; UI.refreshHub() end))

				mkSection(p, "PRESET SLOTS", 2)
				local slRow = mkRow(p, 24, 3); local slGrid = Instance.new("UIGridLayout", slRow); slGrid.CellPadding = UDim2.new(0, 5, 0, 0); slGrid.CellSize = UDim2.new(0.333, -4, 1, 0)
				for _, sn in ipairs(Shader.SLOT_NAMES) do local b = mkBtn(slRow, sn, UDim2.new(0, 80, 1, 0)); addConn(b.MouseButton1Click:Connect(function() Shader.applySlot(sn); UI.refreshHub() end)) end

				local chips = {}
				local function mkGroup(label, key, opts, cols, ord, cb)
					mkSection(p, label, ord); local r = mkRow(p, 24, ord + 1); r.AutomaticSize = Enum.AutomaticSize.Y
					local g = Instance.new("UIGridLayout", r); g.CellPadding = UDim2.new(0, 4, 0, 4); g.CellSize = UDim2.new(1 / cols, -math.ceil(4 * (cols - 1) / cols), 0, 23)
					chips[key] = {}
					for i, opt in ipairs(opts) do local b = mkBtn(r, opt, UDim2.new(0, 60, 0, 23), nil, C.Chip, C.Text, Enum.Font.GothamMedium, 9, 7); b.LayoutOrder = i; chips[key][opt] = b; addConn(b.MouseButton1Click:Connect(function() cb(opt); UI.refreshHub() end)) end
				end
				mkGroup("PANTULAN LANTAI", "floor", { "Off", "Halus", "Kaca", "Cermin" }, 4, 4, function(v) Shader.floorGloss = v; Shader.enabled = true; Shader.refresh(true, false) end)
				mkGroup("FILTER LANTAI", "matF", { "All", "Simple", "NoProps" }, 3, 6, function(v) Shader.materialFilter = v; Shader.enabled = true; Shader.refresh(true, false) end)

				mkSection(p, "MIRROR AVATAR & OPACITY", 8)
				local mrRow = mkRow(p, 24, 9)
				local mrBtn = mkBtn(mrRow, "Mirror: ON", UDim2.new(0.45, -3, 1, 0)); local opBtn = mkBtn(mrRow, "Op:56%", UDim2.new(0.30, -3, 1, 0), UDim2.new(0.45, 2, 0, 0)); local rfBtn = mkBtn(mrRow, "Scan", UDim2.new(0.25, -1, 1, 0), UDim2.new(0.75, 2, 0, 0))
				addConn(mrBtn.MouseButton1Click:Connect(function() Shader.avatarMirror = not Shader.avatarMirror; Shader.enabled = true; Shader.refresh(true, false); UI.refreshHub() end))
				addConn(opBtn.MouseButton1Click:Connect(function() local steps, nxt = { 0.35, 0.56, 0.72, 0.85 }, 0.56; for i, v in ipairs(steps) do if math.abs(Shader.mirrorOpacity - v) < 0.05 then nxt = steps[(i % #steps) + 1]; break end end; Shader.mirrorOpacity = nxt; UI.refreshHub() end))
				addConn(rfBtn.MouseButton1Click:Connect(function() Shader.enabled = true; Shader.refresh(true, false); showToast("success", "Lantai Di-scan", "Pantulan diperbarui.", 1.8) end))

				mkGroup("SKY & ATMOSFER", "sky", { "Asli", "Cerah", "Senja", "Malam", "Salju", "Mendung" }, 3, 10, function(v) Shader.skyPreset = v; if v == "Malam" then Shader.clockTime = 0.5 elseif v == "Senja" then Shader.clockTime = 17.65 elseif v == "Cerah" or v == "Salju" then Shader.clockTime = 14.0 elseif v == "Mendung" then Shader.clockTime = 12.2 end; Shader.enabled = true; Shader.refresh(false, false) end)
				mkGroup("CUACA", "weather", { "Cerah", "Hujan", "Badai", "Salju", "Kabut" }, 5, 12, function(v) Shader.weather = v; Shader.enabled = true; Shader.refresh(false, true) end)

				mkSection(p, "WAKTU (CLOCKTIME) & DOF BLUR", 14)
				local tRow = mkRow(p, 24, 15)
				local tmM = mkBtn(tRow, "-1j", UDim2.new(0, 34, 1, 0)); local tmL = mkLbl(tRow, "14:30", UDim2.new(1, -138, 1, 0), UDim2.new(0, 38, 0, 0), C.Text, Enum.Font.Code, 11, Enum.TextXAlignment.Center)
				local tmP = mkBtn(tRow, "+1j", UDim2.new(0, 34, 1, 0), UDim2.new(1, -98, 0, 0)); local focB = mkBtn(tRow, "Foc:30", UDim2.new(0, 58, 1, 0), UDim2.new(1, -58, 0, 0))
				addConn(tmM.MouseButton1Click:Connect(function() Shader.clockTime = (Shader.clockTime - 1) % 24; Shader.enabled = true; Shader.refresh(false, false); UI.refreshHub() end))
				addConn(tmP.MouseButton1Click:Connect(function() Shader.clockTime = (Shader.clockTime + 1) % 24; Shader.enabled = true; Shader.refresh(false, false); UI.refreshHub() end))
				addConn(focB.MouseButton1Click:Connect(function() local fList, nxt = { 18, 30, 42, 58 }, 30; for i, v in ipairs(fList) do if Shader.focusDistance == v then nxt = fList[(i % #fList) + 1]; break end end; Shader.focusDistance = nxt; Shader.enabled = true; Shader.refresh(false, false); UI.refreshHub() end))

				mkGroup("BURAM JARAK JAUH", "blur", { "Off", "Halus", "Sedang", "Kuat" }, 4, 16, function(v) Shader.blurLevel = v; Shader.enabled = true; Shader.refresh(false, false) end)

				local rstBtn = mkBtn(p, "Reset ke Grafik Asli Game", UDim2.new(1, 0, 0, 26), nil, C.DangerBg, Color3.fromRGB(248, 170, 170), Enum.Font.GothamBold, 10); rstBtn.LayoutOrder = 18
				addConn(rstBtn.MouseButton1Click:Connect(function() Shader.enabled = false; Shader.restoreAll(); UI.refreshHub(); showToast("round", "Reset Grafik", "Kembali ke bawaan game.", 2.2) end))

				UI.refreshers.Shader = function()
					masterBtn.Text = "Shader FX: " .. (Shader.enabled and "ON" or "OFF"); styleChip(masterBtn, Shader.enabled)
					fpsBtn.Text = "FPS Guard: " .. (Shader.fpsGuard and "ON" or "OFF"); styleChip(fpsBtn, Shader.fpsGuard)
					mrBtn.Text = "Mirror: " .. (Shader.avatarMirror and "ON" or "OFF"); styleChip(mrBtn, Shader.enabled and Shader.avatarMirror)
					opBtn.Text = string.format("Op:%d%%", math.floor(Shader.mirrorOpacity * 100 + 0.5)); focB.Text = "Foc:" .. tostring(Shader.focusDistance)
					for k, b in pairs(chips.floor) do styleChip(b, Shader.enabled and Shader.floorGloss == k) end
					for k, b in pairs(chips.matF) do styleChip(b, Shader.materialFilter == k) end
					for k, b in pairs(chips.sky) do styleChip(b, Shader.enabled and Shader.skyPreset == k) end
					for k, b in pairs(chips.weather) do styleChip(b, Shader.enabled and Shader.weather == k) end
					for k, b in pairs(chips.blur) do styleChip(b, Shader.enabled and Shader.blurLevel == k) end
					local hh = math.floor(Shader.clockTime) % 24; local mm = math.floor((Shader.clockTime - math.floor(Shader.clockTime)) * 60 + 0.5)
					if mm >= 60 then mm = 0; hh = (hh + 1) % 24 end; tmL.Text = string.format("%02d:%02d", hh, mm)
				end
			end

			-- TAB 3: HOOK
			do
				local p = tabPages.Hook
				mkSection(p, "STATUS & KONTROL DISCORD", 1)
				local hBox = mkCardBox(p, 38, 2)
				local hStat = mkLbl(hBox, "Webhook: Idle", UDim2.new(1, -20, 0, 15), UDim2.new(0, 10, 0, 5), C.Text, Enum.Font.GothamBold, 10)
				local hSub = mkLbl(hBox, "Queue: 0 · Last Code: -", UDim2.new(1, -20, 0, 13), UDim2.new(0, 10, 0, 21), C.Sub, Enum.Font.Code, 9)

				local r1 = mkRow(p, 24, 3); local g1 = Instance.new("UIGridLayout", r1); g1.CellPadding = UDim2.new(0, 4, 0, 0); g1.CellSize = UDim2.new(0.5, -2, 1, 0)
				local bMute = mkBtn(r1, "Mute: OFF", UDim2.new(0, 80, 1, 0)); local bQuiet = mkBtn(r1, "Quiet: OFF", UDim2.new(0, 80, 1, 0))
				addConn(bMute.MouseButton1Click:Connect(function() CONFIG.MuteWebhook = not CONFIG.MuteWebhook; UI.refreshHub() end))
				addConn(bQuiet.MouseButton1Click:Connect(function() CONFIG.QuietMode = not CONFIG.QuietMode; UI.refreshHub() end))

				local r2 = mkRow(p, 24, 4); local g2 = Instance.new("UIGridLayout", r2); g2.CellPadding = UDim2.new(0, 4, 0, 0); g2.CellSize = UDim2.new(0.5, -2, 1, 0)
				local bMile = mkBtn(r2, "Milestone: ON", UDim2.new(0, 80, 1, 0)); local bCurr = mkBtn(r2, "Curr: Tickets", UDim2.new(0, 80, 1, 0))
				addConn(bMile.MouseButton1Click:Connect(function() CONFIG.MilestoneAlerts = not CONFIG.MilestoneAlerts; UI.refreshHub() end))
				addConn(bCurr.MouseButton1Click:Connect(function() CONFIG.EventCurrency = (CONFIG.EventCurrency == "Tickets") and "Points" or "Tickets"; UI.refreshHub() end))

				local bMask = mkBtn(p, "Mask: edge", UDim2.new(1, 0, 0, 24)); bMask.LayoutOrder = 5
				addConn(bMask.MouseButton1Click:Connect(function() CONFIG.MaskStyle = (CONFIG.MaskStyle == "edge") and "half" or ((CONFIG.MaskStyle == "half") and "full" or "edge"); UI.refreshHub() end))

				mkSection(p, "TIMER OFFSET (DETIK)", 6)
				local oRow = mkRow(p, 24, 7); local og = Instance.new("UIGridLayout", oRow); og.CellPadding = UDim2.new(0, 4, 0, 0); og.CellSize = UDim2.new(0.2, -4, 1, 0)
				for _, dv in ipairs({ -5, -1, 0, 1, 5 }) do
					local b = mkBtn(oRow, (dv == 0) and "Reset" or ((dv > 0 and "+" or "") .. dv .. "s"), UDim2.new(0, 40, 1, 0))
					addConn(b.MouseButton1Click:Connect(function() if dv == 0 then CONFIG.TimerOffsetSeconds = 0 else CONFIG.TimerOffsetSeconds = math.clamp(CONFIG.TimerOffsetSeconds + dv, -60, 60) end; UI.refreshHub() end))
				end

				mkSection(p, "CONFIG & LIFECYCLE", 8)
				local bCopy = mkBtn(p, "Copy Config Snippet", UDim2.new(1, 0, 0, 26)); bCopy.LayoutOrder = 9
				addConn(bCopy.MouseButton1Click:Connect(function()
					local snip = string.format('getgenv().AkioHubConfig = { TimerOffsetSeconds = %d, AutoCloseRewards = %s, AutoCloseDelay = %.1f, AutoVoteMode = "%s", AntiIdle = %s, QuietMode = %s, MaskStyle = "%s", EventCurrency = "%s" }',
						CONFIG.TimerOffsetSeconds, tostring(CONFIG.AutoCloseRewards), CONFIG.AutoCloseDelay, CONFIG.AutoVoteMode, tostring(CONFIG.AntiIdle), tostring(CONFIG.QuietMode), CONFIG.MaskStyle, CONFIG.EventCurrency)
					local ok = Util.copyText(snip)
					showToast(ok and "success" or "error", ok and "Config Disalin" or "Clipboard Tidak Didukung", ok and "Siap di-paste ke loader GitHub." or "Salin manual dari Diag.", 2.5)
				end))
				local bKill = mkBtn(p, "Stop & Cleanup AkioHub", UDim2.new(1, 0, 0, 26), nil, C.DangerBg, Color3.fromRGB(248, 170, 170), Enum.Font.GothamBold, 10); bKill.LayoutOrder = 10
				addConn(bKill.MouseButton1Click:Connect(function() state.cleanup() end))

				UI.refreshers.Hook = function()
					hStat.Text = "Status: " .. RT.lastWebhookStatus .. (CONFIG.WebhookURL:match("^https?://") and " · URL OK" or " · URL Kosong")
					hSub.Text = "Queue: " .. #RT.webhookQueue .. " · HTTP: " .. RT.lastWebhookCode .. " · Off: " .. CONFIG.TimerOffsetSeconds .. "s"
					bMute.Text = "Mute: " .. (CONFIG.MuteWebhook and "ON" or "OFF"); styleChip(bMute, CONFIG.MuteWebhook)
					bQuiet.Text = "Quiet: " .. (CONFIG.QuietMode and "ON" or "OFF"); styleChip(bQuiet, CONFIG.QuietMode)
					bMile.Text = "Milestone: " .. (CONFIG.MilestoneAlerts and "ON" or "OFF"); styleChip(bMile, CONFIG.MilestoneAlerts)
					bCurr.Text = "Curr: " .. CONFIG.EventCurrency; bMask.Text = "Mask: " .. CONFIG.MaskStyle
				end
			end

			-- TAB 4: AFK & AUTO-VOTE
			do
				local p = tabPages.AFK
				mkSection(p, "AUTO CLOSE REWARDS (AFK)", 1)
				local acRow = mkRow(p, 26, 2); local ag = Instance.new("UIGridLayout", acRow); ag.CellPadding = UDim2.new(0, 4, 0, 0); ag.CellSize = UDim2.new(0.5, -2, 1, 0)
				local bAc = mkBtn(acRow, "Auto Close: ON", UDim2.new(0, 80, 1, 0)); local bDelay = mkBtn(acRow, "Delay: 3.0s", UDim2.new(0, 80, 1, 0))
				addConn(bAc.MouseButton1Click:Connect(function() CONFIG.AutoCloseRewards = not CONFIG.AutoCloseRewards; UI.refreshHub() end))
				addConn(bDelay.MouseButton1Click:Connect(function() local dList, nxt = { 1.0, 3.0, 5.0, 8.0 }, 3.0; for i, v in ipairs(dList) do if math.abs(CONFIG.AutoCloseDelay - v) < 0.2 then nxt = dList[(i % #dList) + 1]; break end end; CONFIG.AutoCloseDelay = nxt; UI.refreshHub() end))

				mkSection(p, "AUTO VOTE MAP (EXPERT / HARD)", 3)
				local vRow = mkRow(p, 24, 4); local vg = Instance.new("UIGridLayout", vRow); vg.CellPadding = UDim2.new(0, 4, 0, 0); vg.CellSize = UDim2.new(0.25, -3, 1, 0)
				local vBtns = {}
				for _, vm in ipairs({ "OFF", "ExpertOrHard", "ExpertOnly", "HardOnly" }) do
					local label = (vm == "ExpertOrHard") and "Exp/Hard" or ((vm == "ExpertOnly") and "Expert" or ((vm == "HardOnly") and "Hard" or "OFF"))
					local b = mkBtn(vRow, label, UDim2.new(0, 60, 1, 0)); vBtns[vm] = b
					addConn(b.MouseButton1Click:Connect(function() CONFIG.AutoVoteMode = vm; UI.refreshHub() end))
				end
				local vInfo = mkLbl(p, "Vote: Idle · Total: 0", UDim2.new(1, 0, 0, 14), nil, C.Sub, Enum.Font.Code, 9); vInfo.LayoutOrder = 5

				mkSection(p, "AFK GUARD & RADAR", 6)
				local rAfk = mkRow(p, 24, 7); local rag = Instance.new("UIGridLayout", rAfk); rag.CellPadding = UDim2.new(0, 4, 0, 0); rag.CellSize = UDim2.new(0.5, -2, 1, 0)
				local bIdle = mkBtn(rAfk, "Anti-Idle: ON", UDim2.new(0, 80, 1, 0)); local bRad = mkBtn(rAfk, "Radar HUD: OFF", UDim2.new(0, 80, 1, 0))
				addConn(bIdle.MouseButton1Click:Connect(function() CONFIG.AntiIdle = not CONFIG.AntiIdle; UI.refreshHub() end))
				addConn(bRad.MouseButton1Click:Connect(function() CONFIG.ShowRadarHud = not CONFIG.ShowRadarHud; UI.updateRadarHud(); UI.refreshHub() end))

				local rBox = mkCardBox(p, 48, 8)
				local rTop = mkLbl(rBox, "Ancaman: Aman", UDim2.new(1, -20, 0, 15), UDim2.new(0, 10, 0, 6), C.Text, Enum.Font.GothamBold, 10)
				local rRos = mkLbl(rBox, "Roster: 0 hidup · 0 downed", UDim2.new(1, -20, 0, 13), UDim2.new(0, 10, 0, 22), C.Sub, Enum.Font.GothamMedium, 9)
				local rDwn = mkLbl(rBox, "Downed: -", UDim2.new(1, -20, 0, 11), UDim2.new(0, 10, 0, 35), C.Dim, Enum.Font.GothamMedium, 8)

				mkSection(p, "SAFE-SPOT BOOKMARK", 9)
				local bmLbls = {}
				for i = 1, 3 do
					local br = mkRow(p, 23, 9 + i)
					local lbl = mkLbl(br, "Spot #" .. i .. ": kosong", UDim2.new(1, -92, 1, 0), UDim2.new(0, 4, 0, 0), C.Sub, Enum.Font.Code, 9)
					local sv = mkBtn(br, "Save", UDim2.new(0, 42, 1, 0), UDim2.new(1, -86, 0, 0)); local dl = mkBtn(br, "Hapus", UDim2.new(0, 40, 1, 0), UDim2.new(1, -40, 0, 0))
					bmLbls[i] = lbl
					addConn(sv.MouseButton1Click:Connect(function() Tools.saveBookmark(i); UI.refreshHub() end))
					addConn(dl.MouseButton1Click:Connect(function() RT.bookmarks[i] = nil; UI.refreshHub() end))
				end

				local bRj = mkBtn(p, "Rejoin Server Ini (Double-Tap)", UDim2.new(1, 0, 0, 26), nil, C.Chip, C.Text, Enum.Font.GothamBold, 10); bRj.LayoutOrder = 14
				addConn(bRj.MouseButton1Click:Connect(Tools.rejoinServer))

				UI.refreshers.AFK = function()
					bAc.Text = "Auto Close: " .. (CONFIG.AutoCloseRewards and "ON" or "OFF"); styleChip(bAc, CONFIG.AutoCloseRewards)
					bDelay.Text = string.format("Delay: %.1fs", CONFIG.AutoCloseDelay)
					for vm, b in pairs(vBtns) do styleChip(b, CONFIG.AutoVoteMode == vm) end
					vInfo.Text = "Vote: " .. RT.lastVoteResult .. " · Total: " .. RT.voteCount
					bIdle.Text = "Anti-Idle: " .. (CONFIG.AntiIdle and "ON" or "OFF"); styleChip(bIdle, CONFIG.AntiIdle)
					bRad.Text = "Radar HUD: " .. (CONFIG.ShowRadarHud and "ON" or "OFF"); styleChip(bRad, CONFIG.ShowRadarHud)
					if #RT.threats > 0 then local t = RT.threats[1]; rTop.Text = string.format("Terdekat: %s (%dst · %s)", t.name, t.dist, t.dir); rTop.TextColor3 = (t.dist <= 35) and C.Red or ((t.dist <= 80) and C.Amber or C.Text)
					else rTop.Text = "Ancaman: Aman (tidak terdeteksi)"; rTop.TextColor3 = C.Green end
					rRos.Text = string.format("Roster: %d hidup · %d downed / %d total", RT.roster.alive, RT.roster.downed, RT.roster.total)
					rDwn.Text = (#RT.roster.downedNames > 0) and ("Downed: " .. table.concat(RT.roster.downedNames, ", ")) or "Downed: -"
					local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
					for i = 1, 3 do local pos = RT.bookmarks[i]; bmLbls[i].Text = pos and string.format("#%d: %.0f,%.0f (%dst)", i, pos.X, pos.Z, hrp and math.floor((hrp.Position - pos).Magnitude + 0.5) or 0) or ("Spot #" .. i .. ": kosong") end
				end
			end

			-- TAB 5: DIAGNOSTICS
			do
				local p = tabPages.Diag
				local dBox = mkCardBox(p, 84, 1)
				local dText = mkLbl(dBox, "Memuat diagnostics...", UDim2.new(1, -18, 1, -12), UDim2.new(0, 9, 0, 6), C.Text, Enum.Font.Code, 9); dText.TextYAlignment = Enum.TextYAlignment.Top; dText.TextWrapped = true; dText.TextTruncate = Enum.TextTruncate.None

				local r1 = mkRow(p, 25, 2); local g1 = Instance.new("UIGridLayout", r1); g1.CellPadding = UDim2.new(0, 4, 0, 0); g1.CellSize = UDim2.new(0.5, -2, 1, 0)
				local bRe = mkBtn(r1, "Force Re-Scan", UDim2.new(0, 80, 1, 0)); local bSend = mkBtn(r1, "Send Debug", UDim2.new(0, 80, 1, 0))
				addConn(bRe.MouseButton1Click:Connect(function() Timer.forceRescan(); showToast("active", "Re-Scan Timer", "Cache direset.", 1.8) end))
				addConn(bSend.MouseButton1Click:Connect(function() Webhook.sendDebug() end))

				local bDbg = mkBtn(p, "DebugMode Console: OFF", UDim2.new(1, 0, 0, 24)); bDbg.LayoutOrder = 3
				addConn(bDbg.MouseButton1Click:Connect(function() CONFIG.DebugMode = not CONFIG.DebugMode; UI.refreshHub() end))

				mkSection(p, "POSISI DOCK PILL", 4)
				local snRow = mkRow(p, 24, 5); local sg = Instance.new("UIGridLayout", snRow); sg.CellPadding = UDim2.new(0, 4, 0, 0); sg.CellSize = UDim2.new(0.333, -3, 1, 0)
				local snBtns = {}
				for _, al in ipairs({ "Left", "Center", "Right" }) do local b = mkBtn(snRow, al, UDim2.new(0, 60, 1, 0)); snBtns[al] = b; addConn(b.MouseButton1Click:Connect(function() UI.applyDockSnap(al); UI.refreshHub() end)) end

				UI.refreshers.Diag = function()
					local st = RT.lastRoundState
					dText.Text = string.format("FPS: %d | Phase: %s | Timer: %s (off %ds)\ntSrc: %s\nRewards: %s | Closed: %dx | Btn: %s\nVote: %s (%s) | Count: %dx\nUserData: P=%s C=%s N=%s E=%s M=%s",
						math.floor(RT.fps), tostring(st.phase), tostring(st.timerSec), CONFIG.TimerOffsetSeconds, tostring(st.timerSrc),
						RT.lastPopupStatus, RT.closedPopupCount, RT.lastClosedBtnName, CONFIG.AutoVoteMode, RT.lastVoteResult, RT.voteCount,
						tostring(MODS.Progression ~= nil):sub(1, 1), tostring(MODS.Currency ~= nil):sub(1, 1), tostring(MODS.Counters ~= nil):sub(1, 1), tostring(MODS.Event ~= nil):sub(1, 1), tostring(MODS.Multipliers ~= nil):sub(1, 1))
					bDbg.Text = "DebugMode Console: " .. (CONFIG.DebugMode and "ON" or "OFF"); styleChip(bDbg, CONFIG.DebugMode)
					for al, b in pairs(snBtns) do styleChip(b, CONFIG.DockAlign == al) end
				end
			end

			local dragIn, dStart, sPos
			addConn(header.InputBegan:Connect(function(inp) if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then dragIn, dStart, sPos = inp, inp.Position, panel.Position end end))
			addConn(UserInputService.InputChanged:Connect(function(inp)
				if not dragIn then return end
				if (dragIn.UserInputType == Enum.UserInputType.Touch and inp == dragIn) or (dragIn.UserInputType == Enum.UserInputType.MouseButton1 and inp.UserInputType == Enum.UserInputType.MouseMovement) then
					local c = workspace.CurrentCamera; local v = (c and c.ViewportSize) or Vector2.new(800, 440); local d = inp.Position - dStart
					panel.Position = UDim2.new(0, math.clamp(sPos.X.Scale * v.X + sPos.X.Offset + d.X, pW * 0.5 + 6, math.max(pW * 0.5 + 6, v.X - pW * 0.5 - 6)), 0, math.clamp(sPos.Y.Scale * v.Y + sPos.Y.Offset + d.Y, 6, math.max(6, v.Y - 48)))
				end
			end))
			addConn(UserInputService.InputEnded:Connect(function(inp) if inp == dragIn then dragIn = nil end end))
			UI.hub = { gui = gui, tabBtns = tabBtns, tabPages = tabPages }
		end

		function UI.refreshHub()
			if not UI.hub then return end
			for tName, pg in pairs(UI.hub.tabPages) do local act = (tName == RT.activeTab); pg.Visible = act; styleChip(UI.hub.tabBtns[tName], act) end
			local fn = UI.refreshers[RT.activeTab]; if fn then pcall(fn) end
		end
	end

	-- // Keybind PC
	addConn(UserInputService.InputBegan:Connect(function(inp, gpe)
		if gpe or not isAlive() then return end
		local kc = Enum.KeyCode[CONFIG.HubKeybind]; if kc and inp.KeyCode == kc then UI.toggleHub() end
	end))

	-- // FPS Counter
	addConn(RunService.RenderStepped:Connect(function()
		RT.fpsFrames = RT.fpsFrames + 1; local now = os.clock()
		if (now - RT.fpsLastSample) >= 0.75 then RT.fps = RT.fpsFrames / (now - RT.fpsLastSample); RT.fpsFrames = 0; RT.fpsLastSample = now end
	end))

	-- // Round End Handler
	local function triggerRoundEnded(reason, requireReward)
		if not isAlive() or RT.processingRoundEnd then return end
		local now = os.clock()
		if (now - RT.lastSentTime) < CONFIG.CooldownSeconds or (now - RT.roundStartTime) < CONFIG.MinRoundSeconds then return end
		RT.processingRoundEnd = true
		local mySeq = RT.roundSeq + 1; RT.roundSeq = mySeq; local dedupeKey = "R" .. tostring(mySeq)

		task.spawn(function()
			local ok, err = pcall(function()
				local snapBefore = RT.lastReportedStats; task.wait(CONFIG.RewardWaitSeconds); if not isAlive() then return end
				local endStats = Stats.read(); local pollStart, firstChg = os.clock(), nil
				while isAlive() and (os.clock() - pollStart) < 7.5 do
					local d = Stats.delta(snapBefore, endStats)
					if d.leveledUp or (d.exp and d.exp > 0) then break end
					if Stats.hasChange(snapBefore, endStats) then if not firstChg then firstChg = os.clock() elseif (os.clock() - firstChg) >= CONFIG.ExpGraceSeconds then break end end
					task.wait(0.6); endStats = Stats.read()
				end
				if not isAlive() then return end
				local delta = Stats.delta(snapBefore, endStats)
				if requireReward and not Stats.hasPositive(delta) then log("Transisi tanpa reward (" .. tostring(reason) .. "), dilewati.")
				else
					RT.session.rounds = RT.session.rounds + 1; RT.session.totalDuration = RT.session.totalDuration + (now - RT.roundStartTime); RT.session.lastDelta = delta
					if delta.exp and delta.exp > 0 then RT.session.expEarned = RT.session.expEarned + delta.exp end
					if delta.tokens and delta.tokens > 0 then RT.session.tokensEarned = RT.session.tokensEarned + delta.tokens end
					if delta.tickets and delta.tickets > 0 then RT.session.ticketsEarned = RT.session.ticketsEarned + delta.tickets end
					if delta.points and delta.points > 0 then RT.session.pointsEarned = RT.session.pointsEarned + delta.points end
					if delta.survivals and delta.survivals > 0 then RT.session.survivalsEarned = RT.session.survivalsEarned + delta.survivals end

					if CONFIG.MilestoneAlerts then
						if endStats.eventTier and RT.session.lastTier and endStats.eventTier > RT.session.lastTier then Webhook.sendMilestone("EVENT TIER NAIK", "Tier sekarang: **Tier " .. tostring(endStats.eventTier) .. "**") end
						if endStats.eventTier then RT.session.lastTier = endStats.eventTier end
						if endStats.streak and endStats.streak >= 5 and endStats.streak > RT.session.lastStreakMilestone and (endStats.streak % 5 == 0) then
							RT.session.lastStreakMilestone = endStats.streak; Webhook.sendMilestone("STREAK MILESTONE", "Survival streak mencapai **" .. tostring(endStats.streak) .. "**")
						end
					end

					if CONFIG.QuietMode and not delta.leveledUp and not Stats.hasPositive(delta) then log("QuietMode aktif: round tanpa delta positif dilewati.")
					else
						Webhook.sendRound(endStats, delta, false, now - RT.roundStartTime, RT.session.rounds, false, dedupeKey, function(sent)
							if sent then RT.lastSentTime = os.clock(); RT.lastReportedStats = endStats
								showToast(delta.leveledUp and "levelup" or "success", delta.leveledUp and ("Level Up! · Round #" .. RT.session.rounds) or ("Round #" .. RT.session.rounds .. " Selesai"), "Laporan terkirim ke Discord.", delta.leveledUp and 3.6 or 2.8)
							else showToast("error", "Gagal Kirim Webhook", RT.lastWebhookStatus, 3.0) end
						end)
					end
					RT.lastReportedStats = endStats
				end
				if not RT.roundActive then RT.roundStartTime = os.clock() end
			end)
			if not ok then warnLog("Error round-end:", err) end
			RT.processingRoundEnd = false
		end)
	end

	-- // Startup
	for _ = 1, 6 do
		if not isAlive() then return end
		RT.lastReportedStats = Stats.read()
		if RT.lastReportedStats.level ~= nil and RT.lastReportedStats.expCur ~= nil then break end
		task.wait(0.4)
	end
	if not isAlive() then return end
	RT.session.lastTier = RT.lastReportedStats.eventTier
	if Shader.enabled then Shader.refresh(true, true) end
	UI.buildDock(); UI.buildHub()
	RT.lastRoundState = Timer.readRoundState(); UI.updateDock(RT.lastRoundState)
	if RT.lastRoundState.inRound then RT.roundActive = true; RT.roundStartTime = os.clock() end
	showToast(isReExecute and "reload" or "active", "AkioHub v" .. state.version .. (isReExecute and " Reload" or " Aktif"), "Hub, Auto-Vote, AFK Close & Shader siap.", 3.8)
	if CONFIG.TestOnStart and not CONFIG.MuteWebhook then
		Webhook.sendRound(RT.lastReportedStats, nil, true, nil, 0, RT.lastRoundState.inRound, nil, function(ok) if not ok then showToast("error", "Webhook Gagal", RT.lastWebhookStatus, 3.5) end end)
	end

	-- // Main Loop
	task.spawn(function()
		local step = math.clamp(CONFIG.TimerUpdateInterval, 0.25, 1.0)
		while isAlive() do
			local st = Timer.readRoundState(); RT.lastRoundState = st; UI.updateDock(st)
			Tools.tickAutoCloseRewards(); Tools.tickAutoVote()

			local now = os.clock()
			if (now - RT.lastToolsTick) >= 1.0 then
				RT.lastToolsTick = now; Tools.scanThreatsAndRoster(); UI.updateRadarHud()
				if RT.hubVisible then UI.refreshHub() end
			end

			if st.inRound then
				RT.notInRoundTime = 0
				if not RT.roundActive then
					RT.roundActive = true; RT.roundStartTime = now; Timer.forceRescan(); RT.voteLastSec = nil
					if Shader.enabled and (Shader.floorGloss ~= "Off" or Shader.avatarMirror) then
						task.delay(3.0, function() if isAlive() and Shader.enabled then Shader.scanFloors(); if Shader.avatarMirror then Shader.rebuildMirror() end end end)
					end
				end
			elseif RT.roundActive then
				RT.notInRoundTime = RT.notInRoundTime + step
				if st.isIntermission or RT.notInRoundTime >= 2.0 then
					RT.roundActive = false; RT.notInRoundTime = 0; RT.cachedRoundTimerLbl = nil
					triggerRoundEnded(st.src, not st.isIntermission)
				end
			elseif (now - RT.lastWatcherTick) >= 1.0 then
				RT.lastWatcherTick = now
				if not RT.processingRoundEnd and (now - RT.lastSentTime) >= CONFIG.CooldownSeconds and (now - RT.roundStartTime) >= CONFIG.MinRoundSeconds then
					local nowStats = Stats.read(); local d = Stats.delta(RT.lastReportedStats, nowStats)
					if (d.survivals and d.survivals > 0) or ((d.tokens and d.tokens > 0) and (d.leveledUp or (d.exp and d.exp > 0))) then triggerRoundEnded("Reward Watcher", false) end
				end
			end

			if CONFIG.DebugMode then log("PHASE:", st.phase, "| sec:", tostring(st.timerSec), "| tSrc:", tostring(st.timerSrc), "| Rwd:", RT.lastPopupStatus, "| Vote:", RT.lastVoteResult) end
			task.wait(step)
		end
	end)
	log("AkioHub v5.6 aktif.")
end, function(err) return debug.traceback(tostring(err), 2) end)

if not okBoot then warnLog("Gagal startup:", bootErr); pcall(state.cleanup) end
