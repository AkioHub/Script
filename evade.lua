-- // Evade Winter Event 2026 — Round Webhook Notifier (v2.0)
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
	MinRoundSeconds = tonumber(userCfg.MinRoundSeconds) or 20,
	RewardWaitSeconds = tonumber(userCfg.RewardWaitSeconds) or 3.5,
	MaskStyle = userCfg.MaskStyle or "edge", -- "edge" (A***o) | "half" (Ak***) | "full" (******)
	ShowTotalCash = (userCfg.ShowTotalCash ~= false),
	ShowRoundDuration = (userCfg.ShowRoundDuration ~= false),
	ShowProgressBar = (userCfg.ShowProgressBar ~= false),
	Colors = {
		Round = userColors.Round or 0x1C1C1E,     -- Dark sleek
		LevelUp = userColors.LevelUp or 0xF5C542, -- Gold saat Level Up
		Test = userColors.Test or 0x34D399,       -- Emerald saat test webhook
	},
	-- Isi manual jika hasil DebugMode menunjukkan nama Attribute/Value spesifik
	Overrides = type(userCfg.Overrides) == "table" and userCfg.Overrides or {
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
local lastStatusScan = 0

local seenStatusLabels = setmetatable({}, { __mode = "k" })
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
	table.clear(seenStatusLabels)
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

-- // Helper String, Angka & Format
local function stripRichText(raw)
	if type(raw) ~= "string" then
		return ""
	end
	return (raw:gsub("<[^>]->", ""))
end

local function parseNumber(raw)
	if type(raw) == "number" then
		return math.floor(raw + 0.5)
	end
	if type(raw) ~= "string" then
		return nil
	end
	local cleaned = stripRichText(raw):gsub(",", "")
	-- Suffix K/M/B hanya diterima bila tidak diikuti huruf lain (cegah "45 Min" -> 45M)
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
	if clean:find(":", 1, true) then
		return nil, nil -- Hindari format timer mm:ss
	end
	local curStr, maxStr = clean:match("([%d,%.]+[KkMmBb]?)%s*/%s*([%d,%.]+[KkMmBb]?)")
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
		return formatNumber(n) .. " (terpakai)"
	else
		return "+0"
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

		-- Default "edge": huruf awal & akhir tiap kata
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

-- // Token Matcher & GUI Helpers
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

local function isGuiVisible(obj)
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

local function isLabelValid(lbl, validator)
	if not lbl or not lbl.Parent then
		return false
	end
	return validator(lbl.Text)
end

-- // Scanner Attributes / Folders / leaderstats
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

-- // Scanner HUD TextLabel (cooldown agar ringan di mobile Delta)
local function refreshGuiLabels(force)
	if not force and (os.clock() - lastLabelScan < 4) then
		return
	end
	lastLabelScan = os.clock()

	-- Validasi cache: hapus bila parent hilang atau teks tak lagi cocok formatnya
	if cachedLabels.exp and not isLabelValid(cachedLabels.exp, function(t) return select(1, parseExpPair(t)) ~= nil end) then
		cachedLabels.exp = nil
	end
	if cachedLabels.level and not isLabelValid(cachedLabels.level, function(t) return parseNumber(t) ~= nil end) then
		cachedLabels.level = nil
	end
	if cachedLabels.stars and not isLabelValid(cachedLabels.stars, function(t) return parseNumber(t) ~= nil end) then
		cachedLabels.stars = nil
	end
	if cachedLabels.cash and not isLabelValid(cachedLabels.cash, function(t) return parseNumber(t) ~= nil end) then
		cachedLabels.cash = nil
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
			local txt = stripRichText(obj.Text)
			if txt ~= "" and #txt <= 48 then
				local ctx = getHierarchyName(obj)
				local lowerTxt = txt:lower()

				-- 1. EXP pair "1,240 / 3,500"
				if not cachedLabels.exp and not expCandidate then
					local cExp, mExp = parseExpPair(txt)
					if cExp and mExp then
						local isIgnored = hasToken(ctx, { "player", "players", "alive", "queue", "slot", "server", "wave", "quest", "mission", "battlepass", "tier", "timer" })
						if not isIgnored and hasToken(ctx .. " " .. txt, { "exp", "xp", "experience", "level", "lvl", "progress" }) then
							expCandidate = obj
						end
					end
				end

				-- 2. Level
				if not cachedLabels.level and not lvlCandidate then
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
				if not cachedLabels.stars and not starCandidate
					and hasToken(ctx .. " " .. txt, { "star", "stars", "winterstar", "winterstars", "xmasstar", "xmasstars" })
					and not hasToken(ctx, { "start", "started", "starter", "restart", "cost", "price", "shop", "buy", "battlepass", "tier", "reward" })
					and not txt:find("/", 1, true)
					and not txt:find(":", 1, true)
					and txt:match("%d")
					and isGuiVisible(obj)
				then
					starCandidate = obj
				end

				-- 4. Cash / Tokens (point ijo)
				if not cachedLabels.cash then
					if hasToken(ctx, { "cash", "money", "token", "tokens", "credit", "credits" })
						or txt:match("^%s*%+?%$%s*[%d,%.]+[KkMmBb]?%s*$")
					then
						if not hasToken(ctx, { "cost", "price", "shop", "buy", "robux", "rbx", "pass", "gift" })
							and not txt:find("/", 1, true)
							and not txt:find(":", 1, true)
							and txt:match("%d")
							and isGuiVisible(obj)
							and not cashCandidate
						then
							cashCandidate = obj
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

	-- 1. Prioritas Overrides manual
	for _, e in ipairs(entries) do
		local num = parseNumber(e.value)
		local cPair, mPair = parseExpPair(tostring(e.value))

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

	-- 2. Auto-match dari Attributes / Folders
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

	-- 3. Fallback kedua untuk cash: "Points"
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

	-- 4. Fallback ke PlayerGui TextLabel bila ada yang belum terbaca
	if not s.expCur or not s.expMax or not s.level or not s.stars or not s.cash then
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

-- // Kirim Embed ke Discord Webhook (Clean Dark + Simbol & Emoji)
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

	-- Baris Header / Description
	local descLines = {
		"▸ **Profil**  :  〔 `" .. maskedProfile .. "` 〕",
	}
	if CONFIG.ShowRoundDuration then
		table.insert(descLines, "▸ **Durasi**  :  `" .. (isTest and "—" or formatDuration(durationSec)) .. "`  •  **Status** : " .. statusText)
	else
		table.insert(descLines, "▸ **Status**  :  " .. statusText)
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

	-- Field 2: Stars (inline kiri)
	local starsRoundStr = isTest and "`—`" or ("`" .. formatDelta(delta and delta.stars) .. "`")
	local starsTotalStr = "`" .. formatNumber(stats.stars) .. "`"
	local starsValue = table.concat({
		"▸ **Round**  :  " .. starsRoundStr,
		"▸ **Total**  :  " .. starsTotalStr,
	}, "\n")

	-- Field 3: Cash / Tokens (inline kanan)
	local cashRoundStr = isTest and "`—`" or ("`" .. formatDelta(delta and delta.cash) .. "`")
	local cashLines = {
		"▸ **Round**  :  " .. cashRoundStr,
	}
	if CONFIG.ShowTotalCash then
		table.insert(cashLines, "▸ **Total**  :  `" .. formatNumber(stats.cash) .. "`")
	end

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
				fields = {
					{
						name = "⚡  LEVEL & EXP",
						value = table.concat(expLines, "\n"),
						inline = false,
					},
					{
						name = "⭐  WINTER STARS",
						value = starsValue,
						inline = true,
					},
					{
						name = "💵  CASH / TOKENS",
						value = table.concat(cashLines, "\n"),
						inline = true,
					},
				},
				footer = {
					text = isTest
						and "🔒 Test Notifikasi  •  DisplayName disensor (tanpa username / UserId)"
						or "🔒 Privasi Aman  •  DisplayName disensor (tanpa username / UserId)",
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

-- // Handler Utama Saat Round Selesai
local function triggerRoundEnded(reason)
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
			task.wait(CONFIG.RewardWaitSeconds)
			if not running then
				return
			end

			local endStats = readStats(true)
			-- Polling tambahan ringan bila angka reward sedikit telat masuk ke client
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
			local sent = sendWebhook(endStats, delta, false, elapsed)
			if sent then
				lastSentTime = os.clock()
			end

			baseline = endStats
			roundStartTime = os.clock()
		end)

		if not ok then
			warnLog("Error saat memproses round selesai:", err)
		end
		processingRoundEnd = false
	end)
