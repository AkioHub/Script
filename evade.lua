-- // Evade Winter Event 2026 — Round Webhook Notifier (v3.0)
-- // Locked paths verified on Evade Version 51.2.6
-- // Compatible : Delta & executor berbasis request() / http_request()
-- // GitHub-Safe: Webhook URL diambil dari getgenv().EvadeWebhook

if not game:IsLoaded() then
	game.Loaded:Wait()
end

-- Bersihkan instance lama jika dieksekusi ulang
if getgenv()._EvadeWebhookCleanup then
	pcall(getgenv()._EvadeWebhookCleanup)
end

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")

repeat
	task.wait(0.25)
until Players.LocalPlayer

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

-- // Konfigurasi (bisa di-override lewat getgenv().EvadeWebhookConfig)
local userCfg = type(getgenv().EvadeWebhookConfig) == "table" and getgenv().EvadeWebhookConfig or {}
local userColors = type(userCfg.Colors) == "table" and userCfg.Colors or {}

local CONFIG = {
	WebhookURL = userCfg.WebhookURL or getgenv().EvadeWebhook or "",
	TestOnStart = (userCfg.TestOnStart ~= false),
	DebugMode = (userCfg.DebugMode == true),
	CooldownSeconds = tonumber(userCfg.CooldownSeconds) or 20,
	MinRoundSeconds = tonumber(userCfg.MinRoundSeconds) or 15,
	RewardWaitSeconds = tonumber(userCfg.RewardWaitSeconds) or 3.5,
	MaskStyle = userCfg.MaskStyle or "edge",         -- "edge" (K***E) | "half" (Ki***) | "full" (******)
	EventCurrency = userCfg.EventCurrency or "Tickets", -- "Tickets" (141) | "Points" (35)
	ShowTotalCash = (userCfg.ShowTotalCash ~= false),
	ShowRoundDuration = (userCfg.ShowRoundDuration ~= false),
	ShowProgressBar = (userCfg.ShowProgressBar ~= false),
	ShowExtraStats = (userCfg.ShowExtraStats ~= false),
	Colors = {
		Round = userColors.Round or 0x1C1C1E,     -- Dark monochrome
		LevelUp = userColors.LevelUp or 0xF5C542, -- Gold saat Level Up
		Test = userColors.Test or 0x34D399,       -- Emerald saat test
	},
}

-- // Path Terkunci (Evade v51.2.6)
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

local running = true
local lastSentTime = 0
local roundActive = false
local roundStartTime = os.clock()
local notInRoundStreak = 0
local processingRoundEnd = false
local baseline = nil

local function log(...)
	print("[EvadeWebhook]", ...)
end

local function warnLog(...)
	warn("[EvadeWebhook]", ...)
end

getgenv()._EvadeWebhookCleanup = function()
	running = false
	log("Instance lama dibersihkan.")
end

-- // HTTP Request Finder (Delta friendly)
local function getHttpRequest()
	return request
		or http_request
		or (http and http.request)
		or (syn and syn.request)
		or (fluxus and fluxus.request)
end

-- // Helper GUI Path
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

-- // Helper Parsing & Format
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
		return formatNumber(n) .. " (terpakai)"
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
		return "`" .. string.rep("░", width) .. "`  **N/A**"
	end
	local ratio = math.clamp(cur / mx, 0, 1)
	local filled = math.floor(ratio * width + 0.5)
	local pct = math.floor(ratio * 1000 + 0.5) / 10
	return "`" .. string.rep("█", filled) .. string.rep("░", width - filled) .. "`  **" .. string.format("%.1f%%", pct) .. "**"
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

