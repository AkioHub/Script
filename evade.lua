-- // Evade Winter Event 2026 — Round Webhook Notifier
-- // Compatible: Delta & executor berbasis request() / http_request()
-- // Safe for public GitHub (webhook diambil dari getgenv().EvadeWebhook)

if not game:IsLoaded() then
	game.Loaded:Wait()
end

-- Cleanup jika script dieksekusi ulang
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
local userCfg = getgenv().EvadeWebhookConfig or {}
local CONFIG = {
	WebhookURL = userCfg.WebhookURL or getgenv().EvadeWebhook or "",
	TestOnStart = (userCfg.TestOnStart ~= nil) and userCfg.TestOnStart or true,
	DebugMode = userCfg.DebugMode or false,
	CooldownSeconds = userCfg.CooldownSeconds or 20,
	MinRoundSeconds = userCfg.MinRoundSeconds or 20,
	RewardWaitSeconds = userCfg.RewardWaitSeconds or 3.5,
	MaskStyle = userCfg.MaskStyle or "edge", -- "edge" (A***o) | "half" (Ak***) | "full" (******)
	ShowTotalCash = (userCfg.ShowTotalCash ~= nil) and userCfg.ShowTotalCash or true,
	EmbedColor = 0x1C1C1E,
	-- Isi manual kalau hasil DebugMode nunjukkin nama Attribute/Value/TextLabel spesifik
	Overrides = userCfg.Overrides or {
		ExpAttrOrObj = nil,     -- contoh: "EXP" atau "XP"
		ExpMaxAttrOrObj = nil,  -- contoh: "MaxEXP" atau "RequiredXP"
		LevelAttrOrObj = nil,   -- contoh: "Level"
		StarsAttrOrObj = nil,   -- contoh: "Stars" / "WinterStars"
		CashAttrOrObj = nil,    -- contoh: "Tokens" / "Cash"
	},
}

local running = true
local connections = {}
local lastSentTime = 0
local roundActive = false
local roundStartTime = os.clock()
local processingRoundEnd = false
local baseline = nil
local detectedRoundSource = false
local lastLabelScan = 0
local cachedLabels = {
	exp = nil,
	level = nil,
	stars = nil,
	cash = nil,
}

local function addConnection(conn)
	if conn then
		table.insert(connections, conn)
	end
	return conn
end

local function log(...)
	print("[EvadeWebhook]", ...)
end

local function warnLog(...)
	warn("[EvadeWebhook]", ...)
end

getgenv()._EvadeWebhookCleanup = function()
	running = false
	for _, conn in ipairs(connections) do
		pcall(function()
			conn:Disconnect()
		end)
	end
	table.clear(connections)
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

-- // Helper Format & Parse Angka
local function parseNumber(raw)
	if type(raw) == "number" then
		return math.floor(raw + 0.5)
	end
	if type(raw) ~= "string" then
		return nil
	end
	local cleaned = raw:gsub(",", ""):gsub("%s+", "")
	local numStr, suffix = cleaned:match("([%d%.]+)([KkMmBb]?)")
	if not numStr then
		return nil
	end
	local n = tonumber(numStr)
	if not n then
		return nil
	end
	suffix = string.lower(suffix)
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
	if raw:find(":", 1, true) then
		return nil, nil -- Hindari format timer mm:ss
	end
	local curStr, maxStr = raw:match("([%d,%.]+[KkMmBb]?)%s*/%s*([%d,%.]+[KkMmBb]?)")
	if not curStr or not maxStr then
		return nil, nil
	end
	local cur = parseNumber(curStr)
	local mx = parseNumber(maxStr)
	if cur and mx and mx > 0 and cur >= 0 and cur <= mx * 1.1 then
		return cur, mx
	end
	return nil, nil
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
		return formatNumber(n) .. " (berkurang)"
	else
		return "+0"
	end
end

local function buildProgressBar(cur, mx, width)
	width = width or 10
	if not cur or not mx or mx <= 0 then
		return string.rep("░", width) .. " N/A"
	end
	local ratio = math.clamp(cur / mx, 0, 1)
	local filled = math.floor(ratio * width + 0.5)
	local pct = math.floor(ratio * 1000 + 0.5) / 10
	return string.rep("█", filled) .. string.rep("░", width - filled) .. string.format(" %.1f%%", pct)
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

		-- Default "edge": tampilkan huruf awal & akhir tiap kata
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

