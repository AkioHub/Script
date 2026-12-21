-- // Evade Winter Event 2026 — Round Webhook Notifier (v4.2)
-- // Verified paths for Evade Version 51.2.6
-- // Features: Auto Re-Execute, Multi-Instance Path Collector (anti-stale duplicate),
-- //           Upgraded EXP Fallback + Label Cache, In-Game Toast, Session Tracker
-- // GitHub-Safe: Webhook URL diambil dari getgenv().EvadeWebhook

local env = (type(getgenv) == "function" and getgenv()) or _G
local STATE_KEY = "_EvadeWebhookState"
local RUN_ID_KEY = "_EvadeWebhookRunId"

local userCfg = (type(env.EvadeWebhookConfig) == "table" and env.EvadeWebhookConfig) or {}

-- // RE-EXECUTE: Hentikan & bersihkan instance lama (support v3.0 - v4.2)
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
	version = "4.2",
	startedAt = os.clock(),
	connections = {},
	toastGui = nil,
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
	if env[STATE_KEY] == state then
		env[STATE_KEY] = nil
	end
	log("Instance lama (run #" .. tostring(myRunId) .. ") dihentikan & dibersihkan.")
end

env._EvadeWebhookCleanup = state.cleanup

if isReExecute then
	log("Re-execute terdeteksi -> reload v4.2 (run #" .. tostring(myRunId) .. ")...")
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
	local HttpService = game:GetService("HttpService")
	local TweenService = game:GetService("TweenService")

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
		ShowExpSource = (userCfg.ShowExpSource == true), -- true jika ingin lihat sumber path EXP di embed
		DebugMode = (userCfg.DebugMode == true),
		CooldownSeconds = tonumber(userCfg.CooldownSeconds) or 20,
		MinRoundSeconds = tonumber(userCfg.MinRoundSeconds) or 15,
		RewardWaitSeconds = tonumber(userCfg.RewardWaitSeconds) or 3.5,
		ExpGraceSeconds = tonumber(userCfg.ExpGraceSeconds) or 3.5,
		MaskStyle = userCfg.MaskStyle or "edge",            -- "edge" (K***E) | "half" (Ki***) | "full" (******)
		EventCurrency = userCfg.EventCurrency or "Tickets", -- "Tickets" (Stars) | "Points"
		ShowTotalCash = (userCfg.ShowTotalCash ~= false),
		ShowRoundDuration = (userCfg.ShowRoundDuration ~= false),
		ShowProgressBar = (userCfg.ShowProgressBar ~= false),
		ShowExtraStats = (userCfg.ShowExtraStats ~= false),
		ShowSessionTotals = (userCfg.ShowSessionTotals ~= false),
		Colors = {
			Running = userColors.Running or 0x34D399,
			Round = userColors.Round or 0xD4D4D8,
			LevelUp = userColors.LevelUp or 0xF5C542,
		},
	}

	-- // Path Terkunci (Evade v51.2.6)
	local PATHS = {
		LevelFolder = { "HomePage", "Root", "Bottom", "Level" },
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
	local notInRoundStreak = 0
	local processingRoundEnd = false
	local lastReportedStats = nil
	local cachedExpLabel = nil
	local hookedExpLabel = nil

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

	-- // In-Game Toast Notification (iOS Dark Glassmorphism)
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

				local card = Instance.new("Frame")
				card.Name = "ToastCard"
				card.AnchorPoint = Vector2.new(0.5, 0)
				card.Size = UDim2.new(0, cardW, 0, 50)
				card.Position = UDim2.new(0.5, 0, 0, 26)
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
					Position = UDim2.new(0.5, 0, 0, 58),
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
					Position = UDim2.new(0.5, 0, 0, 32),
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

	-- // Multi-Instance GUI Path Helpers (tangani duplicate HomePage / label)
	local function collectByPath(root, parts, idx, out)
		if not root then
			return
		end
		if idx > #parts then
			table.insert(out, root)
			return
		end
		local target = parts[idx]
		for _, ch in ipairs(root:GetChildren()) do
			if ch.Name == target then
				collectByPath(ch, parts, idx + 1, out)
			end
		end
	end

	local function stripRichText(raw)
		if type(raw) ~= "string" then
			return ""
		end
		return (raw:gsub("<[^>]->", ""))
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

	local function getAllTextObjects(parts)
		local found = {}
		collectByPath(PlayerGui, parts, 1, found)
		local out = {}
		for _, inst in ipairs(found) do
			if inst:IsA("TextLabel") or inst:IsA("TextButton") then
				table.insert(out, inst)
			end
		end
		return out
	end

	local function getBestLabel(parts)
		local list = getAllTextObjects(parts)
		local firstValid = nil
		for _, lbl in ipairs(list) do
			if isVisibleNow(lbl) then
				return lbl
			end
			if not firstValid then
				firstValid = lbl
			end
		end
		return firstValid
	end

	local function getBestText(parts, fallbackParts)
		local list = getAllTextObjects(parts)
		local firstNonEmpty = nil
		for _, lbl in ipairs(list) do
			local t = stripRichText(lbl.Text)
			if t ~= "" then
				if isVisibleNow(lbl) then
					return t
				end
				if not firstNonEmpty then
					firstNonEmpty = t
				end
			end
		end
		if firstNonEmpty then
			return firstNonEmpty
		end
		if fallbackParts then
			return getBestText(fallbackParts, nil)
		end
		return nil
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

	-- // Helper Parsing & Formatting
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
		-- Tolak format timer (02:59), tapi tetap izinkan label seperti "EXP: 185/964"
		if clean:match("%d+:%d+") then
			return nil, nil
		end
		local curStr, maxStr = clean:match("([%d,%.]+[KkMmBb]?)%s*/%s*([%d,%.]+[KkMmBb]?)")
		if not curStr or not maxStr then
			return nil, nil
		end
		local cur = parseNumber(curStr)
		local mx = parseNumber(maxStr)
		if cur and mx and mx > 0 and cur >= 0 and cur <= mx * 1.5 then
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

	-- // Filter Path Non-EXP Player (jangan blokir homepage.root.bottom.level.experience / .Face!)
	local IGNORE_EXP_SUBSTRINGS = {
		"inventorypage", "characterview", "upgrades", "itempanel",
		"shoppage", "eventpage", "missionspage", "medalpage",
		"leaderboard", "chat", "touchgui", "evadewebhooktoastui",
		"freecam", "pagetabs", "purchaseprompt", "rewardprompt",
		"preRound", "preround", "queue",
	}

	local IGNORE_EXP_WORDS = {
		"player", "alive", "hp", "health", "ammo", "stamina",
		"fps", "ping", "memory", "distance", "timer", "survival",
		"owned", "mission", "quest", "speed", "damage",
	}

	local function isIgnoredExpPath(fullLower)
		for _, bad in ipairs(IGNORE_EXP_SUBSTRINGS) do
			if fullLower:find(bad, 1, true) then
				return true
			end
		end
		for _, word in ipairs(IGNORE_EXP_WORDS) do
			if fullLower:find(word, 1, true) then
				return true
			end
		end
		return false
	end

	local function isBetterExpCandidate(a, b, refMax)
		if not b then
			return true
		end
		-- Sama-sama punya max sama: selalu utamakan nilai EXP lebih besar (cegah ketarik label bayangan/lama)
		if a.max == b.max then
			if a.cur ~= b.cur then
				return a.cur > b.cur
			end
			if a.vis ~= b.vis then
				return a.vis
			end
			if a.isDirect ~= b.isDirect then
				return a.isDirect
			end
			return false
		end
		-- Beda max (kemungkinan level up): utamakan yang visible dan dalam rentang wajar (1x - 2.5x refMax)
		if refMax and refMax > 0 then
			local aOk = (a.max >= refMax and a.max <= refMax * 2.5)
			local bOk = (b.max >= refMax and b.max <= refMax * 2.5)
			if aOk ~= bOk then
				return aOk
			end
		end
		if a.vis ~= b.vis then
			return a.vis
		end
		return a.max > b.max
	end

	local function hookExpObject(obj)
		if obj and obj ~= hookedExpLabel and (obj:IsA("TextLabel") or obj:IsA("TextButton")) then
			hookedExpLabel = obj
			addConnection(obj:GetPropertyChangedSignal("Text"):Connect(function()
				if isAlive() and CONFIG.DebugMode then
					log("EXP HUD berubah [" .. getShortPath(obj) .. "] ->", stripRichText(obj.Text))
				end
			end))
		end
	end

	-- // Baca Level & EXP Terbaik dari Semua Copy HomePage.Root.Bottom.Level + cachedExpLabel
	local function readLevelAndExp(refMax)
		local levelFolders = {}
		collectByPath(PlayerGui, PATHS.LevelFolder, 1, levelFolders)

		local bestLevel, bestLevelVis = nil, false
		local bestExp = nil

		for _, folder in ipairs(levelFolders) do
			local descs = folder:GetDescendants()
			for _, obj in ipairs(descs) do
				if obj:IsA("TextLabel") or obj:IsA("TextButton") then
					local raw = stripRichText(obj.Text)
					if raw ~= "" and #raw <= 48 then
						local vis = isVisibleNow(obj)
						local c, m = parseExpPair(raw)
						if c and m then
							local cand = {
								cur = c,
								max = m,
								vis = vis,
								raw = raw,
								src = getShortPath(obj),
								isDirect = (obj.Name == "Experience" or (obj.Parent and obj.Parent.Name == "Experience")),
								obj = obj,
							}
							if isBetterExpCandidate(cand, bestExp, refMax) then
								bestExp = cand
							end
						elseif not raw:find("/", 1, true) and not raw:match("%d+:%d+") and raw:match("%d") then
							local pName = obj.Parent and obj.Parent.Name or ""
							local isLvlLabel = (obj.Name == "Level")
								or (pName == "Level" and (obj.Name == "Face" or obj.Name == "Label" or obj.Name == "Text"))
							if isLvlLabel then
								local lv = parseNumber(raw)
								if lv and lv > 0 and lv < 10000 then
									if bestLevel == nil
										or (vis and not bestLevelVis)
										or (vis == bestLevelVis and lv > bestLevel)
									then
										bestLevel = lv
										bestLevelVis = vis
									end
								end
							end
						end
					end
				end
			end
		end

		-- Cek juga label alternatif yang sebelumnya sudah ditemukan & di-cache
		if cachedExpLabel and cachedExpLabel.Parent then
			local raw = stripRichText(cachedExpLabel.Text)
			local c, m = parseExpPair(raw)
			if c and m then
				local cand = {
					cur = c,
					max = m,
					vis = isVisibleNow(cachedExpLabel),
					raw = raw,
					src = getShortPath(cachedExpLabel),
					isDirect = false,
					obj = cachedExpLabel,
				}
				if isBetterExpCandidate(cand, bestExp, refMax) then
					bestExp = cand
				end
			else
				cachedExpLabel = nil
			end
		else
			cachedExpLabel = nil
		end

		if bestExp and bestExp.obj then
			hookExpObject(bestExp.obj)
		end

		return bestLevel, bestExp
	end

	-- // Global Scan PlayerGui untuk menemukan label EXP yang lebih tinggi (duplikat / .Face / ScreenGui lain)
	local function scanBestGlobalExp(refMax, refCur, debugDump)
		local okD, descs = pcall(function()
			return PlayerGui:GetDescendants()
		end)
		if not okD or not descs then
			return nil
		end

		local best = nil
		local dumped = debugDump and {} or nil

		for _, obj in ipairs(descs) do
			if obj:IsA("TextLabel") or obj:IsA("TextButton") then
				local raw = stripRichText(obj.Text)
				if raw ~= "" and #raw <= 40 and raw:find("/", 1, true) then
					local c, m = parseExpPair(raw)
					if c and m and m >= 50 then
						local shortPath = getShortPath(obj)
						local lower = shortPath:lower()
						local vis = isVisibleNow(obj)
						if dumped then
							table.insert(dumped, (vis and "[V] " or "[H] ") .. shortPath .. " => " .. raw)
						end
						if not isIgnoredExpPath(lower) then
							local isSameMaxUpgrade = (refMax and m == refMax and c > (refCur or -1))
							local isLevelUpCandidate = (refMax and vis and m > refMax and m <= refMax * 2.5
								and (lower:find("level", 1, true) or lower:find("exp", 1, true) or lower:find("xp", 1, true)))
							local isUnknownFallback = (not refMax and vis
								and (lower:find("level", 1, true) or lower:find("exp", 1, true) or lower:find("xp", 1, true)))

							if isSameMaxUpgrade or isLevelUpCandidate or isUnknownFallback then
								local cand = {
									cur = c,
									max = m,
									vis = vis,
									raw = raw,
									src = shortPath,
									isDirect = (obj.Name == "Experience" or (obj.Parent and obj.Parent.Name == "Experience")),
									obj = obj,
								}
								if isBetterExpCandidate(cand, best, refMax) then
									best = cand
								end
							end
						end
					end
				end
			end
		end

		if dumped and #dumped > 0 then
			log("Daftar semua label angka/max di PlayerGui (" .. #dumped .. "):")
			for i = 1, math.min(#dumped, 15) do
				log("  •", dumped[i])
			end
		end

		return best
	end

	-- // Baca Stats Lengkap
	local function readStats(allowGlobalScan)
		local refMax = lastReportedStats and lastReportedStats.expMax or nil
		local refCur = lastReportedStats and lastReportedStats.expCur or nil

		local level, expCand = readLevelAndExp(refMax)

		if allowGlobalScan then
			local scanRefMax = (expCand and expCand.max) or refMax
			local scanRefCur = (expCand and expCand.cur) or refCur or 0
			if refMax and scanRefMax == refMax and refCur and refCur > scanRefCur then
				scanRefCur = refCur
			end
			local alt = scanBestGlobalExp(scanRefMax, scanRefCur, CONFIG.DebugMode)
			if alt and (not expCand or isBetterExpCandidate(alt, expCand, scanRefMax)) then
				if not expCand or alt.cur ~= expCand.cur or alt.max ~= expCand.max then
					log("EXP live ditemukan:", alt.raw, "dari", alt.src)
				end
				expCand = alt
				cachedExpLabel = alt.obj
				hookExpObject(alt.obj)
			end
		end

		local verRaw = getBestText(PATHS.Version)
		local version = verRaw and (verRaw:match("([%d%.]+)") or verRaw) or nil

		return {
			level = level,
			expCur = expCand and expCand.cur or nil,
			expMax = expCand and expCand.max or nil,
			expSrc = expCand and expCand.src or nil,
			expRaw = expCand and expCand.raw or nil,
			tokens = parseNumber(getBestText(PATHS.Tokens, PATHS.TokensFallback)),
			points = parseNumber(getBestText(PATHS.Points, PATHS.PointsFallback)),
			tickets = parseNumber(getBestText(PATHS.Tickets)),
			vouchers = parseNumber(getBestText(PATHS.Vouchers)),
			survivals = parseNumber(getBestText(PATHS.Survivals)),
			streak = parseNumber(getBestText(PATHS.Streak)),
			version = version,
		}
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
			-- Fallback jika teks Level telat naik tapi expMax sudah pindah ke level baru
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

	-- // Deteksi Status Round dari UI Resmi v51.2.6
	local function readRoundState()
		local interAbout = getBestLabel(PATHS.IntermissionAbout)
		local interTimer = getBestLabel(PATHS.IntermissionTimer)
		local specAbout = getBestLabel(PATHS.SpectateAbout)
		local hudAbout = getBestLabel(PATHS.HudRoundAbout)
		local hudTimer = getBestLabel(PATHS.HudRoundTimer)
		local ingameTimer = getBestLabel(PATHS.HudIngameTimer)
		local normalTitle = getBestLabel(PATHS.NormalRoundTitle)
		local specialTitle = getBestLabel(PATHS.SpecialRoundTitle)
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
		local roundSrc = nil

		if not isIntermission then
			local specUpper = specAbout and string.upper(stripRichText(specAbout.Text)) or ""
			if specAbout and isVisibleNow(specAbout) and (specUpper:find("ROUND ACTIVE", 1, true) or specUpper:find("SPECIAL ROUND", 1, true)) then
				inRound = true
				roundSrc = "Spectate.RoundTimer"
			elseif ingameTimer and isVisibleNow(ingameTimer) and (parseTimerSeconds(ingameTimer.Text) or 0) > 0 then
				inRound = true
				roundSrc = "GameHud.IngameRoundTimer"
			elseif hudTimer and isVisibleNow(hudTimer) and (parseTimerSeconds(hudTimer.Text) or 0) > 0 then
				inRound = true
				roundSrc = "GameHud.RoundTimer.Timer"
			elseif (normalTitle and isVisibleNow(normalTitle)) or (specialTitle and isVisibleNow(specialTitle)) then
				inRound = true
				roundSrc = "GameHud.RoundBanner"
			elseif (gameHudGui and gameHudGui:IsA("ScreenGui") and gameHudGui.Enabled)
				or (gameOverlayGui and gameOverlayGui:IsA("ScreenGui") and gameOverlayGui.Enabled)
			then
				inRound = true
				roundSrc = "GameHud.Enabled"
			end
		end

		local inHome = (homeGui and homeGui:IsA("ScreenGui") and homeGui.Enabled) == true

		return {
			inRound = inRound,
			isIntermission = isIntermission,
			inHome = inHome,
			src = roundSrc or interSrc or (inHome and "HomePage" or "Idle"),
		}
	end

	-- // Kirim Embed Discord (v4.2 + Retry HTTP 429)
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
				or "〔 🟢 〕 SCRIPT SEDANG BERJALAN"
			embedColor = CONFIG.Colors.Running
		elseif leveledUp then
			title = "〔 🎉 〕 LEVEL UP!  •  ROUND #" .. tostring(roundNumber)
			embedColor = CONFIG.Colors.LevelUp
		else
			title = "〔 🏁 〕 ROUND SELESAI  •  #" .. tostring(roundNumber)
			embedColor = CONFIG.Colors.Round
		end

		local descLines = {
			"> **Profil**  ·  〔 `" .. maskedProfile .. "` 〕",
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
		if stats.expCur and stats.expMax then
			local remain = math.max(0, stats.expMax - stats.expCur)
			local nextLvl = stats.level and ("Lv. " .. tostring(stats.level + 1)) or "next level"
			table.insert(expLines, "▸ **Sisa EXP**  :  `" .. formatNumber(remain) .. "` ke **" .. nextLvl .. "**")
		end
		if CONFIG.ShowProgressBar then
			table.insert(expLines, "▸ **Progress**  :  " .. buildProgressBar(stats.expCur, stats.expMax, 10))
		end
		if CONFIG.ShowExpSource and stats.expSrc then
			table.insert(expLines, "▸ **EXP Src**   :  `" .. tostring(stats.expSrc) .. "`")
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
				"▸ **Status** :  `Siap Pantau`",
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

		-- Field 4: Extra stats & ringkasan sesi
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

				local endStats = readStats(false)
				local pollStart = os.clock()
				local firstOtherChangeAt = nil

				while isAlive() and (os.clock() - pollStart) < 8.5 do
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

					task.wait(0.8)
					endStats = readStats(false)
				end

				if not isAlive() then
					return
				end

				local delta = computeDelta(snapBefore, endStats)

				-- Jika EXP tetap <= 0 (stagnan / label duplikat), lakukan global scan PlayerGui
				if (delta.exp == nil or delta.exp <= 0) and not delta.leveledUp then
					endStats = readStats(true)
					delta = computeDelta(snapBefore, endStats)
					log("EXP setelah global scan:", tostring(endStats.expRaw), "| src:", tostring(endStats.expSrc))
				end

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

	-- // Inisialisasi: tunggu HUD siap, lalu langsung jalankan global scan EXP 1x agar langsung mengunci label live
	for _ = 1, 8 do
		if not isAlive() then
			return
		end
		lastReportedStats = readStats(false)
		if lastReportedStats.level ~= nil and lastReportedStats.tokens ~= nil then
			break
		end
		task.wait(0.5)
	end
	if not isAlive() then
		return
	end

	-- Scan global sekali saat startup agar angka EXP di layar (> 119/964) langsung terkunci
	lastReportedStats = readStats(true)
	log("EXP awal terkunci:", tostring(lastReportedStats.expRaw), "| src:", tostring(lastReportedStats.expSrc))

	local initState = readRoundState()
	if initState.inRound then
		roundActive = true
		roundStartTime = os.clock()
	end

	if isReExecute then
		showToast("reload", "Evade Tracker Di-reload", "Versi v" .. state.version .. " aktif · anti-duplikat ON.", 4.0)
	else
		showToast("active", "Evade Tracker Aktif", "Versi v" .. state.version .. " · memantau round.", 4.0)
	end

	if CONFIG.TestOnStart then
		task.spawn(function()
			local ok = sendWebhook(lastReportedStats, nil, true, nil, 0, initState.inRound)
			if not ok then
				showToast("error", "Webhook Gagal Terhubung", "Cek URL getgenv().EvadeWebhook.", 4.0)
			end
		end)
	end

	-- // Main Loop (1 detik sekali, hemat CPU/baterai mobile)
	task.spawn(function()
		while isAlive() do
			local st = readRoundState()

			if st.inRound then
				notInRoundStreak = 0
				if not roundActive then
					roundActive = true
					roundStartTime = os.clock()
					log("Round mulai (" .. st.src .. ")")
				end
			elseif roundActive then
				notInRoundStreak = notInRoundStreak + 1
				if st.isIntermission or notInRoundStreak >= 2 then
					roundActive = false
					notInRoundStreak = 0
					triggerRoundEnded(st.src, not st.isIntermission)
				end
			else
				if not processingRoundEnd
					and (os.clock() - lastSentTime) >= CONFIG.CooldownSeconds
					and (os.clock() - roundStartTime) >= CONFIG.MinRoundSeconds
				then
					local nowStats = readStats(false)
					local d = computeDelta(lastReportedStats, nowStats)
					local survUp = (d.survivals ~= nil and d.survivals > 0)
					local expAndCashUp = (d.tokens ~= nil and d.tokens > 0) and (d.leveledUp or (d.exp ~= nil and d.exp > 0))
					if survUp or expAndCashUp then
						triggerRoundEnded("Reward Watcher", false)
					end
				end
			end

			if CONFIG.DebugMode then
				log("STATE:", st.inRound and "ROUND" or (st.isIntermission and "INTERMISSION" or "IDLE"), "| src:", st.src)
			end

			task.wait(1)
		end
	end)

	log("Aktif (v4.2 — multi-instance + EXP fallback locked). Menunggu round selesai...")
end, function(err)
	return debug.traceback(tostring(err), 2)
end)

if not okBoot then
	warnLog("Gagal startup:", bootErr)
	pcall(state.cleanup)
end