-- // Baca Stats Langsung dari Path Resmi
local function readStats()
	local expText = getText(PATHS.Experience)
	local expCur, expMax = parseExpPair(expText)

	local verRaw = getText(PATHS.Version)
	local version = verRaw and (verRaw:match("([%d%.]+)") or verRaw) or nil

	return {
		level = parseNumber(getText(PATHS.Level)),
		expCur = expCur,
		expMax = expMax,
		tokens = parseNumber(getText(PATHS.Tokens, PATHS.TokensFallback)),
		points = parseNumber(getText(PATHS.Points, PATHS.PointsFallback)),
		tickets = parseNumber(getText(PATHS.Tickets)),
		vouchers = parseNumber(getText(PATHS.Vouchers)),
		survivals = parseNumber(getText(PATHS.Survivals)),
		streak = parseNumber(getText(PATHS.Streak)),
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
	local interAbout = getTextLabel(PATHS.IntermissionAbout)
	local interTimer = getTextLabel(PATHS.IntermissionTimer)
	local specAbout = getTextLabel(PATHS.SpectateAbout)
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

-- // Kirim Embed Discord (Clean Dark + Simbol & Emoji)
local function sendWebhook(stats, delta, isTest, durationSec)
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

	local title, embedColor, statusText
	if isTest then
		title = "🎄  WEBHOOK TERHUBUNG"
		embedColor = CONFIG.Colors.Test
		statusText = "🟢 `Aktif & Siap`"
	elseif leveledUp then
		title = "🎉  ROUND SELESAI  ·  LEVEL UP!"
		embedColor = CONFIG.Colors.LevelUp
		statusText = "✅ `Selesai`"
	else
		title = "🏁  ROUND SELESAI"
		embedColor = CONFIG.Colors.Round
		statusText = "✅ `Selesai`"
	end

	local descLines = {
		"▸ **Profil**  :  〔 `" .. maskedProfile .. "` 〕",
	}
	if CONFIG.ShowRoundDuration then
		local durStr = isTest and "—" or formatDuration(durationSec)
		table.insert(descLines, "▸ **Durasi**  :  `" .. durStr .. "`  •  **Status** : " .. statusText)
	else
		table.insert(descLines, "▸ **Status**  :  " .. statusText)
	end
	if stats.version then
		table.insert(descLines, "▸ **Game**    :  `Evade v" .. stats.version .. "`")
	end
	table.insert(descLines, "──────────────────────")

	-- Field 1: Level & EXP
	local levelDisplay = stats.level and ("`Lv. " .. tostring(stats.level) .. "`") or "`N/A`"
	if leveledUp then
		levelDisplay = levelDisplay .. "  🔼 **LEVEL UP!**"
	end

	local expDisplay
	if stats.expCur and stats.expMax then
		expDisplay = "`" .. formatNumber(stats.expCur) .. " / " .. formatNumber(stats.expMax) .. "`"
		if delta and delta.exp and delta.exp > 0 then
			expDisplay = expDisplay .. "  ✨ *(+" .. formatNumber(delta.exp) .. ")*"
		elseif leveledUp then
			expDisplay = expDisplay .. "  ✨ *(Level Up)*"
		end
	elseif stats.expCur then
		expDisplay = "`" .. formatNumber(stats.expCur) .. "`"
	else
		expDisplay = "`N/A`"
	end

	local expLines = {
		"▸ **Level**    :  " .. levelDisplay,
		"▸ **EXP**      :  " .. expDisplay,
	}
	if CONFIG.ShowProgressBar then
		table.insert(expLines, "▸ **Progress** :  " .. buildProgressBar(stats.expCur, stats.expMax, 10))
	end

	-- Field 2: Stars / Event Currency (Tickets atau Points sesuai CONFIG.EventCurrency)
	local usePoints = string.lower(CONFIG.EventCurrency) == "points"
	local evTotal = usePoints and stats.points or stats.tickets
	local evDelta = delta and (usePoints and delta.points or delta.tickets) or nil
	local evTitle = usePoints and "⭐  STARS (POINTS)" or "⭐  STARS / TICKETS"

	local starsValue = table.concat({
		"▸ **Round**  :  `" .. (isTest and "—" or formatDelta(evDelta)) .. "`",
		"▸ **Total**  :  `" .. formatNumber(evTotal) .. "`",
	}, "\n")

	-- Field 3: Tokens (Cash / icon hijau)
	local cashLines = {
		"▸ **Round**  :  `" .. (isTest and "—" or formatDelta(delta and delta.tokens)) .. "`",
	}
	if CONFIG.ShowTotalCash then
		table.insert(cashLines, "▸ **Total**  :  `" .. formatNumber(stats.tokens) .. "`")
	end

	local fields = {
		{
			name = "⚡  LEVEL & EXP",
			value = table.concat(expLines, "\n"),
			inline = false,
		},
		{
			name = evTitle,
			value = starsValue,
			inline = true,
		},
		{
			name = "💵  TOKENS (CASH)",
			value = table.concat(cashLines, "\n"),
			inline = true,
		},
	}

	-- Field 4: Extra stats (biar kelihatan counter lain yang ikut naik)
	if CONFIG.ShowExtraStats then
		local otherLabel = usePoints and "Tickets" or "Points"
		local otherVal = usePoints and stats.tickets or stats.points
		local otherDel = delta and (usePoints and delta.tickets or delta.points) or nil
		local extraLine = string.format(
			"▸ **%s** : `%s`%s  •  **Survivals** : `%s`%s  •  **Streak** : `%s`",
			otherLabel,
			formatNumber(otherVal),
			isTest and "" or formatInlineDelta(otherDel),
			formatNumber(stats.survivals),
			isTest and "" or formatInlineDelta(delta and delta.survivals),
			formatNumber(stats.streak)
		)
		table.insert(fields, {
			name = "📊  STATISTIK LAINNYA",
			value = extraLine,
			inline = false,
		})
	end

	local okTime, isoTime = pcall(os.date, "!%Y-%m-%dT%H:%M:%SZ")
	local payload = {
		username = "Evade Tracker",
		embeds = {
			{
				author = {
					name = "❄️ EVADE  ·  WINTER EVENT 2026",
				},
				title = title,
				description = table.concat(descLines, "\n"),
				color = embedColor,
				fields = fields,
				footer = {
					text = isTest
						and "🔒 Test Notifikasi  •  DisplayName disensor (tanpa username / UserId)"
						or "🔒 Privasi Aman  •  DisplayName disensor (tanpa username / UserId)",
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
		log(isTest and "Test webhook terkirim." or "Notifikasi round selesai terkirim.")
		return true
	else
		warnLog("Webhook ditolak. Status:", code, res and (res.Body or res.StatusMessage) or "")
		return false
	end
end

-- // Handler Round Selesai
local function triggerRoundEnded(reason, requireReward)
	if not running or processingRoundEnd then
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
			local snapBefore = baseline
			task.wait(CONFIG.RewardWaitSeconds)
			if not running then
				return
			end

			local endStats = readStats()
			-- Polling ringan jika angka reward agak telat masuk
			for _ = 1, 6 do
				if not running then
					break
				end
				if hasAnyChange(snapBefore, endStats) then
					break
				end
				task.wait(0.8)
				endStats = readStats()
			end

			local delta = computeDelta(snapBefore, endStats)
			if requireReward and not hasAnyPositiveDelta(delta) then
				log("Transisi tanpa reward baru (" .. tostring(reason) .. "), notif dilewati.")
			else
				local sent = sendWebhook(endStats, delta, false, elapsed)
				if sent then
					lastSentTime = os.clock()
				end
			end

			if not roundActive then
				baseline = endStats
				roundStartTime = os.clock()
			end
		end)

		if not ok then
			warnLog("Error saat memproses round selesai:", err)
		end
		processingRoundEnd = false
	end)
end

-- // Inisialisasi
baseline = readStats()
local initState = readRoundState()
if initState.inRound then
	roundActive = true
	roundStartTime = os.clock()
end

if CONFIG.DebugMode then
	log("DEBUG INIT -> Lv:", baseline.level, "| EXP:", baseline.expCur, "/", baseline.expMax, "| Tokens:", baseline.tokens, "| Tickets:", baseline.tickets, "| Points:", baseline.points, "| Survivals:", baseline.survivals, "| Streak:", baseline.streak, "| State:", initState.src)
end

if CONFIG.TestOnStart then
	task.spawn(function()
		sendWebhook(baseline, nil, true, nil)
	end)
end

-- // Main Loop (1 detik sekali, hemat CPU/baterai)
task.spawn(function()
	while running do
		local st = readRoundState()

		if st.inRound then
			notInRoundStreak = 0
			if not roundActive then
				roundActive = true
				roundStartTime = os.clock()
				baseline = readStats()
				log("Round mulai (" .. st.src .. ")")
			end
		elseif roundActive then
			notInRoundStreak = notInRoundStreak + 1
			-- Jika INTERMISSION jelas tampil langsung proses; selain itu tunggu 2 detik biar tidak false-trigger pas respawn
			if st.isIntermission or notInRoundStreak >= 2 then
				roundActive = false
				notInRoundStreak = 0
				triggerRoundEnded(st.src, not st.isIntermission)
			end
		else
			-- Fallback Reward Watcher (kalau path timer/UI berubah atau player stay di Menu)
			if not processingRoundEnd
				and (os.clock() - lastSentTime) >= CONFIG.CooldownSeconds
				and (os.clock() - roundStartTime) >= CONFIG.MinRoundSeconds
			then
				local nowStats = readStats()
				local d = computeDelta(baseline, nowStats)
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

log("Aktif (v3.0 — Evade v51.2.6 locked). Menunggu round selesai...")
