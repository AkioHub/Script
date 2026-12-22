-- // AkioHub — Evade Companion (v5.7 iOS Glassmorphism + Modular AFK/Telemetry/Webhook Suite)
local env = (type(getgenv) == "function" and getgenv()) or _G
local STATE_KEY, RUN_ID_KEY = "_EvadeWebhookState", "_EvadeWebhookRunId"

local userCfg = {}
for _, src in ipairs({ env.EvadeWebhookConfig, env.AkioHubConfig }) do
	if type(src) == "table" then for k, v in pairs(src) do userCfg[k] = v end end
end

local oldState = env[STATE_KEY]
local isReExecute = (oldState ~= nil)
if oldState and type(oldState.cleanup) == "function" then pcall(oldState.cleanup)
elseif type(env._EvadeWebhookCleanup) == "function" then pcall(env._EvadeWebhookCleanup) end

local myRunId = (tonumber(env[RUN_ID_KEY]) or 0) + 1
env[RUN_ID_KEY] = myRunId

local state = {
	running = true, runId = myRunId, version = "5.7", startedAt = os.clock(),
	connections = {}, guis = {}, restoreShader = nil, cleanup = nil, notify = nil, logs = {},
}
env[STATE_KEY] = state

local function isAlive() return state.running and env[STATE_KEY] == state and env[RUN_ID_KEY] == myRunId end
local function addConn(c) if c then table.insert(state.connections, c) end; return c end

local function pushLog(tag, msg)
	table.insert(state.logs, 1, { t = os.date("%H:%M:%S"), tag = tag, msg = tostring(msg) })
	if #state.logs > 80 then table.remove(state.logs) end
end
local function log(tagOrMsg, msg)
	if msg == nil then msg = tagOrMsg; tagOrMsg = "CORE" end
	pushLog(tagOrMsg, msg); print("[AkioHub][" .. tagOrMsg .. "]", msg)
end
local function warnLog(tagOrMsg, msg)
	if msg == nil then msg = tagOrMsg; tagOrMsg = "WARN" end
	pushLog(tagOrMsg, msg); warn("[AkioHub][" .. tagOrMsg .. "]", msg)
end

state.cleanup = function()
	state.running = false
	if type(state.restoreShader) == "function" then pcall(state.restoreShader); state.restoreShader = nil end
	for _, c in ipairs(state.connections) do pcall(function() c:Disconnect() end) end
	table.clear(state.connections)
	for k, g in pairs(state.guis) do if g then pcall(function() g:Destroy() end) end; state.guis[k] = nil end
	if env[STATE_KEY] == state then env[STATE_KEY] = nil end
	log("CLEAN", "Run #" .. myRunId .. " dibersihkan.")
