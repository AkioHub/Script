-- // Evade Winter Event 2026 — Round Webhook Notifier + Smart Phase Timer + Shader FX (v5.4)
-- // Direct API : ReplicatedStorage.Client.Services.UserData (Progression, Currency, Counters, Event, Multipliers)
-- // Fix v5.4   : Kunci Shared.Popups.Vote(Active).Countdown.Remaining sebagai live timer saat RoundTimer hidden/0:00
-- //              Blokir ServerGameTime, Fallen (0:59), Rewards (3:00/2:38/0:41), Event timer, & hidden fallback
-- // Keep v5.3  : Glassmorphism Shader Pack (Pantulan Lantai/Langit, Mirror Avatar, Sky, Cuaca, Waktu, DOF Blur)
-- // Keep v5.1+ : Stars/Tickets anti-zero fix, Auto Re-Execute, DisplayName Mask, Toast Notif, Full Restore
-- // GitHub-Safe: Webhook URL diambil dari getgenv().EvadeWebhook

local env = (type(getgenv) == "function" and getgenv()) or _G
local STATE_KEY = "_EvadeWebhookState"
local RUN_ID_KEY = "_EvadeWebhookRunId"

local userCfg = (type(env.EvadeWebhookConfig) == "table" and env.EvadeWebhookConfig) or {}

-- // RE-EXECUTE: Hentikan & bersihkan instance lama (support v3.0 - v5.4)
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
	version = "5.4",
	startedAt = os.clock(),
	connections = {},
	toastGui = nil,
	timerGui = nil,
	shaderGui = nil,
	restoreShader = nil,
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
	if type(state.restoreShader) == "function" then
		pcall(state.restoreShader)
		state.restoreShader = nil
	end
	for _, conn in ipairs(state.connections) do
		pcall(function()
			conn:Disconnect()
		end)
	end
	table.clear(state.connections)
	if state.toastGui then
		pcall(function() state.toastGui:Destroy() end)
		state.toastGui = nil
	end
	if state.timerGui then
		pcall(function() state.timerGui:Destroy() end)
		state.timerGui = nil
	end
	if state.shaderGui then
		pcall(function() state.shaderGui:Destroy() end)
		state.shaderGui = nil
	end
	if env[STATE_KEY] == state then
		env[STATE_KEY] = nil
	end
	log("Instance lama (run #" .. tostring(myRunId) .. ") dihentikan & dibersihkan.")
end

env._EvadeWebhookCleanup = state.cleanup