-- // Token Matcher (anti salah baca misal "RoundStarted" != "Stars")
local function tokenize(str)
	if type(str) ~= "string" then
		return " "
	end
	local normalized = str:gsub("(%l)(%u)", "%1 %2"):gsub("[^%a%d]", " "):lower()
	return " " .. normalized .. " "
end

local function hasToken(str, list)
	local padded = tokenize(str)
	for _, tk in ipairs(list) do
		if padded:find(" " .. tk .. " ", 1, true) then
			return true
		end
	end
	return false
end

local function getHierarchyName(inst)
	local parts = {}
	local cur = inst
	for _ = 1, 3 do
		if not cur or cur == PlayerGui or cur == game then
			break
		end
		table.insert(parts, cur.Name)
		cur = cur.Parent
	end
	return table.concat(parts, " ")
end

local function isGuiVisible(label)
	if not label or not label.Parent then
		return false
	end
	local cur = label
	while cur and cur ~= PlayerGui do
		if cur:IsA("ScreenGui") then
			return cur.Enabled
		end
		cur = cur.Parent
	end
	return false
end

-- // Scanner PlayerData / Attributes / leaderstats
local DATA_FOLDERS = {
	"leaderstats", "Stats", "PlayerData", "Data", "Currencies",
	"SavedData", "Info", "Currency", "Profile", "EventData", "WinterEvent",
}

local function scanObjectValues(container, depth, out)
	if not container or depth > 2 then
		return
	end
	local okAttrs, attrs = pcall(function()
		return container:GetAttributes()
	end)
	if okAttrs and attrs then
		for k, v in pairs(attrs) do
			if type(v) == "number" or type(v) == "string" then
				table.insert(out, { key = k, value = v, source = "Attr:" .. container.Name .. "." .. k })
			end
		end
	end

	local okChildren, children = pcall(function()
		return container:GetChildren()
	end)
	if not okChildren or not children then
		return
	end
	for _, child in ipairs(children) do
		if child:IsA("IntValue") or child:IsA("NumberValue") or child:IsA("StringValue") then
			table.insert(out, { key = child.Name, value = child.Value, source = child:GetFullName() })
		elseif child:IsA("Folder") or child:IsA("Configuration") then
			scanObjectValues(child, depth + 1, out)
		end
	end
end

local function collectPlayerEntries()
	local entries = {}
	local okAttrs, attrs = pcall(function()
		return LocalPlayer:GetAttributes()
	end)
	if okAttrs and attrs then
		for k, v in pairs(attrs) do
			if type(v) == "number" or type(v) == "string" then
				table.insert(entries, { key = k, value = v, source = "LocalPlayerAttr." .. k })
			end
		end
	end

	for _, folderName in ipairs(DATA_FOLDERS) do
		local folder = LocalPlayer:FindFirstChild(folderName)
		if folder then
			scanObjectValues(folder, 0, entries)
		end
	end
	return entries
end