end
env._EvadeWebhookCleanup = state.cleanup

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
	local SoundService = game:GetService("SoundService")
	local okVU, VirtualUser = pcall(function() return game:GetService("VirtualUser") end)
	local okVIM, VirtualInputManager = pcall(function() return game:GetService("VirtualInputManager") end)

	while not Players.LocalPlayer do if not isAlive() then return end; task.wait(0.2) end
	local LocalPlayer = Players.LocalPlayer
	local PlayerGui = LocalPlayer:WaitForChild("PlayerGui", 15)
	if not PlayerGui or not isAlive() then error("PlayerGui tidak tersedia.") end

	local uColors = (type(userCfg.Colors) == "table" and userCfg.Colors) or {}
	local uShader = (type(userCfg.Shader) == "table" and userCfg.Shader) or {}
	local uRoutes = (type(userCfg.WebhookRoutes) == "table" and userCfg.WebhookRoutes) or {}

	local CONFIG = {
		WebhookURL = userCfg.WebhookURL or env.EvadeWebhook or "",
		WebhookRoutes = {
			round = uRoutes.round or userCfg.WebhookURL or env.EvadeWebhook or "",
			milestone = uRoutes.milestone or userCfg.WebhookURL or env.EvadeWebhook or "",
			alert = uRoutes.alert or userCfg.WebhookURL or env.EvadeWebhook or "",
		},
		EmbedStyle = userCfg.EmbedStyle or "Detailed", -- Detailed | Minimal | Compact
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
		ShowProgressBar = (userCfg.ShowProgressBar ~= false),
		ShowExtraStats = (userCfg.ShowExtraStats ~= false),
		AutoCloseRewards = (userCfg.AutoCloseRewards ~= false),
		AutoCloseDelay = tonumber(userCfg.AutoCloseDelay) or 3.0,
		DelayCloseOnLevelUp = (userCfg.DelayCloseOnLevelUp ~= false),
		AutoVoteMode = userCfg.AutoVoteMode or "ExpertOrHard", -- OFF | ExpertOrHard | ExpertOnly | HardOnly
		AutoVoteDelay = tonumber(userCfg.AutoVoteDelay) or 1.4,
		VoteSkipKeywords = userCfg.VoteSkipKeywords or "tutorial,lobby",
		AntiIdle = (userCfg.AntiIdle ~= false),
		LowPowerAfk = (userCfg.LowPowerAfk == true),
		OledSaver = false,
		SessionCutoffRounds = 0, -- 0 = off, atau 25/50/100
		StuckAlertMinutes = 18,
		ShowRadarHud = (userCfg.ShowRadarHud == true),
		StreamerMode = (userCfg.StreamerMode == true),
		ChimeAlerts = (userCfg.ChimeAlerts ~= false),
		AutoSaveConfig = (userCfg.AutoSaveConfig ~= false),
		GoalType = userCfg.GoalType or "EXP",
		GoalTarget = tonumber(userCfg.GoalTarget) or 50000,
		Theme = userCfg.Theme or "GlassDark", -- GlassDark | OLED | SpaceGray | Carbon
		DockAlign = userCfg.DockAlign or "Center",
		OrbPos = { x = 0.92, y = 0.72 },
		HubKeybind = userCfg.HubKeybind or "RightControl",
		Colors = {
			Running = uColors.Running or 0x34D399,
			Round = uColors.Round or 0xE5E7EB,
			LevelUp = uColors.LevelUp or 0xF5C542,
			Milestone = uColors.Milestone or 0x60A5FA,
			Alert = uColors.Alert or 0xF87171,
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
			SmoothLerp = (uShader.SmoothLerp ~= false),
			Saturation = tonumber(uShader.Saturation) or 0.08,
			Contrast = tonumber(uShader.Contrast) or 0.06,
			BloomIntensity = tonumber(uShader.BloomIntensity) or 0.35,
			Vignette = false,
		},
	}

	local THEMES = {
		GlassDark = { bg = Color3.fromRGB(16, 17, 22), surf = Color3.fromRGB(26, 27, 35), chip = Color3.fromRGB(38, 39, 49), stroke = 0.84, bgAlpha = 0.08 },
		OLED      = { bg = Color3.fromRGB(4, 4, 6),    surf = Color3.fromRGB(14, 14, 18), chip = Color3.fromRGB(26, 26, 32), stroke = 0.88, bgAlpha = 0.02 },
		SpaceGray = { bg = Color3.fromRGB(28, 30, 36), surf = Color3.fromRGB(40, 42, 50), chip = Color3.fromRGB(54, 57, 68), stroke = 0.82, bgAlpha = 0.12 },
		Carbon    = { bg = Color3.fromRGB(12, 12, 13), surf = Color3.fromRGB(21, 21, 24), chip = Color3.fromRGB(32, 32, 37), stroke = 0.86, bgAlpha = 0.06 },
	}
	local C = {
		Bg = Color3.fromRGB(16, 17, 22), Surface = Color3.fromRGB(26, 27, 35), Chip = Color3.fromRGB(38, 39, 49),
		ChipActive = Color3.fromRGB(244, 244, 246), Text = Color3.fromRGB(245, 245, 247), Sub = Color3.fromRGB(161, 161, 170),
		Dim = Color3.fromRGB(115, 115, 126), Dark = Color3.fromRGB(12, 13, 16), White = Color3.fromRGB(255, 255, 255),
		Green = Color3.fromRGB(52, 211, 153), Blue = Color3.fromRGB(96, 165, 250), Amber = Color3.fromRGB(245, 197, 66),
		Red = Color3.fromRGB(248, 113, 113), DangerBg = Color3.fromRGB(48, 24, 28), StrokeAlpha = 0.84, BgAlpha = 0.08,
	}

	local function applyTheme(name)
		local t = THEMES[name] or THEMES.GlassDark
		CONFIG.Theme = (THEMES[name] and name) or "GlassDark"
		C.Bg, C.Surface, C.Chip, C.StrokeAlpha, C.BgAlpha = t.bg, t.surf, t.chip, t.stroke, t.bgAlpha
	end
	applyTheme(CONFIG.Theme)

	local MODS = {}
	do
		local function safeReq(parts)
			local cur = ReplicatedStorage
			for i = 1, #parts do if not cur then return nil end; cur = cur:FindFirstChild(parts[i]) end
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

	local RT = {
		lastSentTime = 0, roundActive = false, roundStartTime = os.clock(), notInRoundTime = 0,
		processingRoundEnd = false, lastReportedStats = nil, lastKnownTickets = nil, lastWatcherTick = 0,
		lastSentRoundKey = nil, roundSeq = 0, lastProgressAt = os.clock(), stuckAlerted = false,
		cachedRoundTimerLbl = nil, cachedInterTimerLbl = nil, lastTimerScanAt = 0,
		voteLastSec = nil, voteEverTicked = false,
		lastRoundState = { phase = "IDLE", inRound = false, timerSec = nil, timerSrc = nil, src = "Idle" },
		timerState = { phase = "IDLE", maxSec = 0, lastSec = nil, lastSyncAt = 0, collapsed = false },
		session = {
			rounds = 0, expEarned = 0, tokensEarned = 0, ticketsEarned = 0, pointsEarned = 0,
			survivalsEarned = 0, spentTokens = 0, totalDuration = 0, lastDelta = nil,
			lastTier = nil, lastStreakMilestone = 0, bestExp = 0, fastestRound = nil, peakExpHr = 0,
			recentExpDeltas = {}, history = {},
		},
		fps = 60, fpsFrames = 0, fpsLastSample = os.clock(), fpsHist = { 60, 60, 60, 60, 60, 60, 60, 60, 60, 60, 60, 60 },
		toastQueue = {}, toastBusy = false, toastToken = 0,
		hubVisible = false, activeTab = "Home", logFilter = "ALL", rejoinConfirmAt = 0,
		photoModeUntil = 0, lastInteractionAt = os.clock(), lastPixelShift = os.clock(),
		lastPopupStatus = "Hidden", lastClosedBtnName = "-", closedPopupCount = 0,
		rewardsVisibleSince = nil, rewardsCloseAttempts = 0, lastRewardsCloseTry = 0,
		voteWindowId = 0, voteWindowActive = false, voteSeenAt = nil, votedInWindow = false,
		lastVoteResult = "Idle", lastVoteDiff = "-", voteCount = 0,
		bookmarks = {}, threats = {}, roster = { alive = 0, downed = 0, total = 0, downedNames = {} },
		lastToolsTick = 0, webhookQueue = {}, webhookWorkerBusy = false,
		lastWebhookStatus = "Idle", lastWebhookCode = "-", customSlots = {},
	}

	local Util = {}
	function Util.mountGui(gui)
		local mounted = false
		if type(gethui) == "function" then local ok, h = pcall(gethui); if ok and typeof(h) == "Instance" then mounted = pcall(function() gui.Parent = h end) end end
		if not mounted then local okC, cg = pcall(function() return game:GetService("CoreGui") end); if okC and cg then mounted = pcall(function() gui.Parent = cg end) end end
		if not mounted then gui.Parent = PlayerGui end
	end
	function Util.findByPath(root, parts) local cur = root; for i = 1, #parts do if not cur then return nil end; cur = cur:FindFirstChild(parts[i]) end; return cur end
	function Util.getShortPath(obj)
		if not obj then return "nil" end
		local p, cur = {}, obj
		while cur and cur ~= PlayerGui and cur ~= game do table.insert(p, 1, cur.Name); cur = cur.Parent end
		return table.concat(p, ".")
	end
	function Util.stripRichText(raw) return (type(raw) == "string") and (raw:gsub("<[^>]->", "")) or "" end
	function Util.getTextLabel(parts) local i = Util.findByPath(PlayerGui, parts); return (i and (i:IsA("TextLabel") or i:IsA("TextButton"))) and i or nil end
	function Util.getText(parts, fb)
		local l = Util.getTextLabel(parts); if l then local t = Util.stripRichText(l.Text); if t ~= "" then return t end end
		if fb then local f = Util.getTextLabel(fb); if f then local t = Util.stripRichText(f.Text); if t ~= "" then return t end end end
		return nil
	end
	function Util.isVisibleNow(obj)
		if not obj or not obj.Parent then return false end
		local cur = obj
		while cur and cur ~= PlayerGui do
			if cur:IsA("ScreenGui") then return cur.Enabled elseif cur:IsA("GuiObject") and not cur.Visible then return false end
			cur = cur.Parent
		end
		return false
	end
	function Util.parseNumber(raw)
		if type(raw) == "number" then return math.floor(raw + 0.5) end
		if type(raw) ~= "string" then return nil end
		local c = Util.stripRichText(raw):gsub(",", "")
		local nStr, suf = c:match("(%d+%.?%d*)%s*([KkMmBb])%f[^%a]")
		if not nStr then nStr, suf = c:match("(%d+%.?%d*)"), "" end
		local n = tonumber(nStr); if not n then return nil end
		suf = string.lower(suf or "")
		if suf == "k" then n = n * 1000 elseif suf == "m" then n = n * 1e6 elseif suf == "b" then n = n * 1e9 end
		return math.floor(n + 0.5)
	end
	function Util.parseExpPair(raw)
		if type(raw) ~= "string" then return nil, nil end
		local cl = Util.stripRichText(raw); if cl:match("%d+:%d+") then return nil, nil end
		local a, b = cl:match("([%d,%.]+[KkMmBb]?)%s*/%s*([%d,%.]+[KkMmBb]?)")
		local c, m = Util.parseNumber(a), Util.parseNumber(b)
		return (c and m and m > 0 and c >= 0) and c or nil, (c and m and m > 0 and c >= 0) and m or nil
	end
	function Util.parseTimerSeconds(raw, allowBare)
		if type(raw) ~= "string" then return nil end
		local cl = Util.stripRichText(raw); if cl == "" then return nil end
		local h, m, s = cl:match("(%d+):(%d+):(%d+)"); if h then local t = tonumber(h)*3600 + tonumber(m)*60 + tonumber(s); if t <= 3600 then return t end end
		local m2, s2 = cl:match("(%d+):(%d+)"); if m2 and tonumber(s2) < 60 then local t = tonumber(m2)*60 + tonumber(s2); if t <= 3600 then return t end end
		local m3, s3 = cl:match("(%d+)%s*[mM]%s*(%d+)%s*[sS]?"); if m3 then return tonumber(m3)*60 + tonumber(s3) end
		local su = cl:match("^%s*(%d+%.?%d*)%s*[sS]%s*$"); if su then local n = tonumber(su); if n and n <= 3600 then return math.floor(n + 0.5) end end
		if allowBare then local so = cl:match("^%s*(%d+)%s*$"); if so then local n = tonumber(so); if n and n <= 900 then return n end end end
		return nil
	end
	function Util.formatNumber(n) if n == nil then return "N/A" end; local sg = n < 0 and "-" or ""; local s = tostring(math.floor(math.abs(n))):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""); return sg .. s end
	function Util.formatCompact(n) if n == nil then return "0" end; local a = math.abs(n); if a >= 1e6 then return string.format("%.1fM", n/1e6) end; if a >= 1e3 then return string.format("%.1fk", n/1e3) end; return tostring(math.floor(n + 0.5)) end
	function Util.formatDelta(n) if n == nil then return "N/A" end; return n > 0 and ("+" .. Util.formatNumber(n)) or (n < 0 and (Util.formatNumber(n) .. " (pakai)") or "+0") end
	function Util.formatDuration(sec) if not sec or sec < 0 then return "-" end; sec = math.floor(sec + 0.5); local m, s = math.floor(sec/60), sec%60; return m >= 60 and string.format("%dj %02dm %02ds", math.floor(m/60), m%60, s) or string.format("%02dm %02ds", m, s) end
	function Util.formatCountdown(sec) if sec == nil or sec < 0 then return "--:--" end; sec = math.max(0, math.floor(sec + 0.5)); local h = math.floor(sec/3600); local m = math.floor((sec%3600)/60); local s = sec%60; return h > 0 and string.format("%d:%02d:%02d", h, m, s) or string.format("%02d:%02d", m, s) end
	function Util.formatShortRemaining(sec) if not sec or sec < 0 then return "-" end; sec = math.max(0, math.floor(sec + 0.5)); local h, m, s = math.floor(sec/3600), math.floor((sec%3600)/60), sec%60; return h > 0 and string.format("%dj %dm %ds", h, m, s) or (m > 0 and string.format("%dm %ds", m, s) or string.format("%ds", s)) end
	function Util.buildProgressBar(cur, mx, w) w = w or 10; if not cur or not mx or mx <= 0 then return "`" .. string.rep("▱", w) .. "` **N/A**" end; local r = math.clamp(cur/mx, 0, 1); local f = math.floor(r*w + 0.5); return "`" .. string.rep("▰", f) .. string.rep("▱", w - f) .. "` **" .. string.format("%.1f%%", r*100) .. "**" end
	function Util.censorDisplayName(raw)
		if CONFIG.StreamerMode then return "••••••" end
		if type(raw) ~= "string" or raw == "" then return "***" end
		local ok, res = pcall(function()
			if CONFIG.MaskStyle == "full" then return string.rep("*", math.min(utf8.len(raw) or #raw, 6)) end
			if CONFIG.MaskStyle == "half" then local ch = {}; for _, c in utf8.codes(raw) do table.insert(ch, utf8.char(c)) end; local k = math.max(1, math.floor(#ch*0.4)); for i = 1, #ch do if i > k and ch[i] ~= " " then ch[i] = "*" end end; return table.concat(ch) end
			local words = {}; for w in raw:gmatch("%S+") do local wc = {}; for _, c in utf8.codes(w) do table.insert(wc, utf8.char(c)) end; table.insert(words, #wc <= 2 and string.rep("*", #wc) or (wc[1] .. string.rep("*", #wc-2) .. wc[#wc])) end; return table.concat(words, " ")
		end)
		return (ok and res) or "***"
	end
	function Util.copyText(txt)
		if type(setclipboard) == "function" then return pcall(setclipboard, txt) end
		if type(toclipboard) == "function" then return pcall(toclipboard, txt) end
		return false
	end
	function Util.getHttpRequest() return request or http_request or (http and http.request) or (syn and syn.request) or (fluxus and fluxus.request) end
	function Util.fireGuiButton(btn)
		if not btn or not btn.Parent then return false end
		local fired = false
		if type(firesignal) == "function" then fired = pcall(firesignal, btn.Activated) or pcall(firesignal, btn.MouseButton1Click) end
		if not fired and type(getconnections) == "function" then
			for _, sig in ipairs({ btn.Activated, btn.MouseButton1Click }) do
				local okC, conns = pcall(getconnections, sig)
				if okC and type(conns) == "table" then for _, cn in ipairs(conns) do if cn and type(cn.Fire) == "function" then pcall(function() cn:Fire() end); fired = true end end end
			end
		end
		if not fired and okVIM and VirtualInputManager then
			local sg = btn:FindFirstAncestorOfClass("ScreenGui"); local ins = Vector2.zero
			if sg and not sg.IgnoreGuiInset then local okI, v = pcall(function() return GuiService:GetGuiInset() end); if okI and typeof(v) == "Vector2" then ins = v end end
			local x, y = btn.AbsolutePosition.X + btn.AbsoluteSize.X*0.5 + ins.X, btn.AbsolutePosition.Y + btn.AbsoluteSize.Y*0.5 + ins.Y
			pcall(function() VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1); task.wait(0.05); VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1) end); fired = true
		end
		return fired
	end
	function Util.playChime(soundId, vol)
		if not CONFIG.ChimeAlerts or CONFIG.LowPowerAfk then return end
		pcall(function()
			local s = Instance.new("Sound"); s.SoundId = soundId; s.Volume = vol or 0.25; s.Parent = SoundService; s:Play()
			task.delay(2, function() pcall(function() s:Destroy() end) end)
		end)
	end

	-- // Config Persistence (writefile / readfile safe)
	local CFG_FILE = "AkioHub_v57_Config.json"
	local function saveLocalConfig()
		if not CONFIG.AutoSaveConfig or type(writefile) ~= "function" then return false end
		local payload = {
			Theme = CONFIG.Theme, DockAlign = CONFIG.DockAlign, OrbPos = CONFIG.OrbPos,
			EmbedStyle = CONFIG.EmbedStyle, MaskStyle = CONFIG.MaskStyle, EventCurrency = CONFIG.EventCurrency,
			TimerOffsetSeconds = CONFIG.TimerOffsetSeconds, AutoCloseRewards = CONFIG.AutoCloseRewards,
			AutoCloseDelay = CONFIG.AutoCloseDelay, DelayCloseOnLevelUp = CONFIG.DelayCloseOnLevelUp,
			AutoVoteMode = CONFIG.AutoVoteMode, AutoVoteDelay = CONFIG.AutoVoteDelay,
			AntiIdle = CONFIG.AntiIdle, LowPowerAfk = CONFIG.LowPowerAfk, QuietMode = CONFIG.QuietMode,
			MuteWebhook = CONFIG.MuteWebhook, MilestoneAlerts = CONFIG.MilestoneAlerts,
			ShowRadarHud = CONFIG.ShowRadarHud, StreamerMode = CONFIG.StreamerMode,
			ChimeAlerts = CONFIG.ChimeAlerts, GoalType = CONFIG.GoalType, GoalTarget = CONFIG.GoalTarget,
			SessionCutoffRounds = CONFIG.SessionCutoffRounds, Shader = CONFIG.Shader,
		}
		local ok, enc = pcall(function() return HttpService:JSONEncode(payload) end)
		return ok and pcall(writefile, CFG_FILE, enc) or false
	end
	local function loadLocalConfig()
		if type(isfile) ~= "function" or type(readfile) ~= "function" then return end
		local okE, ex = pcall(isfile, CFG_FILE); if not okE or not ex then return end
		local okR, raw = pcall(readfile, CFG_FILE); if not okR or type(raw) ~= "string" then return end
		local okD, dec = pcall(function() return HttpService:JSONDecode(raw) end); if not okD or type(dec) ~= "table" then return end
		for k, v in pairs(dec) do
			if k == "Shader" and type(v) == "table" then for sk, sv in pairs(v) do CONFIG.Shader[sk] = sv end
			elseif CONFIG[k] ~= nil then CONFIG[k] = v end
		end
		applyTheme(CONFIG.Theme)
	end
	loadLocalConfig()

	-- // Dynamic Island FIFO Toast Queue
	local BADGES = { active = "LIVE", reload = "RLD", success = "OK", round = "INFO", levelup = "LVL+", milestone = "GOAL", error = "ERR" }
	local function showToast(kind, title, subtitle, duration)
		if not CONFIG.ShowGameNotif or CONFIG.OledSaver or not isAlive() then return end
		table.insert(RT.toastQueue, { kind = kind or "round", title = tostring(title or "AkioHub"), sub = tostring(subtitle or ""), dur = duration or 3.0 })
		if RT.toastBusy then return end
		RT.toastBusy = true
		task.spawn(function()
			while isAlive() and #RT.toastQueue > 0 do
				local item = table.remove(RT.toastQueue, 1)
				pcall(function()
					local gui = state.guis.toast
					if not gui or not gui.Parent then
						gui = Instance.new("ScreenGui"); gui.Name = "AkioHubToastUI"; gui.ResetOnSpawn = false; gui.IgnoreGuiInset = true; gui.DisplayOrder = 1004; gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
						Util.mountGui(gui); state.guis.toast = gui
					end
					for _, ch in ipairs(gui:GetChildren()) do ch:Destroy() end
					local vpW = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.X) or 800
					local w = math.clamp(vpW - 40, 220, 320)
					local accent = (item.kind == "error") and C.Red or ((item.kind == "levelup") and C.Amber or ((item.kind == "milestone") and C.Blue or C.Green))
					local card = Instance.new("Frame", gui); card.AnchorPoint = Vector2.new(0.5, 0); card.Size = UDim2.new(0, w, 0, 48); card.Position = UDim2.new(0.5, 0, 0, 56)
					card.BackgroundColor3 = C.Bg; card.BackgroundTransparency = 0.08; card.BorderSizePixel = 0
					Instance.new("UICorner", card).CornerRadius = UDim.new(0, 24)
					local st = Instance.new("UIStroke", card); st.Color = C.White; st.Transparency = 0.84; st.Thickness = 1
					local dot = Instance.new("Frame", card); dot.AnchorPoint = Vector2.new(0, 0.5); dot.Size = UDim2.new(0, 8, 0, 8); dot.Position = UDim2.new(0, 14, 0.5, 0); dot.BackgroundColor3 = accent; dot.BorderSizePixel = 0; Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)
					local tLbl = Instance.new("TextLabel", card); tLbl.Size = UDim2.new(1, -92, 0, 16); tLbl.Position = UDim2.new(0, 30, 0, 8); tLbl.BackgroundTransparency = 1; tLbl.Font = Enum.Font.GothamBold; tLbl.Text = item.title; tLbl.TextSize = 11; tLbl.TextColor3 = C.Text; tLbl.TextXAlignment = Enum.TextXAlignment.Left; tLbl.TextTruncate = Enum.TextTruncate.AtEnd
					local sLbl = Instance.new("TextLabel", card); sLbl.Size = UDim2.new(1, -92, 0, 14); sLbl.Position = UDim2.new(0, 30, 0, 24); sLbl.BackgroundTransparency = 1; sLbl.Font = Enum.Font.GothamMedium; sLbl.Text = item.sub; sLbl.TextSize = 9; sLbl.TextColor3 = C.Sub; sLbl.TextXAlignment = Enum.TextXAlignment.Left; sLbl.TextTruncate = Enum.TextTruncate.AtEnd
					local bLbl = Instance.new("TextLabel", card); bLbl.AnchorPoint = Vector2.new(1, 0.5); bLbl.Size = UDim2.new(0, 48, 0, 20); bLbl.Position = UDim2.new(1, -12, 0.5, 0); bLbl.BackgroundColor3 = C.Chip; bLbl.Font = Enum.Font.GothamBold; bLbl.Text = BADGES[item.kind] or "INFO"; bLbl.TextSize = 9; bLbl.TextColor3 = accent; Instance.new("UICorner", bLbl).CornerRadius = UDim.new(1, 0)
					TweenService:Create(card, TweenInfo.new(0.22), { Position = UDim2.new(0.5, 0, 0, 66) }):Play()
					task.wait(item.dur)
					if card.Parent then card:Destroy() end
				end)
			end
			RT.toastBusy = false
		end)
	end
	state.notify = showToast

	-- // Stats Engine
	local Stats = {}
	do
		local function callMod(m, fn, ...) if not m or type(m[fn]) ~= "function" then return false, nil end; local ok, r = pcall(m[fn], ...); return ok, ok and r or nil end
		local function lookupCI(t, keys) if type(t) ~= "table" then return nil end; for _, w in ipairs(keys) do local wl = w:lower(); for k, v in pairs(t) do if type(v) == "number" and tostring(k):lower() == wl then return v end end end; return nil end
		function Stats.read()
			local s = { dataSource = "UI" }
			if MODS.Progression then
				local ok, p = callMod(MODS.Progression, "Get")
				if ok and type(p) == "table" then if type(p.XP) == "number" then s.expCur = math.floor(p.XP+0.5); s.dataSource = "API" end; if type(p.Level) == "number" then s.level = math.floor(p.Level+0.5); s.dataSource = "API" end end
				local oR, req = callMod(MODS.Progression, "RequiredXP"); if oR and type(req) == "number" and req > 0 then s.expMax = math.floor(req+0.5) end
			end
			if MODS.Currency then
				local ok, c = callMod(MODS.Currency, "All")
				if ok and type(c) == "table" then s.tokens = lookupCI(c, { "Tokens", "Cash" }); s.points = lookupCI(c, { "Points" }); s.tickets = lookupCI(c, { "Tickets", "Stars", "EventCurrency" }); s.vouchers = lookupCI(c, { "Vouchers" }) end
			end
			if MODS.Counters then local ok, n = callMod(MODS.Counters, "All"); if ok and type(n) == "table" then s.survivals = lookupCI(n, { "Survivals" }); s.streak = lookupCI(n, { "Streak", "WinStreak" }) end end
			if MODS.Event then local oT, tr = callMod(MODS.Event, "GetProgressTier"); if oT and type(tr) == "number" then s.eventTier = tr end end
			if MODS.Multipliers then local ok, m = callMod(MODS.Multipliers, "GetAll"); if ok and type(m) == "table" then s.expMult = type(m.Experience)=="table" and m.Experience.total or nil; s.tokensMult = type(m.Tokens)=="table" and m.Tokens.total or nil end end
			if s.expCur == nil or s.expMax == nil then local c, m = Util.parseExpPair(Util.getText(PATHS.Experience)); s.expCur = s.expCur or c; s.expMax = s.expMax or m end
			s.level = s.level or Util.parseNumber(Util.getText(PATHS.Level))
			s.tokens = s.tokens or Util.parseNumber(Util.getText(PATHS.Tokens, PATHS.TokensFallback))
			s.points = s.points or Util.parseNumber(Util.getText(PATHS.Points, PATHS.PointsFallback))
			local uiTk = Util.parseNumber(Util.getText(PATHS.Tickets))
			if s.tickets == nil or (s.tickets == 0 and uiTk and uiTk > 0) then s.tickets = uiTk end
			if s.tickets ~= nil then RT.lastKnownTickets = s.tickets elseif RT.lastKnownTickets then s.tickets = RT.lastKnownTickets end
			s.survivals = s.survivals or Util.parseNumber(Util.getText(PATHS.Survivals))
			s.streak = s.streak or Util.parseNumber(Util.getText(PATHS.Streak))
			local vr = Util.getText(PATHS.Version); s.version = vr and (vr:match("([%d%.]+)") or vr) or nil
			return s
		end
		function Stats.delta(b, a)
			local d = { prevLevel = b and b.level, leveledUp = false }; if not b or not a then return d end
			if b.tokens and a.tokens then d.tokens = a.tokens - b.tokens end; if b.points and a.points then d.points = a.points - b.points end
			if b.tickets and a.tickets then d.tickets = a.tickets - b.tickets end; if b.survivals and a.survivals then d.survivals = a.survivals - b.survivals end
			if b.level and a.level and a.level > b.level then d.leveledUp = true; if (a.level - b.level == 1) and b.expCur and b.expMax and a.expCur then d.exp = (b.expMax - b.expCur) + a.expCur end
			elseif b.expCur and a.expCur then d.exp = a.expCur - b.expCur end
			return d
		end
		function Stats.hasChange(b, a) return b and a and ((b.level~=a.level) or (b.expCur~=a.expCur) or (b.tokens~=a.tokens) or (b.tickets~=a.tickets) or (b.points~=a.points) or (b.survivals~=a.survivals)) end
		function Stats.hasPositive(d) return d and (d.leveledUp or (d.exp and d.exp>0) or (d.tokens and d.tokens>0) or (d.tickets and d.tickets>0) or (d.points and d.points>0) or (d.survivals and d.survivals>0)) end
	end

	-- // Timer Engine
	local Timer = {}
	do
		local function extractNode(node)
			if not node or not node.Parent then return nil, nil end
			if node:IsA("TextLabel") or node:IsA("TextButton") then return Util.parseTimerSeconds(node.Text, false), node end
			for _, d in ipairs(node:GetDescendants()) do if d:IsA("TextLabel") or d:IsA("TextButton") then local s = Util.parseTimerSeconds(d.Text, false); if s and s > 0 then return s, d end end end
			return nil, nil
		end
		function Timer.readRoundState()
			local interAbout, interTimer = Util.getTextLabel(PATHS.IntermissionAbout), Util.findByPath(PlayerGui, PATHS.IntermissionTimer)
			local specAbout, specTimer = Util.getTextLabel(PATHS.SpectateAbout), Util.findByPath(PlayerGui, PATHS.SpectateTimer)
			local hudAbout, hudTimer = Util.getTextLabel(PATHS.HudRoundAbout), Util.findByPath(PlayerGui, PATHS.HudRoundTimer)
			local ingameTimer = Util.findByPath(PlayerGui, PATHS.HudIngameTimer)
			local normalTitle, specialTitle = Util.getTextLabel(PATHS.NormalRoundTitle), Util.getTextLabel(PATHS.SpecialRoundTitle)
			local hudUp = hudAbout and Util.stripRichText(hudAbout.Text):upper() or ""
			local specUp = specAbout and Util.stripRichText(specAbout.Text):upper() or ""
			local interUp = interAbout and Util.stripRichText(interAbout.Text):upper() or ""
			local isInter, src = false, nil
			if interAbout and Util.isVisibleNow(interAbout) and interUp:find("INTERMISSION", 1, true) then isInter, src = true, "Menu.Intermission"
			elseif hudAbout and Util.isVisibleNow(hudAbout) and hudUp:find("INTERMISSION", 1, true) then isInter, src = true, "GameHud.Timer"
			elseif specAbout and Util.isVisibleNow(specAbout) and specUp:find("INTERMISSION", 1, true) then isInter, src = true, "Spectate.Timer" end
			local inRound, isSpecial = false, false
			if not isInter then
				if specAbout and Util.isVisibleNow(specAbout) and (specUp:find("ROUND ACTIVE", 1, true) or specUp:find("SPECIAL ROUND", 1, true)) then inRound, isSpecial, src = true, specUp:find("SPECIAL ROUND", 1, true) ~= nil, "Spectate"
				elseif ingameTimer and Util.isVisibleNow(ingameTimer) and (extractNode(ingameTimer) or 0) > 0 then inRound, src = true, "IngameTimer"
				elseif hudTimer and Util.isVisibleNow(hudTimer) and not hudUp:find("INTERMISSION", 1, true) and (extractNode(hudTimer) or 0) > 0 then inRound, src = true, "HudRoundTimer"
				elseif (normalTitle and Util.isVisibleNow(normalTitle)) or (specialTitle and Util.isVisibleNow(specialTitle)) then inRound, isSpecial, src = true, specialTitle and Util.isVisibleNow(specialTitle), "Banner" end
			end
			local phase, sec, tSrc = isInter and "INTERMISSION" or (inRound and (isSpecial and "SPECIAL" or "ROUND") or "IDLE"), nil, nil
			if isInter then sec, _ = extractNode(interTimer); if not sec then sec, _ = extractNode(hudTimer) end; tSrc = "Intermission"
			elseif inRound then sec, _ = extractNode(ingameTimer); if not sec then sec, _ = extractNode(hudTimer) end; if not sec then sec, _ = extractNode(specTimer) end; tSrc = "Round" end
			local raw = sec; if sec ~= nil then sec = math.max(0, sec + (CONFIG.TimerOffsetSeconds or 0)) end
			return { phase = phase, inRound = inRound, isIntermission = isInter, isSpecial = isSpecial, timerSec = sec, rawTimerSec = raw, timerSrc = tSrc, src = src or "Idle" }
		end
		function Timer.forceRescan() RT.cachedRoundTimerLbl, RT.cachedInterTimerLbl, RT.lastTimerScanAt = nil, nil, 0 end
	end

	-- // Shader FX + Post-FX Mixer + Smooth Lerp
	local Shader = {
		enabled = CONFIG.Shader.AutoEnable, backup = nil, fxOwned = {}, origDof = {}, origCc = {}, origBloom = {},
		modifiedFloors = {}, renderConn = nil, mirrorFolder = nil, mirrorModel = nil, mirrorPairs = {}, lastMirrorChar = nil,
		SLOT_NAMES = { "Mirror Day", "Rain Noir", "Winter Fog" },
	}
	do
		local SLOTS = {
			["Mirror Day"] = { FloorGloss = "Cermin", AvatarMirror = true, MirrorOpacity = 0.62, SkyPreset = "Cerah", Weather = "Cerah", BlurLevel = "Halus", FocusDistance = 36, ClockTime = 14.0, Saturation = 0.10, Contrast = 0.08, BloomIntensity = 0.35 },
			["Rain Noir"]  = { FloorGloss = "Kaca", AvatarMirror = true, MirrorOpacity = 0.56, SkyPreset = "Malam", Weather = "Hujan", BlurLevel = "Sedang", FocusDistance = 26, ClockTime = 0.5, Saturation = -0.18, Contrast = 0.14, BloomIntensity = 0.50 },
			["Winter Fog"] = { FloorGloss = "Halus", AvatarMirror = false, MirrorOpacity = 0.45, SkyPreset = "Salju", Weather = "Salju", BlurLevel = "Kuat", FocusDistance = 22, ClockTime = 15.2, Saturation = -0.12, Contrast = 0.05, BloomIntensity = 0.25 },
		}
		local function getFx(cls, name, parent)
			parent = parent or Lighting
			if Shader.fxOwned[name] and Shader.fxOwned[name].Parent then return Shader.fxOwned[name] end
			local i = Instance.new(cls); i.Name = name; i.Parent = parent; Shader.fxOwned[name] = i; return i
		end
		function Shader.applyLighting()
			if not Shader.enabled then return end
			if not Shader.backup then Shader.backup = { ClockTime = Lighting.ClockTime, Brightness = Lighting.Brightness, Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient, ExposureCompensation = Lighting.ExposureCompensation } end
			local s = CONFIG.Shader
			local target = {
				ClockTime = s.ClockTime,
				Brightness = (s.SkyPreset == "Malam") and 1.25 or ((s.SkyPreset == "Senja") and 2.1 or 2.55),
				ExposureCompensation = (s.SkyPreset == "Mendung") and -0.05 or 0.12,
			}
			if s.SmoothLerp then TweenService:Create(Lighting, TweenInfo.new(0.85, Enum.EasingStyle.Quad), target):Play()
			else for k, v in pairs(target) do Lighting[k] = v end end
			local cc = getFx("ColorCorrectionEffect", "AkioShader_CC"); cc.Saturation, cc.Contrast = s.Saturation, s.Contrast
			local bl = getFx("BloomEffect", "AkioShader_Bloom"); bl.Intensity, bl.Size, bl.Threshold = s.BloomIntensity, 24, 1.55
			local dof = getFx("DepthOfFieldEffect", "AkioShader_DOF")
			local far = (s.BlurLevel == "Kuat") and 0.85 or ((s.BlurLevel == "Sedang") and 0.58 or ((s.BlurLevel == "Halus") and 0.28 or 0))
			dof.Enabled, dof.FarIntensity, dof.FocusDistance = far > 0, far, s.FocusDistance
		end
		function Shader.restoreAll()
			if Shader.renderConn then pcall(function() Shader.renderConn:Disconnect() end); Shader.renderConn = nil end
			if Shader.mirrorFolder then pcall(function() Shader.mirrorFolder:Destroy() end); Shader.mirrorFolder = nil end
			for _, i in pairs(Shader.fxOwned) do if i then pcall(function() i:Destroy() end) end end; table.clear(Shader.fxOwned)
			for p, orig in pairs(Shader.modifiedFloors) do if p and p.Parent then pcall(function() p.Reflectance, p.LocalTransparencyModifier = orig.r, orig.l end) end end; table.clear(Shader.modifiedFloors)
			if Shader.backup then pcall(function() for k, v in pairs(Shader.backup) do Lighting[k] = v end end) end
		end
		function Shader.refresh() if not Shader.enabled or CONFIG.LowPowerAfk then Shader.restoreAll(); return end; Shader.applyLighting() end
		function Shader.applySlot(name)
			local sl = SLOTS[name] or RT.customSlots[name]; if not sl then return end
			for k, v in pairs(sl) do CONFIG.Shader[k] = v end
			Shader.enabled = true; Shader.refresh(); saveLocalConfig(); showToast("active", "Preset: " .. name, "Shader diterapkan.", 2.0)
		end
		function Shader.saveCustomSlot(name)
			local cp = {}; for k, v in pairs(CONFIG.Shader) do cp[k] = v end
			RT.customSlots[name] = cp; showToast("success", "Slot Tersimpan", name, 1.8)
		end
		state.restoreShader = Shader.restoreAll
	end

	-- // Multi-Channel Webhook Engine (Batching + Retry 429)
	local Webhook = {}
	do
		local function pickUrl(channel)
			local r = CONFIG.WebhookRoutes
			local u = (channel == "milestone" and r.milestone) or (channel == "alert" and r.alert) or r.round
			return (u and u ~= "") and u or CONFIG.WebhookURL
		end
		local function enqueue(channel, payload, onDone)
			local ok, body = pcall(function() return HttpService:JSONEncode(payload) end); if not ok then return false end
			table.insert(RT.webhookQueue, { url = pickUrl(channel), body = body, onDone = onDone })
			if RT.webhookWorkerBusy then return true end
			RT.webhookWorkerBusy = true
			task.spawn(function()
				while isAlive() and #RT.webhookQueue > 0 do
					local job = table.remove(RT.webhookQueue, 1)
					if CONFIG.MuteWebhook then RT.lastWebhookStatus = "Muted"
					elseif not job.url or not job.url:match("^https?://") then RT.lastWebhookStatus = "No URL"
					else
						local reqFn = Util.getHttpRequest()
						if not reqFn then RT.lastWebhookStatus = "No HTTP"
						else
							local okS = false
							for att = 1, 2 do
								local okR, res = pcall(function() return reqFn({ Url = job.url, Method = "POST", Headers = { ["Content-Type"] = "application/json" }, Body = job.body }) end)
								if not okR then RT.lastWebhookStatus = "ERR"; break end
								local code = res and (res.StatusCode or res.status_code) or 0; RT.lastWebhookCode = tostring(code)
								if code == 200 or code == 204 or (res and res.Success) then RT.lastWebhookStatus = "OK (" .. code .. ")"; okS = true; break
								elseif code == 429 and att == 1 then RT.lastWebhookStatus = "429 Backoff"; task.wait(2.8)
								else RT.lastWebhookStatus = "Fail (" .. code .. ")"; break end
							end
							if job.onDone then pcall(job.onDone, okS) end
						end
					end
					task.wait(0.35)
				end
				RT.webhookWorkerBusy = false
			end)
			return true
		end
		function Webhook.sendRound(stats, delta, isTest, dur, roundNo, inRound, dedupeKey, onDone)
			if not isTest and dedupeKey and RT.lastSentRoundKey == dedupeKey then return false end
			if not isTest and dedupeKey then RT.lastSentRoundKey = dedupeKey end
			local masked = Util.censorDisplayName(LocalPlayer.DisplayName)
			local usePts = CONFIG.EventCurrency:lower() == "points"
			local evTot = usePts and stats.points or stats.tickets
			local evDel = delta and (usePts and delta.points or delta.tickets) or nil
			local lvlUp = (not isTest) and delta and delta.leveledUp
			local okT, iso = pcall(os.date, "!%Y-%m-%dT%H:%M:%SZ")
			local title = isTest and ("〔 🟢 〕 AKIOHUB v" .. state.version .. (isReExecute and " · RELOAD" or " · ONLINE"))
				or (lvlUp and ("〔 🎉 〕 LEVEL UP · ROUND #" .. roundNo) or ("〔 🏁 〕 ROUND #" .. roundNo .. " SELESAI"))
			local col = isTest and CONFIG.Colors.Running or (lvlUp and CONFIG.Colors.LevelUp or CONFIG.Colors.Round)
			local desc = {
				"> **Profil** · `" .. masked .. "`  •  **Source** · `" .. stats.dataSource .. "`  •  **Style** · `" .. CONFIG.EmbedStyle .. "`",
				isTest and ("> **Vote** · `" .. CONFIG.AutoVoteMode .. "`  •  **AFK Close** · `" .. (CONFIG.AutoCloseRewards and (CONFIG.AutoCloseDelay .. "s") or "OFF") .. "`")
					or ("> **Durasi** · `" .. Util.formatDuration(dur) .. "`  •  **Uptime** · `" .. Util.formatDuration(os.clock() - state.startedAt) .. "`"),
			}
			local fields = {
				{ name = "⚡ LEVEL & EXP", value = "▸ **Level**: `" .. (stats.level or "N/A") .. "`  ▸ **EXP**: `" .. Util.formatNumber(stats.expCur) .. "/" .. Util.formatNumber(stats.expMax) .. "`\n▸ **Progress**: " .. Util.buildProgressBar(stats.expCur, stats.expMax, 10), inline = false },
				{ name = "⭐ " .. (usePts and "POINTS" or "TICKETS"), value = "▸ **Total**: `" .. Util.formatNumber(evTot) .. "`" .. (evDel and ("\n▸ **Round**: `" .. Util.formatDelta(evDel) .. "`") or ""), inline = true },
				{ name = "💵 TOKENS", value = "▸ **Total**: `" .. Util.formatNumber(stats.tokens) .. "`" .. (delta and delta.tokens and ("\n▸ **Round**: `" .. Util.formatDelta(delta.tokens) .. "`") or ""), inline = true },
			}
			if CONFIG.EmbedStyle ~= "Compact" and CONFIG.ShowExtraStats then
				local upHr = math.max((os.clock() - state.startedAt)/3600, 1/3600)
				table.insert(fields, { name = "📊 TELEMETRY", value = string.format("▸ **EXP/j**: `%s`  •  **PB Round**: `%s`  •  **Close**: `%dx`  •  **Vote**: `%dx`", Util.formatCompact(RT.session.expEarned/upHr), Util.formatNumber(RT.session.bestExp), RT.closedPopupCount, RT.voteCount), inline = false })
			end
			return enqueue("round", { username = "AkioHub", embeds = {{ author = { name = "AKIOHUB · EVADE COMPANION" }, title = title, description = table.concat(desc, "\n"), color = col, fields = fields, footer = { text = "🔒 Privacy Protected · v" .. state.version }, timestamp = okT and iso or nil }} }, onDone)
		end
		function Webhook.sendAlert(title, detail)
			if CONFIG.MuteWebhook then return end
			local okT, iso = pcall(os.date, "!%Y-%m-%dT%H:%M:%SZ")
			enqueue("alert", { username = "AkioHub Alert", embeds = {{ title = "〔 ⚠️ 〕 " .. title, description = "> " .. detail, color = CONFIG.Colors.Alert, timestamp = okT and iso or nil }} })
		end
		function Webhook.sendMilestone(title, detail)
			if not CONFIG.MilestoneAlerts or CONFIG.MuteWebhook then return end
			local okT, iso = pcall(os.date, "!%Y-%m-%dT%H:%M:%SZ")
			enqueue("milestone", { username = "AkioHub Goal", embeds = {{ title = "〔 🏆 〕 " .. title, description = "> " .. detail, color = CONFIG.Colors.Milestone, timestamp = okT and iso or nil }} })
		end
	end

	-- // AFK Tools: Auto-Close Rewards + Auto-Vote Expert/Hard + Roster/Radar
	local Tools = {}
	do
		function Tools.closeRewardsNow(isAuto, delayClose)
			local root = Util.findByPath(PlayerGui, PATHS.RewardsPopup); if not root or not Util.isVisibleNow(root) then RT.lastPopupStatus = "Hidden"; return false end
			RT.lastPopupStatus = "VISIBLE"
			local target = root:FindFirstChild("Frame") or root
			local btn
			for _, d in ipairs(root:GetDescendants()) do
				if (d:IsA("TextButton") or d:IsA("ImageButton")) and Util.isVisibleNow(d) then
					local n = d.Name:lower(); local t = (d:IsA("TextButton") and Util.stripRichText(d.Text):lower() or "")
					if n:find("close") or n:find("exit") or t == "x" or t == "close" or t == "continue" then btn = d; break end
				end
			end
			if btn then Util.fireGuiButton(btn); RT.lastClosedBtnName = btn.Name end
			task.delay(0.5, function()
				if not isAlive() then return end
				if target:IsA("GuiObject") and Util.isVisibleNow(target) then target.Visible = false; RT.lastClosedBtnName = "HideFrame" end
				RT.closedPopupCount = RT.closedPopupCount + 1; RT.rewardsVisibleSince = nil
				if isAuto then Util.playChime("rbxassetid://9118823101", 0.18); showToast("round", "Rewards Ditutup", "Auto-close aktif.", 1.8) end
			end)
			return true
		end
		function Tools.tickAutoCloseRewards()
			local root = Util.findByPath(PlayerGui, PATHS.RewardsPopup)
			if not root or not Util.isVisibleNow(root) then RT.lastPopupStatus = "Hidden"; RT.rewardsVisibleSince = nil; return end
			RT.lastPopupStatus = "VISIBLE"; if not CONFIG.AutoCloseRewards then return end
			local now = os.clock(); if not RT.rewardsVisibleSince then RT.rewardsVisibleSince = now end
			local effDelay = CONFIG.AutoCloseDelay + ((CONFIG.DelayCloseOnLevelUp and RT.session.lastDelta and RT.session.lastDelta.leveledUp) and 3.0 or 0)
			if (now - RT.rewardsVisibleSince) >= effDelay and (now - RT.lastRewardsCloseTry) >= 1.5 then
				RT.lastRewardsCloseTry = now; Tools.closeRewardsNow(true, effDelay)
			end
		end
		function Tools.tickAutoVote()
			local a, v = Util.findByPath(PlayerGui, PATHS.VoteActivePopup), Util.findByPath(PlayerGui, PATHS.VotePopup)
			local open = (a and Util.isVisibleNow(a)) or (v and Util.isVisibleNow(v))
			if not open then RT.voteWindowActive = false; RT.voteSeenAt = nil; return end
			if not RT.voteWindowActive then RT.voteWindowActive = true; RT.voteWindowId += 1; RT.voteSeenAt = os.clock(); RT.votedInWindow = false end
			if CONFIG.AutoVoteMode == "OFF" or RT.votedInWindow or (os.clock() - RT.voteSeenAt) < CONFIG.AutoVoteDelay then return end
			local best, bestSc = nil, 0
			for _, root in ipairs({ a, v }) do
				if root and Util.isVisibleNow(root) then
					for _, d in ipairs(root:GetDescendants()) do
						if (d:IsA("Frame") or d:IsA("GuiButton")) and Util.isVisibleNow(d) then
							local txt = d.Name:lower()
							for _, tl in ipairs(d:GetDescendants()) do if tl:IsA("TextLabel") or tl:IsA("TextButton") then txt = txt .. " " .. Util.stripRichText(tl.Text):lower() end end
							local isExp, isHard = txt:find("expert", 1, true) ~= nil, txt:find("hard", 1, true) ~= nil
							local okM = (CONFIG.AutoVoteMode == "ExpertOnly" and isExp) or (CONFIG.AutoVoteMode == "HardOnly" and isHard) or (CONFIG.AutoVoteMode == "ExpertOrHard" and (isExp or isHard))
							if okM then
								local sc = isExp and 2 or 1
								local btn = d:IsA("GuiButton") and d or d:FindFirstChildWhichIsA("GuiButton", true)
								if btn and sc > bestSc then bestSc, best = sc, { btn = btn, diff = isExp and "EXPERT" or "HARD" } end
							end
						end
					end
				end
			end
			if best then Util.fireGuiButton(best.btn); RT.votedInWindow = true; RT.voteCount += 1; RT.lastVoteResult = "Voted " .. best.diff; RT.lastVoteDiff = best.diff; showToast("active", "Auto Vote: " .. best.diff, "Map dipilih.", 2.0) end
		end
		addConn(LocalPlayer.Idled:Connect(function() if isAlive() and CONFIG.AntiIdle and okVU and VirtualUser then pcall(function() VirtualUser:CaptureController(); VirtualUser:ClickButton2(Vector2.new()) end) end end))
		function Tools.scanRoster()
			local alive, downed, names = 0, 0, {}
			for _, p in ipairs(Players:GetPlayers()) do
				if p.Character then
					local h = p.Character:FindFirstChildOfClass("Humanoid")
					if (p.Character:GetAttribute("Downed") == true) or (h and h.Health <= 0) then downed += 1; table.insert(names, CONFIG.StreamerMode and "•••" or p.DisplayName) else alive += 1 end
				end
			end
			RT.roster = { alive = alive, downed = downed, total = #Players:GetPlayers(), downedNames = names }
		end
		function Tools.rejoinServer()
			local now = os.clock()
			if (now - RT.rejoinConfirmAt) > 4 then RT.rejoinConfirmAt = now; showToast("round", "Konfirmasi Rejoin", "Tap lagi dalam 4 detik.", 2.5); return end
			pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer) end)
		end
	end

	-- // iOS UI: Dock (NO FX), Separated Floating HUB Orb, Safe-Area Panel
	local UI = { dock = nil, orb = nil, hub = nil, oled = nil, refreshers = {} }
	do
		local function mkBtn(parent, txt, sz, pos, bg, tc, fnt, tSz, rad)
			local b = Instance.new("TextButton", parent); b.Size = sz; if pos then b.Position = pos end
			b.BackgroundColor3 = bg or C.Chip; b.BorderSizePixel = 0; b.Font = fnt or Enum.Font.GothamMedium; b.Text = txt; b.TextSize = tSz or 10; b.TextColor3 = tc or C.Text
			Instance.new("UICorner", b).CornerRadius = UDim.new(0, rad or 10); return b
		end
		local function mkLbl(parent, txt, sz, pos, tc, fnt, tSz, align)
			local l = Instance.new("TextLabel", parent); l.Size = sz; if pos then l.Position = pos end
			l.BackgroundTransparency = 1; l.Font = fnt or Enum.Font.GothamMedium; l.Text = txt; l.TextSize = tSz or 10; l.TextColor3 = tc or C.Text
			l.TextXAlignment = align or Enum.TextXAlignment.Left; l.TextTruncate = Enum.TextTruncate.AtEnd; return l
		end
		local function mkCard(parent, h, ord)
			local f = Instance.new("Frame", parent); f.Size = UDim2.new(1, 0, 0, h); f.BackgroundColor3 = C.Surface; f.BorderSizePixel = 0; f.LayoutOrder = ord
			Instance.new("UICorner", f).CornerRadius = UDim.new(0, 14); local s = Instance.new("UIStroke", f); s.Color = C.White; s.Transparency = C.StrokeAlpha; s.Thickness = 1
			local pad = Instance.new("UIPadding", f); pad.PaddingLeft = UDim.new(0, 12); pad.PaddingRight = UDim.new(0, 12); pad.PaddingTop = UDim.new(0, 8); pad.PaddingBottom = UDim.new(0, 8)
			return f
		end
		local function styleChip(btn, active) btn.BackgroundColor3 = active and C.ChipActive or C.Chip; btn.TextColor3 = active and C.Dark or C.Text; btn.Font = active and Enum.Font.GothamBold or Enum.Font.GothamMedium end

		function UI.toggleHub(force)
			if not UI.hub then UI.buildHub() end
			RT.hubVisible = (force ~= nil) and force or (not RT.hubVisible)
			UI.hub.gui.Enabled = RT.hubVisible; RT.lastInteractionAt = os.clock()
			if RT.hubVisible then UI.refreshHub() end
		end

		function UI.buildDock()
			if not CONFIG.ShowTimerGui then return end
			local gui = Instance.new("ScreenGui"); gui.Name = "AkioHubDockUI"; gui.ResetOnSpawn = false; gui.IgnoreGuiInset = true; gui.DisplayOrder = 998; gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
			Util.mountGui(gui); state.guis.dock = gui
			local vpW = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.X) or 800
			local w = math.clamp(vpW - 120, 190, 250)
			local card = Instance.new("Frame", gui); card.AnchorPoint = Vector2.new(0.5, 0); card.Size = UDim2.new(0, w, 0, 42); card.Position = UDim2.new(0.5, 0, 0, 10)
			card.BackgroundColor3 = C.Bg; card.BackgroundTransparency = C.BgAlpha; card.BorderSizePixel = 0; card.Active = true
			Instance.new("UICorner", card).CornerRadius = UDim.new(0, 21); local st = Instance.new("UIStroke", card); st.Color = C.White; st.Transparency = C.StrokeAlpha; st.Thickness = 1
			local dot = Instance.new("Frame", card); dot.AnchorPoint = Vector2.new(0, 0.5); dot.Size = UDim2.new(0, 7, 0, 7); dot.Position = UDim2.new(0, 12, 0.5, -1); dot.BackgroundColor3 = C.Sub; dot.BorderSizePixel = 0; Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)
			local phase = mkLbl(card, "LOBBY", UDim2.new(1, -110, 0, 14), UDim2.new(0, 25, 0, 6), C.Text, Enum.Font.GothamBold, 10)
			local sub = mkLbl(card, "AkioHub v5.7", UDim2.new(1, -110, 0, 12), UDim2.new(0, 25, 0, 21), C.Sub, Enum.Font.GothamMedium, 8)
			local timer = mkLbl(card, "--:--", UDim2.new(0, 52, 0, 20), nil, C.Text, Enum.Font.Code, 13, Enum.TextXAlignment.Right); timer.AnchorPoint = Vector2.new(1, 0.5); timer.Position = UDim2.new(1, -38, 0.5, -1)
			local minB = mkBtn(card, "–", UDim2.new(0, 22, 0, 22), nil, C.Chip, C.Text, Enum.Font.GothamBold, 12, 11); minB.AnchorPoint = Vector2.new(1, 0.5); minB.Position = UDim2.new(1, -10, 0.5, 0)
			local bar = Instance.new("Frame", card); bar.AnchorPoint = Vector2.new(0.5, 1); bar.Size = UDim2.new(1, -26, 0, 2); bar.Position = UDim2.new(0.5, 0, 1, -4); bar.BackgroundColor3 = C.Chip; bar.BorderSizePixel = 0
			local fill = Instance.new("Frame", bar); fill.Size = UDim2.new(0, 0, 1, 0); fill.BackgroundColor3 = C.Green; fill.BorderSizePixel = 0
			addConn(minB.MouseButton1Click:Connect(function()
				RT.timerState.collapsed = not RT.timerState.collapsed
				phase.Visible, sub.Visible, bar.Visible = not RT.timerState.collapsed, not RT.timerState.collapsed, not RT.timerState.collapsed
				minB.Text = RT.timerState.collapsed and "+" or "–"
				TweenService:Create(card, TweenInfo.new(0.16), { Size = RT.timerState.collapsed and UDim2.new(0, 134, 0, 30) or UDim2.new(0, w, 0, 42) }):Play()
			end))
			UI.dock = { card = card, dot = dot, phase = phase, sub = sub, timer = timer, fill = fill }
		end

		function UI.buildSeparatedOrb()
			local gui = Instance.new("ScreenGui"); gui.Name = "AkioHubOrbUI"; gui.ResetOnSpawn = false; gui.IgnoreGuiInset = true; gui.DisplayOrder = 1002; gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
			Util.mountGui(gui); state.guis.orb = gui
			local orb = mkBtn(gui, "HUB", UDim2.new(0, 56, 0, 34), UDim2.new(CONFIG.OrbPos.x, 0, CONFIG.OrbPos.y, 0), C.Bg, C.Text, Enum.Font.GothamBold, 11, 17)
			orb.BackgroundTransparency = 0.08; orb.Active = true
			local st = Instance.new("UIStroke", orb); st.Color = C.White; st.Transparency = 0.78; st.Thickness = 1.2
			local dragIn, dStart, sPos, moved = nil, nil, nil, false
			addConn(orb.InputBegan:Connect(function(inp)
				if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
					dragIn, dStart, sPos, moved = inp, inp.Position, orb.Position, false; RT.lastInteractionAt = os.clock()
				end
			end))
			addConn(UserInputService.InputChanged:Connect(function(inp)
				if not dragIn then return end
				if (dragIn.UserInputType == Enum.UserInputType.Touch and inp == dragIn) or (dragIn.UserInputType == Enum.UserInputType.MouseButton1 and inp.UserInputType == Enum.UserInputType.MouseMovement) then
					local d = inp.Position - dStart; if d.Magnitude > 8 then moved = true end
					local vp = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or Vector2.new(800, 440)
					local nx = math.clamp((sPos.X.Scale * vp.X + sPos.X.Offset + d.X) / math.max(vp.X, 1), 0.06, 0.94)
					local ny = math.clamp((sPos.Y.Scale * vp.Y + sPos.Y.Offset + d.Y) / math.max(vp.Y, 1), 0.12, 0.90)
					orb.Position = UDim2.new(nx, 0, ny, 0); CONFIG.OrbPos = { x = nx, y = ny }
				end
			end))
			addConn(UserInputService.InputEnded:Connect(function(inp)
				if inp == dragIn then
					local wasMoved = moved; dragIn = nil
					if not wasMoved then UI.toggleHub() else saveLocalConfig() end
				end
			end))
			UI.orb = { btn = orb, stroke = st }
		end

		function UI.toggleOledSaver(force)
			CONFIG.OledSaver = (force ~= nil) and force or (not CONFIG.OledSaver)
			if not CONFIG.OledSaver then if state.guis.oled then state.guis.oled.Enabled = false end; return end
			local gui = state.guis.oled
			if not gui then
				gui = Instance.new("ScreenGui"); gui.Name = "AkioHubOledUI"; gui.ResetOnSpawn = false; gui.IgnoreGuiInset = true; gui.DisplayOrder = 1005; gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
				Util.mountGui(gui); state.guis.oled = gui
				local bg = Instance.new("Frame", gui); bg.Size = UDim2.new(1, 0, 1, 0); bg.BackgroundColor3 = Color3.fromRGB(0, 0, 0); bg.BorderSizePixel = 0
				local box = Instance.new("Frame", bg); box.AnchorPoint = Vector2.new(0.5, 0.5); box.Size = UDim2.new(0, 260, 0, 96); box.Position = UDim2.new(0.5, 0, 0.5, 0); box.BackgroundTransparency = 1
				local clockLbl = mkLbl(box, "00:00", UDim2.new(1, 0, 0, 34), UDim2.new(0, 0, 0, 4), C.Text, Enum.Font.Code, 28, Enum.TextXAlignment.Center)
				local infoLbl = mkLbl(box, "AFK Saver", UDim2.new(1, 0, 0, 20), UDim2.new(0, 0, 0, 40), C.Sub, Enum.Font.GothamMedium, 11, Enum.TextXAlignment.Center)
				local exitB = mkBtn(box, "Tap to Wake", UDim2.new(0, 120, 0, 26), UDim2.new(0.5, -60, 0, 66), C.Chip, C.Text, Enum.Font.GothamBold, 10, 13)
				addConn(exitB.MouseButton1Click:Connect(function() UI.toggleOledSaver(false) end))
				UI.oled = { box = box, clock = clockLbl, info = infoLbl }
			end
			gui.Enabled = true
		end

		function UI.buildHub()
			local gui = Instance.new("ScreenGui"); gui.Name = "AkioHubPanelUI"; gui.ResetOnSpawn = false; gui.IgnoreGuiInset = true; gui.DisplayOrder = 1003; gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling; gui.Enabled = false
			Util.mountGui(gui); state.guis.hub = gui
			local vp = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or Vector2.new(800, 440)
			local pW = math.clamp(vp.X - 36, 300, 430)
			local pH = math.clamp(vp.Y - 96, 220, 360)
			local panel = Instance.new("Frame", gui); panel.AnchorPoint = Vector2.new(0.5, 0.5); panel.Size = UDim2.new(0, pW, 0, pH); panel.Position = UDim2.new(0.5, 0, 0.52, 0)
			panel.BackgroundColor3 = C.Bg; panel.BackgroundTransparency = C.BgAlpha; panel.BorderSizePixel = 0; panel.Active = true
			Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 22); local pst = Instance.new("UIStroke", panel); pst.Color = C.White; pst.Transparency = 0.78; pst.Thickness = 1.2

			local head = Instance.new("Frame", panel); head.Size = UDim2.new(1, 0, 0, 44); head.BackgroundTransparency = 1; head.Active = true
			mkLbl(head, "AKIOHUB  ·  iOS v" .. state.version, UDim2.new(1, -90, 1, 0), UDim2.new(0, 16, 0, 0), C.Text, Enum.Font.GothamBold, 12)
			local photoB = mkBtn(head, "Photo", UDim2.new(0, 46, 0, 24), nil, C.Chip, C.Text, Enum.Font.GothamBold, 9, 12); photoB.AnchorPoint = Vector2.new(1, 0.5); photoB.Position = UDim2.new(1, -48, 0.5, 0)
			local closeB = mkBtn(head, "×", UDim2.new(0, 28, 0, 28), nil, C.Chip, C.Text, Enum.Font.GothamBold, 15, 14); closeB.AnchorPoint = Vector2.new(1, 0.5); closeB.Position = UDim2.new(1, -12, 0.5, 0)
			addConn(closeB.MouseButton1Click:Connect(function() UI.toggleHub(false) end))
			addConn(photoB.MouseButton1Click:Connect(function()
				RT.photoModeUntil = os.clock() + 12; UI.toggleHub(false); showToast("active", "Photo Mode", "HUD disembunyikan 12 detik.", 2.0)
			end))

			local seg = Instance.new("Frame", panel); seg.Size = UDim2.new(1, -24, 0, 30); seg.Position = UDim2.new(0, 12, 0, 46); seg.BackgroundColor3 = C.Surface; seg.BorderSizePixel = 0
			Instance.new("UICorner", seg).CornerRadius = UDim.new(0, 15)
			local segGrid = Instance.new("UIGridLayout", seg); segGrid.CellPadding = UDim2.new(0, 3, 0, 3); segGrid.CellSize = UDim2.new(0.2, -3, 1, -6)
			local TABS = { "Home", "Shader", "Hook", "AFK", "Diag" }
			local tabBtns, tabPages = {}, {}
			for i, t in ipairs(TABS) do
				local b = mkBtn(seg, t, UDim2.new(0, 50, 1, 0), nil, C.Chip, C.Sub, Enum.Font.GothamBold, 10, 12); b.LayoutOrder = i; tabBtns[t] = b
				local sc = Instance.new("ScrollingFrame", panel); sc.Size = UDim2.new(1, -16, 1, -86); sc.Position = UDim2.new(0, 8, 0, 82); sc.BackgroundTransparency = 1; sc.BorderSizePixel = 0; sc.CanvasSize = UDim2.new(0, 0, 0, 0); sc.AutomaticCanvasSize = Enum.AutomaticSize.Y; sc.ScrollBarThickness = 2; sc.Visible = false
				local pd = Instance.new("UIPadding", sc); pd.PaddingLeft = UDim.new(0, 6); pd.PaddingRight = UDim.new(0, 6); pd.PaddingBottom = UDim.new(0, 10)
				local ll = Instance.new("UIListLayout", sc); ll.SortOrder = Enum.SortOrder.LayoutOrder; ll.Padding = UDim.new(0, 7)
				tabPages[t] = sc
				addConn(b.MouseButton1Click:Connect(function() RT.activeTab = t; UI.refreshHub() end))
			end

			-- HOME
			do
				local p = tabPages.Home
				local c1 = mkCard(p, 64, 1)
				local hPhase = mkLbl(c1, "LOBBY", UDim2.new(0.65, 0, 0, 18), UDim2.new(0, 0, 0, 0), C.Text, Enum.Font.GothamBold, 12)
				local hTime = mkLbl(c1, "--:--", UDim2.new(0.35, 0, 0, 20), UDim2.new(0.65, 0, 0, 0), C.Green, Enum.Font.Code, 15, Enum.TextXAlignment.Right)
				local hRate = mkLbl(c1, "EXP/j: 0 · Tok/j: 0 · PB: 0", UDim2.new(1, 0, 0, 15), UDim2.new(0, 0, 0, 22), C.Sub, Enum.Font.Code, 9)
				local hEta = mkLbl(c1, "Goal ETA: -", UDim2.new(1, 0, 0, 14), UDim2.new(0, 0, 0, 38), C.Dim, Enum.Font.GothamMedium, 9)

				local cSpark = mkCard(p, 56, 2)
				mkLbl(cSpark, "FPS SPARKLINE", UDim2.new(1, 0, 0, 14), UDim2.new(0, 0, 0, 0), C.Sub, Enum.Font.GothamBold, 9)
				local bars = {}
				for i = 1, 12 do local br = Instance.new("Frame", cSpark); br.Size = UDim2.new(0.072, 0, 0.5, 0); br.Position = UDim2.new((i-1)*0.083, 0, 1, 0); br.AnchorPoint = Vector2.new(0, 1); br.BackgroundColor3 = C.Green; br.BorderSizePixel = 0; bars[i] = br end

				local row = Instance.new("Frame", p); row.Size = UDim2.new(1, 0, 0, 30); row.BackgroundTransparency = 1; row.LayoutOrder = 3
				local rg = Instance.new("UIGridLayout", row); rg.CellPadding = UDim2.new(0, 6, 0, 0); rg.CellSize = UDim2.new(0.333, -4, 1, 0)
				local bTest = mkBtn(row, "Test Hook", UDim2.new(0, 80, 1, 0)); local bSync = mkBtn(row, "Sync", UDim2.new(0, 80, 1, 0)); local bClose = mkBtn(row, "Close Rwd", UDim2.new(0, 80, 1, 0))
				addConn(bTest.MouseButton1Click:Connect(function() Webhook.sendRound(Stats.read(), nil, true, nil, 0, RT.lastRoundState.inRound, nil, function(ok) showToast(ok and "success" or "error", ok and "Hook OK" or "Hook Fail", RT.lastWebhookStatus, 2.2) end) end))
				addConn(bSync.MouseButton1Click:Connect(function() RT.lastReportedStats = Stats.read(); Timer.forceRescan(); showToast("active", "Synced", "Stats diperbarui.", 1.8) end))
				addConn(bClose.MouseButton1Click:Connect(function() Tools.closeRewardsNow(false) end))

				local cHist = mkCard(p, 84, 4)
				mkLbl(cHist, "ROUND HISTORY (TERBARU)", UDim2.new(1, 0, 0, 14), UDim2.new(0, 0, 0, 0), C.Sub, Enum.Font.GothamBold, 9)
				local hList = mkLbl(cHist, "Belum ada ronde tercatat.", UDim2.new(1, 0, 0, 56), UDim2.new(0, 0, 0, 16), C.Text, Enum.Font.Code, 9); hList.TextWrapped = true; hList.TextYAlignment = Enum.TextYAlignment.Top; hList.TextTruncate = Enum.TextTruncate.None

				UI.refreshers.Home = function()
					local st = RT.lastRoundState; hPhase.Text = st.phase; hTime.Text = Util.formatCountdown(st.timerSec)
					local upHr = math.max((os.clock() - state.startedAt)/3600, 1/3600)
					local eHr = RT.session.expEarned / upHr; if eHr > RT.session.peakExpHr then RT.session.peakExpHr = eHr end
					hRate.Text = string.format("EXP/j: %s · Tok/j: %s · PB: %s", Util.formatCompact(eHr), Util.formatCompact(RT.session.tokensEarned/upHr), Util.formatCompact(RT.session.bestExp))
					local rem = math.max(0, CONFIG.GoalTarget - RT.session.expEarned)
					hEta.Text = (rem == 0) and "Goal tercapai!" or ((eHr > 0) and ("Goal ETA: " .. Util.formatDuration((rem/eHr)*3600)) or "Goal ETA: -")
					for i, v in ipairs(RT.fpsHist) do bars[i].Size = UDim2.new(0.072, 0, math.clamp(v/60, 0.12, 1), 0) end
					if #RT.session.history > 0 then
						local lines = {}; for i = 1, math.min(4, #RT.session.history) do local r = RT.session.history[i]; table.insert(lines, string.format("#%d %s EXP:%s Tok:%s", r.no, r.dur, r.exp, r.tok)) end
						hList.Text = table.concat(lines, "\n")
					end
				end
			end

			-- SHADER (Only in Panel)
			do
				local p = tabPages.Shader
				local bEn = mkBtn(p, "Shader FX: OFF", UDim2.new(1, 0, 0, 30)); bEn.LayoutOrder = 1
				addConn(bEn.MouseButton1Click:Connect(function() Shader.enabled = not Shader.enabled; Shader.refresh(); saveLocalConfig(); UI.refreshHub() end))
				local slRow = Instance.new("Frame", p); slRow.Size = UDim2.new(1, 0, 0, 28); slRow.BackgroundTransparency = 1; slRow.LayoutOrder = 2
				local slG = Instance.new("UIGridLayout", slRow); slG.CellPadding = UDim2.new(0, 5, 0, 0); slG.CellSize = UDim2.new(0.333, -4, 1, 0)
				for _, sn in ipairs(Shader.SLOT_NAMES) do local b = mkBtn(slRow, sn, UDim2.new(0, 80, 1, 0)); addConn(b.MouseButton1Click:Connect(function() Shader.applySlot(sn); UI.refreshHub() end)) end
				local bSave = mkBtn(p, "Save Custom Slot #1", UDim2.new(1, 0, 0, 28)); bSave.LayoutOrder = 3
				addConn(bSave.MouseButton1Click:Connect(function() Shader.saveCustomSlot("Custom 1") end))
				local mRow = Instance.new("Frame", p); mRow.Size = UDim2.new(1, 0, 0, 28); mRow.BackgroundTransparency = 1; mRow.LayoutOrder = 4
				local mg = Instance.new("UIGridLayout", mRow); mg.CellPadding = UDim2.new(0, 5, 0, 0); mg.CellSize = UDim2.new(0.5, -3, 1, 0)
				local bSat = mkBtn(mRow, "Sat +", UDim2.new(0, 80, 1, 0)); local bBlm = mkBtn(mRow, "Bloom +", UDim2.new(0, 80, 1, 0))
				addConn(bSat.MouseButton1Click:Connect(function() CONFIG.Shader.Saturation = (CONFIG.Shader.Saturation >= 0.3) and -0.15 or (CONFIG.Shader.Saturation + 0.15); Shader.enabled = true; Shader.refresh(); UI.refreshHub() end))
				addConn(bBlm.MouseButton1Click:Connect(function() CONFIG.Shader.BloomIntensity = (CONFIG.Shader.BloomIntensity >= 0.8) and 0.2 or (CONFIG.Shader.BloomIntensity + 0.2); Shader.enabled = true; Shader.refresh(); UI.refreshHub() end))
				local bRst = mkBtn(p, "Reset Grafik Asli", UDim2.new(1, 0, 0, 30), nil, C.DangerBg, C.Text, Enum.Font.GothamBold, 10); bRst.LayoutOrder = 5
				addConn(bRst.MouseButton1Click:Connect(function() Shader.enabled = false; Shader.restoreAll(); UI.refreshHub() end))
				UI.refreshers.Shader = function() bEn.Text = "Shader FX: " .. (Shader.enabled and "ON" or "OFF"); styleChip(bEn, Shader.enabled) end
			end

			-- HOOK
			do
				local p = tabPages.Hook
				local cH = mkCard(p, 52, 1)
				local hSt = mkLbl(cH, "Webhook: Idle", UDim2.new(1, 0, 0, 16), UDim2.new(0, 0, 0, 0), C.Text, Enum.Font.GothamBold, 10)
				local hMeta = mkLbl(cH, "Style: Detailed · Mask: edge", UDim2.new(1, 0, 0, 14), UDim2.new(0, 0, 0, 20), C.Sub, Enum.Font.Code, 9)
				local bStyle = mkBtn(p, "Style: Detailed", UDim2.new(1, 0, 0, 28)); bStyle.LayoutOrder = 2
				local bMute = mkBtn(p, "Mute Webhook: OFF", UDim2.new(1, 0, 0, 28)); bMute.LayoutOrder = 3
				local bCsv = mkBtn(p, "Copy History (CSV)", UDim2.new(1, 0, 0, 28)); bCsv.LayoutOrder = 4
				local bStop = mkBtn(p, "Stop & Cleanup AkioHub", UDim2.new(1, 0, 0, 30), nil, C.DangerBg, C.Text, Enum.Font.GothamBold, 10); bStop.LayoutOrder = 5
				addConn(bStyle.MouseButton1Click:Connect(function() CONFIG.EmbedStyle = (CONFIG.EmbedStyle == "Detailed") and "Minimal" or ((CONFIG.EmbedStyle == "Minimal") and "Compact" or "Detailed"); saveLocalConfig(); UI.refreshHub() end))
				addConn(bMute.MouseButton1Click:Connect(function() CONFIG.MuteWebhook = not CONFIG.MuteWebhook; saveLocalConfig(); UI.refreshHub() end))
				addConn(bCsv.MouseButton1Click:Connect(function()
					local rows = { "Round,Duration,EXP,Tokens" }; for _, r in ipairs(RT.session.history) do table.insert(rows, r.no .. "," .. r.dur .. "," .. r.exp .. "," .. r.tok) end
					Util.copyText(table.concat(rows, "\n")); showToast("success", "CSV Copied", #RT.session.history .. " ronde disalin.", 2.0)
				end))
				addConn(bStop.MouseButton1Click:Connect(state.cleanup))
				UI.refreshers.Hook = function() hSt.Text = "Status: " .. RT.lastWebhookStatus .. " (" .. RT.lastWebhookCode .. ")"; hMeta.Text = "Style: " .. CONFIG.EmbedStyle .. " · Mask: " .. CONFIG.MaskStyle; bStyle.Text = "Style: " .. CONFIG.EmbedStyle; bMute.Text = "Mute Webhook: " .. (CONFIG.MuteWebhook and "ON" or "OFF"); styleChip(bMute, CONFIG.MuteWebhook) end
			end

			-- AFK
			do
				local p = tabPages.AFK
				local bAc = mkBtn(p, "Auto Close Rewards: ON", UDim2.new(1, 0, 0, 28)); bAc.LayoutOrder = 1
				local bVote = mkBtn(p, "Auto Vote: ExpertOrHard", UDim2.new(1, 0, 0, 28)); bVote.LayoutOrder = 2
				local bLow = mkBtn(p, "Low-Power AFK: OFF", UDim2.new(1, 0, 0, 28)); bLow.LayoutOrder = 3
				local bOled = mkBtn(p, "OLED Blackout Saver", UDim2.new(1, 0, 0, 28)); bOled.LayoutOrder = 4
				local bRj = mkBtn(p, "Rejoin Server (Double-Tap)", UDim2.new(1, 0, 0, 28)); bRj.LayoutOrder = 5
				addConn(bAc.MouseButton1Click:Connect(function() CONFIG.AutoCloseRewards = not CONFIG.AutoCloseRewards; saveLocalConfig(); UI.refreshHub() end))
				addConn(bVote.MouseButton1Click:Connect(function() CONFIG.AutoVoteMode = (CONFIG.AutoVoteMode == "ExpertOrHard") and "ExpertOnly" or ((CONFIG.AutoVoteMode == "ExpertOnly") and "HardOnly" or ((CONFIG.AutoVoteMode == "HardOnly") and "OFF" or "ExpertOrHard")); saveLocalConfig(); UI.refreshHub() end))
				addConn(bLow.MouseButton1Click:Connect(function() CONFIG.LowPowerAfk = not CONFIG.LowPowerAfk; if CONFIG.LowPowerAfk then Shader.restoreAll() end; saveLocalConfig(); UI.refreshHub() end))
				addConn(bOled.MouseButton1Click:Connect(function() UI.toggleOledSaver(true) end))
				addConn(bRj.MouseButton1Click:Connect(Tools.rejoinServer))
				UI.refreshers.AFK = function() bAc.Text = "Auto Close Rewards: " .. (CONFIG.AutoCloseRewards and "ON" or "OFF"); styleChip(bAc, CONFIG.AutoCloseRewards); bVote.Text = "Auto Vote: " .. CONFIG.AutoVoteMode; bLow.Text = "Low-Power AFK: " .. (CONFIG.LowPowerAfk and "ON" or "OFF"); styleChip(bLow, CONFIG.LowPowerAfk) end
			end

			-- DIAG
			do
				local p = tabPages.Diag
				local tRow = Instance.new("Frame", p); tRow.Size = UDim2.new(1, 0, 0, 26); tRow.BackgroundTransparency = 1; tRow.LayoutOrder = 1
				local tg = Instance.new("UIGridLayout", tRow); tg.CellPadding = UDim2.new(0, 4, 0, 0); tg.CellSize = UDim2.new(0.25, -3, 1, 0)
				for _, th in ipairs({ "GlassDark", "OLED", "SpaceGray", "Carbon" }) do
					local b = mkBtn(tRow, th, UDim2.new(0, 60, 1, 0))
					addConn(b.MouseButton1Click:Connect(function() applyTheme(th); saveLocalConfig(); UI.toggleHub(false); UI.hub = nil; UI.buildHub(); UI.toggleHub(true) end))
				end
				local bStr = mkBtn(p, "Streamer Mode: OFF", UDim2.new(1, 0, 0, 28)); bStr.LayoutOrder = 2
				local cLog = mkCard(p, 112, 3)
				local lTxt = mkLbl(cLog, "Logs...", UDim2.new(1, 0, 1, 0), UDim2.new(0, 0, 0, 0), C.Text, Enum.Font.Code, 8); lTxt.TextWrapped = true; lTxt.TextYAlignment = Enum.TextYAlignment.Top; lTxt.TextTruncate = Enum.TextTruncate.None
				addConn(bStr.MouseButton1Click:Connect(function() CONFIG.StreamerMode = not CONFIG.StreamerMode; saveLocalConfig(); UI.refreshHub() end))
				UI.refreshers.Diag = function()
					bStr.Text = "Streamer Mode: " .. (CONFIG.StreamerMode and "ON" or "OFF"); styleChip(bStr, CONFIG.StreamerMode)
					local lines = {}; for i = 1, math.min(7, #state.logs) do local e = state.logs[i]; table.insert(lines, e.t .. " [" .. e.tag .. "] " .. e.msg) end
					lTxt.Text = table.concat(lines, "\n")
				end
			end

			local dragIn, dStart, sPos
			addConn(head.InputBegan:Connect(function(inp) if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then dragIn, dStart, sPos = inp, inp.Position, panel.Position end end))
			addConn(UserInputService.InputChanged:Connect(function(inp)
				if not dragIn then return end
				if (dragIn.UserInputType == Enum.UserInputType.Touch and inp == dragIn) or (dragIn.UserInputType == Enum.UserInputType.MouseButton1 and inp.UserInputType == Enum.UserInputType.MouseMovement) then
					local d = inp.Position - dStart; panel.Position = UDim2.new(sPos.X.Scale, sPos.X.Offset + d.X, sPos.Y.Scale, sPos.Y.Offset + d.Y)
				end
			end))
			addConn(UserInputService.InputEnded:Connect(function(inp) if inp == dragIn then dragIn = nil end end))
			UI.hub = { gui = gui, tabBtns = tabBtns, tabPages = tabPages }
		end

		function UI.refreshHub()
			if not UI.hub then return end
			for t, pg in pairs(UI.hub.tabPages) do local act = (t == RT.activeTab); pg.Visible = act; styleChip(UI.hub.tabBtns[t], act) end
			local fn = UI.refreshers[RT.activeTab]; if fn then pcall(fn) end
		end
	end

	-- // Disconnect Alert
	addConn(GuiService.ErrorMessageChanged:Connect(function(msg)
		if isAlive() and msg and msg ~= "" then Webhook.sendAlert("Disconnect / Error", msg) end
	end))
	addConn(UserInputService.InputBegan:Connect(function(inp, gpe)
		if gpe or not isAlive() then return end
		local kc = Enum.KeyCode[CONFIG.HubKeybind]; if kc and inp.KeyCode == kc then UI.toggleHub() end
	end))

	-- // Startup
	RT.lastReportedStats = Stats.read()
	if Shader.enabled then Shader.refresh() end
	UI.buildDock(); UI.buildSeparatedOrb(); UI.buildHub()
	showToast(isReExecute and "reload" or "active", "AkioHub v5.7", "HUB Orb terpisah · FX in Panel.", 3.0)
	if CONFIG.TestOnStart and not CONFIG.MuteWebhook then Webhook.sendRound(RT.lastReportedStats, nil, true, nil, 0, false, nil) end

	-- // Main Loop
	task.spawn(function()
		while isAlive() do
			local step = CONFIG.LowPowerAfk and 1.4 or math.clamp(CONFIG.TimerUpdateInterval, 0.25, 1.0)
			local st = Timer.readRoundState(); RT.lastRoundState = st
			local hiddenByPhoto = os.clock() < RT.photoModeUntil
			if UI.dock then
				UI.dock.card.Parent.Enabled = CONFIG.ShowTimerGui and (not hiddenByPhoto) and (not CONFIG.OledSaver)
				UI.dock.phase.Text = st.phase; UI.dock.timer.Text = Util.formatCountdown(st.timerSec)
				UI.dock.dot.BackgroundColor3 = (st.phase == "ROUND") and C.Green or ((st.phase == "INTERMISSION") and C.Amber or C.Sub)
			end
			if UI.orb then UI.orb.btn.Parent.Enabled = (not hiddenByPhoto) and (not CONFIG.OledSaver) end
			if UI.oled and CONFIG.OledSaver and (os.clock() - RT.lastPixelShift) >= 60 then
				RT.lastPixelShift = os.clock(); UI.oled.box.Position = UDim2.new(0.5, math.random(-24, 24), 0.5, math.random(-24, 24))
				UI.oled.clock.Text = os.date("%H:%M"); UI.oled.info.Text = string.format("Rounds: %d · +EXP: %s", RT.session.rounds, Util.formatCompact(RT.session.expEarned))
			end

			Tools.tickAutoCloseRewards(); Tools.tickAutoVote()
			local now = os.clock()
			if (now - RT.lastToolsTick) >= 1.0 then
				RT.lastToolsTick = now; Tools.scanRoster()
				table.remove(RT.fpsHist, 1); table.insert(RT.fpsHist, math.floor(RT.fps + 0.5))
				if RT.hubVisible then UI.refreshHub() end
				if CONFIG.StuckAlertMinutes > 0 and (now - RT.lastProgressAt) >= (CONFIG.StuckAlertMinutes * 60) and not RT.stuckAlerted then
					RT.stuckAlerted = true; Webhook.sendAlert("AFK Stuck Watchdog", "Tidak ada perubahan statistik selama " .. CONFIG.StuckAlertMinutes .. " menit.")
				end
			end

			if st.inRound then
				RT.notInRoundTime = 0
				if not RT.roundActive then RT.roundActive = true; RT.roundStartTime = now end
			elseif RT.roundActive then
				RT.notInRoundTime += step
				if st.isIntermission or RT.notInRoundTime >= 2.0 then
					RT.roundActive = false; RT.notInRoundTime = 0
					local dur = now - RT.roundStartTime
					if dur >= CONFIG.MinRoundSeconds and (now - RT.lastSentTime) >= CONFIG.CooldownSeconds then
						RT.processingRoundEnd = true
						task.spawn(function()
							local before = RT.lastReportedStats; task.wait(CONFIG.RewardWaitSeconds)
							local after = Stats.read(); local d = Stats.delta(before, after)
							if Stats.hasPositive(d) then
								RT.lastProgressAt = os.clock(); RT.stuckAlerted = false; RT.session.rounds += 1; RT.roundSeq += 1
								local expD = d.exp or 0; if expD > 0 then RT.session.expEarned += expD; if expD > RT.session.bestExp then RT.session.bestExp = expD end end
								if d.tokens and d.tokens > 0 then RT.session.tokensEarned += d.tokens end
								if d.tickets and d.tickets > 0 then RT.session.ticketsEarned += d.tickets end
								table.insert(RT.session.history, 1, { no = RT.session.rounds, dur = Util.formatDuration(dur), exp = Util.formatDelta(d.exp), tok = Util.formatDelta(d.tokens) })
								if #RT.session.history > 20 then table.remove(RT.session.history) end
								Webhook.sendRound(after, d, false, dur, RT.session.rounds, false, "R" .. RT.roundSeq, function(ok) if ok then RT.lastSentTime = os.clock(); RT.lastReportedStats = after end end)
								if CONFIG.SessionCutoffRounds > 0 and RT.session.rounds >= CONFIG.SessionCutoffRounds then
									CONFIG.MuteWebhook = true; Webhook.sendMilestone("Session Cutoff", "Target " .. CONFIG.SessionCutoffRounds .. " round tercapai. Webhook di-mute.")
								end
							end
							RT.lastReportedStats = after; RT.processingRoundEnd = false
						end)
					end
				end
			end
			task.wait(step)
		end
	end)
	addConn(RunService.RenderStepped:Connect(function() RT.fpsFrames += 1; local n = os.clock(); if (n - RT.fpsLastSample) >= 0.75 then RT.fps = RT.fpsFrames/(n - RT.fpsLastSample); RT.fpsFrames = 0; RT.fpsLastSample = n end end))
	log("INIT", "AkioHub v5.7 siap.")
end, function(e) return debug.traceback(tostring(e), 2) end)
if not okBoot then warnLog("BOOT", bootErr); pcall(state.cleanup) end