if isReExecute then
	log("Re-execute terdeteksi -> reload v5.4 (run #" .. tostring(myRunId) .. ")...")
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
	local RunService = game:GetService("RunService")
	local Lighting = game:GetService("Lighting")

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
	local userShader = (type(userCfg.Shader) == "table" and userCfg.Shader) or {}
	local CONFIG = {
		WebhookURL = userCfg.WebhookURL or env.EvadeWebhook or "",
		TestOnStart = (userCfg.TestOnStart ~= false),
		ShowGameNotif = (userCfg.ShowGameNotif ~= false),
		ShowTimerGui = (userCfg.ShowTimerGui ~= false),
		ShowShaderBtn = (userCfg.ShowShaderBtn ~= false),
		TimerUpdateInterval = tonumber(userCfg.TimerUpdateInterval) or 0.5,
		DebugMode = (userCfg.DebugMode == true),
		CooldownSeconds = tonumber(userCfg.CooldownSeconds) or 20,
		MinRoundSeconds = tonumber(userCfg.MinRoundSeconds) or 15,
		RewardWaitSeconds = tonumber(userCfg.RewardWaitSeconds) or 2.5,
		ExpGraceSeconds = tonumber(userCfg.ExpGraceSeconds) or 3.5,
		MaskStyle = userCfg.MaskStyle or "edge",            -- "edge" | "half" | "full"
		EventCurrency = userCfg.EventCurrency or "Tickets", -- "Tickets" | "Points"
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
		Shader = {
			AutoEnable = (userShader.AutoEnable == true),
			FloorGloss = userShader.FloorGloss or "Kaca",    -- "Off" | "Halus" | "Kaca" | "Cermin"
			AvatarMirror = (userShader.AvatarMirror ~= false),
			SkyPreset = userShader.SkyPreset or "Cerah",     -- "Asli" | "Cerah" | "Senja" | "Malam" | "Salju" | "Mendung"
			Weather = userShader.Weather or "Cerah",         -- "Cerah" | "Hujan" | "Badai" | "Salju" | "Kabut"
			BlurLevel = userShader.BlurLevel or "Sedang",    -- "Off" | "Halus" | "Sedang" | "Kuat"
			ClockTime = tonumber(userShader.ClockTime) or 14.5,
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

	-- // Locked UI Paths (Evade v51.2.6 + Verified TimerDebug Paths)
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

		-- Round State & Official Timers
		IntermissionAbout = { "Menu", "IntermissionTimer", "RoundTimer", "About" },
		IntermissionTimer = { "Menu", "IntermissionTimer", "RoundTimer", "Timer" },
		SpectateAbout = { "Menu", "Views", "Spectate", "Top", "RoundTimer", "About" },
		SpectateTimer = { "Menu", "Views", "Spectate", "Top", "RoundTimer", "Timer" },
		HudRoundAbout = { "GameHud", "Round", "RoundTimer", "RoundTimer", "About" },
		HudRoundTimer = { "GameHud", "Round", "RoundTimer", "RoundTimer", "Timer" },
		HudIngameTimer = { "GameHud", "Round", "RoundTimer", "IngameRoundTimer", "Timer" },
		NormalRoundTitle = { "GameHud", "Round", "NormalRound", "Title" },
		SpecialRoundTitle = { "GameHud", "Round", "SpecialRound", "Title" },

		-- Live Server-Synced Countdown (terbukti aktif ticking di TimerDebug walau [H])
		VoteActiveRemaining = { "Shared", "Popups", "VoteActive", "Top", "Countdown", "Remaining" },
		VoteRemaining = { "Shared", "Popups", "Vote", "Countdown", "Remaining" },
		VoteActiveText = { "Shared", "Popups", "VoteActive", "Top", "Countdown", "TextLabel" },
		VoteText = { "Shared", "Popups", "Vote", "Countdown", "TextLabel" },
	}

	local lastSentTime = 0
	local roundActive = false
	local roundStartTime = os.clock()
	local notInRoundTime = 0
	local processingRoundEnd = false
	local lastReportedStats = nil
	local lastKnownTickets = nil
	local lastWatcherTick = 0

	-- Smart timer cache & live tracker
	local cachedRoundTimerLbl = nil
	local cachedInterTimerLbl = nil
	local lastTimerScanAt = 0
	local voteTrack = {
		lastSec = nil,
		lastChangeAt = 0,
		everTicked = false,
	}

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

	local function getHttpRequest()
		return request
			or http_request
			or (http and http.request)
			or (syn and syn.request)
			or (fluxus and fluxus.request)
	end

	-- // Palet Minimalis Dark Glassmorphism (Monochrome / Space Gray)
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

	-- // Helper Mount ScreenGui Aman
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

	-- // In-Game Toast Notification
	local function ensureToastGui()
		if state.toastGui and state.toastGui.Parent then
			return state.toastGui
		end
		local gui = Instance.new("ScreenGui")
		gui.Name = "EvadeWebhookToastUI"
		gui.ResetOnSpawn = false
		gui.IgnoreGuiInset = true
		gui.DisplayOrder = 1001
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

				Instance.new("UICorner", card).CornerRadius = UDim.new(0, 14)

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
				Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)

				local badge = Instance.new("Frame")
				badge.AnchorPoint = Vector2.new(1, 0.5)
				badge.Size = UDim2.new(0, 42, 0, 20)
				badge.Position = UDim2.new(1, -12, 0.5, 0)
				badge.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
				badge.BackgroundTransparency = 1
				badge.BorderSizePixel = 0
				badge.Parent = card
				Instance.new("UICorner", badge).CornerRadius = UDim.new(0, 6)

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

	local function getShortPath(obj)
		if not obj then
			return "nil"
		end
		local parts = {}
		local cur = obj
		while cur and cur ~= PlayerGui and cur ~= game do
			table.insert(parts, 1, cur.Name)
			cur = cur.Parent
		end
		return table.concat(parts, ".")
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

	local function parseTimerSeconds(raw, allowBareNumber)
		if type(raw) ~= "string" then
			return nil
		end
		local clean = stripRichText(raw)
		if clean == "" then
			return nil
		end
		local h, m, s = clean:match("(%d+):(%d+):(%d+)")
		if h then
			local tot = tonumber(h) * 3600 + tonumber(m) * 60 + tonumber(s)
			if tot and tot <= 3600 then
				return tot
			end
		end
		local m2, s2 = clean:match("(%d+):(%d+)")
		if m2 then
			local tot = tonumber(m2) * 60 + tonumber(s2)
			if tot and tonumber(s2) < 60 and tot <= 3600 then
				return tot
			end
		end
		local m3, s3 = clean:match("(%d+)%s*[mM]%s*(%d+)%s*[sS]?")
		if m3 then
			return tonumber(m3) * 60 + tonumber(s3)
		end
		local sWithUnit = clean:match("^%s*(%d+%.?%d*)%s*[sS]%s*$")
		if sWithUnit then
			local n = tonumber(sWithUnit)
			if n and n <= 3600 then
				return math.floor(n + 0.5)
			end
		end
		if allowBareNumber then
			local sOnly = clean:match("^%s*(%d+)%s*$")
			if sOnly then
				local n = tonumber(sOnly)
				if n and n <= 900 then
					return n
				end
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
				if ok and type(v) == "number" then s.tokens = math.floor(v + 0.5) end
			end
			if s.points == nil then
				local ok, v = callMod(curr, "Balance", "Points")
				if ok and type(v) == "number" then s.points = math.floor(v + 0.5) end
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

		local cnt = MODS.Counters
		if cnt then
			local okAll, cntTbl = callMod(cnt, "All")
			if okAll and type(cntTbl) == "table" then
				s.survivals = lookupCI(cntTbl, { "Survivals", "Survival" })
				s.streak = lookupCI(cntTbl, { "Streak", "WinStreak", "SurvivalStreak" })
			end
		end

		if MODS.Event then
			local okT, tier = callMod(MODS.Event, "GetProgressTier")
			if okT and type(tier) == "number" then s.eventTier = tier end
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
				if type(mTbl.Experience) == "table" and type(mTbl.Experience.total) == "number" then s.expMult = mTbl.Experience.total end
				if type(mTbl.Tokens) == "table" and type(mTbl.Tokens.total) == "number" then s.tokensMult = mTbl.Tokens.total end
			end
		end

		if s.expCur == nil or s.expMax == nil then
			local c, m = parseExpPair(getText(PATHS.Experience))
			if s.expCur == nil and c ~= nil then s.expCur = c end
			if s.expMax == nil and m ~= nil then s.expMax = m end
		end
		if s.level == nil then s.level = parseNumber(getText(PATHS.Level)) end
		if s.tokens == nil then s.tokens = parseNumber(getText(PATHS.Tokens, PATHS.TokensFallback)) end
		if s.points == nil then s.points = parseNumber(getText(PATHS.Points, PATHS.PointsFallback)) end

		local uiTickets = parseNumber(getText(PATHS.Tickets))
		if s.tickets == nil or (s.tickets == 0 and uiTickets ~= nil and uiTickets > 0) then
			s.tickets = uiTickets
		end
		if s.tickets == 0 and lastKnownTickets and lastKnownTickets > 0 and uiTickets == nil then
			s.tickets = lastKnownTickets
		elseif s.tickets ~= nil then
			lastKnownTickets = s.tickets
		end

		if s.vouchers == nil then s.vouchers = parseNumber(getText(PATHS.Vouchers)) end
		if s.survivals == nil then s.survivals = parseNumber(getText(PATHS.Survivals)) end
		if s.streak == nil then s.streak = parseNumber(getText(PATHS.Streak)) end

		local verRaw = getText(PATHS.Version)
		s.version = verRaw and (verRaw:match("([%d%.]+)") or verRaw) or nil

		return s
	end

	local function computeDelta(before, after)
		local d = {
			exp = nil, tokens = nil, points = nil, tickets = nil, survivals = nil,
			prevLevel = before and before.level or nil, leveledUp = false,
		}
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
			if before.expCur ~= nil and after.expCur ~= nil then
				d.exp = (before.expMax - before.expCur) + after.expCur
			end
		elseif before.expCur ~= nil and after.expCur ~= nil then
			d.exp = after.expCur - before.expCur
		end
		return d
	end

	local function hasAnyChange(before, after)
		if not before or not after then return false end
		return (before.level ~= nil and after.level ~= nil and after.level ~= before.level)
			or (before.expCur ~= nil and after.expCur ~= nil and after.expCur ~= before.expCur)
			or (before.tokens ~= nil and after.tokens ~= nil and after.tokens ~= before.tokens)
			or (before.tickets ~= nil and after.tickets ~= nil and after.tickets ~= before.tickets)
			or (before.points ~= nil and after.points ~= nil and after.points ~= before.points)
			or (before.survivals ~= nil and after.survivals ~= nil and after.survivals ~= before.survivals)
	end

	local function hasAnyPositiveDelta(d)
		if not d then return false end
		return d.leveledUp
			or (d.exp ~= nil and d.exp > 0)
			or (d.tokens ~= nil and d.tokens > 0)
			or (d.tickets ~= nil and d.tickets > 0)
			or (d.points ~= nil and d.points > 0)
			or (d.survivals ~= nil and d.survivals > 0)
	end

	-- // Strict Smart Timer Helpers (v5.4: Berdasarkan hasil TimerDebug)
	local IGNORE_TIMER_PATH = {
		"evadephasetimerui", "evadewebhooktoastui", "evadeshaderpanelui",
		"chat", "leaderboard", "rewards", "overview", "safespot",
		"fallen", "downed", "respawn", "specialround",
		"shop", "inventory", "eventpage", "homepage",
		"missionspage", "medalpage", "settings", "toast", "touchgui",
		"cooldown", "ability", "perk", "item", "deploy", "spawn",
		"boost", "revive", "vote", "cola", "emote",
	}

	local IGNORE_TIMER_WORDS = {
		"/", "%", "$", "xp", "exp", "lvl", "lv.", "hp", "fps", "ping", "stud", "ends in",
	}

	local function isBadTimerPath(lowerPath, phase)
		if phase ~= "INTERMISSION" and lowerPath:find("intermission", 1, true) then
			return true
		end
		for _, b in ipairs(IGNORE_TIMER_PATH) do
			if lowerPath:find(b, 1, true) then
				return true
			end
		end
		return false
	end

	local function extractTimerFromNode(node)
		if not node or not node.Parent then
			return nil, nil
		end
		if node:IsA("TextLabel") or node:IsA("TextButton") then
			local sec = parseTimerSeconds(node.Text, false)
			if sec ~= nil then
				return sec, node
			end
			return nil, nil
		end
		for _, d in ipairs(node:GetDescendants()) do
			if d:IsA("TextLabel") or d:IsA("TextButton") then
				local sec = parseTimerSeconds(d.Text, false)
				if sec and sec > 0 then
					return sec, d
				end
			end
		end
		return nil, nil
	end

	-- Hanya menerima node yang benar-benar visible (tanpa hidden fallback!)
	local function pickVisibleTimerNodes(...)
		local nodes = { ... }
		for i = 1, #nodes do
			local node = nodes[i]
			if node and isVisibleNow(node) then
				local sec, lbl = extractTimerFromNode(node)
				if sec and sec > 0 then
					return sec, lbl
				end
			end
		end
		for i = 1, #nodes do
			local node = nodes[i]
			if node and isVisibleNow(node) then
				local sec, lbl = extractTimerFromNode(node)
				if sec ~= nil then
					return sec, lbl
				end
			end
		end
		return nil, nil
	end

	-- Baca live countdown server-synced dari Shared.Popups.Vote(Active).Countdown.Remaining
	-- Terbukti di TimerDebug turun real-time (147s -> 144s -> 143s) meski [H]
	local function readVoteRemainingTimer(maxAllowed)
		local activeLbl = getTextLabel(PATHS.VoteActiveRemaining)
		local voteLbl = getTextLabel(PATHS.VoteRemaining)
		local chosenLbl = nil
		local chosenSrc = nil
		local sec = nil

		if activeLbl and isVisibleNow(activeLbl) then
			local s = parseTimerSeconds(activeLbl.Text, false)
			if s and s > 0 and s <= maxAllowed then
				sec, chosenLbl, chosenSrc = s, activeLbl, "VoteActive.Remaining"
			end
		end
		if sec == nil and voteLbl and isVisibleNow(voteLbl) then
			local s = parseTimerSeconds(voteLbl.Text, false)
			if s and s > 0 and s <= maxAllowed then
				sec, chosenLbl, chosenSrc = s, voteLbl, "Vote.Remaining"
			end
		end
		if sec == nil and activeLbl then
			local s = parseTimerSeconds(activeLbl.Text, false)
			if s and s > 0 and s <= maxAllowed then
				sec, chosenLbl, chosenSrc = s, activeLbl, "VoteActive.Remaining[H]"
			end
		end
		if sec == nil and voteLbl then
			local s = parseTimerSeconds(voteLbl.Text, false)
			if s and s > 0 and s <= maxAllowed then
				sec, chosenLbl, chosenSrc = s, voteLbl, "Vote.Remaining[H]"
			end
		end

		if sec ~= nil then
			local now = os.clock()
			if voteTrack.lastSec ~= nil and sec ~= voteTrack.lastSec then
				voteTrack.everTicked = true
				voteTrack.lastChangeAt = now
			elseif voteTrack.lastSec == nil then
				voteTrack.lastChangeAt = now
			end
			voteTrack.lastSec = sec
			return sec, chosenSrc, chosenLbl
		end
		return nil, nil, nil
	end

	local function scanGuiForTimer(phase)
		local containers = {}
		local gh = PlayerGui:FindFirstChild("GameHud")
		local gm = PlayerGui:FindFirstChild("Game")
		local mn = PlayerGui:FindFirstChild("Menu")
		local sp = mn and mn:FindFirstChild("Views") and mn.Views:FindFirstChild("Spectate")
		local im = mn and mn:FindFirstChild("IntermissionTimer")

		if phase == "INTERMISSION" then
			if im then table.insert(containers, im) end
			if gh and gh:FindFirstChild("Round") then table.insert(containers, gh.Round) end
			if sp then table.insert(containers, sp) end
		else
			if gh and gh:FindFirstChild("Round") then table.insert(containers, gh.Round) end
			if gh then table.insert(containers, gh) end
			if gm then table.insert(containers, gm) end
			if sp then table.insert(containers, sp) end
		end

		local bestLbl, bestSec, bestScore = nil, nil, -1
		local seen = {}

		for _, cont in ipairs(containers) do
			local okD, descs = pcall(function() return cont:GetDescendants() end)
			if okD and descs then
				for _, obj in ipairs(descs) do
					if not seen[obj] and (obj:IsA("TextLabel") or obj:IsA("TextButton")) and isVisibleNow(obj) then
						seen[obj] = true
						local raw = stripRichText(obj.Text)
						if #raw > 0 and #raw <= 24 then
							local lowerRaw = raw:lower()
							local badTxt = false
							for _, w in ipairs(IGNORE_TIMER_WORDS) do
								if lowerRaw:find(w, 1, true) then
									badTxt = true
									break
								end
							end
							if not badTxt then
								local spath = getShortPath(obj):lower()
								if not isBadTimerPath(spath, phase) then
									local oName = obj.Name:lower()
									local pName = (obj.Parent and obj.Parent.Name or ""):lower()
									local exactTimerName = (oName == "timer" or oName == "timeleft" or oName == "roundtimer")
									local sec = parseTimerSeconds(raw, exactTimerName)
									if sec and sec > 0 and sec <= 1200 then
										local score = 100
										if raw:find(":", 1, true) then score = score + 60 end
										if spath:find("ingameround", 1, true) then score = score + 50 end
										if spath:find("roundtimer", 1, true) then score = score + 40 end
										if pName:find("timer", 1, true) or oName:find("timer", 1, true) then score = score + 25 end
										if phase ~= "INTERMISSION" and sec >= 30 then score = score + 25 end
										if score > bestScore then
											bestScore = score
											bestLbl = obj
											bestSec = sec
										end
									end
								end
							end
						end
					end
				end
			end
		end

		return bestSec, bestLbl
	end

	local function checkTimerNumericValue(keyName, val, phase)
		if type(val) ~= "number" then
			return nil
		end
		local kl = tostring(keyName):lower()
		local wanted = kl:find("timer", 1, true) or kl:find("timeleft", 1, true)
			or kl:find("roundtime", 1, true) or kl:find("remaining", 1, true)
			or kl:find("roundend", 1, true)
		if not wanted then
			return nil
		end
		for _, bad in ipairs({
			"servergametime", "gametime", "elapsed", "uptime",
			"event", "week", "season", "daily", "shop", "xp", "boost", "streak",
			"spawn", "prep", "grace", "delay", "cooldown", "vote", "revive", "nextbot",
		}) do
			if kl:find(bad, 1, true) then
				return nil
			end
		end
		if phase ~= "INTERMISSION" and kl:find("intermission", 1, true) then
			return nil
		end
		if val > 1700000000 then
			local okT, serverNow = pcall(function() return workspace:GetServerTimeNow() end)
			local rem = val - (okT and serverNow or os.time())
			if rem > 0 and rem <= 1200 then
				return math.floor(rem + 0.5)
			end
		elseif val > 0 and val <= 1200 then
			return math.floor(val + 0.5)
		end
		return nil
	end

	local function scanDataTimerFallback(phase)
		local roots = { workspace, ReplicatedStorage }
		local wsGame = workspace:FindFirstChild("Game")
		if wsGame then
			table.insert(roots, wsGame)
			local stats = wsGame:FindFirstChild("Stats")
			if stats then table.insert(roots, stats) end
		end
		for _, r in ipairs(roots) do
			local okA, attrs = pcall(function() return r:GetAttributes() end)
			if okA and attrs then
				for k, v in pairs(attrs) do
					local sec = checkTimerNumericValue(k, v, phase)
					if sec then
						return sec, "Attr:" .. r.Name .. "." .. tostring(k)
					end
				end
			end
			if r ~= workspace and r ~= ReplicatedStorage then
				for _, ch in ipairs(r:GetChildren()) do
					if ch:IsA("NumberValue") or ch:IsA("IntValue") then
						local sec = checkTimerNumericValue(ch.Name, ch.Value, phase)
						if sec then return sec, "Val:" .. ch.Name end
					elseif ch:IsA("StringValue") then
						local kl = ch.Name:lower()
						if (kl:find("timer", 1, true) or kl:find("roundtime", 1, true))
							and not kl:find("servergametime", 1, true)
							and not (phase ~= "INTERMISSION" and kl:find("intermission", 1, true))
						then
							local sec = parseTimerSeconds(ch.Value, false)
							if sec and sec > 0 and sec <= 1200 then
								return sec, "StrVal:" .. ch.Name
							end
						end
					end
				end
			end
		end
		return nil, nil
	end

	-- // Deteksi Status Round + Sisa Waktu Akurat (v5.4)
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

		local hudAboutUpper = hudAbout and string.upper(stripRichText(hudAbout.Text)) or ""
		local specAboutUpper = specAbout and string.upper(stripRichText(specAbout.Text)) or ""
		local interAboutUpper = interAbout and string.upper(stripRichText(interAbout.Text)) or ""

		local isIntermission = false
		local interSrc = nil

		if interAbout and isVisibleNow(interAbout) and interAboutUpper:find("INTERMISSION", 1, true) then
			isIntermission, interSrc = true, "Menu.IntermissionTimer"
		elseif hudAbout and isVisibleNow(hudAbout) and hudAboutUpper:find("INTERMISSION", 1, true) then
			isIntermission, interSrc = true, "GameHud.RoundTimer"
		elseif specAbout and isVisibleNow(specAbout) and specAboutUpper:find("INTERMISSION", 1, true) then
			isIntermission, interSrc = true, "Spectate.RoundTimer"
		elseif interTimer and isVisibleNow(interTimer) then
			local sec = extractTimerFromNode(interTimer)
			if sec and sec > 0 then
				isIntermission, interSrc = true, "Menu.IntermissionTimer.Timer"
			end
		end

		local validHudTimer = (not hudAboutUpper:find("INTERMISSION", 1, true)) and hudTimer or nil
		local validSpecTimer = (not specAboutUpper:find("INTERMISSION", 1, true)) and specTimer or nil

		local inRound = false
		local isSpecial = false
		local roundSrc = nil

		if not isIntermission then
			if specAbout and isVisibleNow(specAbout) and (specAboutUpper:find("ROUND ACTIVE", 1, true) or specAboutUpper:find("SPECIAL ROUND", 1, true)) then
				inRound = true
				isSpecial = (specAboutUpper:find("SPECIAL ROUND", 1, true) ~= nil)
				roundSrc = "Spectate.RoundTimer"
			elseif ingameTimer and isVisibleNow(ingameTimer) and (extractTimerFromNode(ingameTimer) or 0) > 0 then
				inRound = true
				roundSrc = "GameHud.IngameRoundTimer"
			elseif validHudTimer and isVisibleNow(validHudTimer) and (extractTimerFromNode(validHudTimer) or 0) > 0 then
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

		local phase = "IDLE"
		local timerSec = nil
		local timerSrc = nil

		if isIntermission then
			phase = "INTERMISSION"
			local lbl
			timerSec, lbl = pickVisibleTimerNodes(interTimer, hudTimer, specTimer)
			if lbl then timerSrc = getShortPath(lbl) end
			if (timerSec == nil or timerSec <= 0) and cachedInterTimerLbl and isVisibleNow(cachedInterTimerLbl) then
				local cs = parseTimerSeconds(cachedInterTimerLbl.Text, false)
				if cs and cs > 0 and cs <= 1200 then
					timerSec = cs
					timerSrc = "Cache:" .. getShortPath(cachedInterTimerLbl)
				end
			end
			if timerSec == nil or timerSec <= 0 then
				local vs, vsrc = readVoteRemainingTimer(60)
				if vs then
					timerSec, timerSrc = vs, vsrc
				end
			end
		elseif inRound then
			phase = isSpecial and "SPECIAL" or "ROUND"
			local lbl
			-- 1. Priority utama: label resmi yang visible & bukan INTERMISSION
			timerSec, lbl = pickVisibleTimerNodes(ingameTimer, validHudTimer, validSpecTimer)
			if lbl then timerSrc = getShortPath(lbl) end
			-- 2. Cache label visible sebelumnya (tanpa jebakan hidden)
			if (timerSec == nil or timerSec <= 0) and cachedRoundTimerLbl and isVisibleNow(cachedRoundTimerLbl) then
				local cs = parseTimerSeconds(cachedRoundTimerLbl.Text, false)
				if cs and cs > 0 and cs <= 1200 then
					timerSec = cs
					timerSrc = "Cache:" .. getShortPath(cachedRoundTimerLbl)
				end
			end
			-- 3. Priority kunci dari TimerDebug: Shared.Popups.Vote(Active).Countdown.Remaining
			if timerSec == nil or timerSec <= 0 then
				local vs, vsrc = readVoteRemainingTimer(600)
				if vs then
					timerSec, timerSrc = vs, vsrc
				end
			end
		end

		-- 4. Fallback scan ketat (visible only + abaikan semua jebakan & ServerGameTime)
		if phase ~= "IDLE" and (timerSec == nil or timerSec <= 0) then
			local now = os.clock()
			if (now - lastTimerScanAt) >= 2.0 then
				lastTimerScanAt = now
				local gs, gl = scanGuiForTimer(phase)
				if gs and gl then
					timerSec = gs
					timerSrc = "Scan:" .. getShortPath(gl)
					if phase == "INTERMISSION" then
						cachedInterTimerLbl = gl
					else
						cachedRoundTimerLbl = gl
					end
				else
					local ds, dsrc = scanDataTimerFallback(phase)
					if ds then
						timerSec = ds
						timerSrc = dsrc
					end
				end
			end
		end

		local inHome = (homeGui and homeGui:IsA("ScreenGui") and homeGui.Enabled) == true

		return {
			phase = phase,
			inRound = inRound,
			isIntermission = isIntermission,
			isSpecial = isSpecial,
			inHome = inHome,
			timerSec = timerSec,
			timerSrc = timerSrc,
			src = roundSrc or interSrc or (inHome and "HomePage" or "Idle"),
		}
	end

	-- =========================================================================
	-- // SHADER FX ENGINE (Pantulan Lantai/Langit, Mirror Avatar, Sky, Cuaca, Waktu, DOF)
	-- =========================================================================
	local FLOOR_PRESETS = {
		Off    = { refl = 0,    mat = nil,                         ltm = 0 },
		Halus  = { refl = 0.24, mat = nil,                         ltm = 0.14 },
		Kaca   = { refl = 0.45, mat = Enum.Material.SmoothPlastic, ltm = 0.22 },
		Cermin = { refl = 0.72, mat = Enum.Material.SmoothPlastic, ltm = 0.30 },
	}

	local SKY_PRESETS = {
		Asli = nil,
		Cerah = {
			brightness = 2.6,
			ambient = Color3.fromRGB(115, 130, 152),
			outdoor = Color3.fromRGB(145, 168, 198),
			topShift = Color3.fromRGB(230, 240, 255),
			botShift = Color3.fromRGB(170, 190, 210),
			envDiff = 1.0,
			envSpec = 1.0,
			exposure = 0.12,
			atmColor = Color3.fromRGB(185, 212, 245),
			atmDecay = Color3.fromRGB(130, 165, 215),
			atmDensity = 0.26,
			atmHaze = 0.85,
			atmGlare = 0.25,
			cloudCover = 0.42,
			cloudDensity = 0.55,
			cloudColor = Color3.fromRGB(248, 250, 255),
			stars = 200,
			sunSize = 18,
			moonSize = 10,
			ccSat = 0.12,
			ccCon = 0.08,
			ccTint = Color3.fromRGB(255, 255, 255),
			bloomInt = 0.35,
		},
		Senja = {
			brightness = 2.1,
			ambient = Color3.fromRGB(128, 92, 86),
			outdoor = Color3.fromRGB(168, 114, 92),
			topShift = Color3.fromRGB(255, 192, 135),
			botShift = Color3.fromRGB(120, 88, 98),
			envDiff = 1.0,
			envSpec = 1.0,
			exposure = 0.15,
			atmColor = Color3.fromRGB(248, 168, 116),
			atmDecay = Color3.fromRGB(150, 92, 115),
			atmDensity = 0.36,
			atmHaze = 1.65,
			atmGlare = 0.65,
			cloudCover = 0.56,
			cloudDensity = 0.65,
			cloudColor = Color3.fromRGB(255, 200, 165),
			stars = 500,
			sunSize = 26,
			moonSize = 10,
			ccSat = 0.18,
			ccCon = 0.10,
			ccTint = Color3.fromRGB(255, 232, 214),
			bloomInt = 0.55,
		},
		Malam = {
			brightness = 1.25,
			ambient = Color3.fromRGB(54, 62, 82),
			outdoor = Color3.fromRGB(72, 84, 114),
			topShift = Color3.fromRGB(128, 152, 205),
			botShift = Color3.fromRGB(45, 52, 72),
			envDiff = 0.85,
			envSpec = 1.0,
			exposure = 0.18,
			atmColor = Color3.fromRGB(64, 82, 122),
			atmDecay = Color3.fromRGB(32, 42, 68),
			atmDensity = 0.34,
			atmHaze = 1.20,
			atmGlare = 0.10,
			cloudCover = 0.35,
			cloudDensity = 0.48,
			cloudColor = Color3.fromRGB(125, 140, 175),
			stars = 3500,
			sunSize = 12,
			moonSize = 18,
			ccSat = -0.04,
			ccCon = 0.14,
			ccTint = Color3.fromRGB(220, 230, 255),
			bloomInt = 0.48,
		},
		Salju = {
			brightness = 2.4,
			ambient = Color3.fromRGB(126, 138, 156),
			outdoor = Color3.fromRGB(165, 182, 204),
			topShift = Color3.fromRGB(232, 244, 255),
			botShift = Color3.fromRGB(158, 178, 200),
			envDiff = 1.0,
			envSpec = 1.0,
			exposure = 0.10,
			atmColor = Color3.fromRGB(205, 222, 240),
			atmDecay = Color3.fromRGB(150, 174, 205),
			atmDensity = 0.42,
			atmHaze = 1.75,
			atmGlare = 0.18,
			cloudCover = 0.72,
			cloudDensity = 0.72,
			cloudColor = Color3.fromRGB(238, 244, 252),
			stars = 0,
			sunSize = 16,
			moonSize = 12,
			ccSat = -0.10,
			ccCon = 0.06,
			ccTint = Color3.fromRGB(238, 246, 255),
			bloomInt = 0.42,
		},
		Mendung = {
			brightness = 1.55,
			ambient = Color3.fromRGB(92, 98, 108),
			outdoor = Color3.fromRGB(115, 122, 134),
			topShift = Color3.fromRGB(185, 192, 205),
			botShift = Color3.fromRGB(108, 114, 124),
			envDiff = 0.90,
			envSpec = 0.95,
			exposure = -0.04,
			atmColor = Color3.fromRGB(142, 150, 162),
			atmDecay = Color3.fromRGB(98, 106, 120),
			atmDensity = 0.46,
			atmHaze = 2.05,
			atmGlare = 0.05,
			cloudCover = 0.88,
			cloudDensity = 0.86,
			cloudColor = Color3.fromRGB(168, 174, 184),
			stars = 0,
			sunSize = 10,
			moonSize = 10,
			ccSat = -0.22,
			ccCon = 0.09,
			ccTint = Color3.fromRGB(236, 240, 245),
			bloomInt = 0.22,
		},
	}

	local BLUR_PRESETS = {
		Off    = { far = 0,    focus = 45, radius = 35, atmAdd = 0 },
		Halus  = { far = 0.30, focus = 38, radius = 34, atmAdd = 0.06 },
		Sedang = { far = 0.60, focus = 30, radius = 26, atmAdd = 0.14 },
		Kuat   = { far = 0.88, focus = 22, radius = 18, atmAdd = 0.24 },
	}

	local shader = {
		enabled = CONFIG.Shader.AutoEnable,
		floorGloss = FLOOR_PRESETS[CONFIG.Shader.FloorGloss] and CONFIG.Shader.FloorGloss or "Kaca",
		avatarMirror = CONFIG.Shader.AvatarMirror,
		skyPreset = (CONFIG.Shader.SkyPreset == "Asli" or SKY_PRESETS[CONFIG.Shader.SkyPreset]) and CONFIG.Shader.SkyPreset or "Cerah",
		weather = CONFIG.Shader.Weather or "Cerah",
		blurLevel = BLUR_PRESETS[CONFIG.Shader.BlurLevel] and CONFIG.Shader.BlurLevel or "Sedang",
		clockTime = math.clamp(CONFIG.Shader.ClockTime or 14.5, 0, 23.99),

		backup = nil,
		fxOwned = {},
		origDofEnabled = {},
		origCcEnabled = {},
		origBloomEnabled = {},
		origAtm = nil,
		origSky = nil,
		origClouds = nil,
		modifiedFloors = {},
		renderConn = nil,
		weatherFolder = nil,
		weatherParts = {},
		weatherKind = "Cerah",
		mirrorFolder = nil,
		mirrorModel = nil,
		mirrorPairs = {},
		lastMirrorChar = nil,
		mirrorOpacity = 0.56,
		nextLightningAt = 0,
		lightningUntil = 0,
		baseExposure = 0,
	}

	local function captureShaderBackup()
		if shader.backup then return end
		local b = {}
		pcall(function() b.ClockTime = Lighting.ClockTime end)
		pcall(function() b.Brightness = Lighting.Brightness end)
		pcall(function() b.Ambient = Lighting.Ambient end)
		pcall(function() b.OutdoorAmbient = Lighting.OutdoorAmbient end)
		pcall(function() b.ColorShift_Top = Lighting.ColorShift_Top end)
		pcall(function() b.ColorShift_Bottom = Lighting.ColorShift_Bottom end)
		pcall(function() b.EnvironmentDiffuseScale = Lighting.EnvironmentDiffuseScale end)
		pcall(function() b.EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale end)
		pcall(function() b.ExposureCompensation = Lighting.ExposureCompensation end)
		pcall(function() b.GlobalShadows = Lighting.GlobalShadows end)
		pcall(function() b.ShadowSoftness = Lighting.ShadowSoftness end)
		pcall(function() b.FogColor = Lighting.FogColor end)
		pcall(function() b.FogStart = Lighting.FogStart end)
		pcall(function() b.FogEnd = Lighting.FogEnd end)
		shader.backup = b

		local atm = Lighting:FindFirstChildOfClass("Atmosphere")
		if atm and not atm.Name:match("^AkioShader_") then
			shader.origAtm = {
				inst = atm, Density = atm.Density, Offset = atm.Offset,
				Color = atm.Color, Decay = atm.Decay, Glare = atm.Glare, Haze = atm.Haze,
			}
		end

		local sky = Lighting:FindFirstChildOfClass("Sky")
		if sky then
			shader.origSky = {
				inst = sky, CelestialBodiesShown = sky.CelestialBodiesShown,
				StarCount = sky.StarCount, SunAngularSize = sky.SunAngularSize, MoonAngularSize = sky.MoonAngularSize,
			}
		end

		pcall(function()
			local cl = workspace.Terrain:FindFirstChildOfClass("Clouds")
			if cl and not cl.Name:match("^AkioShader_") then
				shader.origClouds = {
					inst = cl, Enabled = cl.Enabled, Cover = cl.Cover, Density = cl.Density, Color = cl.Color,
				}
			end
		end)

		for _, ch in ipairs(Lighting:GetChildren()) do
			if not ch.Name:match("^AkioShader_") then
				if ch:IsA("DepthOfFieldEffect") then
					shader.origDofEnabled[ch] = ch.Enabled
				elseif ch:IsA("ColorCorrectionEffect") then
					shader.origCcEnabled[ch] = ch.Enabled
				elseif ch:IsA("BloomEffect") then
					shader.origBloomEnabled[ch] = ch.Enabled
				end
			end
		end
	end

	local function getOrCreateFx(className, tagName, parent)
		parent = parent or Lighting
		local existing = shader.fxOwned[tagName]
		if existing and existing.Parent then return existing end
		local inst = Instance.new(className)
		inst.Name = tagName
		inst.Parent = parent
		shader.fxOwned[tagName] = inst
		return inst
	end

	local function destroyOwnedFx(tagName)
		local inst = shader.fxOwned[tagName]
		if inst then
			pcall(function() inst:Destroy() end)
			shader.fxOwned[tagName] = nil
		end
	end

	local function isCharacterOrEntity(obj)
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr.Character and obj:IsDescendantOf(plr.Character) then
				return true
			end
		end
		local cur = obj
		while cur and cur ~= workspace do
			local nl = cur.Name:lower()
			if nl == "nextbots" or nl == "bots" or nl == "npcs" or nl == "entities" or nl == "players" then
				return true
			end
			cur = cur.Parent
		end
		return false
	end

	local function isEligibleFloor(part)
		if not part or not part:IsA("BasePart") or part:IsA("Terrain") then return false end
		if not part.Anchored or part.Transparency >= 0.05 then return false end
		if shader.mirrorFolder and part:IsDescendantOf(shader.mirrorFolder) then return false end
		if shader.weatherFolder and part:IsDescendantOf(shader.weatherFolder) then return false end
		if workspace.CurrentCamera and part:IsDescendantOf(workspace.CurrentCamera) then return false end
		if isCharacterOrEntity(part) then return false end
		local sz = part.Size
		if sz.X >= 6 and sz.Z >= 6 and sz.Y <= 24 and sz.Y <= math.max(sz.X, sz.Z) * 0.72 then
			return true
		end
		return false
	end

	local function applyFloorToPart(part)
		if not isEligibleFloor(part) then return end
		if not shader.modifiedFloors[part] then
			shader.modifiedFloors[part] = {
				Reflectance = part.Reflectance,
				Material = part.Material,
				LTM = part.LocalTransparencyModifier,
			}
		end
		local gp = FLOOR_PRESETS[shader.floorGloss] or FLOOR_PRESETS.Off
		pcall(function()
			part.Reflectance = gp.refl
			if gp.mat then
				part.Material = gp.mat
			else
				part.Material = shader.modifiedFloors[part].Material
			end
			local targetLtm = gp.ltm
			if shader.avatarMirror and targetLtm < 0.24 then
				targetLtm = 0.24
			end
			part.LocalTransparencyModifier = targetLtm
		end)
	end

	local function restoreAllFloors()
		for part, orig in pairs(shader.modifiedFloors) do
			if part and part.Parent then
				pcall(function()
					part.Reflectance = orig.Reflectance
					part.Material = orig.Material
					part.LocalTransparencyModifier = orig.LTM
				end)
			end
		end
		table.clear(shader.modifiedFloors)
	end

	local function applyFloorsScan()
		if not shader.enabled or (shader.floorGloss == "Off" and not shader.avatarMirror) then
			restoreAllFloors()
			return
		end
		for part in pairs(shader.modifiedFloors) do
			if not part or not part.Parent then
				shader.modifiedFloors[part] = nil
			else
				applyFloorToPart(part)
			end
		end
		local okD, descs = pcall(function() return workspace:GetDescendants() end)
		if not okD or not descs then return end
		local count = 0
		for _, inst in ipairs(descs) do
			if inst:IsA("BasePart") and isEligibleFloor(inst) then
				applyFloorToPart(inst)
				count = count + 1
				if count > 450 then break end
			end
		end
	end

	local function clearMirror()
		table.clear(shader.mirrorPairs)
		shader.lastMirrorChar = nil
		shader.mirrorModel = nil
		if shader.mirrorFolder then
			pcall(function() shader.mirrorFolder:Destroy() end)
			shader.mirrorFolder = nil
		end
	end

	local KEEP_CLONE_CLASSES = {
		SpecialMesh = true, Decal = true, Texture = true,
		SurfaceAppearance = true, CharacterMesh = true,
	}

	local function sanitizeMirroredPart(part)
		for _, ch in ipairs(part:GetChildren()) do
			if not KEEP_CLONE_CLASSES[ch.ClassName] then
				pcall(function() ch:Destroy() end)
			end
		end
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = false
	end

	local function rebuildMirrorClone()
		clearMirror()
		if not shader.enabled or not shader.avatarMirror then return end
		local char = LocalPlayer.Character
		local cam = workspace.CurrentCamera
		if not char or not cam then return end

		local folder = Instance.new("Folder")
		folder.Name = "AkioShader_MirrorFolder"
		folder.Parent = cam
		shader.mirrorFolder = folder

		local mModel = Instance.new("Model")
		mModel.Name = "MirroredAvatar"
		mModel.Parent = folder
		shader.mirrorModel = mModel

		local hum = Instance.new("Humanoid")
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		pcall(function() hum.EvaluateStateMachine = false end)
		pcall(function() hum.RequiresNeck = false end)
		pcall(function() hum.BreakJointsOnDeath = false end)
		hum.Parent = mModel

		for _, ch in ipairs(char:GetChildren()) do
			if ch:IsA("Shirt") or ch:IsA("Pants") or ch:IsA("BodyColors") or ch:IsA("ShirtGraphic") then
				pcall(function()
					local c = ch:Clone()
					c.Parent = mModel
				end)
			elseif ch:IsA("BasePart") and ch.Name ~= "HumanoidRootPart" then
				local okC, cp = pcall(function() return ch:Clone() end)
				if okC and cp then
					sanitizeMirroredPart(cp)
					cp.Parent = mModel
					table.insert(shader.mirrorPairs, { orig = ch, clone = cp })
				end
			elseif ch:IsA("Accessory") then
				local h = ch:FindFirstChild("Handle")
				if h and h:IsA("BasePart") then
					local okC, cp = pcall(function() return h:Clone() end)
					if okC and cp then
						sanitizeMirroredPart(cp)
						cp.Name = "Acc_" .. ch.Name
						cp.Parent = mModel
						table.insert(shader.mirrorPairs, { orig = h, clone = cp })
					end
				end
			end
		end

		shader.lastMirrorChar = char
	end

	local function clearWeather()
		table.clear(shader.weatherParts)
		if shader.weatherFolder then
			pcall(function() shader.weatherFolder:Destroy() end)
			shader.weatherFolder = nil
		end
		shader.weatherKind = "Cerah"
	end

	local function rebuildWeather()
		clearWeather()
		if not shader.enabled then return end
		local w = shader.weather
		local cam = workspace.CurrentCamera
		if not cam or (w ~= "Hujan" and w ~= "Badai" and w ~= "Salju") then return end

		local folder = Instance.new("Folder")
		folder.Name = "AkioShader_WeatherFolder"
		folder.Parent = cam
		shader.weatherFolder = folder
		shader.weatherKind = w

		local count = (w == "Badai") and 72 or ((w == "Salju") and 52 or 44)
		local rng = Random.new()

		for _ = 1, count do
			local p = Instance.new("Part")
			p.Anchored = true
			p.CanCollide = false
			p.CanTouch = false
			p.CanQuery = false
			p.CastShadow = false
			p.Material = Enum.Material.SmoothPlastic
			if w == "Salju" then
				p.Shape = Enum.PartType.Ball
				local s = rng:NextNumber(0.11, 0.21)
				p.Size = Vector3.new(s, s, s)
				p.Color = Color3.fromRGB(244, 248, 255)
				p.Transparency = rng:NextNumber(0.18, 0.42)
			else
				local len = (w == "Badai") and rng:NextNumber(2.0, 3.2) or rng:NextNumber(1.4, 2.3)
				p.Size = Vector3.new(0.035, len, 0.035)
				p.Color = Color3.fromRGB(210, 228, 255)
				p.Transparency = (w == "Badai") and 0.48 or 0.56
			end
			local offset = Vector3.new(rng:NextNumber(-32, 32), rng:NextNumber(-6, 26), rng:NextNumber(-32, 32))
			p.Parent = folder
			table.insert(shader.weatherParts, {
				part = p,
				off = offset,
				speed = (w == "Salju") and rng:NextNumber(4.5, 7.5) or ((w == "Badai") and rng:NextNumber(78, 98) or rng:NextNumber(60, 78)),
				phase = rng:NextNumber(0, math.pi * 2),
			})
		end

		if w == "Badai" then
			shader.nextLightningAt = os.clock() + math.random(6, 12)
		end
	end

	local function applyLightingAndFx()
		if not shader.enabled then return end
		captureShaderBackup()

		local sky = SKY_PRESETS[shader.skyPreset]
		local blur = BLUR_PRESETS[shader.blurLevel] or BLUR_PRESETS.Off
		local w = shader.weather

		pcall(function()
			Lighting.ClockTime = shader.clockTime
			Lighting.GlobalShadows = true
			Lighting.ShadowSoftness = 0.25
		end)

		local brightness = sky and sky.brightness or (shader.backup.Brightness or 2)
		local ambient = sky and sky.ambient or (shader.backup.Ambient or Color3.fromRGB(110, 110, 110))
		local outdoor = sky and sky.outdoor or (shader.backup.OutdoorAmbient or Color3.fromRGB(130, 130, 130))
		local exposure = sky and sky.exposure or (shader.backup.ExposureCompensation or 0)
		local atmDensity = sky and sky.atmDensity or (shader.origAtm and shader.origAtm.Density or 0.22)
		local atmHaze = sky and sky.atmHaze or (shader.origAtm and shader.origAtm.Haze or 0.5)
		local atmColor = sky and sky.atmColor or (shader.origAtm and shader.origAtm.Color or Color3.fromRGB(195, 210, 230))
		local atmDecay = sky and sky.atmDecay or (shader.origAtm and shader.origAtm.Decay or Color3.fromRGB(120, 140, 175))
		local atmGlare = sky and sky.atmGlare or (shader.origAtm and shader.origAtm.Glare or 0.15)
		local cloudCover = sky and sky.cloudCover or 0.45
		local cloudDensity = sky and sky.cloudDensity or 0.55
		local cloudColor = sky and sky.cloudColor or Color3.fromRGB(235, 240, 248)

		if w == "Hujan" then
			brightness = brightness * 0.78
			atmDensity = math.max(atmDensity, 0.42)
			atmHaze = math.max(atmHaze, 1.85)
			cloudCover = math.max(cloudCover, 0.80)
			cloudDensity = math.max(cloudDensity, 0.78)
			cloudColor = Color3.fromRGB(152, 162, 176)
			exposure = exposure - 0.08
		elseif w == "Badai" then
			brightness = brightness * 0.58
			atmDensity = math.max(atmDensity, 0.52)
			atmHaze = math.max(atmHaze, 2.35)
			atmColor = Color3.fromRGB(108, 118, 136)
			cloudCover = 0.96
			cloudDensity = 0.92
			cloudColor = Color3.fromRGB(98, 106, 120)
			exposure = exposure - 0.16
		elseif w == "Salju" then
			atmDensity = math.max(atmDensity, 0.44)
			atmHaze = math.max(atmHaze, 1.85)
			cloudCover = math.max(cloudCover, 0.76)
			cloudColor = Color3.fromRGB(235, 242, 250)
		elseif w == "Kabut" then
			atmDensity = math.max(atmDensity, 0.64)
			atmHaze = math.max(atmHaze, 2.85)
			exposure = exposure - 0.05
		end

		atmDensity = math.clamp(atmDensity + blur.atmAdd, 0, 0.78)
		shader.baseExposure = exposure

		pcall(function()
			Lighting.Brightness = brightness
			Lighting.Ambient = ambient
			Lighting.OutdoorAmbient = outdoor
			Lighting.ExposureCompensation = exposure
			if sky then
				Lighting.ColorShift_Top = sky.topShift
				Lighting.ColorShift_Bottom = sky.botShift
				Lighting.EnvironmentDiffuseScale = sky.envDiff
				Lighting.EnvironmentSpecularScale = sky.envSpec
			elseif shader.floorGloss ~= "Off" then
				Lighting.EnvironmentDiffuseScale = 1.0
				Lighting.EnvironmentSpecularScale = 1.0
			end
		end)

		if shader.origSky and shader.origSky.inst and shader.origSky.inst.Parent then
			pcall(function()
				if sky then
					shader.origSky.inst.CelestialBodiesShown = true
					shader.origSky.inst.StarCount = sky.stars
					shader.origSky.inst.SunAngularSize = sky.sunSize
					shader.origSky.inst.MoonAngularSize = sky.moonSize
				else
					shader.origSky.inst.CelestialBodiesShown = shader.origSky.CelestialBodiesShown
					shader.origSky.inst.StarCount = shader.origSky.StarCount
					shader.origSky.inst.SunAngularSize = shader.origSky.SunAngularSize
					shader.origSky.inst.MoonAngularSize = shader.origSky.MoonAngularSize
				end
			end)
		end

		local atm = (shader.origAtm and shader.origAtm.inst and shader.origAtm.inst.Parent)
			and shader.origAtm.inst
			or getOrCreateFx("Atmosphere", "AkioShader_Atmosphere", Lighting)
		pcall(function()
			atm.Color = atmColor
			atm.Decay = atmDecay
			atm.Density = atmDensity
			atm.Haze = atmHaze
			atm.Glare = atmGlare
		end)

		pcall(function()
			local cl = (shader.origClouds and shader.origClouds.inst and shader.origClouds.inst.Parent)
				and shader.origClouds.inst
				or getOrCreateFx("Clouds", "AkioShader_Clouds", workspace.Terrain)
			cl.Enabled = true
			cl.Cover = cloudCover
			cl.Density = cloudDensity
			cl.Color = cloudColor
		end)

		for inst in pairs(shader.origCcEnabled) do
			if inst and inst.Parent then
				pcall(function() inst.Enabled = (sky == nil) and shader.origCcEnabled[inst] or false end)
			end
		end
		for inst in pairs(shader.origBloomEnabled) do
			if inst and inst.Parent then
				pcall(function() inst.Enabled = (sky == nil) and shader.origBloomEnabled[inst] or false end)
			end
		end

		if sky then
			local cc = getOrCreateFx("ColorCorrectionEffect", "AkioShader_CC", Lighting)
			pcall(function()
				cc.Enabled = true
				cc.Saturation = sky.ccSat
				cc.Contrast = sky.ccCon
				cc.TintColor = sky.ccTint
			end)
			local bl = getOrCreateFx("BloomEffect", "AkioShader_Bloom", Lighting)
			pcall(function()
				bl.Enabled = true
				bl.Intensity = sky.bloomInt
				bl.Size = 24
				bl.Threshold = 1.6
			end)
		else
			destroyOwnedFx("AkioShader_CC")
			destroyOwnedFx("AkioShader_Bloom")
		end

		for inst in pairs(shader.origDofEnabled) do
			if inst and inst.Parent then
				pcall(function() inst.Enabled = (blur.far <= 0) and shader.origDofEnabled[inst] or false end)
			end
		end
		if blur.far > 0 then
			local dof = getOrCreateFx("DepthOfFieldEffect", "AkioShader_DOF", Lighting)
			pcall(function()
				dof.Enabled = true
				dof.NearIntensity = 0
				dof.FarIntensity = blur.far
				dof.FocusDistance = blur.focus
				dof.InFocusRadius = blur.radius
			end)
		else
			destroyOwnedFx("AkioShader_DOF")
		end
	end

	local function stopShaderRenderLoop()
		if shader.renderConn then
			pcall(function() shader.renderConn:Disconnect() end)
			shader.renderConn = nil
		end
	end

	local function ensureShaderRenderLoop()
		local needLoop = shader.enabled and (
			shader.avatarMirror
			or shader.weather == "Hujan"
			or shader.weather == "Badai"
			or shader.weather == "Salju"
		)
		if not needLoop then
			stopShaderRenderLoop()
			return
		end
		if shader.renderConn then return end

		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		rayParams.IgnoreWater = true

		shader.renderConn = RunService.RenderStepped:Connect(function(dt)
			if not isAlive() or not shader.enabled then
				stopShaderRenderLoop()
				return
			end
			local cam = workspace.CurrentCamera
			if not cam then return end

			if shader.avatarMirror then
				local char = LocalPlayer.Character
				local hrp = char and char:FindFirstChild("HumanoidRootPart")
				if char ~= shader.lastMirrorChar or (char and not shader.mirrorModel) then
					rebuildMirrorClone()
				end
				if shader.mirrorFolder and shader.mirrorFolder.Parent ~= cam then
					shader.mirrorFolder.Parent = cam
				end

				if hrp and #shader.mirrorPairs > 0 then
					local filter = { char }
					if shader.mirrorFolder then table.insert(filter, shader.mirrorFolder) end
					if shader.weatherFolder then table.insert(filter, shader.weatherFolder) end
					rayParams.FilterDescendantsInstances = filter

					local hit = workspace:Raycast(hrp.Position, Vector3.new(0, -18, 0), rayParams)
					local validFloor = hit and hit.Normal.Y >= 0.72

					if validFloor then
						if not shader.modifiedFloors[hit.Instance] and isEligibleFloor(hit.Instance) then
							applyFloorToPart(hit.Instance)
						end
						local floorY = hit.Position.Y
						local op = shader.mirrorOpacity
						for _, pair in ipairs(shader.mirrorPairs) do
							local orig, cp = pair.orig, pair.clone
							if orig and orig.Parent and cp and cp.Parent then
								if orig.Transparency >= 0.96 then
									cp.Transparency = 1
								else
									local cf = orig.CFrame
									local p = cf.Position
									local r = cf.RightVector
									local u = cf.UpVector
									local mPos = Vector3.new(p.X, 2 * floorY - p.Y - 0.03, p.Z)
									local mRight = Vector3.new(-r.X, r.Y, -r.Z)
									local mUp = Vector3.new(u.X, -u.Y, u.Z)
									local mBack = mRight:Cross(mUp)
									cp.CFrame = CFrame.fromMatrix(mPos, mRight, mUp, mBack)
									cp.Transparency = math.clamp(orig.Transparency + (1 - op), 0, 1)
								end
							end
						end
					else
						for _, pair in ipairs(shader.mirrorPairs) do
							if pair.clone and pair.clone.Parent then
								pair.clone.Transparency = 1
							end
						end
					end
				end
			end

			if shader.weatherFolder and #shader.weatherParts > 0 then
				if shader.weatherFolder.Parent ~= cam then
					shader.weatherFolder.Parent = cam
				end
				local camPos = cam.CFrame.Position
				local now = os.clock()
				local isSnow = (shader.weatherKind == "Salju")
				local isStorm = (shader.weatherKind == "Badai")
				local windX = isStorm and 16 or (isSnow and 2.2 or 3.5)

				for _, wp in ipairs(shader.weatherParts) do
					local off = wp.off
					local x = off.X + (isSnow and math.sin(now * 1.4 + wp.phase) * 2.4 or (windX * dt))
					local y = off.Y - wp.speed * dt
					local z = off.Z + (isSnow and math.cos(now * 1.1 + wp.phase) * 1.8 or 0)
					if y < -10 then
						y = 26
						x = math.random(-32, 32)
						z = math.random(-32, 32)
					end
					if x > 32 then x = x - 64 end
					if x < -32 then x = x + 64 end
					wp.off = Vector3.new(x, y, z)
					local pos = camPos + wp.off
					if isSnow then
						wp.part.CFrame = CFrame.new(pos)
					else
						local tilt = isStorm and -0.22 or -0.06
						wp.part.CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, tilt)
					end
				end

				if isStorm then
					if now >= shader.nextLightningAt and now >= shader.lightningUntil then
						shader.lightningUntil = now + 0.11
						shader.nextLightningAt = now + math.random(7, 15)
						pcall(function() Lighting.ExposureCompensation = shader.baseExposure + 1.15 end)
					elseif shader.lightningUntil > 0 and now >= shader.lightningUntil then
						shader.lightningUntil = 0
						pcall(function() Lighting.ExposureCompensation = shader.baseExposure end)
					end
				end
			end
		end)
	end

	local function restoreAllShader()
		stopShaderRenderLoop()
		clearMirror()
		clearWeather()
		restoreAllFloors()

		for tagName, inst in pairs(shader.fxOwned) do
			if inst then pcall(function() inst:Destroy() end) end
			shader.fxOwned[tagName] = nil
		end

		if shader.origAtm and shader.origAtm.inst and shader.origAtm.inst.Parent then
			pcall(function()
				shader.origAtm.inst.Density = shader.origAtm.Density
				shader.origAtm.inst.Offset = shader.origAtm.Offset
				shader.origAtm.inst.Color = shader.origAtm.Color
				shader.origAtm.inst.Decay = shader.origAtm.Decay
				shader.origAtm.inst.Glare = shader.origAtm.Glare
				shader.origAtm.inst.Haze = shader.origAtm.Haze
			end)
		end

		if shader.origSky and shader.origSky.inst and shader.origSky.inst.Parent then
			pcall(function()
				shader.origSky.inst.CelestialBodiesShown = shader.origSky.CelestialBodiesShown
				shader.origSky.inst.StarCount = shader.origSky.StarCount
				shader.origSky.inst.SunAngularSize = shader.origSky.SunAngularSize
				shader.origSky.inst.MoonAngularSize = shader.origSky.MoonAngularSize
			end)
		end

		if shader.origClouds and shader.origClouds.inst and shader.origClouds.inst.Parent then
			pcall(function()
				shader.origClouds.inst.Enabled = shader.origClouds.Enabled
				shader.origClouds.inst.Cover = shader.origClouds.Cover
				shader.origClouds.inst.Density = shader.origClouds.Density
				shader.origClouds.inst.Color = shader.origClouds.Color
			end)
		end

		for inst, en in pairs(shader.origDofEnabled) do
			if inst and inst.Parent then pcall(function() inst.Enabled = en end) end
		end
		for inst, en in pairs(shader.origCcEnabled) do
			if inst and inst.Parent then pcall(function() inst.Enabled = en end) end
		end
		for inst, en in pairs(shader.origBloomEnabled) do
			if inst and inst.Parent then pcall(function() inst.Enabled = en end) end
		end

		if shader.backup then
			pcall(function()
				if shader.backup.ClockTime ~= nil then Lighting.ClockTime = shader.backup.ClockTime end
				if shader.backup.Brightness ~= nil then Lighting.Brightness = shader.backup.Brightness end
				if shader.backup.Ambient ~= nil then Lighting.Ambient = shader.backup.Ambient end
				if shader.backup.OutdoorAmbient ~= nil then Lighting.OutdoorAmbient = shader.backup.OutdoorAmbient end
				if shader.backup.ColorShift_Top ~= nil then Lighting.ColorShift_Top = shader.backup.ColorShift_Top end
				if shader.backup.ColorShift_Bottom ~= nil then Lighting.ColorShift_Bottom = shader.backup.ColorShift_Bottom end
				if shader.backup.EnvironmentDiffuseScale ~= nil then Lighting.EnvironmentDiffuseScale = shader.backup.EnvironmentDiffuseScale end
				if shader.backup.EnvironmentSpecularScale ~= nil then Lighting.EnvironmentSpecularScale = shader.backup.EnvironmentSpecularScale end
				if shader.backup.ExposureCompensation ~= nil then Lighting.ExposureCompensation = shader.backup.ExposureCompensation end
				if shader.backup.GlobalShadows ~= nil then Lighting.GlobalShadows = shader.backup.GlobalShadows end
				if shader.backup.ShadowSoftness ~= nil then Lighting.ShadowSoftness = shader.backup.ShadowSoftness end
				if shader.backup.FogColor ~= nil then Lighting.FogColor = shader.backup.FogColor end
				if shader.backup.FogStart ~= nil then Lighting.FogStart = shader.backup.FogStart end
				if shader.backup.FogEnd ~= nil then Lighting.FogEnd = shader.backup.FogEnd end
			end)
		end
	end

	state.restoreShader = restoreAllShader

	local function refreshAllShader(rescanFloors, rebuildParticles)
		if not shader.enabled then
			restoreAllShader()
			return
		end
		applyLightingAndFx()
		if rescanFloors then applyFloorsScan() end
		if rebuildParticles then rebuildWeather() end
		if shader.avatarMirror then
			if not shader.mirrorModel or shader.lastMirrorChar ~= LocalPlayer.Character then
				rebuildMirrorClone()
			end
		else
			clearMirror()
		end
		ensureShaderRenderLoop()
	end

	addConnection(LocalPlayer.CharacterAdded:Connect(function()
		task.delay(0.8, function()
			if isAlive() and shader.enabled and shader.avatarMirror then
				rebuildMirrorClone()
			end
		end)
	end))

	-- // Glassmorphism Shader Control Panel
	local shaderUiRefresh = nil
	local shaderPanelVisible = false

	local function ensureShaderGui()
		if state.shaderGui and state.shaderGui.Parent then
			return state.shaderGui
		end

		local gui = Instance.new("ScreenGui")
		gui.Name = "EvadeShaderPanelUI"
		gui.ResetOnSpawn = false
		gui.IgnoreGuiInset = true
		gui.DisplayOrder = 1000
		gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		gui.Enabled = false
		mountGui(gui)
		state.shaderGui = gui

		local cam = workspace.CurrentCamera
		local vp = (cam and cam.ViewportSize) or Vector2.new(800, 420)
		local panelW = math.clamp(vp.X - 40, 260, 294)
		local panelH = math.clamp(vp.Y - 96, 224, 340)

		local panel = Instance.new("Frame")
		panel.Name = "ShaderPanel"
		panel.AnchorPoint = Vector2.new(0.5, 0)
		panel.Size = UDim2.new(0, panelW, 0, panelH)
		panel.Position = UDim2.new(0.5, 0, 0, 68)
		panel.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
		panel.BackgroundTransparency = 0.08
		panel.BorderSizePixel = 0
		panel.Active = true
		panel.Parent = gui
		Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 16)

		local pStroke = Instance.new("UIStroke")
		pStroke.Color = Color3.fromRGB(255, 255, 255)
		pStroke.Transparency = 0.86
		pStroke.Thickness = 1
		pStroke.Parent = panel

		local header = Instance.new("Frame")
		header.Name = "Header"
		header.Size = UDim2.new(1, 0, 0, 38)
		header.BackgroundTransparency = 1
		header.Active = true
		header.Parent = panel

		local hTitle = Instance.new("TextLabel")
		hTitle.Size = UDim2.new(1, -110, 1, 0)
		hTitle.Position = UDim2.new(0, 14, 0, 0)
		hTitle.BackgroundTransparency = 1
		hTitle.Font = Enum.Font.GothamBold
		hTitle.Text = "SHADER & ATMOSFER"
		hTitle.TextSize = 11
		hTitle.TextColor3 = Color3.fromRGB(244, 244, 246)
		hTitle.TextXAlignment = Enum.TextXAlignment.Left
		hTitle.Parent = header

		local masterBtn = Instance.new("TextButton")
		masterBtn.AnchorPoint = Vector2.new(1, 0.5)
		masterBtn.Size = UDim2.new(0, 48, 0, 22)
		masterBtn.Position = UDim2.new(1, -38, 0.5, 0)
		masterBtn.BackgroundColor3 = Color3.fromRGB(48, 48, 56)
		masterBtn.BorderSizePixel = 0
		masterBtn.Font = Enum.Font.GothamBold
		masterBtn.Text = "OFF"
		masterBtn.TextSize = 10
		masterBtn.TextColor3 = Color3.fromRGB(212, 212, 216)
		masterBtn.Parent = header
		Instance.new("UICorner", masterBtn).CornerRadius = UDim.new(0, 7)

		local closeBtn = Instance.new("TextButton")
		closeBtn.AnchorPoint = Vector2.new(1, 0.5)
		closeBtn.Size = UDim2.new(0, 22, 0, 22)
		closeBtn.Position = UDim2.new(1, -10, 0.5, 0)
		closeBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		closeBtn.BackgroundTransparency = 0.92
		closeBtn.BorderSizePixel = 0
		closeBtn.Font = Enum.Font.GothamBold
		closeBtn.Text = "×"
		closeBtn.TextSize = 14
		closeBtn.TextColor3 = Color3.fromRGB(220, 220, 225)
		closeBtn.Parent = header
		Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 7)

		local divider = Instance.new("Frame")
		divider.Size = UDim2.new(1, -24, 0, 1)
		divider.Position = UDim2.new(0, 12, 0, 38)
		divider.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		divider.BackgroundTransparency = 0.92
		divider.BorderSizePixel = 0
		divider.Parent = panel

		local scroll = Instance.new("ScrollingFrame")
		scroll.Size = UDim2.new(1, -10, 1, -46)
		scroll.Position = UDim2.new(0, 5, 0, 42)
		scroll.BackgroundTransparency = 1
		scroll.BorderSizePixel = 0
		scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
		scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
		scroll.ScrollBarThickness = 2
		scroll.ScrollBarImageColor3 = Color3.fromRGB(161, 161, 170)
		scroll.ScrollBarImageTransparency = 0.5
		scroll.Parent = panel

		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 9)
		pad.PaddingRight = UDim.new(0, 9)
		pad.PaddingTop = UDim.new(0, 6)
		pad.PaddingBottom = UDim.new(0, 10)
		pad.Parent = scroll

		local listLayout = Instance.new("UIListLayout")
		listLayout.SortOrder = Enum.SortOrder.LayoutOrder
		listLayout.Padding = UDim.new(0, 8)
		listLayout.Parent = scroll

		local chipGroups = {}
		local orderCounter = 0
		local function nextOrder()
			orderCounter = orderCounter + 1
			return orderCounter
		end

		local function makeSectionLabel(text)
			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(1, 0, 0, 14)
			lbl.BackgroundTransparency = 1
			lbl.Font = Enum.Font.GothamBold
			lbl.Text = text
			lbl.TextSize = 9
			lbl.TextColor3 = Color3.fromRGB(161, 161, 170)
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.LayoutOrder = nextOrder()
			lbl.Parent = scroll
			return lbl
		end

		local function makeChipRow(groupKey, options, perRow, onSelect)
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, 0, 0, 26)
			row.AutomaticSize = Enum.AutomaticSize.Y
			row.BackgroundTransparency = 1
			row.LayoutOrder = nextOrder()
			row.Parent = scroll

			local grid = Instance.new("UIGridLayout")
			grid.SortOrder = Enum.SortOrder.LayoutOrder
			grid.CellPadding = UDim2.new(0, 5, 0, 5)
			local wScale = 1 / perRow
			grid.CellSize = UDim2.new(wScale, -math.ceil(5 * (perRow - 1) / perRow), 0, 25)
			grid.Parent = row

			chipGroups[groupKey] = {}
			for idx, opt in ipairs(options) do
				local b = Instance.new("TextButton")
				b.LayoutOrder = idx
				b.BackgroundColor3 = Color3.fromRGB(32, 32, 38)
				b.BorderSizePixel = 0
				b.Font = Enum.Font.GothamMedium
				b.Text = opt
				b.TextSize = 10
				b.TextColor3 = Color3.fromRGB(212, 212, 216)
				b.AutoButtonColor = true
				b.Parent = row
				Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
				chipGroups[groupKey][opt] = b

				addConnection(b.MouseButton1Click:Connect(function()
					onSelect(opt)
					if shaderUiRefresh then shaderUiRefresh() end
				end))
			end
		end

		local function styleChip(btn, active)
			if active then
				btn.BackgroundColor3 = Color3.fromRGB(244, 244, 246)
				btn.TextColor3 = Color3.fromRGB(16, 16, 20)
				btn.Font = Enum.Font.GothamBold
			else
				btn.BackgroundColor3 = Color3.fromRGB(32, 32, 38)
				btn.TextColor3 = Color3.fromRGB(196, 196, 204)
				btn.Font = Enum.Font.GothamMedium
			end
		end

		makeSectionLabel("PANTULAN LANTAI (LANGIT)")
		makeChipRow("floor", { "Off", "Halus", "Kaca", "Cermin" }, 4, function(opt)
			shader.floorGloss = opt
			shader.enabled = true
			refreshAllShader(true, false)
		end)

		makeSectionLabel("PANTULAN AVATAR & LANTAI MAP")
		local mirrorRow = Instance.new("Frame")
		mirrorRow.Size = UDim2.new(1, 0, 0, 26)
		mirrorRow.BackgroundTransparency = 1
		mirrorRow.LayoutOrder = nextOrder()
		mirrorRow.Parent = scroll

		local mirrorBtn = Instance.new("TextButton")
		mirrorBtn.Size = UDim2.new(0.56, -3, 1, 0)
		mirrorBtn.BorderSizePixel = 0
		mirrorBtn.Font = Enum.Font.GothamBold
		mirrorBtn.TextSize = 10
		mirrorBtn.Text = "Mirror Avatar: ON"
		mirrorBtn.Parent = mirrorRow
		Instance.new("UICorner", mirrorBtn).CornerRadius = UDim.new(0, 8)

		local refreshFloorBtn = Instance.new("TextButton")
		refreshFloorBtn.Size = UDim2.new(0.44, -2, 1, 0)
		refreshFloorBtn.Position = UDim2.new(0.56, 2, 0, 0)
		refreshFloorBtn.BackgroundColor3 = Color3.fromRGB(38, 38, 46)
		refreshFloorBtn.BorderSizePixel = 0
		refreshFloorBtn.Font = Enum.Font.GothamMedium
		refreshFloorBtn.TextSize = 10
		refreshFloorBtn.TextColor3 = Color3.fromRGB(224, 224, 230)
		refreshFloorBtn.Text = "Refresh Lantai"
		refreshFloorBtn.Parent = mirrorRow
		Instance.new("UICorner", refreshFloorBtn).CornerRadius = UDim.new(0, 8)

		makeSectionLabel("SKY & ATMOSFER")
		makeChipRow("sky", { "Asli", "Cerah", "Senja", "Malam", "Salju", "Mendung" }, 3, function(opt)
			shader.skyPreset = opt
			if opt == "Malam" then shader.clockTime = 0.5
			elseif opt == "Senja" then shader.clockTime = 17.65
			elseif opt == "Cerah" or opt == "Salju" then shader.clockTime = 14.0
			elseif opt == "Mendung" then shader.clockTime = 12.2 end
			shader.enabled = true
			refreshAllShader(false, false)
		end)

		makeSectionLabel("CUACA")
		makeChipRow("weather", { "Cerah", "Hujan", "Badai", "Salju", "Kabut" }, 5, function(opt)
			shader.weather = opt
			shader.enabled = true
			refreshAllShader(false, true)
		end)

		makeSectionLabel("WAKTU (CLOCKTIME)")
		local timeRow = Instance.new("Frame")
		timeRow.Size = UDim2.new(1, 0, 0, 26)
		timeRow.BackgroundTransparency = 1
		timeRow.LayoutOrder = nextOrder()
		timeRow.Parent = scroll

		local timeMinus = Instance.new("TextButton")
		timeMinus.Size = UDim2.new(0, 32, 1, 0)
		timeMinus.BackgroundColor3 = Color3.fromRGB(38, 38, 46)
		timeMinus.BorderSizePixel = 0
		timeMinus.Font = Enum.Font.GothamBold
		timeMinus.Text = "–1j"
		timeMinus.TextSize = 10
		timeMinus.TextColor3 = Color3.fromRGB(228, 228, 232)
		timeMinus.Parent = timeRow
		Instance.new("UICorner", timeMinus).CornerRadius = UDim.new(0, 8)

		local timeValLbl = Instance.new("TextLabel")
		timeValLbl.Size = UDim2.new(1, -74, 1, 0)
		timeValLbl.Position = UDim2.new(0, 37, 0, 0)
		timeValLbl.BackgroundColor3 = Color3.fromRGB(26, 26, 32)
		timeValLbl.BorderSizePixel = 0
		timeValLbl.Font = Enum.Font.Code
		timeValLbl.Text = "14:30"
		timeValLbl.TextSize = 12
		timeValLbl.TextColor3 = Color3.fromRGB(244, 244, 246)
		timeValLbl.Parent = timeRow
		Instance.new("UICorner", timeValLbl).CornerRadius = UDim.new(0, 8)

		local timePlus = Instance.new("TextButton")
		timePlus.AnchorPoint = Vector2.new(1, 0)
		timePlus.Size = UDim2.new(0, 32, 1, 0)
		timePlus.Position = UDim2.new(1, 0, 0, 0)
		timePlus.BackgroundColor3 = Color3.fromRGB(38, 38, 46)
		timePlus.BorderSizePixel = 0
		timePlus.Font = Enum.Font.GothamBold
		timePlus.Text = "+1j"
		timePlus.TextSize = 10
		timePlus.TextColor3 = Color3.fromRGB(228, 228, 232)
		timePlus.Parent = timeRow
		Instance.new("UICorner", timePlus).CornerRadius = UDim.new(0, 8)

		makeChipRow("timeQuick", { "Pagi", "Siang", "Sore", "Malam" }, 4, function(opt)
			if opt == "Pagi" then shader.clockTime = 7.2
			elseif opt == "Siang" then shader.clockTime = 13.5
			elseif opt == "Sore" then shader.clockTime = 17.65
			else shader.clockTime = 0.5 end
			shader.enabled = true
			refreshAllShader(false, false)
		end)

		makeSectionLabel("BURAM JARAK JAUH (DEPTH OF FIELD)")
		makeChipRow("blur", { "Off", "Halus", "Sedang", "Kuat" }, 4, function(opt)
			shader.blurLevel = opt
			shader.enabled = true
			refreshAllShader(false, false)
		end)

		local resetBtn = Instance.new("TextButton")
		resetBtn.Size = UDim2.new(1, 0, 0, 26)
		resetBtn.BackgroundColor3 = Color3.fromRGB(40, 28, 30)
		resetBtn.BorderSizePixel = 0
		resetBtn.Font = Enum.Font.GothamBold
		resetBtn.Text = "Reset ke Grafik Asli Game"
		resetBtn.TextSize = 10
		resetBtn.TextColor3 = Color3.fromRGB(248, 160, 160)
		resetBtn.LayoutOrder = nextOrder()
		resetBtn.Parent = scroll
		Instance.new("UICorner", resetBtn).CornerRadius = UDim.new(0, 8)

		shaderUiRefresh = function()
			if shader.enabled then
				masterBtn.BackgroundColor3 = Color3.fromRGB(52, 211, 153)
				masterBtn.TextColor3 = Color3.fromRGB(12, 20, 16)
				masterBtn.Text = "ON"
			else
				masterBtn.BackgroundColor3 = Color3.fromRGB(44, 44, 52)
				masterBtn.TextColor3 = Color3.fromRGB(200, 200, 208)
				masterBtn.Text = "OFF"
			end

			styleChip(mirrorBtn, shader.enabled and shader.avatarMirror)
			mirrorBtn.Text = "Mirror Avatar: " .. (shader.avatarMirror and "ON" or "OFF")

			for opt, b in pairs(chipGroups.floor) do styleChip(b, shader.enabled and shader.floorGloss == opt) end
			for opt, b in pairs(chipGroups.sky) do styleChip(b, shader.enabled and shader.skyPreset == opt) end
			for opt, b in pairs(chipGroups.weather) do styleChip(b, shader.enabled and shader.weather == opt) end
			for opt, b in pairs(chipGroups.blur) do styleChip(b, shader.enabled and shader.blurLevel == opt) end
			for opt, b in pairs(chipGroups.timeQuick) do
				local match = (opt == "Pagi" and shader.clockTime >= 5 and shader.clockTime < 10)
					or (opt == "Siang" and shader.clockTime >= 10 and shader.clockTime < 16)
					or (opt == "Sore" and shader.clockTime >= 16 and shader.clockTime < 19.5)
					or (opt == "Malam" and (shader.clockTime >= 19.5 or shader.clockTime < 5))
				styleChip(b, shader.enabled and match)
			end

			local hh = math.floor(shader.clockTime) % 24
			local mm = math.floor((shader.clockTime - math.floor(shader.clockTime)) * 60 + 0.5)
			if mm >= 60 then mm = 0; hh = (hh + 1) % 24 end
			timeValLbl.Text = string.format("%02d:%02d", hh, mm)
		end

		addConnection(masterBtn.MouseButton1Click:Connect(function()
			shader.enabled = not shader.enabled
			if shader.enabled then
				refreshAllShader(true, true)
				showToast("active", "Shader FX Aktif", "Sky, pantulan, cuaca & DOF menyala.", 2.6)
			else
				restoreAllShader()
				showToast("round", "Shader FX Mati", "Grafik dikembalikan ke asli map.", 2.6)
			end
			shaderUiRefresh()
		end))

		addConnection(mirrorBtn.MouseButton1Click:Connect(function()
			shader.avatarMirror = not shader.avatarMirror
			shader.enabled = true
			refreshAllShader(true, false)
			shaderUiRefresh()
		end))

		addConnection(refreshFloorBtn.MouseButton1Click:Connect(function()
			if not shader.enabled then
				shader.enabled = true
				refreshAllShader(true, true)
			else
				applyFloorsScan()
				if shader.avatarMirror then rebuildMirrorClone() end
			end
			showToast("success", "Lantai Di-refresh", "Pantulan map aktif diperbarui.", 2.2)
			shaderUiRefresh()
		end))

		addConnection(timeMinus.MouseButton1Click:Connect(function()
			shader.clockTime = (shader.clockTime - 1) % 24
			shader.enabled = true
			refreshAllShader(false, false)
			shaderUiRefresh()
		end))

		addConnection(timePlus.MouseButton1Click:Connect(function()
			shader.clockTime = (shader.clockTime + 1) % 24
			shader.enabled = true
			refreshAllShader(false, false)
			shaderUiRefresh()
		end))

		addConnection(resetBtn.MouseButton1Click:Connect(function()
			shader.enabled = false
			restoreAllShader()
			showToast("round", "Reset Selesai", "Semua grafik kembali ke bawaan game.", 2.6)
			shaderUiRefresh()
		end))

		addConnection(closeBtn.MouseButton1Click:Connect(function()
			shaderPanelVisible = false
			gui.Enabled = false
		end))

		local activeDrag, dragStart, startPos = nil, nil, nil
		addConnection(header.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				activeDrag, dragStart, startPos = input, input.Position, panel.Position
			end
		end))
		addConnection(UserInputService.InputChanged:Connect(function(input)
			if not activeDrag or not dragStart or not startPos then return end
			local sameTouch = (activeDrag.UserInputType == Enum.UserInputType.Touch and input == activeDrag)
			local mouseMove = (activeDrag.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement)
			if sameTouch or mouseMove then
				local c = workspace.CurrentCamera
				local v = (c and c.ViewportSize) or Vector2.new(800, 420)
				local d = input.Position - dragStart
				local ax = math.clamp(startPos.X.Scale * v.X + startPos.X.Offset + d.X, panelW * 0.5 + 6, math.max(panelW * 0.5 + 6, v.X - panelW * 0.5 - 6))
				local ay = math.clamp(startPos.Y.Scale * v.Y + startPos.Y.Offset + d.Y, 6, math.max(6, v.Y - 48))
				panel.Position = UDim2.new(0, ax, 0, ay)
			end
		end))
		addConnection(UserInputService.InputEnded:Connect(function(input)
			if input == activeDrag then
				activeDrag, dragStart, startPos = nil, nil, nil
			end
		end))

		shaderUiRefresh()
		return gui
	end

	local function toggleShaderPanel()
		local gui = ensureShaderGui()
		shaderPanelVisible = not shaderPanelVisible
		gui.Enabled = shaderPanelVisible
		if shaderUiRefresh then shaderUiRefresh() end
	end

	-- // Floating Phase Timer GUI + tombol FX
	local timerRefs = nil

	local function createTimerGui()
		if not CONFIG.ShowTimerGui then return nil end
		if state.timerGui and state.timerGui.Parent and timerRefs then return timerRefs end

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
		local showFx = CONFIG.ShowShaderBtn
		local expandedW = showFx and math.clamp(vpW - 120, 248, 286) or math.clamp(vpW - 140, 212, 248)
		local collapsedW = showFx and 138 or 112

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
		Instance.new("UICorner", card).CornerRadius = UDim.new(0, 14)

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

		local rightReserve = showFx and 148 or 126
		local phaseLbl = Instance.new("TextLabel")
		phaseLbl.Name = "PhaseLabel"
		phaseLbl.Size = UDim2.new(1, -rightReserve, 0, 15)
		phaseLbl.Position = UDim2.new(0, 25, 0, 6)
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
		subLbl.Size = UDim2.new(1, -rightReserve, 0, 13)
		subLbl.Position = UDim2.new(0, 25, 0, 22)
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
		timeLbl.Size = UDim2.new(0, 58, 0, 22)
		timeLbl.Position = UDim2.new(1, showFx and -60 or -34, 0.5, -2)
		timeLbl.BackgroundTransparency = 1
		timeLbl.Font = Enum.Font.Code
		timeLbl.Text = "--:--"
		timeLbl.TextSize = 15
		timeLbl.TextColor3 = Color3.fromRGB(245, 245, 247)
		timeLbl.TextXAlignment = Enum.TextXAlignment.Right
		timeLbl.Parent = card

		local fxBtn = nil
		if showFx then
			fxBtn = Instance.new("TextButton")
			fxBtn.Name = "FxButton"
			fxBtn.AnchorPoint = Vector2.new(1, 0.5)
			fxBtn.Size = UDim2.new(0, 24, 0, 20)
			fxBtn.Position = UDim2.new(1, -32, 0.5, -2)
			fxBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			fxBtn.BackgroundTransparency = 0.90
			fxBtn.BorderSizePixel = 0
			fxBtn.Font = Enum.Font.GothamBold
			fxBtn.Text = "FX"
			fxBtn.TextSize = 9
			fxBtn.TextColor3 = Color3.fromRGB(232, 232, 238)
			fxBtn.AutoButtonColor = true
			fxBtn.Parent = card
			Instance.new("UICorner", fxBtn).CornerRadius = UDim.new(0, 6)
			addConnection(fxBtn.MouseButton1Click:Connect(toggleShaderPanel))
		end

		local toggleBtn = Instance.new("TextButton")
		toggleBtn.Name = "ToggleButton"
		toggleBtn.AnchorPoint = Vector2.new(1, 0.5)
		toggleBtn.Size = UDim2.new(0, 20, 0, 20)
		toggleBtn.Position = UDim2.new(1, -8, 0.5, -2)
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
			if showFx then
				timeLbl.Position = col and UDim2.new(1, -56, 0.5, 0) or UDim2.new(1, -60, 0.5, -2)
				timeLbl.Size = col and UDim2.new(0, 52, 0, 18) or UDim2.new(0, 58, 0, 22)
				fxBtn.Position = col and UDim2.new(1, -30, 0.5, 0) or UDim2.new(1, -32, 0.5, -2)
			else
				timeLbl.Position = col and UDim2.new(1, -30, 0.5, 0) or UDim2.new(1, -34, 0.5, -2)
				timeLbl.Size = col and UDim2.new(0, 56, 0, 18) or UDim2.new(0, 58, 0, 22)
			end
			timeLbl.TextSize = col and 13 or 15
			toggleBtn.Position = col and UDim2.new(1, -6, 0.5, 0) or UDim2.new(1, -8, 0.5, -2)
			toggleBtn.Text = col and "+" or "–"

			TweenService:Create(card, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = targetSize,
				Position = clampCardPosition(card.Position),
			}):Play()
			card:FindFirstChildOfClass("UICorner").CornerRadius = targetRadius
		end

		addConnection(toggleBtn.MouseButton1Click:Connect(function()
			timerState.collapsed = not timerState.collapsed
			applyCollapsedLayout()
		end))

		local activeDragInput, dragStart, startPos = nil, nil, nil
		addConnection(card.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				activeDragInput, dragStart, startPos = input, input.Position, card.Position
			end
		end))
		addConnection(UserInputService.InputChanged:Connect(function(input)
			if not activeDragInput or not dragStart or not startPos then return end
			local sameTouch = (activeDragInput.UserInputType == Enum.UserInputType.Touch and input == activeDragInput)
			local mouseMove = (activeDragInput.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement)
			if sameTouch or mouseMove then
				local delta = input.Position - dragStart
				card.Position = clampCardPosition(UDim2.new(
					startPos.X.Scale, startPos.X.Offset + delta.X,
					startPos.Y.Scale, startPos.Y.Offset + delta.Y
				))
			end
		end))
		addConnection(UserInputService.InputEnded:Connect(function(input)
			if input == activeDragInput then
				activeDragInput, dragStart, startPos = nil, nil, nil
			end
		end))

		timerRefs = {
			gui = gui, card = card, dot = dot, phaseLbl = phaseLbl,
			subLbl = subLbl, timeLbl = timeLbl, fill = fill, fxBtn = fxBtn,
		}
		return timerRefs
	end

	local function updateTimerGui(st)
		if not CONFIG.ShowTimerGui then return end
		local refs = timerRefs or createTimerGui()
		if not refs or not refs.gui or not refs.gui.Parent then return end

		local now = os.clock()
		local phase = st.phase or "IDLE"
		local meta = PHASE_META[phase] or PHASE_META.IDLE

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
		elseif phase ~= "IDLE" and timerState.lastSec ~= nil and (now - timerState.lastSyncAt) <= 4.0 then
			displaySec = math.max(0, timerState.lastSec - (now - timerState.lastSyncAt))
			isEstimated = true
		end

		refs.dot.BackgroundColor3 = meta.color
		refs.fill.BackgroundColor3 = meta.color
		refs.phaseLbl.Text = meta.label
		refs.timeLbl.Text = formatCountdown(displaySec)

		if refs.fxBtn then
			if shader.enabled then
				refs.fxBtn.BackgroundColor3 = Color3.fromRGB(244, 244, 246)
				refs.fxBtn.BackgroundTransparency = 0.08
				refs.fxBtn.TextColor3 = Color3.fromRGB(16, 16, 20)
			else
				refs.fxBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
				refs.fxBtn.BackgroundTransparency = 0.90
				refs.fxBtn.TextColor3 = Color3.fromRGB(232, 232, 238)
			end
		end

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

		-- Skala bar ronde normal minimal 180s (3:00) agar tidak terlihat penuh palsu di 00:10
		local barMax = (phase == "ROUND" or phase == "SPECIAL")
			and math.max(timerState.maxSec, 180)
			or timerState.maxSec
		local ratio = 0
		if displaySec ~= nil and barMax > 0 then
			ratio = math.clamp(displaySec / barMax, 0, 1)
		end
		TweenService:Create(
			refs.fill,
			TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = UDim2.new(ratio, 0, 1, 0) }
		):Play()
	end

	-- // Kirim Embed Discord (v5.4 Direct API + Stars Fix + Retry HTTP 429)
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

		local expLines = { "▸ **Level**     :  " .. levelDisplay }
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

		local cashLines
		if isTest then
			cashLines = {
				"▸ **Total**  :  `" .. formatNumber(stats.tokens) .. "`",
				"▸ **Status** :  `Siap Pantau`",
			}
		else
			cashLines = { "▸ **Round**  :  `" .. formatDelta(delta and delta.tokens) .. "`" }
			if CONFIG.ShowTotalCash then
				table.insert(cashLines, "▸ **Total**  :  `" .. formatNumber(stats.tokens) .. "`")
			end
			if CONFIG.ShowSessionTotals then
				table.insert(cashLines, "▸ **Sesi**   :  `+" .. formatNumber(session.tokensEarned) .. "`")
			end
		end

		local fields = {
			{ name = isTest and "⚡  DATA AWAL  ·  LEVEL & EXP" or "⚡  LEVEL & EXP", value = table.concat(expLines, "\n"), inline = false },
			{ name = evTitle, value = table.concat(starsLines, "\n"), inline = true },
			{ name = "💵  TOKENS (CASH)", value = table.concat(cashLines, "\n"), inline = true },
		}

		if CONFIG.ShowExtraStats then
			local otherLabel = usePoints and "Tickets" or "Points"
			local otherVal = usePoints and stats.tickets or stats.points
			local otherDel = delta and (usePoints and delta.tickets or delta.points) or nil
			local extraLines = {
				string.format(
					"▸ **%s** : `%s`%s  •  **Survivals** : `%s`%s  •  **Streak** : `%s`",
					otherLabel, formatNumber(otherVal), isTest and "" or formatInlineDelta(otherDel),
					formatNumber(stats.survivals), isTest and "" or formatInlineDelta(delta and delta.survivals), formatNumber(stats.streak)
				),
			}
			if CONFIG.ShowMultipliers and (stats.expMult or stats.tokensMult) then
				table.insert(extraLines, string.format("▸ **Boost** : `EXP x%.2f`  •  `Tokens x%.2f`", stats.expMult or 1, stats.tokensMult or 1))
			end
			if (not isTest) and CONFIG.ShowSessionTotals and session.rounds > 0 then
				table.insert(extraLines, string.format("▸ **Total Sesi** : `+%s EXP`  •  `%d Round`  •  `+%s Survivals`",
					formatNumber(session.expEarned), session.rounds, formatNumber(session.survivalsEarned)))
			end
			table.insert(fields, { name = isTest and "📊  SNAPSHOT AWAL" or "📊  RINGKASAN SESI", value = table.concat(extraLines, "\n"), inline = false })
		end

		local okTime, isoTime = pcall(os.date, "!%Y-%m-%dT%H:%M:%SZ")
		local payload = {
			username = "Evade Tracker",
			embeds = {{
				author = { name = "❄️  EVADE TRACKER  ·  WINTER 2026" },
				title = title,
				description = table.concat(descLines, "\n"),
				color = embedColor,
				fields = fields,
				footer = { text = isTest and ("🔒 DisplayName disensor · Tanpa Username / UserId · v" .. state.version) or ("🔒 DisplayName disensor · Tanpa Username / UserId · Round #" .. tostring(roundNumber) .. " · v" .. state.version) },
				timestamp = okTime and isoTime or nil,
			}},
		}

		local okJson, body = pcall(function() return HttpService:JSONEncode(payload) end)
		if not okJson then
			warnLog("Gagal encode JSON:", body)
			return false
		end

		for attempt = 1, 2 do
			if not isAlive() then return false end
			local okReq, res = pcall(function()
				return httpReq({ Url = CONFIG.WebhookURL, Method = "POST", Headers = { ["Content-Type"] = "application/json" }, Body = body })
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
				warnLog("Rate limit Discord (429), retry 2.5 detik...")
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
		if not isAlive() or processingRoundEnd then return end
		local now = os.clock()
		if (now - lastSentTime) < CONFIG.CooldownSeconds then return end
		local elapsed = now - roundStartTime
		if elapsed < CONFIG.MinRoundSeconds then return end

		processingRoundEnd = true
		log("Round selesai terdeteksi (" .. tostring(reason) .. "), menunggu reward masuk...")

		task.spawn(function()
			local ok, err = pcall(function()
				local snapBefore = lastReportedStats
				task.wait(CONFIG.RewardWaitSeconds)
				if not isAlive() then return end

				local endStats = readStats()
				local pollStart = os.clock()
				local firstOtherChangeAt = nil

				while isAlive() and (os.clock() - pollStart) < 7.5 do
					local d = computeDelta(snapBefore, endStats)
					if d.leveledUp or (d.exp ~= nil and d.exp > 0) then break end
					if hasAnyChange(snapBefore, endStats) then
						if not firstOtherChangeAt then firstOtherChangeAt = os.clock()
						elseif (os.clock() - firstOtherChangeAt) >= CONFIG.ExpGraceSeconds then break end
					end
					task.wait(0.6)
					endStats = readStats()
				end
				if not isAlive() then return end

				local delta = computeDelta(snapBefore, endStats)
				if requireReward and not hasAnyPositiveDelta(delta) then
					log("Transisi tanpa reward baru (" .. tostring(reason) .. "), notif dilewati.")
				else
					session.rounds = session.rounds + 1
					if delta.exp and delta.exp > 0 then session.expEarned = session.expEarned + delta.exp end
					if delta.tokens and delta.tokens > 0 then session.tokensEarned = session.tokensEarned + delta.tokens end
					if delta.tickets and delta.tickets > 0 then session.ticketsEarned = session.ticketsEarned + delta.tickets end
					if delta.points and delta.points > 0 then session.pointsEarned = session.pointsEarned + delta.points end
					if delta.survivals and delta.survivals > 0 then session.survivalsEarned = session.survivalsEarned + delta.survivals end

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
				if not roundActive then roundStartTime = os.clock() end
			end)
			if not ok then warnLog("Error saat memproses round selesai:", err) end
			processingRoundEnd = false
		end)
	end

	-- // Inisialisasi
	for _ = 1, 6 do
		if not isAlive() then return end
		lastReportedStats = readStats()
		if lastReportedStats.level ~= nil and lastReportedStats.expCur ~= nil then break end
		task.wait(0.4)
	end
	if not isAlive() then return end

	if CONFIG.ShowShaderBtn then
		ensureShaderGui()
	end
	if shader.enabled then
		refreshAllShader(true, true)
	end

	createTimerGui()
	local initState = readRoundState()
	updateTimerGui(initState)

	if initState.inRound then
		roundActive = true
		roundStartTime = os.clock()
	end

	showToast(
		isReExecute and "reload" or "active",
		"Evade Tracker v5.4 " .. (isReExecute and "Reload" or "Aktif"),
		"Live Timer fix & Shader FX siap.",
		4.0
	)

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
					cachedRoundTimerLbl = nil
					cachedInterTimerLbl = nil
					voteTrack.lastSec = nil
					voteTrack.lastChangeAt = now
					log("Round mulai (" .. st.src .. ")")
					if shader.enabled and (shader.floorGloss ~= "Off" or shader.avatarMirror) then
						task.delay(3.0, function()
							if isAlive() and shader.enabled then
								applyFloorsScan()
								if shader.avatarMirror then rebuildMirrorClone() end
							end
						end)
					end
				end
			elseif roundActive then
				notInRoundTime = notInRoundTime + step
				if st.isIntermission or notInRoundTime >= 2.0 then
					roundActive = false
					notInRoundTime = 0
					cachedRoundTimerLbl = nil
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
					if (d.survivals and d.survivals > 0) or ((d.tokens and d.tokens > 0) and (d.leveledUp or (d.exp and d.exp > 0))) then
						triggerRoundEnded("Reward Watcher", false)
					end
				end
			end

			if CONFIG.DebugMode then
				log("PHASE:", st.phase, "| sec:", tostring(st.timerSec), "| tSrc:", tostring(st.timerSrc), "| src:", st.src)
			end

			task.wait(step)
		end
	end)

	log("Aktif (v5.4 — Direct API + Live Vote/Round Timer + Shader FX). Menunggu round...")
end, function(err)
	return debug.traceback(tostring(err), 2)
end)

if not okBoot then
	warnLog("Gagal startup:", bootErr)
	pcall(state.cleanup)
end