-- // Scanner HUD TextLabel (dibatasi cooldown biar ringan di mobile Delta)
local function refreshGuiLabels(force)
	if not force and (os.clock() - lastLabelScan < 4) then
		return
	end
	lastLabelScan = os.clock()

	-- Reset cache hanya kalau parent sudah hilang
	for k, lbl in pairs(cachedLabels) do
		if lbl and not lbl.Parent then
			cachedLabels[k] = nil
		end
	end

	local okDesc, descendants = pcall(function()
		return PlayerGui:GetDescendants()
	end)
	if not okDesc or not descendants then
		return
	end

	local expCandidate, lvlCandidate, starCandidate, cashCandidate, pointsCandidate

	for _, obj in ipairs(descendants) do
		if obj:IsA("TextLabel") then
			local txt = obj.Text
			if type(txt) == "string" and txt ~= "" and #txt <= 48 then
				local ctx = getHierarchyName(obj)
				local lowerTxt = txt:lower()

				-- 1. EXP pair "1,240 / 3,500"
				local cExp, mExp = parseExpPair(txt)
				if cExp and mExp then
					local isIgnored = hasToken(ctx, { "player", "players", "alive", "queue", "slot", "server", "wave", "quest", "mission", "battlepass", "tier", "timer" })
					if not isIgnored then
						local isExpMatch = hasToken(ctx .. " " .. txt, { "exp", "xp", "experience", "level", "lvl", "progress" })
						if isExpMatch and not expCandidate then
							expCandidate = obj
						end
					end
				end

				-- 2. Level
				if not lvlCandidate then
					if lowerTxt:match("lvl?%.?%s*:?%s*%d+") or lowerTxt:match("level%s*:?%s*%d+") then
						if not hasToken(ctx, { "next", "req", "unlock", "buy", "quest", "pass", "tier" }) then
							lvlCandidate = obj
						end
					elseif hasToken(ctx, { "level", "lvl" })
						and not hasToken(ctx, { "exp", "xp", "bar", "fill", "next", "req", "max", "unlock", "tier", "pass", "title" })
						and txt:match("^%s*[%d,]+%s*$")
					then
						lvlCandidate = obj
					end
				end

				-- 3. Stars (Winter Event 2026)
				if not starCandidate
					and hasToken(ctx .. " " .. txt, { "star", "stars", "winterstar", "winterstars", "xmasstar", "xmasstars" })
					and not hasToken(ctx, { "start", "started", "starter", "restart", "cost", "price", "shop", "buy", "battlepass", "tier", "reward" })
					and not txt:find("/", 1, true)
					and not txt:find(":", 1, true)
					and txt:match("%d")
				then
					if isGuiVisible(obj) then
						starCandidate = obj
					end
				end

				-- 4. Cash / Tokens (point ijo)
				if hasToken(ctx, { "cash", "money", "token", "tokens", "credit", "credits" })
					or txt:match("^%s*%+?%$%s*[%d,%.]+[KkMmBb]?%s*$")
				then
					if not hasToken(ctx, { "cost", "price", "shop", "buy", "robux", "rbx", "pass", "gift" })
						and not txt:find("/", 1, true)
						and not txt:find(":", 1, true)
						and txt:match("%d")
						and isGuiVisible(obj)
					then
						if not cashCandidate then
							cashCandidate = obj
						end
					end
				elseif not pointsCandidate
					and hasToken(ctx, { "points", "point" })
					and not hasToken(ctx, { "checkpoint", "spawnpoint", "waypoint", "cost", "price", "shop", "buy", "pointshop" })
					and not txt:find("/", 1, true)
					and not txt:find(":", 1, true)
					and txt:match("%d")
					and isGuiVisible(obj)
				then
					pointsCandidate = obj
				end
			end
		end
	end

	cachedLabels.exp = cachedLabels.exp or expCandidate
	cachedLabels.level = cachedLabels.level or lvlCandidate
	cachedLabels.stars = cachedLabels.stars or starCandidate
	cachedLabels.cash = cachedLabels.cash or cashCandidate or pointsCandidate
end