end

-- // Debug Inspector (bila ada angka N/A setelah update Evade)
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

-- // Layer 2: Deteksi banner Round Over / Intermission (baru & yang dipakai ulang)
local END_KEYWORDS = {
	"round over", "round ended", "round complete", "round finished",
	"intermission", "next round in", "round summary", "round results",
}

local function checkEndBannerText(txt)
	local clean = stripRichText(txt)
	if clean == "" or #clean > 40 then
		return false
	end
	local lower = clean:lower()
	for _, kw in ipairs(END_KEYWORDS) do
		if lower:find(kw, 1, true) then
			return true
		end
	end
	return false
end

local function isStatusCandidate(lbl)
	if not lbl or not lbl:IsA("TextLabel") then
		return false
	end
	if checkEndBannerText(lbl.Text) then
		return true
	end
	return hasToken(getHierarchyName(lbl), { "round", "status", "timer", "intermission", "banner", "header", "state", "match", "phase" })
end

local function hookStatusLabel(lbl)
	if not lbl or not lbl:IsA("TextLabel") or seenStatusLabels[lbl] then
		return
	end
	seenStatusLabels[lbl] = true

	local function check()
		if not running or detectedRoundSource or not lbl.Parent then
			return
		end
		if isGuiVisible(lbl) and checkEndBannerText(lbl.Text) then
			triggerRoundEnded("UI Banner: " .. stripRichText(lbl.Text))
		end
	end

	addConnection(lbl:GetPropertyChangedSignal("Text"):Connect(check))
	addConnection(lbl:GetPropertyChangedSignal("Visible"):Connect(check))
	task.defer(check)
