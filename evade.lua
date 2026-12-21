-- // Evade Winter Event 2026 — Round Webhook Notifier + Phase Timer GUI (v5.2)
-- // Direct API: ReplicatedStorage.Client.Services.UserData (Progression, Currency, Counters, Event, Multipliers)
-- // Fallback  : Locked UI Paths (Evade v51.2.6)
-- // New v5.2  : Floating Glassmorphism Intermission / Round Countdown Pill (Draggable + Collapsible)
-- // Keep v5.1 : Stars/Tickets lookup (Currency:All fuzzy + Event:Balance/Meter fallback + anti-zero guard)
-- // GitHub-Safe: Webhook URL diambil dari getgenv().EvadeWebhook

local env = (type(getgenv) == "function" and getgenv()) or _G
local STATE_KEY = "_EvadeWebhookState"
local RUN_ID_KEY = "_EvadeWebhookRunId"

local userCfg = (type(env.EvadeWebhookConfig) == "table" and env.EvadeWebhookConfig) or {}

-- // RE-EXECUTE: Hentikan & bersihkan instance lama (support v3.0 - v5.2)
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
	version = "5.2",
	startedAt = os.clock(),
	connections = {},
	toastGui = nil,
	timerGui = nil,
	cleanup = nil,
	notify = nil,
}
env[STATE_KEY] = state

local function isAlive()
	return state.running and env[STATE_KEY] == state and env[RUN_ID_KEY] == myRunId
end

local function addConnection(conn)
	if conn then
		table.insert(state.connections, conn)
	end
	return conn
end

local function log(...)
	print("[EvadeWebhook]", ...)
end

local function warnLog(...)
	warn("[EvadeWebhook]", ...)
end

state.cleanup = function()
	state.running = false
	for _, conn in ipairs(state.connections) do
		pcall(function()
			conn:Disconnect()
		end)
	end
	table.clear(state.connections)
	if state.toastGui then
		pcall(function()
			state.toastGui:Destroy()
		end)
		state.toastGui = nil
	end
	if state.timerGui then
		pcall(function()
			state.timerGui:Destroy()
		end)
		state.timerGui = nil
	end
	if env[STATE_KEY] == state then
		env[STATE_KEY] = nil
	end
	log("Instance lama (run #" .. tostring(myRunId) .. ") dihentikan & dibersihkan.")
end

env._EvadeWebhookCleanup = state.cleanup

if isReExecute then
	log("Re-execute terdeteksi -> reload v5.2 (run #" .. tostring(myRunId) .. ")...")
end

local toastToken = 0