-- // Ambil Snapshot Stats Lengkap
local function readStats(forceGuiScan)
	local s = {
		expCur = nil,
		expMax = nil,
		level = nil,
		stars = nil,
		cash = nil,
		sources = {},
	}

	local entries = collectPlayerEntries()
	local ov = CONFIG.Overrides

	local function matchOverride(entryKey, target)
		return target and string.lower(entryKey) == string.lower(target)
	end

	for _, e in ipairs(entries) do
		local num = parseNumber(e.value)
		local cPair, mPair = parseExpPair(tostring(e.value))

		-- Overrides manual diprioritaskan
		if matchOverride(e.key, ov.ExpAttrOrObj) then
			if cPair and mPair then
				s.expCur, s.expMax = cPair, mPair
			elseif num then
				s.expCur = num
			end
			s.sources.exp = e.source
		elseif matchOverride(e.key, ov.ExpMaxAttrOrObj) and num then
			s.expMax = num
			s.sources.expMax = e.source
		elseif matchOverride(e.key, ov.LevelAttrOrObj) and num then
			s.level = num
			s.sources.level = e.source
		elseif matchOverride(e.key, ov.StarsAttrOrObj) and num then
			s.stars = num
			s.sources.stars = e.source
		elseif matchOverride(e.key, ov.CashAttrOrObj) and num then
			s.cash = num
			s.sources.cash = e.source
		end
	end

	-- Auto-match dari Attribute / Folder
	for _, e in ipairs(entries) do
		local key = e.key
		local num = parseNumber(e.value)

		if not s.expMax and hasToken(key, { "maxexp", "maxxp", "expmax", "xpmax", "expneeded", "xpneeded", "neededxp", "requiredexp", "requiredxp" }) and num then
			s.expMax = num
			s.sources.expMax = e.source
		elseif not s.expCur and hasToken(key, { "exp", "xp", "experience" }) then
			local cPair, mPair = parseExpPair(tostring(e.value))
			if cPair and mPair then
				s.expCur, s.expMax = cPair, mPair
				s.sources.exp = e.source
			elseif num and not hasToken(key, { "max", "needed", "required", "total", "mult", "multiplier", "boost" }) then
				s.expCur = num
				s.sources.exp = e.source
			end
		end

		if not s.level and hasToken(key, { "level", "lvl" })
			and not hasToken(key, { "next", "max", "req", "needed", "exp", "xp", "pass", "tier", "prestige" })
			and num
		then
			s.level = num
			s.sources.level = e.source
		end

		if not s.stars and hasToken(key, { "stars", "star", "winterstars", "winterstar", "xmasstars", "eventcurrency" })
			and not hasToken(key, { "start", "started", "starter", "restart", "mult", "boost" })
			and num
		then
			s.stars = num
			s.sources.stars = e.source
		end

		if not s.cash and hasToken(key, { "cash", "money", "tokens", "token", "credits" })
			and not hasToken(key, { "cost", "price", "mult", "boost", "robux" })
			and num
		then
			s.cash = num
			s.sources.cash = e.source
		end
	end

	-- Fallback kedua untuk cash: "Points" (kalau belum ketemu cash/tokens)
	if not s.cash then
		for _, e in ipairs(entries) do
			if hasToken(e.key, { "points", "point" })
				and not hasToken(e.key, { "checkpoint", "spawnpoint", "waypoint", "pointshop" })
			then
				local num = parseNumber(e.value)
				if num then
					s.cash = num
					s.sources.cash = e.source
					break
				end
			end
		end
	end

	-- Fallback ke PlayerGui TextLabel bila ada yang belum terbaca
	if (not s.expCur or not s.expMax or not s.level or not s.stars or not s.cash) then
		refreshGuiLabels(forceGuiScan)

		if (not s.expCur or not s.expMax) and cachedLabels.exp and cachedLabels.exp.Parent then
			local c, m = parseExpPair(cachedLabels.exp.Text)
			if c and m then
				s.expCur, s.expMax = c, m
				s.sources.exp = "GUI:" .. cachedLabels.exp:GetFullName()
			end
		end

		if not s.level and cachedLabels.level and cachedLabels.level.Parent then
			local lv = parseNumber(cachedLabels.level.Text)
			if lv then
				s.level = lv
				s.sources.level = "GUI:" .. cachedLabels.level:GetFullName()
			end
		end

		if not s.stars and cachedLabels.stars and cachedLabels.stars.Parent then
			local st = parseNumber(cachedLabels.stars.Text)
			if st then
				s.stars = st
				s.sources.stars = "GUI:" .. cachedLabels.stars:GetFullName()
			end
		end

		if not s.cash and cachedLabels.cash and cachedLabels.cash.Parent then
			local ca = parseNumber(cachedLabels.cash.Text)
			if ca then
				s.cash = ca
				s.sources.cash = "GUI:" .. cachedLabels.cash:GetFullName()
			end
		end
	end

	return s
end