end

local function scanExistingStatusLabels()
	if os.clock() - lastStatusScan < 5 then
		return
	end
	lastStatusScan = os.clock()

	local okDesc, descendants = pcall(function()
		return PlayerGui:GetDescendants()
	end)
	if not okDesc or not descendants then
		return
	end
	for _, inst in ipairs(descendants) do
		if inst:IsA("TextLabel") and isStatusCandidate(inst) then
			hookStatusLabel(inst)
		end
	end
end

addConnection(PlayerGui.DescendantAdded:Connect(function(inst)
	if not running or detectedRoundSource then
		return
	end
	if inst:IsA("TextLabel") then
		task.defer(function()
			if not running or not inst.Parent then
				return
			end
			if isStatusCandidate(inst) then
				hookStatusLabel(inst)
			elseif isGuiVisible(inst) and checkEndBannerText(inst.Text) then
				triggerRoundEnded("UI Banner: " .. stripRichText(inst.Text))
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
		sendWebhook(baseline, nil, true, nil)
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
			-- Pantau ulang label status UI jika path Game.Stats belum terdeteksi
			scanExistingStatusLabels()

			-- Fallback reward spike (EXP & Cash sama-sama naik)
			if not processingRoundEnd
				and (os.clock() - lastSentTime) >= CONFIG.CooldownSeconds
				and (os.clock() - roundStartTime) >= CONFIG.MinRoundSeconds
			then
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

log("Aktif (v2.0). Menunggu round selesai...")