local okBoot, bootErr = xpcall(function()
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	if not isAlive() then
		return
	end

	local Players = game:GetService("Players")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local HttpService = game:GetService("HttpService")
	local TweenService = game:GetService("TweenService")
	local UserInputService = game:GetService("UserInputService")

	while not Players.LocalPlayer do
		if not isAlive() then
			return
		end
		task.wait(0.2)
	end

	local LocalPlayer = Players.LocalPlayer
	local PlayerGui = LocalPlayer:WaitForChild("PlayerGui", 15)
	if not PlayerGui or not isAlive() then
		error("PlayerGui tidak tersedia.")
	end

	-- // Konfigurasi (override lewat getgenv().EvadeWebhookConfig)
	local userColors = (type(userCfg.Colors) == "table" and userCfg.Colors) or {}
	local CONFIG = {
		WebhookURL = userCfg.WebhookURL or env.EvadeWebhook or "",
		TestOnStart = (userCfg.TestOnStart ~= false),
		ShowGameNotif = (userCfg.ShowGameNotif ~= false),
		ShowTimerGui = (userCfg.ShowTimerGui ~= false),
		TimerUpdateInterval = tonumber(userCfg.TimerUpdateInterval) or 0.5,
		DebugMode = (userCfg.DebugMode == true),
		CooldownSeconds = tonumber(userCfg.CooldownSeconds) or 20,
		MinRoundSeconds = tonumber(userCfg.MinRoundSeconds) or 15,
		RewardWaitSeconds = tonumber(userCfg.RewardWaitSeconds) or 2.5,
		ExpGraceSeconds = tonumber(userCfg.ExpGraceSeconds) or 3.5,
		MaskStyle = userCfg.MaskStyle or "edge",            -- "edge" (K***E) | "half" (Ki***) | "full" (******)
		EventCurrency = userCfg.EventCurrency or "Tickets", -- "Tickets" (Stars) | "Points"
		ShowTotalCash = (userCfg.ShowTotalCash ~= false),
		ShowRoundDuration = (userCfg.ShowRoundDuration ~= false),
		ShowProgressBar = (userCfg.ShowProgressBar ~= false),
		ShowExtraStats = (userCfg.ShowExtraStats ~= false),
		ShowSessionTotals = (userCfg.ShowSessionTotals ~= false),
		ShowMultipliers = (userCfg.ShowMultipliers ~= false),
		Colors = {
			Running = userColors.Running or 0x34D399,
			Round = userColors.Round or 0xD4D4D8,
			LevelUp = userColors.LevelUp or 0xF5C542,
		},
	}

	-- // Load Modul Resmi Evade v51.2.6 (UserData)
	local function findModule(parts)
		local cur = ReplicatedStorage
		for i = 1, #parts do
			if not cur then
				return nil
			end
			cur = cur:FindFirstChild(parts[i])
		end
		return cur
	end

	local function safeRequire(parts)
		local m = findModule(parts)
		if not m or not m:IsA("ModuleScript") then
			return nil
		end
		local ok, res = pcall(require, m)
		if ok and type(res) == "table" then
			return res
		end
		return nil
	end

	local MODS = {
		Progression = safeRequire({ "Client", "Services", "UserData", "Progression" }),
		Currency = safeRequire({ "Client", "Services", "UserData", "Currency" }),
		Counters = safeRequire({ "Client", "Services", "UserData", "Counters" }),
		Event = safeRequire({ "Client", "Services", "UserData", "Event" }),
		Multipliers = safeRequire({ "Client", "Services", "UserData", "Multipliers" }),
	}

	log(
		"Modul UserData ->",
		"Prog:", tostring(MODS.Progression ~= nil),
		"| Curr:", tostring(MODS.Currency ~= nil),
		"| Cnt:", tostring(MODS.Counters ~= nil),
		"| Ev:", tostring(MODS.Event ~= nil),
		"| Mult:", tostring(MODS.Multipliers ~= nil)
	)

	-- // Locked UI Paths (Evade v51.2.6)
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

		-- Round State & Timers
		IntermissionAbout = { "Menu", "IntermissionTimer", "RoundTimer", "About" },
		IntermissionTimer = { "Menu", "IntermissionTimer", "RoundTimer", "Timer" },
		SpectateAbout = { "Menu", "Views", "Spectate", "Top", "RoundTimer", "About" },
		SpectateTimer = { "Menu", "Views", "Spectate", "Top", "RoundTimer", "Timer" },
		HudRoundAbout = { "GameHud", "Round", "RoundTimer", "RoundTimer", "About" },
		HudRoundTimer = { "GameHud", "Round", "RoundTimer", "RoundTimer", "Timer" },
		HudIngameTimer = { "GameHud", "Round", "RoundTimer", "IngameRoundTimer", "Timer" },
		NormalRoundTitle = { "GameHud", "Round", "NormalRound", "Title" },
		SpecialRoundTitle = { "GameHud", "Round", "SpecialRound", "Title" },
	}

	local lastSentTime = 0
	local roundActive = false
	local roundStartTime = os.clock()
	local notInRoundTime = 0
	local processingRoundEnd = false
	local lastReportedStats = nil
	local lastKnownTickets = nil
	local lastWatcherTick = 0

	local timerState = {
		phase = "IDLE",
		maxSec = 0,
		lastSec = nil,
		lastSyncAt = 0,
		collapsed = false,
	}

	local session = {
		rounds = 0,
		expEarned = 0,
		tokensEarned = 0,
		ticketsEarned = 0,
		pointsEarned = 0,
		survivalsEarned = 0,
	}

	-- // HTTP Request Finder (Delta friendly)
	local function getHttpRequest()
		return request
			or http_request
			or (http and http.request)
			or (syn and syn.request)
			or (fluxus and fluxus.request)
	end

	-- // Palet Warna Minimalis Dark Glassmorphism
	local ACCENTS = {
		active = Color3.fromRGB(52, 211, 153),
		reload = Color3.fromRGB(96, 165, 250),
		success = Color3.fromRGB(52, 211, 153),
		round = Color3.fromRGB(229, 231, 235),
		levelup = Color3.fromRGB(245, 197, 66),
		error = Color3.fromRGB(248, 113, 113),
	}

	local BADGES = {
		active = "LIVE",
		reload = "RLD",
		success = "SENT",
		round = "DONE",
		levelup = "LVL+",
		error = "ERR",
	}

	local PHASE_META = {
		INTERMISSION = {
			label = "INTERMISSION",
			color = Color3.fromRGB(245, 197, 66),
		},
		ROUND = {
			label = "ROUND AKTIF",
			color = Color3.fromRGB(52, 211, 153),
		},
		SPECIAL = {
			label = "SPECIAL ROUND",
			color = Color3.fromRGB(248, 113, 113),
		},
		IDLE = {
			label = "LOBBY / MENU",
			color = Color3.fromRGB(161, 161, 170),
		},
	}

	-- // Helper Mount ScreenGui Aman (gethui -> CoreGui -> PlayerGui)
	local function mountGui(gui)
		local mounted = false
		if type(gethui) == "function" then
			local ok, hui = pcall(gethui)
			if ok and typeof(hui) == "Instance" then
				mounted = pcall(function()
					gui.Parent = hui
				end)
			end
		end
		if not mounted then
			local okCore, coreGui = pcall(function()
				return game:GetService("CoreGui")
			end)
			if okCore and coreGui then
				mounted = pcall(function()
					gui.Parent = coreGui
				end)
			end
		end
		if not mounted then
			gui.Parent = PlayerGui
		end
	end

	-- // In-Game Toast Notification (digeser di bawah Timer Pill agar tidak overlap)
	local function ensureToastGui()
		if state.toastGui and state.toastGui.Parent then
			return state.toastGui
		end
		local gui = Instance.new("ScreenGui")
		gui.Name = "EvadeWebhookToastUI"
		gui.ResetOnSpawn = false
		gui.IgnoreGuiInset = true
		gui.DisplayOrder = 999
		gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		mountGui(gui)
		state.toastGui = gui
		return gui
	end

	local function showToast(kind, title, subtitle, duration)
		if not CONFIG.ShowGameNotif or not isAlive() then
			return
		end
		duration = duration or 3.5

		task.spawn(function()
			pcall(function()
				local gui = ensureToastGui()
				for _, ch in ipairs(gui:GetChildren()) do
					ch:Destroy()
				end

				toastToken = toastToken + 1
				local myToken = toastToken

				local cam = workspace.CurrentCamera
				local vpW = (cam and cam.ViewportSize.X) or 800
				local cardW = math.clamp(vpW - 36, 220, 310)
				local accent = ACCENTS[kind] or ACCENTS.round
				local badgeText = BADGES[kind] or "INFO"

				local startY = CONFIG.ShowTimerGui and 54 or 26
				local targetY = CONFIG.ShowTimerGui and 68 or 58

				local card = Instance.new("Frame")
				card.Name = "ToastCard"
				card.AnchorPoint = Vector2.new(0.5, 0)
				card.Size = UDim2.new(0, cardW, 0, 50)
				card.Position = UDim2.new(0.5, 0, 0, startY)
				card.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
				card.BackgroundTransparency = 1
				card.BorderSizePixel = 0
				card.Parent = gui

				local corner = Instance.new("UICorner")
				corner.CornerRadius = UDim.new(0, 14)
				corner.Parent = card

				local stroke = Instance.new("UIStroke")
				stroke.Thickness = 1
				stroke.Color = Color3.fromRGB(255, 255, 255)
				stroke.Transparency = 1
				stroke.Parent = card

				local dot = Instance.new("Frame")
				dot.AnchorPoint = Vector2.new(0, 0.5)
				dot.Size = UDim2.new(0, 7, 0, 7)
				dot.Position = UDim2.new(0, 14, 0.5, 0)
				dot.BackgroundColor3 = accent
				dot.BackgroundTransparency = 1
				dot.BorderSizePixel = 0
				dot.Parent = card

				local dotCorner = Instance.new("UICorner")
				dotCorner.CornerRadius = UDim.new(1, 0)
				dotCorner.Parent = dot

				local badge = Instance.new("Frame")
				badge.AnchorPoint = Vector2.new(1, 0.5)
				badge.Size = UDim2.new(0, 42, 0, 20)
				badge.Position = UDim2.new(1, -12, 0.5, 0)
				badge.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
				badge.BackgroundTransparency = 1
				badge.BorderSizePixel = 0
				badge.Parent = card

				local badgeCorner = Instance.new("UICorner")
				badgeCorner.CornerRadius = UDim.new(0, 6)
				badgeCorner.Parent = badge

				local badgeLbl = Instance.new("TextLabel")
				badgeLbl.Size = UDim2.new(1, 0, 1, 0)
				badgeLbl.BackgroundTransparency = 1
				badgeLbl.Font = Enum.Font.GothamBold
				badgeLbl.Text = badgeText
				badgeLbl.TextSize = 9
				badgeLbl.TextColor3 = accent
				badgeLbl.TextTransparency = 1
				badgeLbl.Parent = badge

				local titleLbl = Instance.new("TextLabel")
				titleLbl.Size = UDim2.new(1, -92, 0, 17)
				titleLbl.Position = UDim2.new(0, 30, 0, 8)
				titleLbl.BackgroundTransparency = 1
				titleLbl.Font = Enum.Font.GothamBold
				titleLbl.Text = tostring(title or "Evade Tracker")
				titleLbl.TextSize = 12
				titleLbl.TextColor3 = Color3.fromRGB(245, 245, 247)
				titleLbl.TextTransparency = 1
				titleLbl.TextXAlignment = Enum.TextXAlignment.Left
				titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
				titleLbl.Parent = card

				local subLbl = Instance.new("TextLabel")
				subLbl.Size = UDim2.new(1, -92, 0, 15)
				subLbl.Position = UDim2.new(0, 30, 0, 26)
				subLbl.BackgroundTransparency = 1
				subLbl.Font = Enum.Font.GothamMedium
				subLbl.Text = tostring(subtitle or "")
				subLbl.TextSize = 10
				subLbl.TextColor3 = Color3.fromRGB(161, 161, 170)
				subLbl.TextTransparency = 1
				subLbl.TextXAlignment = Enum.TextXAlignment.Left
				subLbl.TextTruncate = Enum.TextTruncate.AtEnd
				subLbl.Parent = card

				local inInfo = TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
				TweenService:Create(card, inInfo, {
					Position = UDim2.new(0.5, 0, 0, targetY),
					BackgroundTransparency = 0.12,
				}):Play()
				TweenService:Create(stroke, inInfo, { Transparency = 0.85 }):Play()
				TweenService:Create(dot, inInfo, { BackgroundTransparency = 0 }):Play()
				TweenService:Create(badge, inInfo, { BackgroundTransparency = 0.90 }):Play()
				TweenService:Create(badgeLbl, inInfo, { TextTransparency = 0 }):Play()
				TweenService:Create(titleLbl, inInfo, { TextTransparency = 0 }):Play()
				TweenService:Create(subLbl, inInfo, { TextTransparency = 0 }):Play()

				task.wait(duration)
				if myToken ~= toastToken or not card.Parent or not isAlive() then
					return
				end

				local outInfo = TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
				TweenService:Create(card, outInfo, {
					Position = UDim2.new(0.5, 0, 0, startY),
					BackgroundTransparency = 1,
				}):Play()
				TweenService:Create(stroke, outInfo, { Transparency = 1 }):Play()
				TweenService:Create(dot, outInfo, { BackgroundTransparency = 1 }):Play()
				TweenService:Create(badge, outInfo, { BackgroundTransparency = 1 }):Play()
				TweenService:Create(badgeLbl, outInfo, { TextTransparency = 1 }):Play()
				TweenService:Create(titleLbl, outInfo, { TextTransparency = 1 }):Play()
				TweenService:Create(subLbl, outInfo, { TextTransparency = 1 }):Play()

				task.wait(0.28)
				if myToken == toastToken and card.Parent then
					card:Destroy()
				end
			end)
		end)
	end

	state.notify = showToast

	-- // GUI & Formatting Helpers
	local function findByPath(root, parts)
		local cur = root
		for i = 1, #parts do
			if not cur then
				return nil
			end
			cur = cur:FindFirstChild(parts[i])
		end
		return cur
	end

	local function stripRichText(raw)
		if type(raw) ~= "string" then
			return ""
		end
		return (raw:gsub("<[^>]->", ""))
	end

	local function getTextLabel(parts)
		local inst = findByPath(PlayerGui, parts)
		if inst and (inst:IsA("TextLabel") or inst:IsA("TextButton")) then
			return inst
		end
		return nil
	end

	local function getText(parts, fallbackParts)
		local lbl = getTextLabel(parts)
		if lbl then
			local t = stripRichText(lbl.Text)
			if t ~= "" then
				return t
			end
		end
		if fallbackParts then
			local fb = getTextLabel(fallbackParts)
			if fb then
				local t = stripRichText(fb.Text)
				if t ~= "" then
					return t
				end
			end
		end
		return nil
	end

	local function isVisibleNow(obj)
		if not obj or not obj.Parent then
			return false
		end
		local cur = obj
		while cur and cur ~= PlayerGui do
			if cur:IsA("ScreenGui") then
				return cur.Enabled
			elseif cur:IsA("GuiObject") and not cur.Visible then
				return false
			end
			cur = cur.Parent
		end
		return false
	end

	local function parseNumber(raw)
		if type(raw) == "number" then
			return math.floor(raw + 0.5)
		end
		if type(raw) ~= "string" then
			return nil
		end
		local cleaned = stripRichText(raw):gsub(",", "")
		local numStr, suffix = cleaned:match("(%d+%.?%d*)%s*([KkMmBb])%f[^%a]")
		if not numStr then
			numStr = cleaned:match("(%d+%.?%d*)")
			suffix = ""
		end
		if not numStr then
			return nil
		end
		local n = tonumber(numStr)
		if not n then
			return nil
		end
		suffix = string.lower(suffix or "")
		if suffix == "k" then
			n = n * 1000
		elseif suffix == "m" then
			n = n * 1000000
		elseif suffix == "b" then
			n = n * 1000000000
		end
		return math.floor(n + 0.5)
	end

	local function parseExpPair(raw)
		if type(raw) ~= "string" then
			return nil, nil
		end
		local clean = stripRichText(raw)
		if clean:match("%d+:%d+") then
			return nil, nil
		end
		local curStr, maxStr = clean:match("([%d,%.]+[KkMmBb]?)%s*/%s*([%d,%.]+[KkMmBb]?)")
		if not curStr or not maxStr then
			return nil, nil
		end
		local cur = parseNumber(curStr)
		local mx = parseNumber(maxStr)
		if cur and mx and mx > 0 and cur >= 0 then
			return cur, mx
		end
		return nil, nil
	end

	local function parseTimerSeconds(raw)
		if type(raw) ~= "string" then
			return nil
		end
		local clean = stripRichText(raw)
		local h, m, s = clean:match("(%d+):(%d+):(%d+)")
		if h then
			return tonumber(h) * 3600 + tonumber(m) * 60 + tonumber(s)
		end
		local m2, s2 = clean:match("(%d+):(%d+)")
		if m2 then
			return tonumber(m2) * 60 + tonumber(s2)
		end
		local m3, s3 = clean:match("(%d+)%s*[mM]%s*(%d+)%s*[sS]?")
		if m3 then
			return tonumber(m3) * 60 + tonumber(s3)
		end
		local sOnly = clean:match("^%s*(%d+)%s*[sS]?%s*$")
		if sOnly then
			local n = tonumber(sOnly)
			if n and n <= 3600 then
				return n
			end
		end
		return nil
	end

	local function formatNumber(n)
		if n == nil then
			return "N/A"
		end
		local sign = n < 0 and "-" or ""
		local s = tostring(math.floor(math.abs(n)))
		local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
		return sign .. formatted
	end

	local function formatDelta(n)
		if n == nil then
			return "N/A"
		end
		if n > 0 then
			return "+" .. formatNumber(n)
		elseif n < 0 then
			return formatNumber(n) .. " (pakai)"
		else
			return "+0"
		end
	end

	local function formatInlineDelta(n)
		if n == nil or n == 0 then
			return ""
		elseif n > 0 then
			return " *(+" .. formatNumber(n) .. ")*"
		else
			return " *(" .. formatNumber(n) .. ")*"
		end
	end

	local function formatDuration(sec)
		if not sec or sec < 0 then
			return "—"
		end
		sec = math.floor(sec + 0.5)
		local m = math.floor(sec / 60)
		local s = sec % 60
		if m >= 60 then
			local h = math.floor(m / 60)
			m = m % 60
			return string.format("%dj %02dm %02ds", h, m, s)
		end
		return string.format("%02dm %02ds", m, s)
	end

	local function formatCountdown(sec)
		if sec == nil or sec < 0 then
			return "--:--"
		end
		sec = math.max(0, math.floor(sec + 0.5))
		local h = math.floor(sec / 3600)
		local m = math.floor((sec % 3600) / 60)
		local s = sec % 60
		if h > 0 then
			return string.format("%d:%02d:%02d", h, m, s)
		end
		return string.format("%02d:%02d", m, s)
	end

	local function formatShortRemaining(sec)
		if sec == nil or sec < 0 then
			return "—"
		end
		sec = math.max(0, math.floor(sec + 0.5))
		local h = math.floor(sec / 3600)
		local m = math.floor((sec % 3600) / 60)
		local s = sec % 60
		if h > 0 then
			return string.format("%dj %dm %ds", h, m, s)
		elseif m > 0 then
			return string.format("%dm %ds", m, s)
		else
			return string.format("%ds", s)
		end
	end

	local function buildProgressBar(cur, mx, width)
		width = width or 10
		if not cur or not mx or mx <= 0 then
			return "`" .. string.rep("▱", width) .. "`  **N/A**"
		end
		local ratio = math.clamp(cur / mx, 0, 1)
		local filled = math.floor(ratio * width + 0.5)
		local pct = math.floor(ratio * 1000 + 0.5) / 10
		return "`" .. string.rep("▰", filled) .. string.rep("▱", width - filled) .. "`  **" .. string.format("%.1f%%", pct) .. "**"
	end

	-- // Sensor DisplayName (tanpa username & tanpa UserId)
	local function censorDisplayName(rawName)
		if type(rawName) ~= "string" or rawName == "" then
			return "***"
		end
		local ok, result = pcall(function()
			if CONFIG.MaskStyle == "full" then
				return string.rep("*", math.min(utf8.len(rawName) or #rawName, 6))
			end

			if CONFIG.MaskStyle == "half" then
				local chars = {}
				for _, code in utf8.codes(rawName) do
					table.insert(chars, utf8.char(code))
				end
				local keep = math.max(1, math.floor(#chars * 0.4))
				local out = {}
				for i, ch in ipairs(chars) do
					if i <= keep or ch == " " then
						table.insert(out, ch)
					else
						table.insert(out, "*")
					end
				end
				return table.concat(out)
			end

			local words = {}
			for word in rawName:gmatch("%S+") do
				local wc = {}
				for _, code in utf8.codes(word) do
					table.insert(wc, utf8.char(code))
				end
				local n = #wc
				if n <= 2 then
					table.insert(words, string.rep("*", n))
				else
					table.insert(words, wc[1] .. string.rep("*", n - 2) .. wc[n])
				end
			end
			return table.concat(words, " ")
		end)

		return (ok and result) or "***"
	end

	-- // Reader Helper dari Modul UserData Resmi
	local function callMod(mod, fnName, ...)
		if not mod or type(mod[fnName]) ~= "function" then
			return false, nil
		end
		local ok, res = pcall(mod[fnName], ...)
		if ok then
			return true, res
		end
		return false, nil
	end

	local function lookupCI(tbl, targetKeys)
		if type(tbl) ~= "table" then
			return nil
		end
		for _, want in ipairs(targetKeys) do
			local wantL = string.lower(want)
			for k, v in pairs(tbl) do
				if type(v) == "number" and string.lower(tostring(k)) == wantL then
					return v
				end
			end
		end
		return nil
	end

	-- // Fix v5.1: Fuzzy lookup mata uang event agar Stars/Tickets tidak jatuh ke 0
	local function lookupEventCurrency(tbl)
		if type(tbl) ~= "table" then
			return nil
		end
		local exact = lookupCI(tbl, {
			"Tickets", "Stars", "WinterStars", "EventCurrency",
			"Snowflakes", "Candy", "Emblems",
		})
		if exact ~= nil then
			return exact
		end
		for k, v in pairs(tbl) do
			if type(v) == "number" then
				local kl = string.lower(tostring(k))
				if (kl:find("star") or kl:find("ticket") or kl:find("winter") or kl:find("event"))
					and not kl:find("token")
					and not kl:find("point")
					and not kl:find("cash")
					and not kl:find("voucher")
				then
					return v
				end
			end
		end
		return nil
	end

	local function readStats()
		local s = {
			level = nil,
			expCur = nil,
			expMax = nil,
			xpToNext = nil,
			tokens = nil,
			points = nil,
			tickets = nil,
			vouchers = nil,
			survivals = nil,
			streak = nil,
			expMult = nil,
			tokensMult = nil,
			eventTier = nil,
			version = nil,
			dataSource = "UI",
		}

		-- 1. PROGRESSION (Utama: Direct Module API)
		local prog = MODS.Progression
		if prog then
			local okGet, pTbl = callMod(prog, "Get")
			if okGet and type(pTbl) == "table" then
				if type(pTbl.XP) == "number" then
					s.expCur = math.floor(pTbl.XP + 0.5)
					s.dataSource = "API"
				end
				if type(pTbl.Level) == "number" then
					s.level = math.floor(pTbl.Level + 0.5)
					s.dataSource = "API"
				end
			end
			if s.expCur == nil then
				local ok, v = callMod(prog, "XP")
				if ok and type(v) == "number" then
					s.expCur = math.floor(v + 0.5)
					s.dataSource = "API"
				end
			end
			if s.level == nil then
				local ok, v = callMod(prog, "Level")
				if ok and type(v) == "number" then
					s.level = math.floor(v + 0.5)
					s.dataSource = "API"
				end
			end
			local okReq, req = callMod(prog, "RequiredXP")
			if okReq and type(req) == "number" and req > 0 then
				s.expMax = math.floor(req + 0.5)
			end
			local okNext, nxt = callMod(prog, "XPToNextLevel")
			if okNext and type(nxt) == "number" and nxt >= 0 then
				s.xpToNext = math.floor(nxt + 0.5)
			end
		end

		-- 2. CURRENCY (Direct Module API + Fuzzy Stars/Tickets)
		local curr = MODS.Currency
		if curr then
			local okAll, cTbl = callMod(curr, "All")
			if okAll and type(cTbl) == "table" then
				s.tokens = lookupCI(cTbl, { "Tokens", "Cash", "Money" })
				s.points = lookupCI(cTbl, { "Points", "Point" })
				s.tickets = lookupEventCurrency(cTbl)
				s.vouchers = lookupCI(cTbl, { "Vouchers", "Voucher" })
			end
			if s.tokens == nil then
				local ok, v = callMod(curr, "Balance", "Tokens")
				if ok and type(v) == "number" then
					s.tokens = math.floor(v + 0.5)
				end
			end
			if s.points == nil then
				local ok, v = callMod(curr, "Balance", "Points")
				if ok and type(v) == "number" then
					s.points = math.floor(v + 0.5)
				end
			end
			if s.tickets == nil then
				for _, balKey in ipairs({ "Tickets", "Stars", "WinterStars", "EventCurrency" }) do
					local ok, v = callMod(curr, "Balance", balKey)
					if ok and type(v) == "number" and (v > 0 or lastKnownTickets == nil) then
						s.tickets = math.floor(v + 0.5)
						break
					end
				end
			end
		end

		-- 3. COUNTERS (Direct Module API)
		local cnt = MODS.Counters
		if cnt then
			local okAll, cntTbl = callMod(cnt, "All")
			if okAll and type(cntTbl) == "table" then
				s.survivals = lookupCI(cntTbl, { "Survivals", "Survival" })
				s.streak = lookupCI(cntTbl, { "Streak", "WinStreak", "SurvivalStreak" })
			end
		end

		-- 4. EVENT & MULTIPLIERS (plus Event Balance/Meter fallback untuk Stars/Tickets)
		if MODS.Event then
			local okT, tier = callMod(MODS.Event, "GetProgressTier")
			if okT and type(tier) == "number" then
				s.eventTier = tier
			end
			if s.tickets == nil or (s.tickets == 0 and (lastKnownTickets or 0) > 0) then
				local okBal, evBal = callMod(MODS.Event, "Balance")
				if okBal and type(evBal) == "number" and evBal > 0 then
					s.tickets = math.floor(evBal + 0.5)
				else
					local okM, meter = callMod(MODS.Event, "GetMeter")
					if okM and type(meter) == "table" and type(meter.Value) == "number" and meter.Value > 0 then
						s.tickets = math.floor(meter.Value + 0.5)
					end
				end
			end
		end

		if MODS.Multipliers then
			local okM, mTbl = callMod(MODS.Multipliers, "GetAll")
			if okM and type(mTbl) == "table" then
				if type(mTbl.Experience) == "table" and type(mTbl.Experience.total) == "number" then
					s.expMult = mTbl.Experience.total
				end
				if type(mTbl.Tokens) == "table" and type(mTbl.Tokens.total) == "number" then
					s.tokensMult = mTbl.Tokens.total
				end
			end
		end

		-- 5. FALLBACK UI (termasuk anti-zero guard untuk Stars/Tickets)
		if s.expCur == nil or s.expMax == nil then
			local c, m = parseExpPair(getText(PATHS.Experience))
			if s.expCur == nil and c ~= nil then s.expCur = c end
			if s.expMax == nil and m ~= nil then s.expMax = m end
		end
		if s.level == nil then
			s.level = parseNumber(getText(PATHS.Level))
		end
		if s.tokens == nil then
			s.tokens = parseNumber(getText(PATHS.Tokens, PATHS.TokensFallback))
		end
		if s.points == nil then
			s.points = parseNumber(getText(PATHS.Points, PATHS.PointsFallback))
		end

		local uiTickets = parseNumber(getText(PATHS.Tickets))
		if s.tickets == nil or (s.tickets == 0 and uiTickets ~= nil and uiTickets > 0) then
			s.tickets = uiTickets
		end
		if s.tickets == 0 and lastKnownTickets and lastKnownTickets > 0 and uiTickets == nil then
			s.tickets = lastKnownTickets
		elseif s.tickets ~= nil then
			lastKnownTickets = s.tickets
		end

		if s.vouchers == nil then
			s.vouchers = parseNumber(getText(PATHS.Vouchers))
		end
		if s.survivals == nil then
			s.survivals = parseNumber(getText(PATHS.Survivals))
		end
		if s.streak == nil then
			s.streak = parseNumber(getText(PATHS.Streak))
		end

		local verRaw = getText(PATHS.Version)
		s.version = verRaw and (verRaw:match("([%d%.]+)") or verRaw) or nil

		return s
	end

	-- // Hitung Selisih Sebelum vs Sesudah Round
	local function computeDelta(before, after)
		local d = {
			exp = nil,
			tokens = nil,
			points = nil,
			tickets = nil,
			survivals = nil,
			prevLevel = before and before.level or nil,
			leveledUp = false,
		}
		if not before or not after then
			return d
		end

		if before.tokens ~= nil and after.tokens ~= nil then
			d.tokens = after.tokens - before.tokens
		end
		if before.points ~= nil and after.points ~= nil then
			d.points = after.points - before.points
		end
		if before.tickets ~= nil and after.tickets ~= nil then
			d.tickets = after.tickets - before.tickets
		end
		if before.survivals ~= nil and after.survivals ~= nil then
			d.survivals = after.survivals - before.survivals
		end

		if before.level ~= nil and after.level ~= nil and after.level > before.level then
			d.leveledUp = true
			if (after.level - before.level == 1) and before.expCur ~= nil and before.expMax ~= nil and after.expCur ~= nil then
				d.exp = (before.expMax - before.expCur) + after.expCur
			end
		elseif before.expMax ~= nil and after.expMax ~= nil and after.expMax > before.expMax then
			d.leveledUp = true
			if before.expCur ~= nil and after.expCur ~= nil then
				d.exp = (before.expMax - before.expCur) + after.expCur
			end
		elseif before.expCur ~= nil and after.expCur ~= nil then
			d.exp = after.expCur - before.expCur
		end

		return d
	end

	local function hasAnyChange(before, after)
		if not before or not after then
			return false
		end
		return (before.level ~= nil and after.level ~= nil and after.level ~= before.level)
			or (before.expCur ~= nil and after.expCur ~= nil and after.expCur ~= before.expCur)
			or (before.tokens ~= nil and after.tokens ~= nil and after.tokens ~= before.tokens)
			or (before.tickets ~= nil and after.tickets ~= nil and after.tickets ~= before.tickets)
			or (before.points ~= nil and after.points ~= nil and after.points ~= before.points)
			or (before.survivals ~= nil and after.survivals ~= nil and after.survivals ~= before.survivals)
	end

	local function hasAnyPositiveDelta(d)
		if not d then
			return false
		end
		return d.leveledUp
			or (d.exp ~= nil and d.exp > 0)
			or (d.tokens ~= nil and d.tokens > 0)
			or (d.tickets ~= nil and d.tickets > 0)
			or (d.points ~= nil and d.points > 0)
			or (d.survivals ~= nil and d.survivals > 0)
	end

	-- // Pilih Timer Aktif Terbaik dari Beberapa Label
	local function pickValidTimer(...)
		local labels = { ... }
		for i = 1, #labels do
			local lbl = labels[i]
			if lbl and isVisibleNow(lbl) then
				local sec = parseTimerSeconds(lbl.Text)
				if sec and sec > 0 then
					return sec, stripRichText(lbl.Text)
				end
			end
		end
		for i = 1, #labels do
			local lbl = labels[i]
			if lbl and isVisibleNow(lbl) then
				local sec = parseTimerSeconds(lbl.Text)
				if sec ~= nil then
					return sec, stripRichText(lbl.Text)
				end
			end
		end
		for i = 1, #labels do
			local lbl = labels[i]
			if lbl then
				local sec = parseTimerSeconds(lbl.Text)
				if sec and sec > 0 then
					return sec, stripRichText(lbl.Text)
				end
			end
		end
		return nil, nil
	end

	-- // Deteksi Status Round + Sisa Waktu Intermission / Putaran (v51.2.6)
	local function readRoundState()
		local interAbout = getTextLabel(PATHS.IntermissionAbout)
		local interTimer = getTextLabel(PATHS.IntermissionTimer)
		local specAbout = getTextLabel(PATHS.SpectateAbout)
		local specTimer = getTextLabel(PATHS.SpectateTimer)
		local hudAbout = getTextLabel(PATHS.HudRoundAbout)
		local hudTimer = getTextLabel(PATHS.HudRoundTimer)
		local ingameTimer = getTextLabel(PATHS.HudIngameTimer)
		local normalTitle = getTextLabel(PATHS.NormalRoundTitle)
		local specialTitle = getTextLabel(PATHS.SpecialRoundTitle)
		local gameHudGui = PlayerGui:FindFirstChild("GameHud")
		local gameOverlayGui = PlayerGui:FindFirstChild("Game")
		local homeGui = PlayerGui:FindFirstChild("HomePage")

		local isIntermission = false
		local interSrc = nil

		if interAbout and isVisibleNow(interAbout) and string.upper(stripRichText(interAbout.Text)):find("INTERMISSION", 1, true) then
			isIntermission = true
			interSrc = "Menu.IntermissionTimer"
		elseif hudAbout and isVisibleNow(hudAbout) and string.upper(stripRichText(hudAbout.Text)):find("INTERMISSION", 1, true) then
			isIntermission = true
			interSrc = "GameHud.RoundTimer"
		elseif specAbout and isVisibleNow(specAbout) and string.upper(stripRichText(specAbout.Text)):find("INTERMISSION", 1, true) then
			isIntermission = true
			interSrc = "Spectate.RoundTimer"
		elseif interTimer and isVisibleNow(interTimer) and (parseTimerSeconds(interTimer.Text) or 0) > 0 then
			isIntermission = true
			interSrc = "Menu.IntermissionTimer.Timer"
		end

		local inRound = false
		local isSpecial = false
		local roundSrc = nil
		local specUpper = specAbout and string.upper(stripRichText(specAbout.Text)) or ""

		if not isIntermission then
			if specAbout and isVisibleNow(specAbout) and (specUpper:find("ROUND ACTIVE", 1, true) or specUpper:find("SPECIAL ROUND", 1, true)) then
				inRound = true
				isSpecial = (specUpper:find("SPECIAL ROUND", 1, true) ~= nil)
				roundSrc = "Spectate.RoundTimer"
			elseif ingameTimer and isVisibleNow(ingameTimer) and (parseTimerSeconds(ingameTimer.Text) or 0) > 0 then
				inRound = true
				roundSrc = "GameHud.IngameRoundTimer"
			elseif hudTimer and isVisibleNow(hudTimer) and (parseTimerSeconds(hudTimer.Text) or 0) > 0 then
				inRound = true
				roundSrc = "GameHud.RoundTimer.Timer"
			elseif (normalTitle and isVisibleNow(normalTitle)) or (specialTitle and isVisibleNow(specialTitle)) then
				inRound = true
				isSpecial = (specialTitle ~= nil and isVisibleNow(specialTitle))
				roundSrc = "GameHud.RoundBanner"
			elseif (gameHudGui and gameHudGui:IsA("ScreenGui") and gameHudGui.Enabled)
				or (gameOverlayGui and gameOverlayGui:IsA("ScreenGui") and gameOverlayGui.Enabled)
			then
				inRound = true
				roundSrc = "GameHud.Enabled"
			end

			if inRound and not isSpecial and specialTitle and isVisibleNow(specialTitle) then
				isSpecial = true
			end
		end

		local timerSec = nil
		local timerRaw = nil
		local phase = "IDLE"

		if isIntermission then
			phase = "INTERMISSION"
			timerSec, timerRaw = pickValidTimer(interTimer, hudTimer, specTimer)
		elseif inRound then
			phase = isSpecial and "SPECIAL" or "ROUND"
			timerSec, timerRaw = pickValidTimer(ingameTimer, hudTimer, specTimer)
		end

		local inHome = (homeGui and homeGui:IsA("ScreenGui") and homeGui.Enabled) == true

		return {
			phase = phase,
			inRound = inRound,
			isIntermission = isIntermission,
			isSpecial = isSpecial,
			inHome = inHome,
			timerSec = timerSec,
			timerRaw = timerRaw,
			src = roundSrc or interSrc or (inHome and "HomePage" or "Idle"),
		}
	end

	-- // Floating Phase Timer GUI (Intermission / Round Countdown Pill)
	local timerRefs = nil

	local function createTimerGui()
		if not CONFIG.ShowTimerGui then
			return nil
		end
		if state.timerGui and state.timerGui.Parent and timerRefs then
			return timerRefs
		end

		local gui = Instance.new("ScreenGui")
		gui.Name = "EvadePhaseTimerUI"
		gui.ResetOnSpawn = false
		gui.IgnoreGuiInset = true
		gui.DisplayOrder = 998
		gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		mountGui(gui)
		state.timerGui = gui

		local cam = workspace.CurrentCamera
		local vpW = (cam and cam.ViewportSize.X) or 800
		local expandedW = math.clamp(vpW - 140, 212, 248)
		local collapsedW = 112

		local card = Instance.new("Frame")
		card.Name = "PhaseTimerCard"
		card.AnchorPoint = Vector2.new(0.5, 0)
		card.Size = UDim2.new(0, expandedW, 0, 46)
		card.Position = UDim2.new(0.5, 0, 0, 14)
		card.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
		card.BackgroundTransparency = 0.14
		card.BorderSizePixel = 0
		card.Active = true
		card.Parent = gui

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 14)
		corner.Parent = card

		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(255, 255, 255)
		stroke.Transparency = 0.86
		stroke.Thickness = 1
		stroke.Parent = card

		local dot = Instance.new("Frame")
		dot.Name = "StatusDot"
		dot.AnchorPoint = Vector2.new(0, 0.5)
		dot.Size = UDim2.new(0, 7, 0, 7)
		dot.Position = UDim2.new(0, 12, 0.5, -2)
		dot.BackgroundColor3 = PHASE_META.IDLE.color
		dot.BorderSizePixel = 0
		dot.Parent = card
		Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)

		local phaseLbl = Instance.new("TextLabel")
		phaseLbl.Name = "PhaseLabel"
		phaseLbl.Size = UDim2.new(1, -126, 0, 15)
		phaseLbl.Position = UDim2.new(0, 26, 0, 6)
		phaseLbl.BackgroundTransparency = 1
		phaseLbl.Font = Enum.Font.GothamBold
		phaseLbl.Text = "LOBBY / MENU"
		phaseLbl.TextSize = 10
		phaseLbl.TextColor3 = Color3.fromRGB(244, 244, 246)
		phaseLbl.TextXAlignment = Enum.TextXAlignment.Left
		phaseLbl.TextTruncate = Enum.TextTruncate.AtEnd
		phaseLbl.Parent = card

		local subLbl = Instance.new("TextLabel")
		subLbl.Name = "SubLabel"
		subLbl.Size = UDim2.new(1, -126, 0, 13)
		subLbl.Position = UDim2.new(0, 26, 0, 22)
		subLbl.BackgroundTransparency = 1
		subLbl.Font = Enum.Font.GothamMedium
		subLbl.Text = "Menunggu ronde..."
		subLbl.TextSize = 9
		subLbl.TextColor3 = Color3.fromRGB(161, 161, 170)
		subLbl.TextXAlignment = Enum.TextXAlignment.Left
		subLbl.TextTruncate = Enum.TextTruncate.AtEnd
		subLbl.Parent = card

		local timeLbl = Instance.new("TextLabel")
		timeLbl.Name = "TimeLabel"
		timeLbl.AnchorPoint = Vector2.new(1, 0.5)
		timeLbl.Size = UDim2.new(0, 66, 0, 22)
		timeLbl.Position = UDim2.new(1, -34, 0.5, -2)
		timeLbl.BackgroundTransparency = 1
		timeLbl.Font = Enum.Font.Code
		timeLbl.Text = "--:--"
		timeLbl.TextSize = 15
		timeLbl.TextColor3 = Color3.fromRGB(245, 245, 247)
		timeLbl.TextXAlignment = Enum.TextXAlignment.Right
		timeLbl.Parent = card

		local toggleBtn = Instance.new("TextButton")
		toggleBtn.Name = "ToggleButton"
		toggleBtn.AnchorPoint = Vector2.new(1, 0.5)
		toggleBtn.Size = UDim2.new(0, 20, 0, 20)
		toggleBtn.Position = UDim2.new(1, -9, 0.5, -2)
		toggleBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		toggleBtn.BackgroundTransparency = 0.92
		toggleBtn.BorderSizePixel = 0
		toggleBtn.Font = Enum.Font.GothamBold
		toggleBtn.Text = "–"
		toggleBtn.TextSize = 12
		toggleBtn.TextColor3 = Color3.fromRGB(212, 212, 216)
		toggleBtn.AutoButtonColor = true
		toggleBtn.Parent = card
		Instance.new("UICorner", toggleBtn).CornerRadius = UDim.new(0, 6)

		local track = Instance.new("Frame")
		track.Name = "ProgressTrack"
		track.AnchorPoint = Vector2.new(0.5, 1)
		track.Size = UDim2.new(1, -24, 0, 2)
		track.Position = UDim2.new(0.5, 0, 1, -5)
		track.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		track.BackgroundTransparency = 0.90
		track.BorderSizePixel = 0
		track.Parent = card
		Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

		local fill = Instance.new("Frame")
		fill.Name = "ProgressFill"
		fill.Size = UDim2.new(0, 0, 1, 0)
		fill.BackgroundColor3 = PHASE_META.IDLE.color
		fill.BorderSizePixel = 0
		fill.Parent = track
		Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

		local function clampCardPosition(targetPos)
			local c = workspace.CurrentCamera
			local vp = (c and c.ViewportSize) or Vector2.new(800, 600)
			local curW = timerState.collapsed and collapsedW or expandedW
			local curH = timerState.collapsed and 30 or 46
			local absX = targetPos.X.Scale * vp.X + targetPos.X.Offset
			local absY = targetPos.Y.Scale * vp.Y + targetPos.Y.Offset
			local halfW = curW * 0.5
			local cx = math.clamp(absX, halfW + 6, math.max(halfW + 6, vp.X - halfW - 6))
			local cy = math.clamp(absY, 6, math.max(6, vp.Y - curH - 6))
			return UDim2.new(0, cx, 0, cy)
		end

		local function applyCollapsedLayout()
			local col = timerState.collapsed
			local targetSize = col and UDim2.new(0, collapsedW, 0, 30) or UDim2.new(0, expandedW, 0, 46)
			local targetRadius = col and UDim.new(0, 12) or UDim.new(0, 14)

			phaseLbl.Visible = not col
			subLbl.Visible = not col
			track.Visible = not col

			dot.Position = col and UDim2.new(0, 10, 0.5, 0) or UDim2.new(0, 12, 0.5, -2)
			timeLbl.Position = col and UDim2.new(1, -30, 0.5, 0) or UDim2.new(1, -34, 0.5, -2)
			timeLbl.Size = col and UDim2.new(0, 56, 0, 18) or UDim2.new(0, 66, 0, 22)
			timeLbl.TextSize = col and 13 or 15
			toggleBtn.Position = col and UDim2.new(1, -6, 0.5, 0) or UDim2.new(1, -9, 0.5, -2)
			toggleBtn.Text = col and "+" or "–"
			corner.CornerRadius = targetRadius

			TweenService:Create(card, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = targetSize,
				Position = clampCardPosition(card.Position),
			}):Play()
		end

		addConnection(toggleBtn.MouseButton1Click:Connect(function()
			timerState.collapsed = not timerState.collapsed
			applyCollapsedLayout()
		end))

		-- // Smooth Drag Handler (Mobile Touch + Desktop Mouse, leak-free)
		local activeDragInput = nil
		local dragStart = nil
		local startPos = nil

		addConnection(card.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			then
				activeDragInput = input
				dragStart = input.Position
				startPos = card.Position
			end
		end))

		addConnection(UserInputService.InputChanged:Connect(function(input)
			if not activeDragInput or not dragStart or not startPos then
				return
			end
			local sameTouch = (activeDragInput.UserInputType == Enum.UserInputType.Touch and input == activeDragInput)
			local mouseMove = (activeDragInput.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement)
			if sameTouch or mouseMove then
				local delta = input.Position - dragStart
				local movedPos = UDim2.new(
					startPos.X.Scale,
					startPos.X.Offset + delta.X,
					startPos.Y.Scale,
					startPos.Y.Offset + delta.Y
				)
				card.Position = clampCardPosition(movedPos)
			end
		end))

		addConnection(UserInputService.InputEnded:Connect(function(input)
			if input == activeDragInput then
				activeDragInput = nil
				dragStart = nil
				startPos = nil
			end
		end))

		timerRefs = {
			gui = gui,
			card = card,
			dot = dot,
			phaseLbl = phaseLbl,
			subLbl = subLbl,
			timeLbl = timeLbl,
			fill = fill,
		}
		return timerRefs
	end

	local function updateTimerGui(st)
		if not CONFIG.ShowTimerGui then
			return
		end
		local refs = timerRefs or createTimerGui()
		if not refs or not refs.gui or not refs.gui.Parent then
			return
		end

		local now = os.clock()
		local phase = st.phase or "IDLE"
		local meta = PHASE_META[phase] or PHASE_META.IDLE

		-- Reset ceiling progress bar ketika berganti fase
		if phase ~= timerState.phase then
			timerState.phase = phase
			timerState.maxSec = 0
			timerState.lastSec = nil
			timerState.lastSyncAt = 0
		end

		local displaySec = nil
		local isEstimated = false

		if st.timerSec ~= nil then
			displaySec = st.timerSec
			timerState.lastSec = st.timerSec
			timerState.lastSyncAt = now
			if st.timerSec > timerState.maxSec then
				timerState.maxSec = st.timerSec
			end
		elseif phase ~= "IDLE" and timerState.lastSec ~= nil and (now - timerState.lastSyncAt) <= 3.0 then
			-- Anti-flicker singkat saat label game sedang transisi
			displaySec = math.max(0, timerState.lastSec - (now - timerState.lastSyncAt))
			isEstimated = true
		end

		refs.dot.BackgroundColor3 = meta.color
		refs.fill.BackgroundColor3 = meta.color
		refs.phaseLbl.Text = meta.label
		refs.timeLbl.Text = formatCountdown(displaySec)

		if phase == "INTERMISSION" then
			if displaySec ~= nil then
				refs.subLbl.Text = "Mulai dalam " .. formatShortRemaining(displaySec) .. (isEstimated and " (~)" or "")
			else
				refs.subLbl.Text = "Persiapan ronde baru..."
			end
		elseif phase == "ROUND" or phase == "SPECIAL" then
			if displaySec ~= nil then
				refs.subLbl.Text = "Sisa " .. formatShortRemaining(displaySec) .. (isEstimated and " (~)" or "")
			else
				refs.subLbl.Text = "Ronde berlangsung..."
			end
		else
			refs.subLbl.Text = "Menunggu ronde..."
		end

		local ratio = 0
		if displaySec ~= nil and timerState.maxSec > 0 then
			ratio = math.clamp(displaySec / timerState.maxSec, 0, 1)
		end
		TweenService:Create(
			refs.fill,
			TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = UDim2.new(ratio, 0, 1, 0) }
		):Play()
	end

	-- // Kirim Embed Discord (v5.2 Direct API + Stars Fix + Retry HTTP 429)
	local function sendWebhook(stats, delta, isTest, durationSec, roundNumber, initialInRound)
		if not CONFIG.WebhookURL or CONFIG.WebhookURL == "" or not CONFIG.WebhookURL:match("^https?://") then
			warnLog("WebhookURL kosong/tidak valid. Set getgenv().EvadeWebhook terlebih dahulu.")
			return false
		end

		local httpReq = getHttpRequest()
		if not httpReq then
			warnLog("Executor tidak mendukung fungsi request HTTP.")
			return false
		end

		local maskedProfile = censorDisplayName(LocalPlayer.DisplayName)
		local leveledUp = (not isTest) and delta and delta.leveledUp
		local uptimeStr = formatDuration(os.clock() - state.startedAt)

		local title, embedColor
		if isTest then
			title = isReExecute
				and ("〔 🔄 〕 SCRIPT DI-RELOAD  •  v" .. state.version)
				or ("〔 🟢 〕 SCRIPT SEDANG BERJALAN  •  v" .. state.version)
			embedColor = CONFIG.Colors.Running
		elseif leveledUp then
			title = "〔 🎉 〕 LEVEL UP!  •  ROUND #" .. tostring(roundNumber)
			embedColor = CONFIG.Colors.LevelUp
		else
			title = "〔 🏁 〕 ROUND SELESAI  •  #" .. tostring(roundNumber)
			embedColor = CONFIG.Colors.Round
		end

		local descLines = {
			"> **Profil**  ·  〔 `" .. maskedProfile .. "` 〕  •  **Source** · `" .. (stats.dataSource == "API" and "⚡ Direct API" or "UI Fallback") .. "`",
		}
		if isTest then
			local posText = initialInRound and "Sedang di Round" or "Lobby / Menu"
			table.insert(descLines, "> **Status**  ·  🟢 `Aktif · " .. posText .. "`  •  🔄 `Re-Execute ON`")
			table.insert(descLines, "> **Game**    ·  `" .. (stats.version and ("Evade v" .. stats.version) or "Evade") .. "`  •  **Tracker** · `v" .. state.version .. "`")
		else
			if CONFIG.ShowRoundDuration then
				table.insert(descLines, "> **Durasi**  ·  `" .. formatDuration(durationSec) .. "`  •  **Status** · `✅ Selesai`")
			else
				table.insert(descLines, "> **Status**  ·  `✅ Selesai`")
			end
			table.insert(descLines, "> **Game**    ·  `" .. (stats.version and ("Evade v" .. stats.version) or "Evade") .. "`  •  **Uptime** · `" .. uptimeStr .. "`")
		end
		table.insert(descLines, "━━━━━━━━━━━━━━━━━━━━")

		-- Field 1: Level & EXP
		local levelDisplay
		if leveledUp and delta.prevLevel and stats.level and stats.level > delta.prevLevel then
			levelDisplay = "`Lv. " .. tostring(delta.prevLevel) .. "`  ➔  `Lv. " .. tostring(stats.level) .. "`  🔼"
		elseif stats.level then
			levelDisplay = "`Lv. " .. tostring(stats.level) .. "`"
		else
			levelDisplay = "`N/A`"
		end

		local expTotalDisplay = (stats.expCur and stats.expMax)
			and ("`" .. formatNumber(stats.expCur) .. " / " .. formatNumber(stats.expMax) .. "`")
			or (stats.expCur and ("`" .. formatNumber(stats.expCur) .. "`") or "`N/A`")

		local expLines = {
			"▸ **Level**     :  " .. levelDisplay,
		}
		if not isTest then
			local expRoundStr = formatDelta(delta and delta.exp)
			if delta and delta.exp and delta.exp > 0 then
				table.insert(expLines, "▸ **EXP Round** :  `" .. expRoundStr .. "`  ✨")
			elseif leveledUp then
				table.insert(expLines, "▸ **EXP Round** :  `" .. expRoundStr .. "`  🔼")
			else
				table.insert(expLines, "▸ **EXP Round** :  `" .. expRoundStr .. "`")
			end
		end
		table.insert(expLines, "▸ **EXP Total** :  " .. expTotalDisplay)
		local remain = stats.xpToNext or ((stats.expCur and stats.expMax) and math.max(0, stats.expMax - stats.expCur) or nil)
		if remain ~= nil then
			local nextLvl = stats.level and ("Lv. " .. tostring(stats.level + 1)) or "next level"
			table.insert(expLines, "▸ **Sisa EXP**  :  `" .. formatNumber(remain) .. "` ke **" .. nextLvl .. "**")
		end
		if CONFIG.ShowProgressBar then
			table.insert(expLines, "▸ **Progress**  :  " .. buildProgressBar(stats.expCur, stats.expMax, 10))
		end

		-- Field 2: Stars / Event Currency
		local usePoints = string.lower(CONFIG.EventCurrency) == "points"
		local evTotal = usePoints and stats.points or stats.tickets
		local evDelta = delta and (usePoints and delta.points or delta.tickets) or nil
		local evSession = usePoints and session.pointsEarned or session.ticketsEarned
		local evTitle = usePoints and "⭐  STARS (POINTS)" or "⭐  STARS / TICKETS"

		local starsLines
		if isTest then
			starsLines = {
				"▸ **Total**  :  `" .. formatNumber(evTotal) .. "`",
				"▸ **Tier**   :  `" .. (stats.eventTier and ("Tier " .. tostring(stats.eventTier)) or "Siap Pantau") .. "`",
			}
		else
			starsLines = {
				"▸ **Round**  :  `" .. formatDelta(evDelta) .. "`",
				"▸ **Total**  :  `" .. formatNumber(evTotal) .. "`",
			}
			if CONFIG.ShowSessionTotals then
				table.insert(starsLines, "▸ **Sesi**   :  `+" .. formatNumber(evSession) .. "`")
			end
		end

		-- Field 3: Tokens (Cash / icon hijau)
		local cashLines
		if isTest then
			cashLines = {
				"▸ **Total**  :  `" .. formatNumber(stats.tokens) .. "`",
				"▸ **Status** :  `Siap Pantau`",
			}
		else
			cashLines = {
				"▸ **Round**  :  `" .. formatDelta(delta and delta.tokens) .. "`",
			}
			if CONFIG.ShowTotalCash then
				table.insert(cashLines, "▸ **Total**  :  `" .. formatNumber(stats.tokens) .. "`")
			end
			if CONFIG.ShowSessionTotals then
				table.insert(cashLines, "▸ **Sesi**   :  `+" .. formatNumber(session.tokensEarned) .. "`")
			end
		end

		local fields = {
			{
				name = isTest and "⚡  DATA AWAL  ·  LEVEL & EXP" or "⚡  LEVEL & EXP",
				value = table.concat(expLines, "\n"),
				inline = false,
			},
			{
				name = evTitle,
				value = table.concat(starsLines, "\n"),
				inline = true,
			},
			{
				name = "💵  TOKENS (CASH)",
				value = table.concat(cashLines, "\n"),
				inline = true,
			},
		}

		-- Field 4: Extra stats & multiplier
		if CONFIG.ShowExtraStats then
			local otherLabel = usePoints and "Tickets" or "Points"
			local otherVal = usePoints and stats.tickets or stats.points
			local otherDel = delta and (usePoints and delta.tickets or delta.points) or nil
			local extraLines = {
				string.format(
					"▸ **%s** : `%s`%s  •  **Survivals** : `%s`%s  •  **Streak** : `%s`",
					otherLabel,
					formatNumber(otherVal),
					isTest and "" or formatInlineDelta(otherDel),
					formatNumber(stats.survivals),
					isTest and "" or formatInlineDelta(delta and delta.survivals),
					formatNumber(stats.streak)
				),
			}
			if CONFIG.ShowMultipliers and (stats.expMult or stats.tokensMult) then
				table.insert(
					extraLines,
					string.format(
						"▸ **Boost** : `EXP x%.2f`  •  `Tokens x%.2f`",
						stats.expMult or 1,
						stats.tokensMult or 1
					)
				)
			end
			if (not isTest) and CONFIG.ShowSessionTotals and session.rounds > 0 then
				table.insert(
					extraLines,
					string.format(
						"▸ **Total Sesi** : `+%s EXP`  •  `%d Round`  •  `+%s Survivals`",
						formatNumber(session.expEarned),
						session.rounds,
						formatNumber(session.survivalsEarned)
					)
				)
			end
			table.insert(fields, {
				name = isTest and "📊  SNAPSHOT AWAL" or "📊  RINGKASAN SESI",
				value = table.concat(extraLines, "\n"),
				inline = false,
			})
		end

		local okTime, isoTime = pcall(os.date, "!%Y-%m-%dT%H:%M:%SZ")
		local footerText = isTest
			and ("🔒 DisplayName disensor · Tanpa Username / UserId · v" .. state.version)
			or ("🔒 DisplayName disensor · Tanpa Username / UserId · Round #" .. tostring(roundNumber) .. " · v" .. state.version)

		local payload = {
			username = "Evade Tracker",
			embeds = {
				{
					author = {
						name = "❄️  EVADE TRACKER  ·  WINTER 2026",
					},
					title = title,
					description = table.concat(descLines, "\n"),
					color = embedColor,
					fields = fields,
					footer = {
						text = footerText,
					},
					timestamp = okTime and isoTime or nil,
				},
			},
		}

		local okJson, body = pcall(function()
			return HttpService:JSONEncode(payload)
		end)
		if not okJson then
			warnLog("Gagal encode JSON:", body)
			return false
		end

		for attempt = 1, 2 do
			if not isAlive() then
				return false
			end
			local okReq, res = pcall(function()
				return httpReq({
					Url = CONFIG.WebhookURL,
					Method = "POST",
					Headers = { ["Content-Type"] = "application/json" },
					Body = body,
				})
			end)
			if not okReq then
				warnLog("HTTP error:", res)
				return false
			end

			local code = res and (res.StatusCode or res.status_code) or 0
			if code == 200 or code == 204 or (res and res.Success) then
				log(isTest and "Notif startup terkirim." or ("Notif round #" .. tostring(roundNumber) .. " terkirim."))
				return true
			elseif code == 429 and attempt == 1 then
				warnLog("Rate limit Discord (429), mencoba ulang dalam 2.5 detik...")
				task.wait(2.5)
			else
				warnLog("Webhook ditolak. Status:", code, res and (res.Body or res.StatusMessage) or "")
				return false
			end
		end
		return false
	end

	-- // Handler Round Selesai
	local function triggerRoundEnded(reason, requireReward)
		if not isAlive() or processingRoundEnd then
			return
		end
		local now = os.clock()
		if (now - lastSentTime) < CONFIG.CooldownSeconds then
			return
		end
		local elapsed = now - roundStartTime
		if elapsed < CONFIG.MinRoundSeconds then
			return
		end

		processingRoundEnd = true
		log("Round selesai terdeteksi (" .. tostring(reason) .. "), menunggu reward masuk...")

		task.spawn(function()
			local ok, err = pcall(function()
				local snapBefore = lastReportedStats
				task.wait(CONFIG.RewardWaitSeconds)
				if not isAlive() then
					return
				end

				local endStats = readStats()
				local pollStart = os.clock()
				local firstOtherChangeAt = nil

				while isAlive() and (os.clock() - pollStart) < 7.5 do
					local d = computeDelta(snapBefore, endStats)
					local expChanged = d.leveledUp or (d.exp ~= nil and d.exp > 0)
					local otherChanged = hasAnyChange(snapBefore, endStats)

					if expChanged then
						break
					end
					if otherChanged then
						if not firstOtherChangeAt then
							firstOtherChangeAt = os.clock()
						elseif (os.clock() - firstOtherChangeAt) >= CONFIG.ExpGraceSeconds then
							break
						end
					end

					task.wait(0.6)
					endStats = readStats()
				end

				if not isAlive() then
					return
				end

				local delta = computeDelta(snapBefore, endStats)
				if requireReward and not hasAnyPositiveDelta(delta) then
					log("Transisi tanpa reward baru (" .. tostring(reason) .. "), notif dilewati.")
				else
					session.rounds = session.rounds + 1
					if delta.exp and delta.exp > 0 then
						session.expEarned = session.expEarned + delta.exp
					end
					if delta.tokens and delta.tokens > 0 then
						session.tokensEarned = session.tokensEarned + delta.tokens
					end
					if delta.tickets and delta.tickets > 0 then
						session.ticketsEarned = session.ticketsEarned + delta.tickets
					end
					if delta.points and delta.points > 0 then
						session.pointsEarned = session.pointsEarned + delta.points
					end
					if delta.survivals and delta.survivals > 0 then
						session.survivalsEarned = session.survivalsEarned + delta.survivals
					end

					local sent = sendWebhook(endStats, delta, false, elapsed, session.rounds, false)
					if sent then
						lastSentTime = os.clock()
						lastReportedStats = endStats
						if delta.leveledUp then
							showToast("levelup", "Level Up! · Round #" .. session.rounds, "Notif dikirim ke Discord.", 4.0)
						else
							showToast("success", "Round #" .. session.rounds .. " Selesai", "Laporan berhasil dikirim ke Discord.", 3.2)
						end
					else
						showToast("error", "Gagal Kirim Webhook", "Cek koneksi atau URL webhook lu.", 3.5)
					end
				end

				if not roundActive then
					roundStartTime = os.clock()
				end
			end)

			if not ok then
				warnLog("Error saat memproses round selesai:", err)
			end
			processingRoundEnd = false
		end)
	end

	-- // Inisialisasi: tunggu data awal siap
	for _ = 1, 6 do
		if not isAlive() then
			return
		end
		lastReportedStats = readStats()
		if lastReportedStats.level ~= nil and lastReportedStats.expCur ~= nil then
			break
		end
		task.wait(0.4)
	end
	if not isAlive() then
		return
	end

	-- // Init Timer GUI langsung saat startup
	createTimerGui()
	local initState = readRoundState()
	updateTimerGui(initState)

	if initState.inRound then
		roundActive = true
		roundStartTime = os.clock()
	end

	if isReExecute then
		showToast("reload", "Evade Tracker v5.2 Reload", "Timer Pill & Direct API aktif.", 4.0)
	else
		showToast("active", "Evade Tracker v5.2 Aktif", "Timer Pill & Direct API siap.", 4.0)
	end

	if CONFIG.TestOnStart then
		task.spawn(function()
			local ok = sendWebhook(lastReportedStats, nil, true, nil, 0, initState.inRound)
			if not ok then
				showToast("error", "Webhook Gagal Terhubung", "Cek URL getgenv().EvadeWebhook.", 4.0)
			end
		end)
	end

	-- // Main Loop (Timer GUI tiap 0.5s, Reward Watcher tiap 1.0s)
	task.spawn(function()
		local step = math.clamp(CONFIG.TimerUpdateInterval, 0.25, 1.0)
		while isAlive() do
			local st = readRoundState()
			updateTimerGui(st)

			local now = os.clock()
			if st.inRound then
				notInRoundTime = 0
				if not roundActive then
					roundActive = true
					roundStartTime = now
					log("Round mulai (" .. st.src .. ")")
				end
			elseif roundActive then
				notInRoundTime = notInRoundTime + step
				if st.isIntermission or notInRoundTime >= 2.0 then
					roundActive = false
					notInRoundTime = 0
					triggerRoundEnded(st.src, not st.isIntermission)
				end
			elseif (now - lastWatcherTick) >= 1.0 then
				lastWatcherTick = now
				if not processingRoundEnd
					and (now - lastSentTime) >= CONFIG.CooldownSeconds
					and (now - roundStartTime) >= CONFIG.MinRoundSeconds
				then
					local nowStats = readStats()
					local d = computeDelta(lastReportedStats, nowStats)
					local survUp = (d.survivals ~= nil and d.survivals > 0)
					local expAndCashUp = (d.tokens ~= nil and d.tokens > 0) and (d.leveledUp or (d.exp ~= nil and d.exp > 0))
					if survUp or expAndCashUp then
						triggerRoundEnded("Reward Watcher", false)
					end
				end
			end

			if CONFIG.DebugMode then
				log("PHASE:", st.phase, "| sec:", tostring(st.timerSec), "| src:", st.src)
			end

			task.wait(step)
		end
	end)

	log("Aktif (v5.2 — Direct UserData API + Phase Timer GUI). Menunggu round selesai...")
end, function(err)
	return debug.traceback(tostring(err), 2)
end)

if not okBoot then
	warnLog("Gagal startup:", bootErr)
	pcall(state.cleanup)
end