-- // Kirim Embed ke Discord Webhook (iOS Dark Monochrome Style)
local function sendWebhook(stats, delta, isTest)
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
	local title = isTest and "■ EVADE  ·  WEBHOOK TERHUBUNG" or "■ EVADE  ·  ROUND SELESAI"

	local expText
	if stats.expCur and stats.expMax then
		expText = formatNumber(stats.expCur) .. " / " .. formatNumber(stats.expMax)
		if delta and delta.exp and delta.exp > 0 then
			expText = expText .. " (+" .. formatNumber(delta.exp) .. ")"
		elseif delta and delta.leveledUp then
			expText = expText .. " (Level Up)"
		end
	elseif stats.expCur then
		expText = formatNumber(stats.expCur)
	else
		expText = "N/A"
	end

	local levelText = stats.level and tostring(stats.level) or "N/A"
	if delta and delta.leveledUp and stats.level then
		levelText = levelText .. "  ↑"
	end

	local barText = buildProgressBar(stats.expCur, stats.expMax, 10)
	local starsRoundText = isTest and "—" or formatDelta(delta and delta.stars)
	local starsTotalText = formatNumber(stats.stars)
	local cashRoundText = isTest and "—" or formatDelta(delta and delta.cash)
	local cashTotalText = formatNumber(stats.cash)

	local lines = {
		"```",
		"Profil       : 〔 " .. maskedProfile .. " 〕",
		"Level        : " .. levelText,
		"EXP          : " .. expText,
		"Progress     : " .. barText,
		"─────────────────────────────",
		"Stars Round  : " .. starsRoundText,
		"Total Stars  : " .. starsTotalText,
		"Cash Round   : " .. cashRoundText,
	}
	if CONFIG.ShowTotalCash then
		table.insert(lines, "Total Cash   : " .. cashTotalText)
	end
	table.insert(lines, "```")

	local payload = {
		username = "Evade Tracker",
		embeds = {
			{
				title = title,
				description = table.concat(lines, "\n"),
				color = CONFIG.EmbedColor,
				footer = {
					text = isTest
						and "Test notifikasi aktif · tanpa username / UserId"
						or "Evade Winter Event · tanpa username / UserId",
				},
				timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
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
			Headers = {
				["Content-Type"] = "application/json",
			},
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

-- // Hitung Selisih Sebelum vs Sesudah Round
local function computeDelta(beforeStats, afterStats)
	local d = {
		stars = nil,
		cash = nil,
		exp = nil,
		leveledUp = false,
	}

	if not beforeStats or not afterStats then
		return d
	end

	if beforeStats.stars ~= nil and afterStats.stars ~= nil then
		d.stars = afterStats.stars - beforeStats.stars
	end

	if beforeStats.cash ~= nil and afterStats.cash ~= nil then
		d.cash = afterStats.cash - beforeStats.cash
	end

	if beforeStats.level ~= nil and afterStats.level ~= nil and afterStats.level > beforeStats.level then
		d.leveledUp = true
		if beforeStats.expCur ~= nil and beforeStats.expMax ~= nil and afterStats.expCur ~= nil and (afterStats.level - beforeStats.level == 1) then
			d.exp = (beforeStats.expMax - beforeStats.expCur) + afterStats.expCur
		end
	elseif beforeStats.expCur ~= nil and afterStats.expCur ~= nil then
		d.exp = afterStats.expCur - beforeStats.expCur
	end

	return d
end

-- // Handler Utama Saat Round Selesai
local function triggerRoundEnded(reason)
	if not running or processingRoundEnd then
		return
	end
	local now = os.clock()
	if (now - lastSentTime) < CONFIG.CooldownSeconds then
		return
	end
	if (now - roundStartTime) < CONFIG.MinRoundSeconds then
		return
	end

	processingRoundEnd = true
	log("Round selesai terdeteksi (" .. tostring(reason) .. "), menunggu reward masuk...")

	task.spawn(function()
		task.wait(CONFIG.RewardWaitSeconds)

		local endStats = readStats(true)
		-- Polling ringan tambahan kalau angka reward belum masuk ke client
		for _ = 1, 4 do
			if not running then
				break
			end
			local changed = baseline and (
				(baseline.stars ~= nil and endStats.stars ~= nil and endStats.stars ~= baseline.stars)
				or (baseline.cash ~= nil and endStats.cash ~= nil and endStats.cash ~= baseline.cash)
				or (baseline.expCur ~= nil and endStats.expCur ~= nil and endStats.expCur ~= baseline.expCur)
				or (baseline.level ~= nil and endStats.level ~= nil and endStats.level ~= baseline.level)
			)
			if changed then
				break
			end
			task.wait(0.8)
			endStats = readStats(true)
		end

		local delta = computeDelta(baseline, endStats)
		local sent = sendWebhook(endStats, delta, false)
		if sent then
			lastSentTime = os.clock()
		end

		baseline = endStats
		roundStartTime = os.clock()
		processingRoundEnd = false
	end)
end

-- // Debug Inspector (berguna kalau Evade ganti nama path di update baru)
local function runDebugDump()
	log("─── DEBUG MODE DUMP ───")
	local snap = readStats(true)
	log("Terbaca -> EXP:", snap.expCur, "/", snap.expMax, "| LVL:", snap.level, "| Stars:", snap.stars, "| Cash:", snap.cash)
	for k, v in pairs(snap.sources) do
		log("Source [" .. k .. "]:", v)
	end

	local entries = collectPlayerEntries()
	log("Jumlah Attribute/Value player:", #entries)
	for _, e in ipairs(entries) do
		if type(e.value) == "number" or (type(e.value) == "string" and #e.value <= 24) then
			log("  •", e.key, "=", e.value, "(" .. e.source .. ")")
		end
	end

	local gameFolder = workspace:FindFirstChild("Game")
	if gameFolder then
		local statsFolder = gameFolder:FindFirstChild("Stats")
		if statsFolder then
			local okA, attrs = pcall(function() return statsFolder:GetAttributes() end)
			if okA and attrs then
				for k, v in pairs(attrs) do
					log("  [Game.Stats Attr]", k, "=", v)
				end
			end
			for _, ch in ipairs(statsFolder:GetChildren()) do
				if ch:IsA("ValueBase") then
					log("  [Game.Stats Val]", ch.Name, "=", ch.Value)
				end
			end
		end
	end
	log("─── SELESAI DEBUG ───")
end

-- // Layer 1: Deteksi dari workspace.Game.Stats
local function readWorkspaceRoundState()
	local gameFolder = workspace:FindFirstChild("Game")
	if not gameFolder then
		return nil
	end
	local statsFolder = gameFolder:FindFirstChild("Stats")
	if not statsFolder then
		return nil
	end

	local okA, attrs = pcall(function()
		return statsFolder:GetAttributes()
	end)
	if okA and attrs then
		for _, attrName in ipairs({ "RoundStarted", "InRound", "RoundActive", "IsRound" }) do
			if type(attrs[attrName]) == "boolean" then
				detectedRoundSource = true
				return attrs[attrName], "Game.Stats Attr:" .. attrName
			end
		end
		for _, attrName in ipairs({ "Intermission", "RoundOver" }) do
			if type(attrs[attrName]) == "boolean" then
				detectedRoundSource = true
				return not attrs[attrName], "Game.Stats Attr:" .. attrName
			end
		end
	end

	for _, valName in ipairs({ "RoundStarted", "InRound", "RoundActive" }) do
		local v = statsFolder:FindFirstChild(valName)
		if v and v:IsA("BoolValue") then
			detectedRoundSource = true
			return v.Value, "Game.Stats." .. valName
		end
	end
	for _, valName in ipairs({ "Intermission", "RoundOver" }) do
		local v = statsFolder:FindFirstChild(valName)
		if v and v:IsA("BoolValue") then
			detectedRoundSource = true
			return not v.Value, "Game.Stats." .. valName
		end
	end

	return nil
end

-- // Layer 2: Deteksi teks Round Over / Intermission pada UI
local END_KEYWORDS = {
	"round over", "round ended", "round complete", "round finished",
	"intermission", "next round in", "round summary", "round results",
}

local function checkEndBannerText(txt)
	if type(txt) ~= "string" or txt == "" or #txt > 40 then
		return false
	end
	local lower = txt:lower()
	for _, kw in ipairs(END_KEYWORDS) do
		if lower:find(kw, 1, true) then
			return true
		end
	end
	return false
end

addConnection(PlayerGui.DescendantAdded:Connect(function(inst)
	if not running or detectedRoundSource then
		return
	end
	if inst:IsA("TextLabel") then
		task.defer(function()
			if running and inst.Parent and isGuiVisible(inst) and checkEndBannerText(inst.Text) then
				triggerRoundEnded("UI Banner: " .. inst.Text)
			end
		end)
	end
end))

-- // Init Baseline + Test Webhook
baseline = readStats(true)
if CONFIG.DebugMode then
	runDebugDump()
end

if CONFIG.TestOnStart then
	task.spawn(function()
		sendWebhook(baseline, nil, true)
	end)
end

-- // Main Loop Ringan (1 detik sekali, hemat baterai & FPS mobile)
task.spawn(function()
	while running do
		local active, src = readWorkspaceRoundState()

		if active ~= nil then
			if active and not roundActive then
				roundActive = true
				roundStartTime = os.clock()
				baseline = readStats(false)
				log("Round mulai terdeteksi (" .. tostring(src) .. ")")
			elseif (not active) and roundActive then
				roundActive = false
				triggerRoundEnded(src)
			end
		else
			-- Fallback reward spike jika path round state berubah di update baru
			if not processingRoundEnd and (os.clock() - lastSentTime) >= CONFIG.CooldownSeconds and (os.clock() - roundStartTime) >= CONFIG.MinRoundSeconds then
				local nowStats = readStats(false)
				if baseline then
					local expUp = (baseline.expCur and nowStats.expCur and nowStats.expCur > baseline.expCur)
						or (baseline.level and nowStats.level and nowStats.level > baseline.level)
					local cashUp = (baseline.cash and nowStats.cash and nowStats.cash > baseline.cash)
					if expUp and cashUp then
						triggerRoundEnded("Reward Spike Fallback")
					end
				end
			end
		end

		task.wait(1)
	end
end)

log("Aktif. Menunggu round selesai...")
