-- ============================================================================
-- AkioHub v6.0.0 — iOS Monochrome Glass Edition
-- Single-File Modular Companion, Telemetry, Visual FX & Webhook Studio
-- ============================================================================
-- Author / Brand : Akio / AkioMidnights
-- Release Date   : December 2026
-- Target Engine  : Roblox Luau (Client LocalScript / Companion Module)
-- Layout         : True iOS Dark Glassmorphism (Monochrome Neutral)
-- Architecture   : Self-contained single file; zero external CSS/UI frameworks
--
-- KEY v6.0 CHANGES:
--   [1] Standalone Floating Hub Toggle Button in its own ScreenGui
--       ("AkioHub_ToggleGui"), decoupled from main Hub window with edge-snap,
--       position lock, idle opacity, size slider, tap / double-tap support.
--   [2] Floating FX button REMOVED completely. All shader/lighting/FX controls
--       reside strictly inside the Visual & FX tab inside the Hub panel.
--   [3] Completely overhauled iOS-inspired Webhook Studio:
--       - Live Discord Embed Preview Card (matches Discord dark message layout)
--       - 3 Payload Modes: Minimal / Compact / Detailed
--       - Priority Queue Manager, Deduplication Window, HTTP 429 Exponential
--         Backoff + Retry-After Parser + Circuit Breaker
--       - Quiet Mode / Do Not Disturb schedule + Batch Digest coalescing
--       - Privacy & Masking Rules (name/UserId/JobId/URL redaction)
--       - Discord 6,000-char & 25-field quota validator + Raw JSON inspector
--       - Delivery Analytics, Latency Sparkline & Searchable Delivery Log
--   [4] Zero-leak lifecycle via Janitor, scoped local closures (avoids 200
--       local limit in Luau), and safe non-destructive Lighting snapshots.
--   [5] Spotlight Command Palette (Ctrl+K), Mobile/Tablet/Desktop responsive
--       shell (Sidebar on landscape, Bottom Tab Bar on portrait).
--
-- SAFE WEBHOOK INTEGRATION (ServerScriptService reference):
--   Client scripts never store raw Discord webhook URLs or call HttpService
--   directly. Keep your webhook URL on the server and relay via RemoteEvent:
--
--     local HttpService = game:GetService("HttpService")
--     local RS = game:GetService("ReplicatedStorage")
--     local remote = RS:FindFirstChild("AkioHubWebhookRemote")
--     if not remote then
--         remote = Instance.new("RemoteEvent")
--         remote.Name = "AkioHubWebhookRemote"
--         remote.Parent = RS
--     end
--     -- Configure URL safely inside ServerScriptService / Secret store:
--     local WEBHOOK_URL = "" -- set via Secrets/Server config only
--     local cooldowns = {}
--     remote.OnServerEvent:Connect(function(player, payloadJson)
--         if WEBHOOK_URL == "" then return end
--         if os.clock() - (cooldowns[player.UserId] or 0) < 2 then return end
--         cooldowns[player.UserId] = os.clock()
--         if typeof(payloadJson) ~= "string" or #payloadJson > 6500 then return end
--         local ok, res = pcall(function()
--             return HttpService:RequestAsync({
--                 Url = WEBHOOK_URL,
--                 Method = "POST",
--                 Headers = { ["Content-Type"] = "application/json" },
--                 Body = payloadJson,
--             })
--         end)
--         remote:FireClient(player, ok and res.StatusCode or 0, ok and res.Body or tostring(res))
--     end)
--
--   By default, WebhookEngine runs in safe DRY_RUN mode so you can preview
--   embeds, test queues, simulate 429 retries, and inspect JSON immediately.
-- ============================================================================

-- Guard against duplicate instances on re-execution / reload
if _G.AkioHubInstance and typeof(_G.AkioHubInstance) == "table" then
    pcall(function()
        if typeof(_G.AkioHubInstance.Destroy) == "function" then
            _G.AkioHubInstance:Destroy()
        end
    end)
    _G.AkioHubInstance = nil
end

-- ============================================================================
-- SECTION 1: ROBLOX SERVICES
-- ============================================================================
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")
local Stats = game:GetService("Stats")
local LogService = game:GetService("LogService")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local StarterGui = game:GetService("StarterGui")
local TextService = game:GetService("TextService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
    Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
    LocalPlayer = Players.LocalPlayer
end

local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

-- ============================================================================
-- SECTION 2: CORE CONSTANTS & DEFAULT CONFIGURATION
-- ============================================================================
local HUB_META = {
    Name = "AkioHub",
    Edition = "iOS Monochrome Glass",
    Version = "6.0.0",
    Build = "2026.12.22",
    Author = "AkioMidnights",
    ToggleGuiName = "AkioHub_ToggleGui",
    WindowGuiName = "AkioHub_WindowGui",
    OverlayGuiName = "AkioHub_OverlayGui",
    FXTagPrefix = "AkioHub_FX_",
    StorageAttributeKey = "AkioHub_v6_SavedConfig",
    MaxLogEntries = 400,
    MaxWebhookLogs = 200,
    MaxTelemetrySamples = 60,
    MaxQueueSize = 120,
    DiscordMaxEmbedChars = 6000,
    DiscordMaxFields = 25,
    DiscordMaxFieldName = 256,
    DiscordMaxFieldValue = 1024,
    DiscordMaxTitle = 256,
    DiscordMaxDescription = 4096,
    DiscordMaxFooter = 2048,
    -- Strictly enforced v6.0 spec: standalone FX button is never created.
    SHOW_STANDALONE_FX_BUTTON = false,
}

local WHITELISTED_USERS = {
    ["AkioMidnights"] = "Owner",
    ["Kiostfx"] = "Developer",
    ["KengPrime"] = "Supporter",
    ["TuanReyyy"] = "Staff",
}

local function hex(hexStr)
    local cleaned = string.gsub(hexStr, "#", "")
    if #cleaned ~= 6 then
        return Color3.new(1, 1, 1)
    end
    local r = tonumber(string.sub(cleaned, 1, 2), 16) or 255
    local g = tonumber(string.sub(cleaned, 3, 4), 16) or 255
    local b = tonumber(string.sub(cleaned, 5, 6), 16) or 255
    return Color3.fromRGB(r, g, b)
end

local function safeFont(enumName, fallback)
    local ok, font = pcall(function()
        return Enum.Font[enumName]
    end)
    if ok and font then
        return font
    end
    return fallback or Enum.Font.Gotham
end

local FONTS = {
    Regular = safeFont("Gotham", Enum.Font.SourceSans),
    Medium = safeFont("GothamMedium", Enum.Font.SourceSansSemibold),
    SemiBold = safeFont("GothamSemibold", Enum.Font.SourceSansBold),
    Bold = safeFont("GothamBold", Enum.Font.SourceSansBold),
    Black = safeFont("GothamBlack", Enum.Font.SourceSansBold),
    Mono = safeFont("RobotoMono", Enum.Font.Code),
}

local THEMES = {
    ["Obsidian"] = {
        Name = "Obsidian Glass",
        WindowBg = hex("#0B0B0E"),
        SidebarBg = hex("#0F0F13"),
        HeaderBg = hex("#121216"),
        CardBg = hex("#16161B"),
        CardHover = hex("#1F1F26"),
        InputBg = hex("#1C1C22"),
        GroupBg = hex("#141418"),
        ElevatedBg = hex("#222228"),
        PillBg = hex("#282830"),
        Stroke = hex("#FFFFFF"),
        StrokeAlpha = 0.88,
        Divider = hex("#FFFFFF"),
        DividerAlpha = 0.91,
        TextPrimary = hex("#F5F5F7"),
        TextSecondary = hex("#A1A1A6"),
        TextTertiary = hex("#6E6E73"),
        InverseText = hex("#0B0B0E"),
        Accent = hex("#F5F5F7"),
        AccentSoft = hex("#2C2C32"),
        ToggleOn = hex("#F5F5F7"),
        ToggleOnKnob = hex("#0B0B0E"),
        ToggleOff = hex("#2C2C30"),
        ToggleOffKnob = hex("#E5E5EA"),
        Success = hex("#30D158"),
        Warning = hex("#FFD60A"),
        Danger = hex("#FF453A"),
        Info = hex("#64D2FF"),
        Neutral = hex("#8E8E93"),
        GlassTint = hex("#FFFFFF"),
        Shadow = hex("#000000"),
    },
    ["Titanium"] = {
        Name = "Titanium Dark",
        WindowBg = hex("#121215"),
        SidebarBg = hex("#16161A"),
        HeaderBg = hex("#1A1A1F"),
        CardBg = hex("#1E1E24"),
        CardHover = hex("#27272F"),
        InputBg = hex("#24242C"),
        GroupBg = hex("#1B1B21"),
        ElevatedBg = hex("#2C2C34"),
        PillBg = hex("#34343D"),
        Stroke = hex("#E5E5EA"),
        StrokeAlpha = 0.86,
        Divider = hex("#E5E5EA"),
        DividerAlpha = 0.90,
        TextPrimary = hex("#FFFFFF"),
        TextSecondary = hex("#B0B0B8"),
        TextTertiary = hex("#7C7C85"),
        InverseText = hex("#121215"),
        Accent = hex("#E5E5EA"),
        AccentSoft = hex("#36363F"),
        ToggleOn = hex("#E5E5EA"),
        ToggleOnKnob = hex("#121215"),
        ToggleOff = hex("#3A3A42"),
        ToggleOffKnob = hex("#F2F2F7"),
        Success = hex("#32D74B"),
        Warning = hex("#FFD60A"),
        Danger = hex("#FF453A"),
        Info = hex("#5AC8FA"),
        Neutral = hex("#98989D"),
        GlassTint = hex("#F2F2F7"),
        Shadow = hex("#000000"),
    },
    ["Midnight"] = {
        Name = "Midnight Slate",
        WindowBg = hex("#080B10"),
        SidebarBg = hex("#0C1017"),
        HeaderBg = hex("#0F141C"),
        CardBg = hex("#131923"),
        CardHover = hex("#1B2331"),
        InputBg = hex("#18202C"),
        GroupBg = hex("#111720"),
        ElevatedBg = hex("#202938"),
        PillBg = hex("#263042"),
        Stroke = hex("#DCE6F7"),
        StrokeAlpha = 0.87,
        Divider = hex("#DCE6F7"),
        DividerAlpha = 0.91,
        TextPrimary = hex("#F2F6FC"),
        TextSecondary = hex("#99A6BA"),
        TextTertiary = hex("#647287"),
        InverseText = hex("#080B10"),
        Accent = hex("#E6EEFA"),
        AccentSoft = hex("#253042"),
        ToggleOn = hex("#E6EEFA"),
        ToggleOnKnob = hex("#080B10"),
        ToggleOff = hex("#252F3F"),
        ToggleOffKnob = hex("#E6EEFA"),
        Success = hex("#30D158"),
        Warning = hex("#FFD60A"),
        Danger = hex("#FF453A"),
        Info = hex("#64D2FF"),
        Neutral = hex("#8C9AB0"),
        GlassTint = hex("#E6EEFA"),
        Shadow = hex("#000000"),
    },
    ["Graphite"] = {
        Name = "Graphite Pure",
        WindowBg = hex("#050505"),
        SidebarBg = hex("#0A0A0A"),
        HeaderBg = hex("#0E0E0E"),
        CardBg = hex("#141414"),
        CardHover = hex("#1C1C1C"),
        InputBg = hex("#1A1A1A"),
        GroupBg = hex("#111111"),
        ElevatedBg = hex("#242424"),
        PillBg = hex("#2B2B2B"),
        Stroke = hex("#FFFFFF"),
        StrokeAlpha = 0.89,
        Divider = hex("#FFFFFF"),
        DividerAlpha = 0.92,
        TextPrimary = hex("#FFFFFF"),
        TextSecondary = hex("#9A9A9A"),
        TextTertiary = hex("#666666"),
        InverseText = hex("#050505"),
        Accent = hex("#FFFFFF"),
        AccentSoft = hex("#2A2A2A"),
        ToggleOn = hex("#FFFFFF"),
        ToggleOnKnob = hex("#050505"),
        ToggleOff = hex("#2E2E2E"),
        ToggleOffKnob = hex("#EAEAEA"),
        Success = hex("#30D158"),
        Warning = hex("#FFD60A"),
        Danger = hex("#FF453A"),
        Info = hex("#D1D1D6"),
        Neutral = hex("#8E8E93"),
        GlassTint = hex("#FFFFFF"),
        Shadow = hex("#000000"),
    },
}

local ACCENT_OVERRIDES = {
    ["Monochrome"] = nil,
    ["iOS Blue"] = hex("#0A84FF"),
    ["iOS Green"] = hex("#30D158"),
    ["Warm Silver"] = hex("#E5DFD5"),
}

local EMBED_COLORS = {
    { Name = "Obsidian", Hex = "#1C1C1E", Int = 0x1C1C1E },
    { Name = "Silver", Hex = "#E5E5EA", Int = 0xE5E5EA },
    { Name = "Emerald", Hex = "#30D158", Int = 0x30D158 },
    { Name = "Amber", Hex = "#FFD60A", Int = 0xFFD60A },
    { Name = "Crimson", Hex = "#FF453A", Int = 0xFF453A },
    { Name = "Sky", Hex = "#0A84FF", Int = 0x0A84FF },
}

local DEFAULT_CONFIG = {
    Version = HUB_META.Version,
    UI = {
        Theme = "Obsidian",
        AccentMode = "Monochrome",
        GlassOpacity = 0.14,
        BackdropBlur = true,
        BlurSize = 14,
        WindowScale = 1.0,
        AnimationMode = "Smooth",
        Density = "Comfortable",
        AutoSave = true,
        OpenOnStart = true,
        ToggleKey = "RightShift",
        SpotlightKey = "K",
        HideUIKey = "H",
        LastTab = "Dashboard",
        WindowWidth = 920,
        WindowHeight = 600,
    },
    HubButton = {
        Visible = true,
        Size = 52,
        IdleOpacity = 0.86,
        EdgeSnap = true,
        LockPosition = false,
        DoubleTapToToggle = false,
        ShowStatusDot = true,
        ShowLabel = false,
        Style = "Capsule",
        PositionX = 18,
        PositionY = 180,
    },
    Webhook = {
        Enabled = true,
        TransportMode = "DRY_RUN", -- DRY_RUN | REMOTE_EVENT | CUSTOM
        RemoteName = "AkioHubWebhookRemote",
        DisplayEndpointHint = "",
        PayloadMode = "Detailed", -- Minimal | Compact | Detailed
        BotUsername = "AkioHub Telemetry",
        BotAvatarUrl = "",
        FooterText = "AkioHub v6.0 • iOS Glass Edition",
        AccentColorHex = "#1C1C1E",
        DedupeEnabled = true,
        DedupeWindowSec = 25,
        MaxRetries = 4,
        BaseBackoffSec = 2.0,
        QuietMode = false,
        DndStartHour = 23,
        DndEndHour = 7,
        UseDndSchedule = false,
        BatchDigestEnabled = false,
        BatchIntervalSec = 45,
        Simulate429Chance = 0,
        MaskPlayerName = false,
        MaskUserId = false,
        MaskJobId = true,
        MaskCoordinates = true,
        IncludeServerFooter = true,
        IncludeDeviceBadge = true,
        IncludeTimestamp = true,
        HeartbeatEnabled = false,
        HeartbeatIntervalMin = 15,
        FpsAlertThreshold = 25,
        PingAlertThreshold = 280,
        Triggers = {
            SessionStart = true,
            SessionEnd = true,
            PlayerJoin = false,
            PlayerLeave = false,
            LevelUp = true,
            StreakMilestone = true,
            Checkpoint = true,
            PerformanceAlert = true,
            FxChanged = false,
            ManualNote = true,
            Heartbeat = false,
        },
        LevelMilestoneStep = 5,
        StreakMilestones = { 3, 5, 10, 25, 50, 100 },
        CustomHeaderTitle = "",
    },
    FX = {
        ActivePreset = "Original",
        Exposure = 0.0,
        Brightness = 2.0,
        Contrast = 0.0,
        Saturation = 0.0,
        TintHex = "#FFFFFF",
        AtmosphereDensity = 0.30,
        Haze = 0.0,
        Glare = 0.0,
        BloomIntensity = 0.25,
        BloomSize = 24,
        BloomThreshold = 0.95,
        SunRaysIntensity = 0.05,
        DepthOfFieldEnabled = false,
        FocusDistance = 65,
        InFocusRadius = 35,
        FarIntensity = 0.15,
        GlobalShadows = true,
        ClockTime = 14.0,
        UseCustomClock = false,
        AutoDayCycle = false,
        DayCycleSpeed = 0.25,
        FOV = 70,
        UseCustomFOV = false,
        PerformanceGuard = true,
        PerformanceGuardFPS = 28,
        MaterialGuardEnabled = false,
        ReflectanceCap = 0.35,
        CustomPresets = {},
    },
    Telemetry = {
        SampleIntervalSec = 1.0,
        Paused = false,
        ShowHudChip = false,
        HudChipPosition = "TopLeft",
        CaptureLogService = false,
        ShowAltitude = true,
    },
    Milestones = {
        Level = 1,
        Streak = 0,
        Checkpoints = 0,
        BestStreak = 0,
    },
    Notes = {},
}

-- ============================================================================
-- SECTION 3: CORE UTILITIES (Deep Copy, Merge, Signal, Janitor, RingBuffer)
-- ============================================================================
local Utils = {}

function Utils.deepCopy(orig)
    if typeof(orig) ~= "table" then
        return orig
    end
    local copy = {}
    for k, v in pairs(orig) do
        copy[Utils.deepCopy(k)] = Utils.deepCopy(v)
    end
    return copy
end

function Utils.deepMerge(base, overlay)
    if typeof(base) ~= "table" or typeof(overlay) ~= "table" then
        return Utils.deepCopy(base)
    end
    local merged = Utils.deepCopy(base)
    for k, v in pairs(overlay) do
        if typeof(v) == "table" and typeof(merged[k]) == "table" then
            if #v > 0 then
                merged[k] = Utils.deepCopy(v)
            else
                merged[k] = Utils.deepMerge(merged[k], v)
            end
        elseif v ~= nil and typeof(v) == typeof(merged[k]) or merged[k] == nil then
            merged[k] = Utils.deepCopy(v)
        end
    end
    return merged
end

function Utils.clamp(n, lo, hi)
    if n < lo then return lo end
    if n > hi then return hi end
    return n
end

function Utils.round(n, decimals)
    local mult = 10 ^ (decimals or 0)
    return math.floor(n * mult + 0.5) / mult
end

function Utils.formatNumber(n)
    local num = tonumber(n) or 0
    local isNeg = num < 0
    num = math.abs(math.floor(num + 0.5))
    local formatted = tostring(num)
    while true do
        local k
        formatted, k = string.gsub(formatted, "^(-?%d+)(%d%d%d)", "%1,%2")
        if k == 0 then break end
    end
    return isNeg and ("-" .. formatted) or formatted
end

function Utils.formatDuration(seconds)
    local s = math.max(0, math.floor(seconds or 0))
    local hrs = math.floor(s / 3600)
    local mins = math.floor((s % 3600) / 60)
    local secs = s % 60
    if hrs > 0 then
        return string.format("%02d:%02d:%02d", hrs, mins, secs)
    end
    return string.format("%02d:%02d", mins, secs)
end

function Utils.formatClockTime(clockTime)
    local ct = (clockTime or 0) % 24
    local h = math.floor(ct)
    local m = math.floor((ct - h) * 60 + 0.5)
    if m >= 60 then
        m = 0
        h = (h + 1) % 24
    end
    return string.format("%02d:%02d", h, m)
end

function Utils.isoTimestamp(unixSec)
    local t = unixSec or os.time()
    local ok, str = pcall(function()
        return os.date("!%Y-%m-%dT%H:%M:%SZ", t)
    end)
    return ok and str or "1970-01-01T00:00:00Z"
end

function Utils.localTimestamp(unixSec)
    local t = unixSec or os.time()
    local ok, str = pcall(function()
        return os.date("%H:%M:%S", t)
    end)
    return ok and str or "00:00:00"
end

function Utils.truncate(str, maxLen)
    local s = tostring(str or "")
    local limit = maxLen or 64
    if #s <= limit then
        return s
    end
    if limit <= 3 then
        return string.sub(s, 1, limit)
    end
    return string.sub(s, 1, limit - 3) .. "..."
end

function Utils.escapeMarkdown(str)
    local s = tostring(str or "")
    s = string.gsub(s, "([\\*_`~|])", "\\%1")
    return s
end

function Utils.maskMiddle(str, keepStart, keepEnd)
    local s = tostring(str or "")
    if #s == 0 then return "(empty)" end
    local ks = keepStart or 2
    local ke = keepEnd or 1
    if #s <= (ks + ke) then
        return string.sub(s, 1, 1) .. string.rep("•", math.max(1, #s - 1))
    end
    return string.sub(s, 1, ks) .. string.rep("•", math.min(6, #s - ks - ke)) .. string.sub(s, #s - ke + 1)
end

function Utils.maskWebhookUrl(url)
    local s = tostring(url or "")
    if s == "" then return "(Dry-Run / Server-Managed)" end
    local prefix, idPart, tokenPart = string.match(s, "^(https?://[^/]+/api/webhooks/)(%d+)/([^/?]+)")
    if prefix and idPart and tokenPart then
        return prefix .. Utils.maskMiddle(idPart, 4, 2) .. "/" .. string.rep("•", 10)
    end
    return Utils.maskMiddle(s, 8, 4)
end

function Utils.colorToHex(color)
    local r = math.clamp(math.floor(color.R * 255 + 0.5), 0, 255)
    local g = math.clamp(math.floor(color.G * 255 + 0.5), 0, 255)
    local b = math.clamp(math.floor(color.B * 255 + 0.5), 0, 255)
    return string.format("#%02X%02X%02X", r, g, b)
end

function Utils.hexToInt(hexStr)
    local cleaned = string.gsub(tostring(hexStr or "#1C1C1E"), "#", "")
    return tonumber(cleaned, 16) or 0x1C1C1E
end

function Utils.safeJsonEncode(tbl)
    local ok, encoded = pcall(function()
        return HttpService:JSONEncode(tbl)
    end)
    if ok then
        return encoded, nil
    end
    return "{}", tostring(encoded)
end

function Utils.safeJsonDecode(str)
    if typeof(str) ~= "string" or #str == 0 then
        return nil, "Empty input"
    end
    local ok, decoded = pcall(function()
        return HttpService:JSONDecode(str)
    end)
    if ok and typeof(decoded) == "table" then
        return decoded, nil
    end
    return nil, tostring(decoded)
end

function Utils.prettyJson(tbl, indent)
    local level = indent or 0
    local pad = string.rep("  ", level)
    local childPad = string.rep("  ", level + 1)
    local t = typeof(tbl)
    if t == "string" then
        local esc = string.gsub(tbl, "\\", "\\\\")
        esc = string.gsub(esc, '"', '\\"')
        esc = string.gsub(esc, "\n", "\\n")
        esc = string.gsub(esc, "\r", "")
        return '"' .. esc .. '"'
    elseif t == "number" then
        if tbl ~= tbl then return "0" end
        return tostring(tbl)
    elseif t == "boolean" then
        return tbl and "true" or "false"
    elseif t == "nil" then
        return "null"
    elseif t == "table" then
        local isArray = true
        local count = 0
        for k, _ in pairs(tbl) do
            count = count + 1
            if typeof(k) ~= "number" or k ~= math.floor(k) or k < 1 then
                isArray = false
                break
            end
        end
        if isArray then
            if count == 0 then return "[]" end
            local parts = {}
            for i = 1, count do
                table.insert(parts, childPad .. Utils.prettyJson(tbl[i], level + 1))
            end
            return "[\n" .. table.concat(parts, ",\n") .. "\n" .. pad .. "]"
        else
            local keys = {}
            for k, _ in pairs(tbl) do
                table.insert(keys, tostring(k))
            end
            table.sort(keys)
            if #keys == 0 then return "{}" end
            local parts = {}
            for _, k in ipairs(keys) do
                local v = tbl[k]
                table.insert(parts, childPad .. '"' .. k .. '": ' .. Utils.prettyJson(v, level + 1))
            end
            return "{\n" .. table.concat(parts, ",\n") .. "\n" .. pad .. "}"
        end
    end
    return '"' .. tostring(tbl) .. '"'
end

function Utils.simpleHash(str)
    local h = 5381
    local s = tostring(str or "")
    for i = 1, #s do
        h = ((h * 33) + string.byte(s, i)) % 2147483647
    end
    return string.format("%08x", h)
end

function Utils.detectDeviceTier()
    local touch = UserInputService.TouchEnabled
    local keyboard = UserInputService.KeyboardEnabled
    local vp = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
    if touch and not keyboard then
        if math.min(vp.X, vp.Y) >= 620 then
            return "Tablet"
        end
        return "Mobile"
    end
    return "Desktop"
end

function Utils.getViewport()
    local cam = Workspace.CurrentCamera
    if cam then
        return cam.ViewportSize
    end
    return Vector2.new(1280, 720)
end

function Utils.safeCopyClipboard(text)
    -- Standard Roblox Studio/game environments restrict OS clipboard;
    -- always return a helpful fallback flag so UI can show a selectable TextBox.
    if typeof(text) ~= "string" then
        text = tostring(text or "")
    end
    local ok = false
    pcall(function()
        if StarterGui and StarterGui.SetCore then
            -- No-op probe; Roblox itself does not expose clipboard write to clients.
            ok = false
        end
    end)
    return ok, text
end

function Utils.getRoleForUser(username)
    return WHITELISTED_USERS[username] or "Member"
end

function Utils.getExperienceName()
    local fallback = "Roblox Experience"
    local ok, info = pcall(function()
        return MarketplaceService:GetProductInfo(game.PlaceId)
    end)
    if ok and typeof(info) == "table" and info.Name then
        return tostring(info.Name)
    end
    return fallback
end

-- Lightweight Signal implementation
local function createSignal()
    local listeners = {}
    local sig = {}
    function sig:Connect(fn)
        local conn = { Connected = true, _fn = fn }
        table.insert(listeners, conn)
        function conn:Disconnect()
            if not self.Connected then return end
            self.Connected = false
            for i = #listeners, 1, -1 do
                if listeners[i] == self then
                    table.remove(listeners, i)
                    break
                end
            end
        end
        return conn
    end
    function sig:Once(fn)
        local c
        c = self:Connect(function(...)
            if c then c:Disconnect() end
            fn(...)
        end)
        return c
    end
    function sig:Fire(...)
        local snapshot = {}
        for i = 1, #listeners do
            snapshot[i] = listeners[i]
        end
        for i = 1, #snapshot do
            local conn = snapshot[i]
            if conn.Connected then
                local ok, err = pcall(conn._fn, ...)
                if not ok then
                    warn("[AkioHub Signal Error]:", err)
                end
            end
        end
    end
    function sig:DisconnectAll()
        for i = #listeners, 1, -1 do
            listeners[i].Connected = false
            listeners[i] = nil
        end
    end
    function sig:Count()
        return #listeners
    end
    return sig
end

-- Janitor resource tracker for zero-leak cleanup
local function createJanitor()
    local items = {}
    local janitor = {}
    function janitor:Add(item, methodName)
        if item == nil then return item end
        table.insert(items, { item = item, method = methodName })
        return item
    end
    function janitor:Connect(signalObj, fn)
        local conn = signalObj:Connect(fn)
        table.insert(items, { item = conn, method = "Disconnect" })
        return conn
    end
    function janitor:Count()
        return #items
    end
    function janitor:Cleanup()
        for i = #items, 1, -1 do
            local entry = items[i]
            local obj = entry.item
            local method = entry.method
            pcall(function()
                if typeof(obj) == "RBXScriptConnection" then
                    if obj.Connected then obj:Disconnect() end
                elseif typeof(obj) == "Instance" then
                    obj:Destroy()
                elseif typeof(obj) == "function" then
                    obj()
                elseif typeof(obj) == "table" then
                    if method and typeof(obj[method]) == "function" then
                        obj[method](obj)
                    elseif typeof(obj.Disconnect) == "function" then
                        obj:Disconnect()
                    elseif typeof(obj.Destroy) == "function" then
                        obj:Destroy()
                    elseif typeof(obj.Cleanup) == "function" then
                        obj:Cleanup()
                    end
                end
            end)
            items[i] = nil
        end
    end
    return janitor
end

-- Ring buffer for telemetry series and rolling logs
local function createRingBuffer(capacity)
    local buf = {
        Capacity = capacity or 60,
        Data = {},
    }
    function buf:Push(value)
        table.insert(self.Data, value)
        while #self.Data > self.Capacity do
            table.remove(self.Data, 1)
        end
    end
    function buf:Clear()
        table.clear(self.Data)
    end
    function buf:Count()
        return #self.Data
    end
    function buf:Last()
        return self.Data[#self.Data]
    end
    function buf:GetAll()
        local out = {}
        for i = 1, #self.Data do
            out[i] = self.Data[i]
        end
        return out
    end
    function buf:Stats()
        if #self.Data == 0 then
            return { min = 0, max = 0, avg = 0, p95 = 0, last = 0 }
        end
        local mn = math.huge
        local mx = -math.huge
        local sum = 0
        local sorted = {}
        for i = 1, #self.Data do
            local v = tonumber(self.Data[i]) or 0
            if v < mn then mn = v end
            if v > mx then mx = v end
            sum = sum + v
            sorted[i] = v
        end
        table.sort(sorted)
        local p95Idx = math.clamp(math.ceil(#sorted * 0.95), 1, #sorted)
        return {
            min = mn,
            max = mx,
            avg = sum / #self.Data,
            p95 = sorted[p95Idx],
            last = tonumber(self.Data[#self.Data]) or 0,
        }
    end
    return buf
end

-- Config Store (safe Attribute-based persistence for same-session / Studio)
local ConfigStore = {
    Data = Utils.deepCopy(DEFAULT_CONFIG),
    OnChanged = createSignal(),
}

function ConfigStore:Load()
    local loaded = nil
    pcall(function()
        local raw = LocalPlayer:GetAttribute(HUB_META.StorageAttributeKey)
        if typeof(raw) == "string" and #raw > 2 then
            local decoded = Utils.safeJsonDecode(raw)
            if decoded then
                loaded = decoded
            end
        end
    end)
    if loaded then
        self.Data = Utils.deepMerge(DEFAULT_CONFIG, loaded)
        self.Data.Version = HUB_META.Version
    else
        self.Data = Utils.deepCopy(DEFAULT_CONFIG)
    end
    return self.Data
end

function ConfigStore:Save()
    local json, err = Utils.safeJsonEncode(self.Data)
    if err then
        return false, err
    end
    local ok, setErr = pcall(function()
        LocalPlayer:SetAttribute(HUB_META.StorageAttributeKey, json)
    end)
    if not ok then
        return false, tostring(setErr)
    end
    return true, #json
end

function ConfigStore:ExportJson()
    return Utils.prettyJson(self.Data, 0)
end

function ConfigStore:ImportJson(rawStr)
    local decoded, err = Utils.safeJsonDecode(rawStr)
    if not decoded then
        return false, err or "Invalid JSON"
    end
    self.Data = Utils.deepMerge(DEFAULT_CONFIG, decoded)
    self.Data.Version = HUB_META.Version
    if self.Data.UI.AutoSave then
        self:Save()
    end
    self.OnChanged:Fire("import", self.Data)
    return true, nil
end

function ConfigStore:Reset()
    self.Data = Utils.deepCopy(DEFAULT_CONFIG)
    self:Save()
    self.OnChanged:Fire("reset", self.Data)
end

function ConfigStore:NotifyChange(path)
    if self.Data.UI.AutoSave then
        self:Save()
    end
    self.OnChanged:Fire(path, self.Data)
end

-- Logger service with ring buffer & filtering
local Logger = {
    Buffer = createRingBuffer(HUB_META.MaxLogEntries),
    OnAdded = createSignal(),
    Paused = false,
}

function Logger:Push(level, source, message)
    if self.Paused and level ~= "ERROR" then
        return nil
    end
    local entry = {
        Id = tostring(os.clock()):gsub("%.", "") .. "_" .. tostring(math.random(100, 999)),
        Timestamp = os.time(),
        TimeText = Utils.localTimestamp(os.time()),
        Level = string.upper(tostring(level or "INFO")),
        Source = tostring(source or "CORE"),
        Message = tostring(message or ""),
    }
    self.Buffer:Push(entry)
    self.OnAdded:Fire(entry)
    return entry
end

function Logger:Info(src, msg) return self:Push("INFO", src, msg) end
function Logger:Warn(src, msg) return self:Push("WARN", src, msg) end
function Logger:Error(src, msg) return self:Push("ERROR", src, msg) end
function Logger:Webhook(src, msg) return self:Push("WEBHOOK", src, msg) end
function Logger:FX(src, msg) return self:Push("FX", src, msg) end
function Logger:Clear()
    self.Buffer:Clear()
    self.OnAdded:Fire(nil)
end

-- Runtime Hub State shared across modules
local HubState = {
    Config = ConfigStore:Load(),
    Janitor = createJanitor(),
    SessionStartUnix = os.time(),
    SessionStartClock = os.clock(),
    ExperienceName = "Loading...",
    IsOpen = true,
    IsScreenshotHidden = false,
    CurrentTab = "Dashboard",
    Theme = THEMES["Obsidian"],
    DeviceTier = Utils.detectDeviceTier(),
    UserRole = Utils.getRoleForUser(LocalPlayer.Name),
    OnThemeChanged = createSignal(),
    OnStateChanged = createSignal(),
}

local function resolveActiveTheme()
    local cfg = HubState.Config.UI
    local base = THEMES[cfg.Theme] or THEMES["Obsidian"]
    local resolved = Utils.deepCopy(base)
    local override = ACCENT_OVERRIDES[cfg.AccentMode]
    if override then
        resolved.Accent = override
        resolved.ToggleOn = override
        resolved.ToggleOnKnob = hex("#FFFFFF")
        if cfg.AccentMode == "Warm Silver" then
            resolved.ToggleOnKnob = hex("#0B0B0E")
        end
    end
    return resolved
end

HubState.Theme = resolveActiveTheme()

local function getTweenInfo(duration, style, dir)
    local mode = HubState.Config.UI.AnimationMode
    if mode == "Instant" or mode == "Reduced" then
        return TweenInfo.new(0.01, Enum.EasingStyle.Linear, Enum.EasingDirection.Out)
    elseif mode == "Snappy" then
        return TweenInfo.new((duration or 0.22) * 0.65, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out)
    end
    return TweenInfo.new(duration or 0.24, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out)
end

local function tween(inst, props, duration, style, dir)
    if not inst or not inst.Parent then return nil end
    local tw = TweenService:Create(inst, getTweenInfo(duration, style, dir), props)
    tw:Play()
    return tw
end


-- ============================================================================
-- SECTION 4: iOS DESIGN SYSTEM & PROCEDURAL UI KIT
-- ============================================================================
local UIKit = {}

function UIKit.new(className, props, parent)
    local inst = Instance.new(className)
    if props then
        for k, v in pairs(props) do
            if k ~= "Parent" then
                pcall(function()
                    inst[k] = v
                end)
            end
        end
    end
    if parent then
        inst.Parent = parent
    end
    return inst
end

function UIKit.corner(parent, radius)
    return UIKit.new("UICorner", {
        CornerRadius = typeof(radius) == "UDim" and radius or UDim.new(0, radius or 12),
    }, parent)
end

function UIKit.stroke(parent, color, transparency, thickness)
    local t = HubState.Theme
    return UIKit.new("UIStroke", {
        Color = color or t.Stroke,
        Transparency = transparency ~= nil and transparency or t.StrokeAlpha,
        Thickness = thickness or 1,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, parent)
end

function UIKit.padding(parent, top, right, bottom, left)
    local r = right ~= nil and right or top
    local b = bottom ~= nil and bottom or top
    local l = left ~= nil and left or r
    return UIKit.new("UIPadding", {
        PaddingTop = UDim.new(0, top or 0),
        PaddingRight = UDim.new(0, r or 0),
        PaddingBottom = UDim.new(0, b or 0),
        PaddingLeft = UDim.new(0, l or 0),
    }, parent)
end

function UIKit.list(parent, gap, direction, hAlign, vAlign)
    return UIKit.new("UIListLayout", {
        Padding = UDim.new(0, gap or 8),
        FillDirection = direction or Enum.FillDirection.Vertical,
        HorizontalAlignment = hAlign or Enum.HorizontalAlignment.Left,
        VerticalAlignment = vAlign or Enum.VerticalAlignment.Top,
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, parent)
end

function UIKit.glassSheen(parent, alphaTop, alphaBottom)
    return UIKit.new("UIGradient", {
        Rotation = 90,
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(160, 160, 175)),
        }),
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, alphaTop or 0.94),
            NumberSequenceKeypoint.new(0.45, 0.985),
            NumberSequenceKeypoint.new(1, alphaBottom or 1.0),
        }),
    }, parent)
end

function UIKit.shadow(parent, cornerRadius, alpha)
    local wrap = UIKit.new("Frame", {
        Name = "DropShadow",
        BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = alpha or 0.65,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 14, 1, 14),
        Position = UDim2.new(0, -7, 0, -4),
        ZIndex = math.max(0, (parent.ZIndex or 1) - 1),
    }, parent)
    UIKit.corner(wrap, (cornerRadius or 18) + 6)
    return wrap
end

function UIKit.label(parent, text, opts)
    opts = opts or {}
    local t = HubState.Theme
    local lbl = UIKit.new("TextLabel", {
        Name = opts.Name or "Label",
        BackgroundTransparency = 1,
        Text = tostring(text or ""),
        Font = opts.Font or FONTS.Regular,
        TextSize = opts.Size or 13,
        TextColor3 = opts.Color or t.TextPrimary,
        TextTransparency = opts.Transparency or 0,
        TextXAlignment = opts.XAlign or Enum.TextXAlignment.Left,
        TextYAlignment = opts.YAlign or Enum.TextYAlignment.Center,
        TextWrapped = opts.Wrapped ~= false,
        TextTruncate = opts.Truncate or Enum.TextTruncate.AtEnd,
        RichText = opts.RichText == true,
        Size = opts.FrameSize or UDim2.new(1, 0, 0, opts.Height or 18),
        Position = opts.Position or UDim2.fromOffset(0, 0),
        LayoutOrder = opts.Order or 0,
        AutomaticSize = opts.AutoSize or Enum.AutomaticSize.None,
        ZIndex = opts.ZIndex or (parent.ZIndex or 1),
    }, parent)
    return lbl
end

function UIKit.autoCanvas(scrollFrame, layout, bottomPad)
    local extra = bottomPad or 20
    local function update()
        if not scrollFrame or not scrollFrame.Parent then return end
        local sz = layout.AbsoluteContentSize
        scrollFrame.CanvasSize = UDim2.fromOffset(0, math.max(0, sz.Y + extra))
    end
    local c = layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(update)
    task.defer(update)
    return c
end

function UIKit.scrollPage(parent, gap)
    local page = UIKit.new("ScrollingFrame", {
        Name = "Page",
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Size = UDim2.fromScale(1, 1),
        CanvasSize = UDim2.fromOffset(0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.None,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = HubState.Theme.TextTertiary,
        ScrollBarImageTransparency = 0.45,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        ElasticBehavior = Enum.ElasticBehavior.WhenScrollable,
        Visible = false,
    }, parent)
    UIKit.padding(page, 14, 16, 28, 16)
    local layout = UIKit.list(page, gap or 12, Enum.FillDirection.Vertical)
    UIKit.autoCanvas(page, layout, 36)
    return page, layout
end

function UIKit.card(parent, opts)
    opts = opts or {}
    local t = HubState.Theme
    local glassAlpha = opts.GlassAlpha ~= nil and opts.GlassAlpha or math.clamp(HubState.Config.UI.GlassOpacity, 0, 0.38)
    local frame = UIKit.new("Frame", {
        Name = opts.Name or "GlassCard",
        BackgroundColor3 = opts.Bg or t.CardBg,
        BackgroundTransparency = glassAlpha,
        BorderSizePixel = 0,
        Size = opts.Size or UDim2.new(1, 0, 0, 0),
        AutomaticSize = opts.AutoSize or Enum.AutomaticSize.Y,
        LayoutOrder = opts.Order or 0,
        ClipsDescendants = opts.Clips == true,
        ZIndex = opts.ZIndex or 2,
    }, parent)
    UIKit.corner(frame, opts.Radius or 16)
    UIKit.stroke(frame, opts.StrokeColor or t.Stroke, opts.StrokeAlpha or t.StrokeAlpha, 1)
    if opts.Sheen ~= false then
        local sheen = UIKit.new("Frame", {
            Name = "GlassSheen",
            BackgroundColor3 = t.GlassTint,
            BackgroundTransparency = 0,
            BorderSizePixel = 0,
            Size = UDim2.fromScale(1, 1),
            ZIndex = frame.ZIndex,
            Active = false,
        }, frame)
        UIKit.corner(sheen, opts.Radius or 16)
        UIKit.glassSheen(sheen, 0.96, 1.0)
    end
    local pad = opts.Padding or 14
    local inner = UIKit.new("Frame", {
        Name = "Content",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        ZIndex = frame.ZIndex + 1,
    }, frame)
    UIKit.padding(inner, pad, pad, pad, pad)
    local layout = UIKit.list(inner, opts.Gap or 10, Enum.FillDirection.Vertical)
    return frame, inner, layout
end

function UIKit.sectionHeader(parent, title, subtitle, order)
    local t = HubState.Theme
    local box = UIKit.new("Frame", {
        Name = "SectionHeader",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, subtitle and 36 or 22),
        LayoutOrder = order or 0,
    }, parent)
    UIKit.padding(box, 2, 4, 0, 4)
    UIKit.label(box, string.upper(tostring(title or "")), {
        Font = FONTS.SemiBold,
        Size = 11,
        Color = t.TextTertiary,
        Height = 16,
    })
    if subtitle and subtitle ~= "" then
        UIKit.label(box, subtitle, {
            Font = FONTS.Regular,
            Size = 12,
            Color = t.TextSecondary,
            Height = 16,
            Position = UDim2.fromOffset(0, 17),
        })
    end
    return box
end

function UIKit.insetGroup(parent, title, order)
    local t = HubState.Theme
    local outer = UIKit.new("Frame", {
        Name = "InsetGroup",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = order or 0,
    }, parent)
    local outerLayout = UIKit.list(outer, 6, Enum.FillDirection.Vertical)
    if title and title ~= "" then
        local hdr = UIKit.new("Frame", {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 18),
            LayoutOrder = 1,
        }, outer)
        UIKit.padding(hdr, 0, 6, 0, 12)
        UIKit.label(hdr, string.upper(title), {
            Font = FONTS.SemiBold,
            Size = 11,
            Color = t.TextTertiary,
            Height = 16,
        })
    end
    local box = UIKit.new("Frame", {
        Name = "GroupSurface",
        BackgroundColor3 = t.GroupBg,
        BackgroundTransparency = math.clamp(HubState.Config.UI.GlassOpacity + 0.02, 0.04, 0.36),
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 2,
        ClipsDescendants = true,
    }, outer)
    UIKit.corner(box, 14)
    UIKit.stroke(box, t.Stroke, t.StrokeAlpha, 1)
    local list = UIKit.list(box, 0, Enum.FillDirection.Vertical)
    return outer, box, list, outerLayout
end

function UIKit.divider(parent, leftInset, order)
    local t = HubState.Theme
    local wrap = UIKit.new("Frame", {
        Name = "Divider",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 1),
        LayoutOrder = order or 0,
    }, parent)
    UIKit.new("Frame", {
        BackgroundColor3 = t.Divider,
        BackgroundTransparency = t.DividerAlpha,
        BorderSizePixel = 0,
        Size = UDim2.new(1, -(leftInset or 14), 0, 1),
        Position = UDim2.fromOffset(leftInset or 14, 0),
    }, wrap)
    return wrap
end

function UIKit.badge(parent, text, toneColor, opts)
    opts = opts or {}
    local t = HubState.Theme
    local fg = toneColor or t.TextPrimary
    local pill = UIKit.new("Frame", {
        Name = "Badge",
        BackgroundColor3 = fg,
        BackgroundTransparency = opts.Solid and 0.08 or 0.84,
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(0, opts.Height or 20),
        AutomaticSize = Enum.AutomaticSize.X,
        LayoutOrder = opts.Order or 0,
    }, parent)
    UIKit.corner(pill, 999)
    if not opts.Solid then
        UIKit.stroke(pill, fg, 0.65, 1)
    end
    UIKit.padding(pill, 0, 8, 0, 8)
    local lbl = UIKit.label(pill, text, {
        Font = FONTS.SemiBold,
        Size = opts.FontSize or 10,
        Color = opts.Solid and t.InverseText or fg,
        AutoSize = Enum.AutomaticSize.X,
        Height = opts.Height or 20,
        XAlign = Enum.TextXAlignment.Center,
    })
    return pill, lbl
end

function UIKit.button(parent, text, opts)
    opts = opts or {}
    local t = HubState.Theme
    local variant = opts.Variant or "Secondary" -- Primary | Secondary | Ghost | Destructive | Success
    local bg = t.PillBg
    local fg = t.TextPrimary
    local strokeAlpha = 0.86
    local bgTrans = 0.06
    if variant == "Primary" then
        bg = t.Accent
        fg = t.InverseText
        strokeAlpha = 0.72
        bgTrans = 0
    elseif variant == "Ghost" then
        bg = t.CardBg
        fg = t.TextSecondary
        strokeAlpha = 0.92
        bgTrans = 0.65
    elseif variant == "Destructive" then
        bg = t.Danger
        fg = Color3.fromRGB(255, 255, 255)
        strokeAlpha = 0.60
        bgTrans = 0.14
    elseif variant == "Success" then
        bg = t.Success
        fg = Color3.fromRGB(10, 14, 10)
        strokeAlpha = 0.65
        bgTrans = 0.10
    end
    local btn = UIKit.new("TextButton", {
        Name = opts.Name or "Button",
        BackgroundColor3 = bg,
        BackgroundTransparency = bgTrans,
        BorderSizePixel = 0,
        Text = opts.Text ~= nil and opts.Text or tostring(text or ""),
        Font = opts.Font or FONTS.SemiBold,
        TextSize = opts.FontSize or 12,
        TextColor3 = fg,
        AutoButtonColor = false,
        Size = opts.Size or UDim2.new(0, opts.Width or 110, 0, opts.Height or 34),
        LayoutOrder = opts.Order or 0,
        ZIndex = opts.ZIndex or 3,
    }, parent)
    UIKit.corner(btn, opts.Radius or 10)
    local st = UIKit.stroke(btn, variant == "Secondary" and t.Stroke or bg, strokeAlpha, 1)
    local scale = UIKit.new("UIScale", { Scale = 1 }, btn)

    btn.MouseEnter:Connect(function()
        tween(btn, { BackgroundTransparency = math.max(0, bgTrans - 0.08) }, 0.14)
        tween(st, { Transparency = math.max(0.4, strokeAlpha - 0.14) }, 0.14)
    end)
    btn.MouseLeave:Connect(function()
        tween(btn, { BackgroundTransparency = bgTrans }, 0.18)
        tween(st, { Transparency = strokeAlpha }, 0.18)
        tween(scale, { Scale = 1 }, 0.14)
    end)
    btn.MouseButton1Down:Connect(function()
        tween(scale, { Scale = 0.96 }, 0.09)
    end)
    btn.MouseButton1Up:Connect(function()
        tween(scale, { Scale = 1 }, 0.14, Enum.EasingStyle.Back)
    end)
    if opts.OnClick then
        btn.MouseButton1Click:Connect(opts.OnClick)
    end
    return btn
end

function UIKit.row(parent, title, subtitle, opts)
    opts = opts or {}
    local t = HubState.Theme
    local height = subtitle and (opts.Height or 54) or (opts.Height or 44)
    local frame = UIKit.new("Frame", {
        Name = "Row",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, height),
        LayoutOrder = opts.Order or 0,
    }, parent)
    UIKit.padding(frame, 0, 14, 0, 14)

    local leftOffset = 0
    if opts.Icon and opts.Icon ~= "" then
        local iconBg = UIKit.new("Frame", {
            Name = "IconTile",
            BackgroundColor3 = opts.IconBg or t.ElevatedBg,
            BackgroundTransparency = 0.12,
            BorderSizePixel = 0,
            Size = UDim2.fromOffset(28, 28),
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 0, 0.5, 0),
        }, frame)
        UIKit.corner(iconBg, 8)
        UIKit.stroke(iconBg, t.Stroke, 0.88, 1)
        UIKit.label(iconBg, opts.Icon, {
            Font = FONTS.Bold,
            Size = 13,
            Color = opts.IconColor or t.TextPrimary,
            FrameSize = UDim2.fromScale(1, 1),
            XAlign = Enum.TextXAlignment.Center,
        })
        leftOffset = 38
    end

    local rightReserve = opts.RightReserve or 130
    local textBox = UIKit.new("Frame", {
        Name = "TextBox",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -(leftOffset + rightReserve), 1, 0),
        Position = UDim2.fromOffset(leftOffset, 0),
    }, frame)
    if subtitle then
        UIKit.label(textBox, title, {
            Font = FONTS.Medium,
            Size = 13,
            Color = t.TextPrimary,
            Height = 18,
            Position = UDim2.new(0, 0, 0.5, -16),
        })
        UIKit.label(textBox, subtitle, {
            Font = FONTS.Regular,
            Size = 11,
            Color = t.TextSecondary,
            Height = 16,
            Position = UDim2.new(0, 0, 0.5, 1),
        })
    else
        UIKit.label(textBox, title, {
            Font = FONTS.Medium,
            Size = 13,
            Color = t.TextPrimary,
            Height = 20,
            Position = UDim2.new(0, 0, 0.5, -10),
        })
    end

    local rightSlot = UIKit.new("Frame", {
        Name = "RightSlot",
        BackgroundTransparency = 1,
        Size = UDim2.new(0, rightReserve, 1, 0),
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0.5, 0),
    }, frame)
    return frame, rightSlot
end

function UIKit.toggle(parent, title, subtitle, initialValue, onChanged, opts)
    opts = opts or {}
    opts.RightReserve = opts.RightReserve or 56
    local t = HubState.Theme
    local row, rightSlot = UIKit.row(parent, title, subtitle, opts)
    local value = initialValue == true

    local track = UIKit.new("TextButton", {
        Name = "SwitchTrack",
        BackgroundColor3 = value and t.ToggleOn or t.ToggleOff,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        Size = UDim2.fromOffset(46, 26),
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0.5, 0),
    }, rightSlot)
    UIKit.corner(track, 999)
    UIKit.stroke(track, t.Stroke, value and 0.72 or 0.90, 1)

    local knob = UIKit.new("Frame", {
        Name = "Knob",
        BackgroundColor3 = value and t.ToggleOnKnob or t.ToggleOffKnob,
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(20, 20),
        AnchorPoint = Vector2.new(0, 0.5),
        Position = value and UDim2.new(0, 23, 0.5, 0) or UDim2.new(0, 3, 0.5, 0),
    }, track)
    UIKit.corner(knob, 999)

    local function render(animated)
        local ct = HubState.Theme
        local targetTrack = value and ct.ToggleOn or ct.ToggleOff
        local targetKnobColor = value and ct.ToggleOnKnob or ct.ToggleOffKnob
        local targetPos = value and UDim2.new(0, 23, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
        if animated then
            tween(track, { BackgroundColor3 = targetTrack }, 0.20)
            tween(knob, { BackgroundColor3 = targetKnobColor, Position = targetPos }, 0.20, Enum.EasingStyle.Back)
        else
            track.BackgroundColor3 = targetTrack
            knob.BackgroundColor3 = targetKnobColor
            knob.Position = targetPos
        end
    end

    local api = {
        Row = row,
        Get = function() return value end,
        Set = function(_, newVal, fire)
            value = newVal == true
            render(true)
            if fire and onChanged then
                onChanged(value)
            end
        end,
    }

    track.MouseButton1Click:Connect(function()
        value = not value
        render(true)
        if onChanged then
            onChanged(value)
        end
    end)
    return api
end

function UIKit.slider(parent, title, minVal, maxVal, initialVal, step, suffix, onChanged, opts)
    opts = opts or {}
    local t = HubState.Theme
    local container = UIKit.new("Frame", {
        Name = "SliderRow",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 56),
        LayoutOrder = opts.Order or 0,
    }, parent)
    UIKit.padding(container, 8, 14, 8, 14)

    local topBar = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 18),
    }, container)
    UIKit.label(topBar, title, {
        Font = FONTS.Medium,
        Size = 12.5,
        Color = t.TextPrimary,
        FrameSize = UDim2.new(0.72, 0, 1, 0),
    })

    local valLbl = UIKit.label(topBar, "", {
        Font = FONTS.Mono,
        Size = 11.5,
        Color = t.TextSecondary,
        FrameSize = UDim2.new(0.28, 0, 1, 0),
        Position = UDim2.fromScale(0.72, 0),
        XAlign = Enum.TextXAlignment.Right,
    })

    local hitArea = UIKit.new("TextButton", {
        Name = "SliderHit",
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        Size = UDim2.new(1, 0, 0, 22),
        Position = UDim2.fromOffset(0, 20),
    }, container)

    local track = UIKit.new("Frame", {
        Name = "Track",
        BackgroundColor3 = t.ElevatedBg,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 5),
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.fromScale(0, 0.5),
    }, hitArea)
    UIKit.corner(track, 999)

    local fill = UIKit.new("Frame", {
        Name = "Fill",
        BackgroundColor3 = t.Accent,
        BorderSizePixel = 0,
        Size = UDim2.fromScale(0.5, 1),
    }, track)
    UIKit.corner(fill, 999)

    local thumb = UIKit.new("Frame", {
        Name = "Thumb",
        BackgroundColor3 = Color3.fromRGB(255, 255, 255),
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(16, 16),
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        ZIndex = 4,
    }, hitArea)
    UIKit.corner(thumb, 999)
    UIKit.stroke(thumb, Color3.fromRGB(0, 0, 0), 0.72, 1)
    local thumbScale = UIKit.new("UIScale", { Scale = 1 }, thumb)

    local stepSize = step or 0.01
    local decimals = 0
    if stepSize < 1 then
        if stepSize < 0.1 then
            decimals = 2
        else
            decimals = 1
        end
    end

    local currentVal = Utils.clamp(tonumber(initialVal) or minVal, minVal, maxVal)
    local dragging = false

    local function formatVal(v)
        local rounded = Utils.round(v, decimals)
        if decimals == 0 then
            return tostring(math.floor(rounded)) .. (suffix or "")
        end
        return string.format("%." .. tostring(decimals) .. "f%s", rounded, suffix or "")
    end

    local function render()
        local alpha = (maxVal > minVal) and ((currentVal - minVal) / (maxVal - minVal)) or 0
        alpha = Utils.clamp(alpha, 0, 1)
        fill.Size = UDim2.fromScale(alpha, 1)
        thumb.Position = UDim2.fromScale(alpha, 0.5)
        valLbl.Text = formatVal(currentVal)
    end

    local function applyFromX(screenX, fire)
        local absPos = track.AbsolutePosition.X
        local absSize = math.max(1, track.AbsoluteSize.X)
        local alpha = Utils.clamp((screenX - absPos) / absSize, 0, 1)
        local raw = minVal + (maxVal - minVal) * alpha
        local snapped = math.floor((raw - minVal) / stepSize + 0.5) * stepSize + minVal
        snapped = Utils.clamp(Utils.round(snapped, decimals), minVal, maxVal)
        if snapped ~= currentVal then
            currentVal = snapped
            render()
            if fire and onChanged then
                onChanged(currentVal)
            end
        end
    end

    hitArea.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            tween(thumbScale, { Scale = 1.22 }, 0.1)
            applyFromX(input.Position.X, true)
        end
    end)

    local moveConn = UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            applyFromX(input.Position.X, true)
        end
    end)
    local endConn = UserInputService.InputEnded:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
            dragging = false
            tween(thumbScale, { Scale = 1 }, 0.14)
        end
    end)
    HubState.Janitor:Add(moveConn)
    HubState.Janitor:Add(endConn)

    render()
    return {
        Frame = container,
        Get = function() return currentVal end,
        Set = function(_, v, fire)
            currentVal = Utils.clamp(Utils.round(tonumber(v) or minVal, decimals), minVal, maxVal)
            render()
            if fire and onChanged then
                onChanged(currentVal)
            end
        end,
    }
end

function UIKit.segmented(parent, options, initialKey, onChanged, opts)
    opts = opts or {}
    local t = HubState.Theme
    local count = math.max(1, #options)
    local wrap = UIKit.new("Frame", {
        Name = "SegmentedControl",
        BackgroundColor3 = t.ElevatedBg,
        BackgroundTransparency = 0.15,
        BorderSizePixel = 0,
        Size = opts.Size or UDim2.new(1, 0, 0, 32),
        LayoutOrder = opts.Order or 0,
    }, parent)
    UIKit.corner(wrap, 10)
    UIKit.stroke(wrap, t.Stroke, 0.90, 1)
    UIKit.padding(wrap, 3, 3, 3, 3)

    local activeKey = initialKey or options[1]
    local activeIdx = 1
    for i, opt in ipairs(options) do
        if opt == activeKey then activeIdx = i end
    end

    local indicator = UIKit.new("Frame", {
        Name = "Indicator",
        BackgroundColor3 = t.Accent,
        BorderSizePixel = 0,
        Size = UDim2.new(1 / count, 0, 1, 0),
        Position = UDim2.new((activeIdx - 1) / count, 0, 0, 0),
        ZIndex = 2,
    }, wrap)
    UIKit.corner(indicator, 7)

    local labels = {}
    for i, opt in ipairs(options) do
        local btn = UIKit.new("TextButton", {
            Name = "Seg_" .. tostring(opt),
            BackgroundTransparency = 1,
            Text = tostring(opt),
            Font = FONTS.SemiBold,
            TextSize = opts.FontSize or 11.5,
            TextColor3 = (i == activeIdx) and t.InverseText or t.TextSecondary,
            AutoButtonColor = false,
            Size = UDim2.new(1 / count, 0, 1, 0),
            Position = UDim2.new((i - 1) / count, 0, 0, 0),
            ZIndex = 3,
        }, wrap)
        labels[i] = btn
        btn.MouseButton1Click:Connect(function()
            activeKey = opt
            activeIdx = i
            tween(indicator, { Position = UDim2.new((i - 1) / count, 0, 0, 0) }, 0.22, Enum.EasingStyle.Quint)
            for j, l in ipairs(labels) do
                tween(l, { TextColor3 = (j == i) and HubState.Theme.InverseText or HubState.Theme.TextSecondary }, 0.16)
            end
            if onChanged then
                onChanged(opt)
            end
        end)
    end

    return {
        Frame = wrap,
        Get = function() return activeKey end,
        Set = function(_, key, fire)
            for i, opt in ipairs(options) do
                if opt == key then
                    activeKey = opt
                    activeIdx = i
                    indicator.Position = UDim2.new((i - 1) / count, 0, 0, 0)
                    for j, l in ipairs(labels) do
                        l.TextColor3 = (j == i) and HubState.Theme.InverseText or HubState.Theme.TextSecondary
                    end
                    if fire and onChanged then onChanged(opt) end
                    break
                end
            end
        end,
    }
end

function UIKit.textInput(parent, placeholder, initialText, opts)
    opts = opts or {}
    local t = HubState.Theme
    local boxFrame = UIKit.new("Frame", {
        Name = "InputBox",
        BackgroundColor3 = t.InputBg,
        BackgroundTransparency = 0.08,
        BorderSizePixel = 0,
        Size = opts.Size or UDim2.new(1, 0, 0, opts.MultiLine and 78 or 34),
        LayoutOrder = opts.Order or 0,
    }, parent)
    UIKit.corner(boxFrame, 10)
    local st = UIKit.stroke(boxFrame, t.Stroke, 0.89, 1)
    UIKit.padding(boxFrame, opts.MultiLine and 8 or 0, 10, opts.MultiLine and 8 or 0, 10)

    local tb = UIKit.new("TextBox", {
        Name = "Field",
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Font = opts.Mono and FONTS.Mono or FONTS.Regular,
        TextSize = opts.FontSize or 12,
        TextColor3 = t.TextPrimary,
        PlaceholderText = placeholder or "",
        PlaceholderColor3 = t.TextTertiary,
        Text = tostring(initialText or ""),
        ClearTextOnFocus = false,
        MultiLine = opts.MultiLine == true,
        TextWrapped = opts.MultiLine == true,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = opts.MultiLine and Enum.TextYAlignment.Top or Enum.TextYAlignment.Center,
    }, boxFrame)

    tb.Focused:Connect(function()
        tween(st, { Transparency = 0.45, Color = HubState.Theme.Accent }, 0.14)
    end)
    tb.FocusLost:Connect(function(enterPressed)
        tween(st, { Transparency = 0.89, Color = HubState.Theme.Stroke }, 0.18)
        if opts.OnFocusLost then
            opts.OnFocusLost(tb.Text, enterPressed)
        end
    end)
    if opts.OnChanged then
        tb:GetPropertyChangedSignal("Text"):Connect(function()
            opts.OnChanged(tb.Text)
        end)
    end
    return boxFrame, tb
end

function UIKit.searchBar(parent, placeholder, onChanged, order)
    local t = HubState.Theme
    local frame = UIKit.new("Frame", {
        Name = "SearchBar",
        BackgroundColor3 = t.InputBg,
        BackgroundTransparency = 0.08,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 34),
        LayoutOrder = order or 0,
    }, parent)
    UIKit.corner(frame, 10)
    local st = UIKit.stroke(frame, t.Stroke, 0.90, 1)
    UIKit.padding(frame, 0, 10, 0, 10)

    UIKit.label(frame, "⌕", {
        Font = FONTS.Bold,
        Size = 15,
        Color = t.TextTertiary,
        FrameSize = UDim2.fromOffset(18, 34),
        XAlign = Enum.TextXAlignment.Center,
    })

    local tb = UIKit.new("TextBox", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(24, 0),
        Size = UDim2.new(1, -46, 1, 0),
        Font = FONTS.Regular,
        TextSize = 12,
        TextColor3 = t.TextPrimary,
        PlaceholderText = placeholder or "Search...",
        PlaceholderColor3 = t.TextTertiary,
        Text = "",
        ClearTextOnFocus = false,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, frame)

    local clearBtn = UIKit.new("TextButton", {
        BackgroundTransparency = 1,
        Text = "×",
        Font = FONTS.Bold,
        TextSize = 15,
        TextColor3 = t.TextTertiary,
        Size = UDim2.fromOffset(20, 34),
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0.5, 0),
        Visible = false,
    }, frame)

    tb.Focused:Connect(function()
        tween(st, { Transparency = 0.45, Color = HubState.Theme.Accent }, 0.14)
    end)
    tb.FocusLost:Connect(function()
        tween(st, { Transparency = 0.90, Color = HubState.Theme.Stroke }, 0.16)
    end)
    tb:GetPropertyChangedSignal("Text"):Connect(function()
        clearBtn.Visible = #tb.Text > 0
        if onChanged then
            onChanged(tb.Text)
        end
    end)
    clearBtn.MouseButton1Click:Connect(function()
        tb.Text = ""
    end)
    return frame, tb
end

function UIKit.progressBar(parent, initialRatio, color, height, order)
    local t = HubState.Theme
    local track = UIKit.new("Frame", {
        Name = "ProgressTrack",
        BackgroundColor3 = t.ElevatedBg,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, height or 6),
        LayoutOrder = order or 0,
    }, parent)
    UIKit.corner(track, 999)
    local fill = UIKit.new("Frame", {
        Name = "ProgressFill",
        BackgroundColor3 = color or t.Accent,
        BorderSizePixel = 0,
        Size = UDim2.fromScale(Utils.clamp(initialRatio or 0, 0, 1), 1),
    }, track)
    UIKit.corner(fill, 999)
    return {
        Frame = track,
        Set = function(_, ratio, newColor)
            tween(fill, { Size = UDim2.fromScale(Utils.clamp(ratio or 0, 0, 1), 1) }, 0.22)
            if newColor then
                fill.BackgroundColor3 = newColor
            end
        end,
    }
end

function UIKit.liveChart(parent, height, barCount, accentColor, labelPrefix)
    local t = HubState.Theme
    local count = barCount or 40
    local holder = UIKit.new("Frame", {
        Name = "LiveBarChart",
        BackgroundColor3 = t.InputBg,
        BackgroundTransparency = 0.25,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, height or 82),
        ClipsDescendants = true,
    }, parent)
    UIKit.corner(holder, 10)
    UIKit.stroke(holder, t.Stroke, 0.91, 1)
    UIKit.padding(holder, 8, 8, 6, 8)

    local gridTop = UIKit.new("Frame", {
        BackgroundColor3 = t.Divider,
        BackgroundTransparency = 0.93,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 1),
        Position = UDim2.fromScale(0, 0.33),
        ZIndex = 1,
    }, holder)
    local gridMid = UIKit.new("Frame", {
        BackgroundColor3 = t.Divider,
        BackgroundTransparency = 0.93,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 1),
        Position = UDim2.fromScale(0, 0.66),
        ZIndex = 1,
    }, holder)
    gridTop.Name = "GridTop"
    gridMid.Name = "GridMid"

    local barsLayer = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        ZIndex = 2,
    }, holder)

    local bars = {}
    local slotW = 1 / count
    for i = 1, count do
        local bar = UIKit.new("Frame", {
            BackgroundColor3 = accentColor or t.Accent,
            BackgroundTransparency = 0.32,
            BorderSizePixel = 0,
            AnchorPoint = Vector2.new(0, 1),
            Position = UDim2.fromScale((i - 1) * slotW, 1),
            Size = UDim2.new(slotW, -2, 0.04, 0),
        }, barsLayer)
        UIKit.corner(bar, 2)
        bars[i] = bar
    end

    local peakLbl = UIKit.label(holder, (labelPrefix or "") .. "—", {
        Font = FONTS.Mono,
        Size = 9.5,
        Color = t.TextTertiary,
        FrameSize = UDim2.fromOffset(100, 14),
        Position = UDim2.fromOffset(2, -2),
        ZIndex = 3,
    })

    return {
        Frame = holder,
        Update = function(_, samples, fixedMax, overrideColor)
            local n = #samples
            local maxVal = fixedMax or 1
            if not fixedMax then
                for i = 1, n do
                    if samples[i] > maxVal then maxVal = samples[i] end
                end
                maxVal = math.max(1, maxVal * 1.15)
            end
            local startIdx = math.max(1, n - count + 1)
            local barPos = 1
            local blankLead = count - (n - startIdx + 1)
            for b = 1, blankLead do
                bars[b].Size = UDim2.new(slotW, -2, 0.03, 0)
                bars[b].BackgroundTransparency = 0.85
                barPos = b + 1
            end
            for i = startIdx, n do
                local bar = bars[barPos]
                if bar then
                    local ratio = Utils.clamp((tonumber(samples[i]) or 0) / maxVal, 0.04, 1)
                    bar.Size = UDim2.new(slotW, -2, ratio, 0)
                    bar.BackgroundTransparency = (i == n) and 0.02 or (0.55 - ratio * 0.25)
                    if overrideColor then
                        bar.BackgroundColor3 = overrideColor
                    end
                end
                barPos = barPos + 1
            end
            if n > 0 then
                peakLbl.Text = string.format("%sMax %.0f", labelPrefix and (labelPrefix .. " • ") or "", maxVal)
            end
        end,
    }
end

function UIKit.statTile(parent, label, initialValue, subtext, order)
    local t = HubState.Theme
    local tile = UIKit.new("Frame", {
        Name = "StatTile",
        BackgroundColor3 = t.InputBg,
        BackgroundTransparency = 0.20,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 68),
        LayoutOrder = order or 0,
    }, parent)
    UIKit.corner(tile, 12)
    UIKit.stroke(tile, t.Stroke, 0.90, 1)
    UIKit.padding(tile, 9, 11, 8, 11)

    local lblTitle = UIKit.label(tile, string.upper(label), {
        Font = FONTS.SemiBold,
        Size = 9.5,
        Color = t.TextTertiary,
        Height = 14,
    })
    local lblVal = UIKit.label(tile, initialValue or "—", {
        Font = FONTS.Bold,
        Size = 20,
        Color = t.TextPrimary,
        Height = 24,
        Position = UDim2.fromOffset(0, 16),
    })
    local lblSub = UIKit.label(tile, subtext or "", {
        Font = FONTS.Regular,
        Size = 10,
        Color = t.TextSecondary,
        Height = 14,
        Position = UDim2.fromOffset(0, 40),
    })
    return {
        Frame = tile,
        SetValue = function(_, v, sub, color)
            lblVal.Text = tostring(v)
            if sub ~= nil then lblSub.Text = tostring(sub) end
            if color then lblVal.TextColor3 = color end
        end,
        TitleLabel = lblTitle,
    }
end

-- ============================================================================
-- SECTION 5: DYNAMIC ISLAND TOAST & MODAL OVERLAY SYSTEM
-- ============================================================================
local Overlay = {}

function Overlay:Init()
    local gui = UIKit.new("ScreenGui", {
        Name = HUB_META.OverlayGuiName,
        DisplayOrder = 100,
        IgnoreGuiInset = true,
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    }, PlayerGui)
    self.Gui = gui
    HubState.Janitor:Add(gui)

    -- Dynamic Island Capsule at top center
    local island = UIKit.new("TextButton", {
        Name = "DynamicIsland",
        BackgroundColor3 = hex("#0C0C0F"),
        BackgroundTransparency = 0.06,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, -76),
        Size = UDim2.fromOffset(310, 52),
        ZIndex = 200,
        Visible = false,
    }, gui)
    UIKit.corner(island, 26)
    local islandStroke = UIKit.stroke(island, hex("#FFFFFF"), 0.80, 1)

    local dotWrap = UIKit.new("Frame", {
        BackgroundColor3 = hex("#30D158"),
        BackgroundTransparency = 0.80,
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(32, 32),
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 10, 0.5, 0),
        ZIndex = 201,
    }, island)
    UIKit.corner(dotWrap, 999)
    local dotGlyph = UIKit.label(dotWrap, "✓", {
        Font = FONTS.Bold,
        Size = 14,
        Color = hex("#30D158"),
        FrameSize = UDim2.fromScale(1, 1),
        XAlign = Enum.TextXAlignment.Center,
        ZIndex = 202,
    })

    local titleLbl = UIKit.label(island, "AkioHub", {
        Font = FONTS.SemiBold,
        Size = 12.5,
        Color = hex("#F5F5F7"),
        FrameSize = UDim2.new(1, -66, 0, 17),
        Position = UDim2.fromOffset(50, 9),
        ZIndex = 202,
    })
    local bodyLbl = UIKit.label(island, "", {
        Font = FONTS.Regular,
        Size = 11,
        Color = hex("#A1A1A6"),
        FrameSize = UDim2.new(1, -66, 0, 16),
        Position = UDim2.fromOffset(50, 26),
        ZIndex = 202,
    })

    self.Island = island
    self.IslandStroke = islandStroke
    self.DotWrap = dotWrap
    self.DotGlyph = dotGlyph
    self.TitleLbl = titleLbl
    self.BodyLbl = bodyLbl
    self.Queue = {}
    self.IsShowing = false

    island.MouseButton1Click:Connect(function()
        self:DismissCurrent()
    end)

    -- Modal sheet backdrop container
    local modalShade = UIKit.new("TextButton", {
        Name = "ModalBackdrop",
        BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        Size = UDim2.fromScale(1, 1),
        Visible = false,
        ZIndex = 150,
    }, gui)
    self.ModalShade = modalShade
    self.ActiveModal = nil

    modalShade.MouseButton1Click:Connect(function()
        self:CloseModal()
    end)
end

function Overlay:DismissCurrent()
    if not self.IsShowing then return end
    self.DismissToken = (self.DismissToken or 0) + 1
    tween(self.Island, { Position = UDim2.new(0.5, 0, 0, -76), BackgroundTransparency = 0.25 }, 0.22, Enum.EasingStyle.Quint)
    task.delay(0.24, function()
        if not self.IsShowing then return end
        self.IsShowing = false
        self.Island.Visible = false
        if #self.Queue > 0 then
            self:_showNext()
        end
    end)
end

function Overlay:_showNext()
    if #self.Queue == 0 or self.IsShowing then return end
    local item = table.remove(self.Queue, 1)
    self.IsShowing = true
    local toneMap = {
        success = { Color = hex("#30D158"), Glyph = "✓" },
        warning = { Color = hex("#FFD60A"), Glyph = "!" },
        error = { Color = hex("#FF453A"), Glyph = "×" },
        webhook = { Color = hex("#64D2FF"), Glyph = "↗" },
        fx = { Color = hex("#E5E5EA"), Glyph = "◐" },
        info = { Color = hex("#F5F5F7"), Glyph = "◈" },
    }
    local tone = toneMap[string.lower(tostring(item.Kind or "info"))] or toneMap.info
    self.DotWrap.BackgroundColor3 = tone.Color
    self.DotGlyph.TextColor3 = tone.Color
    self.DotGlyph.Text = tone.Glyph
    self.IslandStroke.Color = tone.Color
    self.IslandStroke.Transparency = 0.72
    self.TitleLbl.Text = Utils.truncate(item.Title, 42)
    self.BodyLbl.Text = Utils.truncate(item.Body, 58)
    local vp = Utils.getViewport()
    local targetW = math.clamp(vp.X - 32, 260, 360)
    self.Island.Size = UDim2.fromOffset(targetW, 52)
    self.Island.Position = UDim2.new(0.5, 0, 0, -76)
    self.Island.BackgroundTransparency = 0.06
    self.Island.Visible = true

    tween(self.Island, { Position = UDim2.new(0.5, 0, 0, 18) }, 0.34, Enum.EasingStyle.Back)
    local token = (self.DismissToken or 0) + 1
    self.DismissToken = token
    task.delay(item.Duration or 3.0, function()
        if self.DismissToken == token and self.IsShowing then
            self:DismissCurrent()
        end
    end)
end

function Overlay:Notify(title, body, kind, duration)
    if HubState.IsScreenshotHidden then return end
    if #self.Queue >= 8 then
        table.remove(self.Queue, 1)
    end
    table.insert(self.Queue, {
        Title = tostring(title or "AkioHub"),
        Body = tostring(body or ""),
        Kind = kind or "info",
        Duration = duration or 3.0,
    })
    if not self.IsShowing then
        self:_showNext()
    end
end

function Overlay:CloseModal()
    if self.ActiveModal then
        local m = self.ActiveModal
        self.ActiveModal = nil
        tween(m, { Position = UDim2.new(0.5, 0, 0.56, 0), BackgroundTransparency = 0.3 }, 0.18)
        tween(self.ModalShade, { BackgroundTransparency = 1 }, 0.18)
        task.delay(0.20, function()
            if m and m.Parent then m:Destroy() end
            if not self.ActiveModal then
                self.ModalShade.Visible = false
            end
        end)
    else
        self.ModalShade.Visible = false
    end
end

function Overlay:ShowModal(title, width, height, buildFn)
    self:CloseModal()
    local t = HubState.Theme
    local vp = Utils.getViewport()
    local w = math.clamp(width or 500, 300, vp.X - 28)
    local h = math.clamp(height or 380, 220, vp.Y - 48)

    self.ModalShade.Visible = true
    tween(self.ModalShade, { BackgroundTransparency = 0.42 }, 0.18)

    local sheet = UIKit.new("Frame", {
        Name = "ModalSheet",
        BackgroundColor3 = t.CardBg,
        BackgroundTransparency = 0.04,
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.56, 0),
        Size = UDim2.fromOffset(w, h),
        ZIndex = 160,
        ClipsDescendants = true,
    }, self.Gui)
    UIKit.corner(sheet, 18)
    UIKit.stroke(sheet, t.Stroke, 0.78, 1)

    local hdr = UIKit.new("Frame", {
        BackgroundColor3 = t.HeaderBg,
        BackgroundTransparency = 0.10,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 48),
        ZIndex = 162,
    }, sheet)
    UIKit.label(hdr, title, {
        Font = FONTS.Bold,
        Size = 14,
        Color = t.TextPrimary,
        FrameSize = UDim2.new(1, -64, 1, 0),
        Position = UDim2.fromOffset(16, 0),
        ZIndex = 163,
    })
    local closeBtn = UIKit.new("TextButton", {
        BackgroundColor3 = t.ElevatedBg,
        BorderSizePixel = 0,
        Text = "×",
        Font = FONTS.Bold,
        TextSize = 16,
        TextColor3 = t.TextSecondary,
        Size = UDim2.fromOffset(28, 28),
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -12, 0.5, 0),
        ZIndex = 163,
    }, hdr)
    UIKit.corner(closeBtn, 999)
    closeBtn.MouseButton1Click:Connect(function()
        self:CloseModal()
    end)

    UIKit.new("Frame", {
        BackgroundColor3 = t.Divider,
        BackgroundTransparency = t.DividerAlpha,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 1),
        Position = UDim2.fromOffset(0, 48),
        ZIndex = 163,
    }, sheet)

    local body = UIKit.new("ScrollingFrame", {
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(0, 49),
        Size = UDim2.new(1, 0, 1, -49),
        CanvasSize = UDim2.fromOffset(0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.None,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = t.TextTertiary,
        ZIndex = 162,
    }, sheet)
    UIKit.padding(body, 14, 16, 16, 16)
    local bodyLayout = UIKit.list(body, 10, Enum.FillDirection.Vertical)
    UIKit.autoCanvas(body, bodyLayout, 22)

    if buildFn then
        buildFn(body, function() self:CloseModal() end)
    end

    self.ActiveModal = sheet
    tween(sheet, { Position = UDim2.new(0.5, 0, 0.5, 0) }, 0.24, Enum.EasingStyle.Back)
    return sheet
end

function Overlay:ShowTextExport(title, subtitle, textContent)
    self:ShowModal(title, 560, 420, function(body, closeFn)
        UIKit.label(body, subtitle or "Select all inside the box below to copy (Ctrl+A / Ctrl+C or long-press on mobile).", {
            Font = FONTS.Regular,
            Size = 11.5,
            Color = HubState.Theme.TextSecondary,
            FrameSize = UDim2.new(1, 0, 0, 32),
            Order = 1,
            ZIndex = 164,
        })
        local boxFrame, tb = UIKit.textInput(body, "", tostring(textContent or ""), {
            Size = UDim2.new(1, 0, 0, 260),
            MultiLine = true,
            Mono = true,
            FontSize = 10.5,
            Order = 2,
        })
        boxFrame.ZIndex = 164
        tb.ZIndex = 165
        tb.TextEditable = false
        local row = UIKit.new("Frame", {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 36),
            LayoutOrder = 3,
            ZIndex = 164,
        }, body)
        local rList = UIKit.list(row, 8, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right)
        rList.VerticalAlignment = Enum.VerticalAlignment.Center
        UIKit.button(row, "Select All", {
            Variant = "Secondary",
            Width = 100,
            ZIndex = 165,
            OnClick = function()
                tb:CaptureFocus()
                tb.CursorPosition = #tb.Text + 1
                tb.SelectionStart = 1
            end,
        })
        UIKit.button(row, "Done", {
            Variant = "Primary",
            Width = 90,
            ZIndex = 165,
            OnClick = closeFn,
        })
    end)
end

function Overlay:Confirm(title, message, confirmLabel, onConfirm, isDestructive)
    self:ShowModal(title, 380, 210, function(body, closeFn)
        UIKit.label(body, message, {
            Font = FONTS.Regular,
            Size = 12.5,
            Color = HubState.Theme.TextSecondary,
            FrameSize = UDim2.new(1, 0, 0, 68),
            Order = 1,
            ZIndex = 164,
        })
        local actions = UIKit.new("Frame", {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 38),
            LayoutOrder = 2,
            ZIndex = 164,
        }, body)
        local l = UIKit.list(actions, 8, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right)
        l.VerticalAlignment = Enum.VerticalAlignment.Center
        UIKit.button(actions, "Cancel", {
            Variant = "Secondary",
            Width = 96,
            ZIndex = 165,
            OnClick = closeFn,
        })
        UIKit.button(actions, confirmLabel or "Confirm", {
            Variant = isDestructive and "Destructive" or "Primary",
            Width = 120,
            ZIndex = 165,
            OnClick = function()
                closeFn()
                if onConfirm then onConfirm() end
            end,
        })
    end)
end

-- ============================================================================
-- SECTION 6: WEBHOOK ENGINE (Queue, Dedupe, 429 Retry, Quiet Mode, Embeds)
-- ============================================================================
local WebhookEngine = {
    Queue = {},
    History = createRingBuffer(HUB_META.MaxWebhookLogs),
    LatencySeries = createRingBuffer(36),
    DedupeCache = {},
    CustomTransport = nil,
    QueuePaused = false,
    Processing = false,
    RateLimitUntil = 0,
    ConsecutiveFailures = 0,
    CircuitOpenUntil = 0,
    LastBatchFlush = os.clock(),
    LastHeartbeat = os.clock(),
    LastPerfAlert = 0,
    Metrics = {
        Enqueued = 0,
        Sent = 0,
        DryRun = 0,
        Failed = 0,
        Retried429 = 0,
        Deduped = 0,
        Dropped = 0,
        Batched = 0,
        TotalLatencyMs = 0,
        LatencyCount = 0,
    },
    OnUpdated = createSignal(),
    OnDelivery = createSignal(),
}

local PRIORITY_WEIGHT = {
    CRITICAL = 4,
    HIGH = 3,
    NORMAL = 2,
    LOW = 1,
}

local EVENT_META = {
    SessionStart = { Title = "Session Started", Emoji = "◈", Color = "#E5E5EA", Priority = "NORMAL" },
    SessionEnd = { Title = "Session Summary", Emoji = "◇", Color = "#8E8E93", Priority = "HIGH" },
    PlayerJoin = { Title = "Player Joined", Emoji = "↗", Color = "#30D158", Priority = "LOW" },
    PlayerLeave = { Title = "Player Left", Emoji = "↙", Color = "#FFD60A", Priority = "LOW" },
    LevelUp = { Title = "Level Milestone", Emoji = "▲", Color = "#30D158", Priority = "HIGH" },
    StreakMilestone = { Title = "Streak Milestone", Emoji = "⚡", Color = "#FFD60A", Priority = "HIGH" },
    Checkpoint = { Title = "Checkpoint Reached", Emoji = "◎", Color = "#64D2FF", Priority = "NORMAL" },
    PerformanceAlert = { Title = "Performance Alert", Emoji = "!", Color = "#FF453A", Priority = "CRITICAL" },
    FxChanged = { Title = "Visual Preset Updated", Emoji = "◐", Color = "#E5E5EA", Priority = "LOW" },
    ManualNote = { Title = "Broadcast Note", Emoji = "≡", Color = "#0A84FF", Priority = "NORMAL" },
    Heartbeat = { Title = "Server Heartbeat", Emoji = "●", Color = "#8E8E93", Priority = "LOW" },
    BatchDigest = { Title = "Event Digest", Emoji = "▤", Color = "#E5E5EA", Priority = "NORMAL" },
}

function WebhookEngine:SetTransport(callbackFn)
    if callbackFn == nil or typeof(callbackFn) == "function" then
        self.CustomTransport = callbackFn
        if callbackFn then
            HubState.Config.Webhook.TransportMode = "CUSTOM"
        end
        self.OnUpdated:Fire()
        return true
    end
    return false
end

function WebhookEngine:IsQuietActive()
    local cfg = HubState.Config.Webhook
    if cfg.QuietMode then
        return true, "Manual Quiet Mode"
    end
    if cfg.UseDndSchedule then
        local hour = tonumber(os.date("%H")) or 0
        local s = math.floor(Utils.clamp(cfg.DndStartHour or 23, 0, 23))
        local e = math.floor(Utils.clamp(cfg.DndEndHour or 7, 0, 23))
        if s == e then
            return false, nil
        elseif s < e then
            if hour >= s and hour < e then
                return true, string.format("DND (%02d:00-%02d:00)", s, e)
            end
        else
            if hour >= s or hour < e then
                return true, string.format("DND (%02d:00-%02d:00)", s, e)
            end
        end
    end
    return false, nil
end

function WebhookEngine:GetMaskedContext(rawData)
    local cfg = HubState.Config.Webhook
    rawData = rawData or {}
    local playerName = tostring(rawData.playerName or LocalPlayer.Name)
    local displayName = tostring(rawData.displayName or LocalPlayer.DisplayName)
    local userId = tostring(rawData.userId or LocalPlayer.UserId)
    local jobId = tostring(rawData.jobId or (game.JobId ~= "" and game.JobId or "Studio-Local"))
    local placeName = tostring(rawData.placeName or HubState.ExperienceName)
    local coords = tostring(rawData.coords or "")

    if cfg.MaskPlayerName then
        playerName = Utils.maskMiddle(playerName, 2, 1)
        displayName = Utils.maskMiddle(displayName, 2, 1)
    end
    if cfg.MaskUserId then
        userId = Utils.maskMiddle(userId, 2, 2)
    end
    if cfg.MaskJobId then
        jobId = Utils.maskMiddle(jobId, 4, 4)
    end
    if cfg.MaskCoordinates and coords ~= "" then
        coords = "[Redacted]"
    end

    local fps = tonumber(rawData.fps) or 60
    local ping = tonumber(rawData.ping) or 0
    local mem = tonumber(rawData.memory) or 0
    local uptime = Utils.formatDuration(os.clock() - HubState.SessionStartClock)

    return {
        player = playerName,
        displayName = displayName,
        userId = userId,
        jobId = jobId,
        placeName = placeName,
        coords = coords,
        level = tostring(rawData.level or HubState.Config.Milestones.Level),
        streak = tostring(rawData.streak or HubState.Config.Milestones.Streak),
        checkpoints = tostring(rawData.checkpoints or HubState.Config.Milestones.Checkpoints),
        fps = tostring(math.floor(fps + 0.5)),
        ping = tostring(math.floor(ping + 0.5)),
        memory = tostring(math.floor(mem + 0.5)),
        playerCount = tostring(#Players:GetPlayers()) .. "/" .. tostring(Players.MaxPlayers),
        uptime = uptime,
        device = HubState.DeviceTier,
        preset = HubState.Config.FX.ActivePreset,
        time = Utils.localTimestamp(os.time()),
        role = HubState.UserRole,
    }
end

function WebhookEngine:ValidateEmbed(payload)
    local warnings = {}
    local totalChars = 0
    local embed = payload.embeds and payload.embeds[1]
    if not embed then
        return { valid = true, chars = 0, fields = 0, warnings = warnings }
    end

    if embed.title then
        if #embed.title > HUB_META.DiscordMaxTitle then
            embed.title = Utils.truncate(embed.title, HUB_META.DiscordMaxTitle)
            table.insert(warnings, "Title trimmed to 256 chars")
        end
        totalChars = totalChars + #embed.title
    end

    if embed.description then
        if #embed.description > HUB_META.DiscordMaxDescription then
            embed.description = Utils.truncate(embed.description, HUB_META.DiscordMaxDescription)
            table.insert(warnings, "Description trimmed to 4096 chars")
        end
        totalChars = totalChars + #embed.description
    end

    local fieldCount = 0
    if typeof(embed.fields) == "table" then
        while #embed.fields > HUB_META.DiscordMaxFields do
            table.remove(embed.fields)
            table.insert(warnings, "Extra fields trimmed to 25")
        end
        for _, f in ipairs(embed.fields) do
            fieldCount = fieldCount + 1
            f.name = Utils.truncate(tostring(f.name or "-"), HUB_META.DiscordMaxFieldName)
            f.value = Utils.truncate(tostring(f.value or "-"), HUB_META.DiscordMaxFieldValue)
            totalChars = totalChars + #f.name + #f.value
        end
    end

    if embed.footer and embed.footer.text then
        if #embed.footer.text > HUB_META.DiscordMaxFooter then
            embed.footer.text = Utils.truncate(embed.footer.text, HUB_META.DiscordMaxFooter)
            table.insert(warnings, "Footer trimmed to 2048 chars")
        end
        totalChars = totalChars + #embed.footer.text
    end

    if embed.author and embed.author.name then
        totalChars = totalChars + #embed.author.name
    end

    if totalChars > HUB_META.DiscordMaxEmbedChars then
        table.insert(warnings, "Exceeds Discord 6000-char embed budget (" .. tostring(totalChars) .. ")")
    end

    return {
        valid = totalChars <= HUB_META.DiscordMaxEmbedChars and fieldCount <= HUB_META.DiscordMaxFields,
        chars = totalChars,
        fields = fieldCount,
        warnings = warnings,
    }
end

function WebhookEngine:BuildPayload(eventType, rawData, overrideMode)
    local cfg = HubState.Config.Webhook
    local meta = EVENT_META[eventType] or EVENT_META.ManualNote
    local mode = overrideMode or cfg.PayloadMode or "Detailed"
    local ctx = self:GetMaskedContext(rawData)
    rawData = rawData or {}

    local titleText = tostring(rawData.title or (meta.Emoji .. "  " .. meta.Title))
    if cfg.CustomHeaderTitle ~= "" and not rawData.title then
        titleText = cfg.CustomHeaderTitle .. " — " .. meta.Title
    end
    local summary = tostring(rawData.message or rawData.description or "")
    if summary == "" then
        if eventType == "SessionStart" then
            summary = string.format("Companion initialized on **%s** by **%s** (%s).", ctx.placeName, ctx.displayName, ctx.role)
        elseif eventType == "LevelUp" then
            summary = string.format("**%s** reached **Level %s**.", ctx.displayName, ctx.level)
        elseif eventType == "StreakMilestone" then
            summary = string.format("**%s** achieved a **%sx streak**!", ctx.displayName, ctx.streak)
        elseif eventType == "Checkpoint" then
            summary = string.format("Checkpoint **#%s** recorded during active climb session.", ctx.checkpoints)
        elseif eventType == "PerformanceAlert" then
            summary = string.format("Threshold breach detected: **%s FPS** | **%s ms ping** | **%s MB**.", ctx.fps, ctx.ping, ctx.memory)
        elseif eventType == "FxChanged" then
            summary = string.format("Visual preset switched to **%s**.", ctx.preset)
        elseif eventType == "Heartbeat" then
            summary = string.format("Periodic status digest • **%s** players online.", ctx.playerCount)
        else
            summary = string.format("Event **%s** dispatched by %s.", eventType, ctx.displayName)
        end
    end

    local colorHex = cfg.AccentColorHex
    if colorHex == "#1C1C1E" and meta.Color then
        colorHex = meta.Color
    end
    if rawData.colorHex then
        colorHex = rawData.colorHex
    end

    local embed = {
        color = Utils.hexToInt(colorHex),
    }

    if mode == "Minimal" then
        embed.description = string.format("**%s** — %s  •  `%s`", titleText, summary, ctx.time)
        if cfg.IncludeTimestamp then
            embed.timestamp = Utils.isoTimestamp(os.time())
        end
    elseif mode == "Compact" then
        embed.title = titleText
        embed.description = summary
        embed.fields = {
            { name = "User", value = string.format("%s (`%s`)", ctx.player, ctx.userId), inline = true },
            { name = "Metrics", value = string.format("%s FPS • %sms • %sMB", ctx.fps, ctx.ping, ctx.memory), inline = true },
        }
        if cfg.IncludeServerFooter then
            embed.footer = { text = string.format("%s  •  %s", cfg.FooterText, ctx.placeName) }
        end
        if cfg.IncludeTimestamp then
            embed.timestamp = Utils.isoTimestamp(os.time())
        end
    else
        embed.author = {
            name = string.format("AkioHub  •  %s  •  %s", eventType, ctx.role),
        }
        embed.title = titleText
        embed.description = summary .. "\n" .. string.rep("─", 22)
        local fields = {
            { name = "Player", value = string.format("**%s**\n`%s`", ctx.displayName, ctx.player), inline = true },
            { name = "Identity", value = string.format("ID: `%s`\nDevice: `%s`", ctx.userId, ctx.device), inline = true },
            { name = "Session", value = string.format("Uptime: `%s`\nPreset: `%s`", ctx.uptime, ctx.preset), inline = true },
            { name = "Telemetry", value = string.format("FPS: `%s`  •  Ping: `%sms`  •  Mem: `%s MB`", ctx.fps, ctx.ping, ctx.memory), inline = false },
            { name = "Milestones", value = string.format("Lv `%s`  •  Streak `%sx`  •  CP `#%s`", ctx.level, ctx.streak, ctx.checkpoints), inline = true },
            { name = "Server", value = string.format("Players: `%s`\nJob: `%s`", ctx.playerCount, ctx.jobId), inline = true },
        }
        if rawData.coords and rawData.coords ~= "" then
            table.insert(fields, { name = "Coordinates", value = "`" .. ctx.coords .. "`", inline = true })
        end
        if typeof(rawData.extraFields) == "table" then
            for _, ef in ipairs(rawData.extraFields) do
                table.insert(fields, {
                    name = tostring(ef.name or "Detail"),
                    value = tostring(ef.value or "-"),
                    inline = ef.inline == true,
                })
            end
        end
        embed.fields = fields
        local footerParts = { cfg.FooterText }
        if cfg.IncludeServerFooter then
            table.insert(footerParts, ctx.placeName)
        end
        if cfg.IncludeDeviceBadge then
            table.insert(footerParts, ctx.device)
        end
        embed.footer = { text = table.concat(footerParts, "  •  ") }
        if cfg.IncludeTimestamp then
            embed.timestamp = Utils.isoTimestamp(os.time())
        end
    end

    local payload = {
        username = cfg.BotUsername ~= "" and cfg.BotUsername or "AkioHub Telemetry",
        embeds = { embed },
    }
    if cfg.BotAvatarUrl and cfg.BotAvatarUrl ~= "" then
        payload.avatar_url = cfg.BotAvatarUrl
    end

    local validation = self:ValidateEmbed(payload)
    return payload, validation
end

function WebhookEngine:_recordHistory(item, statusLabel, statusCode, latencyMs, detailText)
    local entry = {
        Id = item.Id,
        EventType = item.EventType,
        Priority = item.Priority,
        PayloadMode = item.PayloadMode,
        Status = statusLabel,
        Code = statusCode or 0,
        LatencyMs = math.floor((latencyMs or 0) + 0.5),
        Attempts = item.Attempts or 1,
        Detail = tostring(detailText or ""),
        TimeText = Utils.localTimestamp(os.time()),
        Timestamp = os.time(),
        PayloadJson = item.PayloadJson or "{}",
        Chars = item.Chars or 0,
    }
    self.History:Push(entry)
    if latencyMs and latencyMs > 0 then
        self.LatencySeries:Push(entry.LatencyMs)
        self.Metrics.TotalLatencyMs = self.Metrics.TotalLatencyMs + entry.LatencyMs
        self.Metrics.LatencyCount = self.Metrics.LatencyCount + 1
    end
    self.OnDelivery:Fire(entry)
    self.OnUpdated:Fire()
    return entry
end

function WebhookEngine:QueueEvent(eventType, rawData, opts)
    opts = opts or {}
    local cfg = HubState.Config.Webhook
    if not cfg.Enabled and not opts.Force then
        return false, "Webhook disabled"
    end
    if not opts.Force and cfg.Triggers[eventType] == false then
        return false, "Trigger disabled"
    end

    local meta = EVENT_META[eventType] or EVENT_META.ManualNote
    local priority = opts.Priority or meta.Priority or "NORMAL"

    -- Deduplication check
    local payload, validation = self:BuildPayload(eventType, rawData, opts.Mode)
    local payloadJson = Utils.safeJsonEncode(payload)
    local dedupeKey = Utils.simpleHash(eventType .. "|" .. tostring(rawData and rawData.dedupeKey or payloadJson))
    local nowClock = os.clock()

    if cfg.DedupeEnabled and not opts.BypassDedupe then
        local lastSent = self.DedupeCache[dedupeKey]
        if lastSent and (nowClock - lastSent) < (cfg.DedupeWindowSec or 25) then
            self.Metrics.Deduped = self.Metrics.Deduped + 1
            self:_recordHistory({
                Id = "DDP_" .. tostring(math.random(1000, 9999)),
                EventType = eventType,
                Priority = priority,
                PayloadMode = opts.Mode or cfg.PayloadMode,
                Attempts = 0,
                PayloadJson = payloadJson,
                Chars = validation.chars,
            }, "DEDUPED", 0, 0, "Suppressed within " .. tostring(cfg.DedupeWindowSec) .. "s window")
            Logger:Webhook("DEDUPE", "Suppressed duplicate event: " .. eventType)
            return false, "Deduplicated"
        end
    end
    self.DedupeCache[dedupeKey] = nowClock

    -- Quiet mode / DND filter (allows CRITICAL alerts through)
    local quietOn, quietReason = self:IsQuietActive()
    if quietOn and priority ~= "CRITICAL" and not opts.Force then
        if cfg.BatchDigestEnabled then
            self.Metrics.Batched = self.Metrics.Batched + 1
        else
            self.Metrics.Dropped = self.Metrics.Dropped + 1
            self:_recordHistory({
                Id = "QUT_" .. tostring(math.random(1000, 9999)),
                EventType = eventType,
                Priority = priority,
                PayloadMode = opts.Mode or cfg.PayloadMode,
                Attempts = 0,
                PayloadJson = payloadJson,
                Chars = validation.chars,
            }, "QUIET", 0, 0, "Held by " .. tostring(quietReason))
            return false, "Quiet mode"
        end
    end

    -- Max queue size protection
    if #self.Queue >= HUB_META.MaxQueueSize then
        local dropIdx = 1
        for i, qItem in ipairs(self.Queue) do
            if (PRIORITY_WEIGHT[qItem.Priority] or 1) < (PRIORITY_WEIGHT[self.Queue[dropIdx].Priority] or 1) then
                dropIdx = i
            end
        end
        local dropped = table.remove(self.Queue, dropIdx)
        self.Metrics.Dropped = self.Metrics.Dropped + 1
        Logger:Warn("WEBHOOK", "Queue full; dropped lowest priority item: " .. tostring(dropped and dropped.EventType))
    end

    local queueItem = {
        Id = "WH_" .. tostring(math.floor(nowClock * 1000)) .. "_" .. tostring(math.random(10, 99)),
        EventType = eventType,
        Priority = priority,
        PayloadMode = opts.Mode or cfg.PayloadMode,
        Payload = payload,
        PayloadJson = payloadJson,
        Chars = validation.chars,
        Warnings = validation.warnings,
        Attempts = 0,
        NextTryAt = 0,
        CreatedAt = os.time(),
        RawData = rawData,
    }

    table.insert(self.Queue, queueItem)
    table.sort(self.Queue, function(a, b)
        local wa = PRIORITY_WEIGHT[a.Priority] or 1
        local wb = PRIORITY_WEIGHT[b.Priority] or 1
        if wa ~= wb then return wa > wb end
        return a.CreatedAt < b.CreatedAt
    end)

    self.Metrics.Enqueued = self.Metrics.Enqueued + 1
    Logger:Webhook("QUEUE", string.format("Queued %s [%s] (%d chars)", eventType, priority, validation.chars))
    self.OnUpdated:Fire()

    task.spawn(function()
        self:ProcessQueue()
    end)
    return true, queueItem.Id
end

function WebhookEngine:_dispatchItem(item)
    local cfg = HubState.Config.Webhook
    local t0 = os.clock()

    if cfg.TransportMode == "DRY_RUN" then
        task.wait(0.08 + math.random() * 0.09)
        local sim429 = (cfg.Simulate429Chance or 0) > 0 and (math.random(1, 100) <= cfg.Simulate429Chance)
        local elapsed = (os.clock() - t0) * 1000
        if sim429 and item.Attempts <= 1 then
            return { success = false, status = 429, retryAfter = 1.5, error = "Simulated HTTP 429 Too Many Requests" }, elapsed
        end
        return { success = true, status = 200, dryRun = true }, elapsed
    elseif cfg.TransportMode == "REMOTE_EVENT" then
        local remote = ReplicatedStorage:FindFirstChild(cfg.RemoteName or "AkioHubWebhookRemote")
        if not remote or not remote:IsA("RemoteEvent") then
            return { success = false, status = 0, error = "RemoteEvent '" .. tostring(cfg.RemoteName) .. "' not found in ReplicatedStorage" }, (os.clock() - t0) * 1000
        end
        local ok, err = pcall(function()
            remote:FireServer(item.PayloadJson)
        end)
        local elapsed = (os.clock() - t0) * 1000
        if ok then
            return { success = true, status = 202, remoteQueued = true }, elapsed
        end
        return { success = false, status = 0, error = tostring(err) }, elapsed
    elseif cfg.TransportMode == "CUSTOM" then
        if typeof(self.CustomTransport) ~= "function" then
            return { success = false, status = 0, error = "No custom transport callback registered via SetTransport()" }, 0
        end
        local ok, res = pcall(self.CustomTransport, item.PayloadJson, item.Payload)
        local elapsed = (os.clock() - t0) * 1000
        if not ok then
            return { success = false, status = 0, error = tostring(res) }, elapsed
        end
        if typeof(res) == "table" then
            return res, elapsed
        end
        return { success = res == true, status = res == true and 200 or 500 }, elapsed
    end

    return { success = false, status = 0, error = "Unknown transport mode" }, 0
end

function WebhookEngine:ProcessQueue()
    if self.Processing or self.QueuePaused then return end
    if #self.Queue == 0 then return end
    self.Processing = true

    while #self.Queue > 0 and not self.QueuePaused do
        local now = os.clock()
        if now < self.CircuitOpenUntil then
            break
        end
        if now < self.RateLimitUntil then
            break
        end

        local idx = nil
        for i, qItem in ipairs(self.Queue) do
            if qItem.NextTryAt <= now then
                idx = i
                break
            end
        end
        if not idx then break end

        local item = table.remove(self.Queue, idx)
        item.Attempts = item.Attempts + 1
        local res, latencyMs = self:_dispatchItem(item)

        if res.success then
            self.ConsecutiveFailures = 0
            if res.dryRun then
                self.Metrics.DryRun = self.Metrics.DryRun + 1
                self:_recordHistory(item, "DRY-RUN", 200, latencyMs, "Preview validated (" .. tostring(item.Chars) .. " chars)")
            else
                self.Metrics.Sent = self.Metrics.Sent + 1
                self:_recordHistory(item, res.remoteQueued and "SENT (SRV)" or "200 OK", res.status or 200, latencyMs, "Delivered successfully")
            end
            Overlay:Notify("Webhook " .. (res.dryRun and "Simulated" or "Sent"), item.EventType .. " • " .. tostring(math.floor(latencyMs)) .. "ms", "webhook", 2.1)
        elseif res.status == 429 then
            self.Metrics.Retried429 = self.Metrics.Retried429 + 1
            local cfg = HubState.Config.Webhook
            local retryAfter = tonumber(res.retryAfter) or (cfg.BaseBackoffSec * (2 ^ (item.Attempts - 1)))
            local jitter = math.random() * 0.45
            local waitSec = math.clamp(retryAfter + jitter, 0.8, 30)
            self.RateLimitUntil = os.clock() + waitSec
            if item.Attempts <= (cfg.MaxRetries or 4) then
                item.NextTryAt = self.RateLimitUntil
                table.insert(self.Queue, 1, item)
                self:_recordHistory(item, "429 RETRY", 429, latencyMs, string.format("Backoff %.1fs (attempt %d/%d)", waitSec, item.Attempts, cfg.MaxRetries))
                Logger:Warn("WEBHOOK", string.format("HTTP 429 rate-limit; retry in %.1fs", waitSec))
                Overlay:Notify("Webhook 429 Rate-Limit", string.format("Retrying %s in %.1fs", item.EventType, waitSec), "warning", 2.6)
            else
                self.Metrics.Failed = self.Metrics.Failed + 1
                self:_recordHistory(item, "FAILED", 429, latencyMs, "Max 429 retries exceeded")
            end
        else
            self.ConsecutiveFailures = self.ConsecutiveFailures + 1
            local cfg = HubState.Config.Webhook
            if item.Attempts <= (cfg.MaxRetries or 4) and res.status ~= 400 and res.status ~= 404 then
                local waitSec = math.clamp(cfg.BaseBackoffSec * (2 ^ (item.Attempts - 1)), 1.0, 20.0)
                item.NextTryAt = os.clock() + waitSec
                table.insert(self.Queue, item)
                self:_recordHistory(item, "RETRYING", res.status or 0, latencyMs, tostring(res.error or "Transient error"))
            else
                self.Metrics.Failed = self.Metrics.Failed + 1
                self:_recordHistory(item, "FAILED", res.status or 0, latencyMs, tostring(res.error or "Dispatch failed"))
                Logger:Error("WEBHOOK", "Delivery failed: " .. tostring(res.error))
            end
            if self.ConsecutiveFailures >= 5 then
                self.CircuitOpenUntil = os.clock() + 30
                Logger:Error("WEBHOOK", "Circuit breaker opened for 30s after 5 consecutive failures")
                Overlay:Notify("Circuit Breaker Open", "Webhook paused 30s after repeated errors", "error", 3.5)
            end
        end
    end

    self.Processing = false
    self.OnUpdated:Fire()
end

function WebhookEngine:FlushNow()
    self.RateLimitUntil = 0
    self.CircuitOpenUntil = 0
    for _, qItem in ipairs(self.Queue) do
        qItem.NextTryAt = 0
    end
    task.spawn(function()
        self:ProcessQueue()
    end)
end

function WebhookEngine:ClearQueue()
    local cleared = #self.Queue
    table.clear(self.Queue)
    Logger:Webhook("QUEUE", "Cleared " .. tostring(cleared) .. " pending items")
    self.OnUpdated:Fire()
    return cleared
end

function WebhookEngine:GetAverageLatency()
    if self.Metrics.LatencyCount == 0 then return 0 end
    return self.Metrics.TotalLatencyMs / self.Metrics.LatencyCount
end

function WebhookEngine:GetSuccessRate()
    local okCount = self.Metrics.Sent + self.Metrics.DryRun
    local total = okCount + self.Metrics.Failed
    if total == 0 then return 100 end
    return (okCount / total) * 100
end

function WebhookEngine:GetHealthState()
    local now = os.clock()
    if not HubState.Config.Webhook.Enabled then
        return "Disabled", HubState.Theme.Neutral
    elseif now < self.CircuitOpenUntil then
        return "Circuit Open", HubState.Theme.Danger
    elseif now < self.RateLimitUntil then
        return "Cooldown 429", HubState.Theme.Warning
    elseif self.QueuePaused then
        return "Paused", HubState.Theme.Warning
    elseif self:IsQuietActive() then
        return "Quiet Mode", HubState.Theme.Info
    end
    return HubState.Config.Webhook.TransportMode == "DRY_RUN" and "Dry-Run Ready" or "Active", HubState.Theme.Success
end

function WebhookEngine:Step(currentFps, currentPing, currentMem)
    local now = os.clock()
    if #self.Queue > 0 and not self.Processing and not self.QueuePaused then
        if now >= self.RateLimitUntil and now >= self.CircuitOpenUntil then
            task.spawn(function()
                self:ProcessQueue()
            end)
        end
    end

    local cfg = HubState.Config.Webhook
    if cfg.HeartbeatEnabled and cfg.Triggers.Heartbeat then
        local intervalSec = math.max(60, (cfg.HeartbeatIntervalMin or 15) * 60)
        if (now - self.LastHeartbeat) >= intervalSec then
            self.LastHeartbeat = now
            self:QueueEvent("Heartbeat", { fps = currentFps, ping = currentPing, memory = currentMem })
        end
    end

    if cfg.Triggers.PerformanceAlert and (now - self.LastPerfAlert) >= 60 then
        local fpsLow = currentFps > 0 and currentFps < (cfg.FpsAlertThreshold or 25)
        local pingHigh = currentPing > (cfg.PingAlertThreshold or 280)
        if fpsLow or pingHigh then
            self.LastPerfAlert = now
            self:QueueEvent("PerformanceAlert", {
                fps = currentFps,
                ping = currentPing,
                memory = currentMem,
                message = fpsLow
                    and string.format("FPS dropped to **%d** (threshold %d).", math.floor(currentFps), cfg.FpsAlertThreshold)
                    or string.format("Ping spiked to **%d ms** (threshold %d ms).", math.floor(currentPing), cfg.PingAlertThreshold),
            })
        end
    end
end

-- ============================================================================
-- SECTION 7: INTEGRATED VISUAL, SHADER & FX ENGINE (Panel-Only — NO Float Btn)
-- ============================================================================
local FXEngine = {
    OriginalLighting = nil,
    OriginalPostFX = {},
    MaterialBackup = {},
    TaggedFX = {},
    GuardSuspended = false,
    OnPresetChanged = createSignal(),
}

local FX_PRESETS = {
    {
        Id = "Original",
        Name = "Original",
        Subtitle = "Restore exact game defaults",
        Badge = "BASE",
        Values = nil,
    },
    {
        Id = "Mirror Day",
        Name = "Mirror Day",
        Subtitle = "Crisp daylight & clean reflections",
        Badge = "DAY",
        Values = {
            Exposure = 0.25, Brightness = 2.4, Contrast = 0.08, Saturation = 0.10,
            TintHex = "#F7FAFF", AtmosphereDensity = 0.22, Haze = 0.4, Glare = 0.15,
            BloomIntensity = 0.35, BloomSize = 26, BloomThreshold = 0.90,
            SunRaysIntensity = 0.08, DepthOfFieldEnabled = false,
            FocusDistance = 75, InFocusRadius = 40, FarIntensity = 0.10,
            GlobalShadows = true,
        },
    },
    {
        Id = "Rain Noir",
        Name = "Rain Noir",
        Subtitle = "Moody desaturated cinema overcast",
        Badge = "NOIR",
        Values = {
            Exposure = -0.35, Brightness = 1.15, Contrast = 0.22, Saturation = -0.68,
            TintHex = "#C8D4E3", AtmosphereDensity = 0.48, Haze = 1.8, Glare = 0.05,
            BloomIntensity = 0.28, BloomSize = 32, BloomThreshold = 0.78,
            SunRaysIntensity = 0.02, DepthOfFieldEnabled = true,
            FocusDistance = 42, InFocusRadius = 28, FarIntensity = 0.28,
            GlobalShadows = true,
        },
    },
    {
        Id = "Winter Fog",
        Name = "Winter Fog",
        Subtitle = "Soft frost haze & cool alpine tint",
        Badge = "FOG",
        Values = {
            Exposure = 0.05, Brightness = 1.85, Contrast = -0.04, Saturation = -0.28,
            TintHex = "#DDEAF5", AtmosphereDensity = 0.62, Haze = 2.4, Glare = 0.12,
            BloomIntensity = 0.42, BloomSize = 36, BloomThreshold = 0.85,
            SunRaysIntensity = 0.04, DepthOfFieldEnabled = true,
            FocusDistance = 50, InFocusRadius = 32, FarIntensity = 0.22,
            GlobalShadows = true,
        },
    },
    {
        Id = "Obsidian Night",
        Name = "Obsidian Night",
        Subtitle = "Minimalist monochrome moonlight",
        Badge = "NIGHT",
        Values = {
            Exposure = -0.55, Brightness = 0.75, Contrast = 0.18, Saturation = -0.45,
            TintHex = "#B4BDD0", AtmosphereDensity = 0.36, Haze = 0.9, Glare = 0.0,
            BloomIntensity = 0.30, BloomSize = 28, BloomThreshold = 0.75,
            SunRaysIntensity = 0.0, DepthOfFieldEnabled = false,
            FocusDistance = 60, InFocusRadius = 35, FarIntensity = 0.12,
            GlobalShadows = true, ClockTime = 1.5,
        },
    },
    {
        Id = "Golden Summit",
        Name = "Golden Summit",
        Subtitle = "Warm alpine dusk with crisp rays",
        Badge = "DUSK",
        Values = {
            Exposure = 0.12, Brightness = 2.05, Contrast = 0.14, Saturation = 0.18,
            TintHex = "#FFE3C4", AtmosphereDensity = 0.32, Haze = 1.1, Glare = 0.25,
            BloomIntensity = 0.45, BloomSize = 30, BloomThreshold = 0.82,
            SunRaysIntensity = 0.16, DepthOfFieldEnabled = false,
            FocusDistance = 90, InFocusRadius = 50, FarIntensity = 0.14,
            GlobalShadows = true, ClockTime = 17.6,
        },
    },
    {
        Id = "Studio Clean",
        Name = "Studio Clean",
        Subtitle = "Neutral balanced showcase tone",
        Badge = "PRO",
        Values = {
            Exposure = 0.08, Brightness = 2.15, Contrast = 0.04, Saturation = 0.0,
            TintHex = "#FFFFFF", AtmosphereDensity = 0.12, Haze = 0.0, Glare = 0.0,
            BloomIntensity = 0.14, BloomSize = 18, BloomThreshold = 1.0,
            SunRaysIntensity = 0.02, DepthOfFieldEnabled = false,
            FocusDistance = 80, InFocusRadius = 45, FarIntensity = 0.0,
            GlobalShadows = true,
        },
    },
    {
        Id = "Low Poly Lite",
        Name = "Low Poly Lite",
        Subtitle = "Crisp flat clarity, zero haze",
        Badge = "LITE",
        Values = {
            Exposure = 0.02, Brightness = 2.1, Contrast = 0.05, Saturation = 0.06,
            TintHex = "#FFFFFF", AtmosphereDensity = 0.04, Haze = 0.0, Glare = 0.0,
            BloomIntensity = 0.05, BloomSize = 12, BloomThreshold = 1.2,
            SunRaysIntensity = 0.0, DepthOfFieldEnabled = false,
            FocusDistance = 80, InFocusRadius = 45, FarIntensity = 0.0,
            GlobalShadows = false,
        },
    },
    {
        Id = "Soft Matte",
        Name = "Soft Matte",
        Subtitle = "Low-glare matte comfort for mobile",
        Badge = "EYE",
        Values = {
            Exposure = -0.10, Brightness = 1.75, Contrast = -0.06, Saturation = -0.14,
            TintHex = "#F4F2EE", AtmosphereDensity = 0.20, Haze = 0.5, Glare = 0.0,
            BloomIntensity = 0.08, BloomSize = 16, BloomThreshold = 1.1,
            SunRaysIntensity = 0.0, DepthOfFieldEnabled = false,
            FocusDistance = 70, InFocusRadius = 40, FarIntensity = 0.0,
            GlobalShadows = true,
        },
    },
    {
        Id = "Ultra Performance",
        Name = "Ultra Performance",
        Subtitle = "Minimum post-FX to maximize FPS",
        Badge = "FPS+",
        Values = {
            Exposure = 0.0, Brightness = 2.0, Contrast = 0.0, Saturation = 0.0,
            TintHex = "#FFFFFF", AtmosphereDensity = 0.0, Haze = 0.0, Glare = 0.0,
            BloomIntensity = 0.0, BloomSize = 8, BloomThreshold = 2.0,
            SunRaysIntensity = 0.0, DepthOfFieldEnabled = false,
            FocusDistance = 100, InFocusRadius = 60, FarIntensity = 0.0,
            GlobalShadows = false,
        },
    },
}

function FXEngine:BackupOriginals()
    if self.OriginalLighting then return end
    self.OriginalLighting = {
        ExposureCompensation = Lighting.ExposureCompensation,
        Brightness = Lighting.Brightness,
        GlobalShadows = Lighting.GlobalShadows,
        ClockTime = Lighting.ClockTime,
        Ambient = Lighting.Ambient,
        OutdoorAmbient = Lighting.OutdoorAmbient,
        FogStart = Lighting.FogStart,
        FogEnd = Lighting.FogEnd,
        FOV = Workspace.CurrentCamera and Workspace.CurrentCamera.FieldOfView or 70,
    }
    self.OriginalPostFX = {}
    for _, child in ipairs(Lighting:GetChildren()) do
        if not string.find(child.Name, "^" .. HUB_META.FXTagPrefix) then
            if child:IsA("PostEffect") or child:IsA("Atmosphere") then
                table.insert(self.OriginalPostFX, {
                    Instance = child,
                    Enabled = child:IsA("PostEffect") and child.Enabled or nil,
                    Density = child:IsA("Atmosphere") and child.Density or nil,
                    Haze = child:IsA("Atmosphere") and child.Haze or nil,
                    Glare = child:IsA("Atmosphere") and child.Glare or nil,
                })
            end
        end
    end
end

function FXEngine:_ensureEffect(className, tagSuffix)
    local name = HUB_META.FXTagPrefix .. tagSuffix
    local existing = self.TaggedFX[tagSuffix]
    if existing and existing.Parent == Lighting then
        return existing
    end
    local found = Lighting:FindFirstChild(name)
    if found and found:IsA(className) then
        self.TaggedFX[tagSuffix] = found
        return found
    end
    local created = Instance.new(className)
    created.Name = name
    created.Parent = Lighting
    self.TaggedFX[tagSuffix] = created
    return created
end

function FXEngine:ClearTaggedFX()
    for key, inst in pairs(self.TaggedFX) do
        pcall(function()
            if inst and inst.Parent then inst:Destroy() end
        end)
        self.TaggedFX[key] = nil
    end
    for _, child in ipairs(Lighting:GetChildren()) do
        if string.find(child.Name, "^" .. HUB_META.FXTagPrefix) then
            pcall(function() child:Destroy() end)
        end
    end
end

function FXEngine:RestoreMaterialGuard()
    for part, origRefl in pairs(self.MaterialBackup) do
        pcall(function()
            if part and part.Parent and part:IsA("BasePart") then
                part.Reflectance = origRefl
            end
        end)
    end
    table.clear(self.MaterialBackup)
end

function FXEngine:ApplyMaterialGuard()
    local cfg = HubState.Config.FX
    if not cfg.MaterialGuardEnabled then
        self:RestoreMaterialGuard()
        return 0
    end
    local cap = Utils.clamp(cfg.ReflectanceCap or 0.35, 0, 1)
    local count = 0
    for _, inst in ipairs(Workspace:GetDescendants()) do
        if inst:IsA("BasePart") and inst.Reflectance > cap then
            if self.MaterialBackup[inst] == nil then
                self.MaterialBackup[inst] = inst.Reflectance
            end
            inst.Reflectance = cap
            count = count + 1
            if count >= 2500 then break end
        end
    end
    return count
end

function FXEngine:RestoreOriginal()
    self:BackupOriginals()
    self:ClearTaggedFX()
    self:RestoreMaterialGuard()
    local orig = self.OriginalLighting
    if orig then
        pcall(function()
            Lighting.ExposureCompensation = orig.ExposureCompensation
            Lighting.Brightness = orig.Brightness
            Lighting.GlobalShadows = orig.GlobalShadows
            if HubState.Config.FX.UseCustomClock then
                Lighting.ClockTime = orig.ClockTime
            end
            if Workspace.CurrentCamera and HubState.Config.FX.UseCustomFOV then
                Workspace.CurrentCamera.FieldOfView = orig.FOV
            end
        end)
    end
    for _, rec in ipairs(self.OriginalPostFX) do
        pcall(function()
            if rec.Instance and rec.Instance.Parent then
                if rec.Enabled ~= nil then rec.Instance.Enabled = rec.Enabled end
                if rec.Density ~= nil then rec.Instance.Density = rec.Density end
                if rec.Haze ~= nil then rec.Instance.Haze = rec.Haze end
                if rec.Glare ~= nil then rec.Instance.Glare = rec.Glare end
            end
        end)
    end
    HubState.Config.FX.ActivePreset = "Original"
    self.GuardSuspended = false
    Logger:FX("FX", "Restored original scene lighting & post-FX")
    self.OnPresetChanged:Fire("Original")
end

function FXEngine:ApplyCurrentSliders()
    self:BackupOriginals()
    local cfg = HubState.Config.FX

    if cfg.ActivePreset == "Original" then
        self:RestoreOriginal()
        return
    end

    pcall(function()
        Lighting.ExposureCompensation = Utils.clamp(cfg.Exposure, -2.5, 2.5)
        Lighting.Brightness = Utils.clamp(cfg.Brightness, 0, 5)
        Lighting.GlobalShadows = cfg.GlobalShadows == true
        if cfg.UseCustomClock then
            Lighting.ClockTime = (cfg.ClockTime or 14) % 24
        end
        if cfg.UseCustomFOV and Workspace.CurrentCamera then
            Workspace.CurrentCamera.FieldOfView = Utils.clamp(cfg.FOV or 70, 50, 100)
        end
    end)

    -- Disable conflicting original post-FX temporarily so tagged stack is deterministic
    for _, rec in ipairs(self.OriginalPostFX) do
        pcall(function()
            if rec.Instance and rec.Instance.Parent and rec.Instance:IsA("PostEffect") then
                rec.Instance.Enabled = false
            end
        end)
    end

    local cc = self:_ensureEffect("ColorCorrectionEffect", "ColorCorrection")
    cc.Enabled = true
    cc.Contrast = Utils.clamp(cfg.Contrast, -1, 1)
    cc.Saturation = Utils.clamp(cfg.Saturation, -1, 1)
    cc.TintColor = hex(cfg.TintHex or "#FFFFFF")

    local atmo = self:_ensureEffect("Atmosphere", "Atmosphere")
    atmo.Density = Utils.clamp(cfg.AtmosphereDensity, 0, 1)
    atmo.Haze = Utils.clamp(cfg.Haze, 0, 10)
    atmo.Glare = Utils.clamp(cfg.Glare, 0, 10)

    local bloom = self:_ensureEffect("BloomEffect", "Bloom")
    bloom.Enabled = (not self.GuardSuspended) and (cfg.BloomIntensity > 0.01)
    bloom.Intensity = Utils.clamp(cfg.BloomIntensity, 0, 2)
    bloom.Size = Utils.clamp(cfg.BloomSize or 24, 0, 56)
    bloom.Threshold = Utils.clamp(cfg.BloomThreshold or 0.95, 0.2, 4)

    local rays = self:_ensureEffect("SunRaysEffect", "SunRays")
    rays.Enabled = (not self.GuardSuspended) and (cfg.SunRaysIntensity > 0.005)
    rays.Intensity = Utils.clamp(cfg.SunRaysIntensity, 0, 0.6)
    rays.Spread = 0.65

    local dof = self:_ensureEffect("DepthOfFieldEffect", "DOF")
    dof.Enabled = (not self.GuardSuspended) and (cfg.DepthOfFieldEnabled == true)
    dof.FocusDistance = Utils.clamp(cfg.FocusDistance or 65, 5, 250)
    dof.InFocusRadius = Utils.clamp(cfg.InFocusRadius or 35, 5, 150)
    dof.FarIntensity = Utils.clamp(cfg.FarIntensity or 0.15, 0, 1)
    dof.NearIntensity = 0.05

    if cfg.MaterialGuardEnabled then
        self:ApplyMaterialGuard()
    else
        self:RestoreMaterialGuard()
    end
end

function FXEngine:ApplyPreset(presetId, notifyWebhook)
    self:BackupOriginals()
    if presetId == "Original" then
        self:RestoreOriginal()
        Overlay:Notify("Visual FX Restored", "Original game lighting active", "fx", 2.2)
        if notifyWebhook ~= false and HubState.Config.Webhook.Triggers.FxChanged then
            WebhookEngine:QueueEvent("FxChanged", { message = "Restored **Original** game lighting." })
        end
        return true
    end

    local found = nil
    for _, p in ipairs(FX_PRESETS) do
        if p.Id == presetId then
            found = p
            break
        end
    end
    if not found then
        local custom = HubState.Config.FX.CustomPresets[presetId]
        if typeof(custom) == "table" then
            found = { Id = presetId, Name = presetId, Values = custom }
        end
    end
    if not found or not found.Values then
        return false
    end

    local cfg = HubState.Config.FX
    for k, v in pairs(found.Values) do
        if cfg[k] ~= nil then
            cfg[k] = v
        end
    end
    if found.Values.ClockTime ~= nil then
        cfg.UseCustomClock = true
        cfg.ClockTime = found.Values.ClockTime
    end
    cfg.ActivePreset = presetId
    self.GuardSuspended = false
    self:ApplyCurrentSliders()
    ConfigStore:NotifyChange("FX.Preset")
    Logger:FX("FX", "Applied preset: " .. presetId)
    Overlay:Notify("FX Preset Applied", presetId .. " (inside Panel Studio)", "fx", 2.2)
    self.OnPresetChanged:Fire(presetId)
    if notifyWebhook ~= false and HubState.Config.Webhook.Triggers.FxChanged then
        WebhookEngine:QueueEvent("FxChanged", { message = "Visual preset switched to **" .. presetId .. "**." })
    end
    return true
end

function FXEngine:SaveCustomPreset(name)
    local clean = tostring(name or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if clean == "" or clean == "Original" then
        return false, "Invalid preset name"
    end
    local cfg = HubState.Config.FX
    cfg.CustomPresets[clean] = {
        Exposure = cfg.Exposure,
        Brightness = cfg.Brightness,
        Contrast = cfg.Contrast,
        Saturation = cfg.Saturation,
        TintHex = cfg.TintHex,
        AtmosphereDensity = cfg.AtmosphereDensity,
        Haze = cfg.Haze,
        Glare = cfg.Glare,
        BloomIntensity = cfg.BloomIntensity,
        BloomSize = cfg.BloomSize,
        BloomThreshold = cfg.BloomThreshold,
        SunRaysIntensity = cfg.SunRaysIntensity,
        DepthOfFieldEnabled = cfg.DepthOfFieldEnabled,
        FocusDistance = cfg.FocusDistance,
        InFocusRadius = cfg.InFocusRadius,
        FarIntensity = cfg.FarIntensity,
        GlobalShadows = cfg.GlobalShadows,
        ClockTime = cfg.ClockTime,
    }
    cfg.ActivePreset = clean
    ConfigStore:NotifyChange("FX.CustomPresets")
    Logger:FX("FX", "Saved custom preset: " .. clean)
    self.OnPresetChanged:Fire(clean)
    return true, nil
end

function FXEngine:DeleteCustomPreset(name)
    if HubState.Config.FX.CustomPresets[name] then
        HubState.Config.FX.CustomPresets[name] = nil
        if HubState.Config.FX.ActivePreset == name then
            self:RestoreOriginal()
        end
        ConfigStore:NotifyChange("FX.CustomPresets")
        Logger:FX("FX", "Deleted custom preset: " .. name)
        self.OnPresetChanged:Fire(HubState.Config.FX.ActivePreset)
        return true
    end
    return false
end

function FXEngine:Step(dt, currentFps)
    local cfg = HubState.Config.FX
    if cfg.AutoDayCycle and cfg.UseCustomClock and cfg.ActivePreset ~= "Original" then
        cfg.ClockTime = (cfg.ClockTime + dt * (cfg.DayCycleSpeed or 0.25)) % 24
        pcall(function()
            Lighting.ClockTime = cfg.ClockTime
        end)
    end

    if cfg.PerformanceGuard and cfg.ActivePreset ~= "Original" and currentFps > 0 then
        local thresh = cfg.PerformanceGuardFPS or 28
        if (not self.GuardSuspended) and currentFps < thresh then
            self.GuardSuspended = true
            self:ApplyCurrentSliders()
            Logger:FX("GUARD", string.format("FPS guard active (%d FPS < %d): suspended Bloom/Rays/DOF", math.floor(currentFps), thresh))
            Overlay:Notify("FX Perf Guard", "Heavy post-FX paused to protect FPS", "warning", 2.4)
        elseif self.GuardSuspended and currentFps >= (thresh + 10) then
            self.GuardSuspended = false
            self:ApplyCurrentSliders()
            Logger:FX("GUARD", string.format("FPS recovered (%d FPS): re-enabled post-FX", math.floor(currentFps)))
        end
    end
end

function FXEngine:GetPresetList()
    return FX_PRESETS
end

-- ============================================================================
-- SECTION 8: TELEMETRY & HUD METRICS ENGINE
-- ============================================================================
local TelemetryEngine = {
    FpsBuffer = createRingBuffer(HUB_META.MaxTelemetrySamples),
    PingBuffer = createRingBuffer(HUB_META.MaxTelemetrySamples),
    MemBuffer = createRingBuffer(HUB_META.MaxTelemetrySamples),
    FrameMsBuffer = createRingBuffer(HUB_META.MaxTelemetrySamples),
    CurrentFPS = 60,
    CurrentPing = 0,
    CurrentMemMB = 0,
    CurrentFrameMs = 16.6,
    FrameCounter = 0,
    FrameAccum = 0,
    SampleAccum = 0,
    OnSample = createSignal(),
}

function TelemetryEngine:ReadPingMs()
    local ping = 0
    local ok = pcall(function()
        local net = Stats:FindFirstChild("Network")
        if net then
            local serverStats = net:FindFirstChild("ServerStatsItem")
            if serverStats then
                local dataPing = serverStats:FindFirstChild("Data Ping")
                if dataPing and dataPing.GetValue then
                    ping = tonumber(dataPing:GetValue()) or 0
                end
            end
        end
    end)
    if not ok or ping <= 0 then
        pcall(function()
            ping = (LocalPlayer:GetNetworkPing() or 0) * 1000
        end)
    end
    return math.max(0, math.floor(ping + 0.5))
end

function TelemetryEngine:ReadMemoryMB()
    local mb = 0
    pcall(function()
        mb = Stats:GetTotalMemoryUsageMb()
    end)
    return math.max(0, math.floor(mb + 0.5))
end

function TelemetryEngine:GetAltitude()
    local char = LocalPlayer.Character
    if char then
        local hrp = char:FindFirstChild("HumanoidRootPart")
        if hrp then
            return math.floor(hrp.Position.Y + 0.5), hrp.Position
        end
    end
    return 0, Vector3.new(0, 0, 0)
end

function TelemetryEngine:CollectWorkspaceCounts()
    local counts = {
        Parts = 0,
        MeshParts = 0,
        Models = 0,
        Lights = 0,
        Sounds = 0,
        Scripts = 0,
        Total = 0,
    }
    local list = Workspace:GetDescendants()
    counts.Total = #list
    local limit = math.min(#list, 8000)
    for i = 1, limit do
        local obj = list[i]
        if obj:IsA("MeshPart") then
            counts.MeshParts = counts.MeshParts + 1
            counts.Parts = counts.Parts + 1
        elseif obj:IsA("BasePart") then
            counts.Parts = counts.Parts + 1
        elseif obj:IsA("Model") then
            counts.Models = counts.Models + 1
        elseif obj:IsA("Light") then
            counts.Lights = counts.Lights + 1
        elseif obj:IsA("Sound") then
            counts.Sounds = counts.Sounds + 1
        elseif obj:IsA("LuaSourceContainer") then
            counts.Scripts = counts.Scripts + 1
        end
    end
    counts.Sampled = limit < #list
    return counts
end

function TelemetryEngine:BuildSnapshot()
    local alt, pos = self:GetAltitude()
    local fpsStats = self.FpsBuffer:Stats()
    local pingStats = self.PingBuffer:Stats()
    local memStats = self.MemBuffer:Stats()
    return {
        hub = HUB_META.Name .. " v" .. HUB_META.Version,
        timestamp = Utils.isoTimestamp(os.time()),
        experience = HubState.ExperienceName,
        placeId = game.PlaceId,
        gameId = game.GameId,
        jobId = HubState.Config.Webhook.MaskJobId and Utils.maskMiddle(game.JobId, 4, 4) or game.JobId,
        playerCount = #Players:GetPlayers(),
        maxPlayers = Players.MaxPlayers,
        device = HubState.DeviceTier,
        viewport = string.format("%dx%d", math.floor(Utils.getViewport().X), math.floor(Utils.getViewport().Y)),
        uptimeSec = math.floor(os.clock() - HubState.SessionStartClock),
        fps = { current = self.CurrentFPS, min = fpsStats.min, avg = Utils.round(fpsStats.avg, 1), max = fpsStats.max },
        pingMs = { current = self.CurrentPing, min = pingStats.min, avg = Utils.round(pingStats.avg, 1), p95 = pingStats.p95 },
        memoryMB = { current = self.CurrentMemMB, avg = Utils.round(memStats.avg, 1), max = memStats.max },
        altitude = alt,
        coords = HubState.Config.Webhook.MaskCoordinates and "[Redacted]" or string.format("%.1f, %.1f, %.1f", pos.X, pos.Y, pos.Z),
        fxPreset = HubState.Config.FX.ActivePreset,
        webhookHealth = (WebhookEngine:GetHealthState()),
        janitorCount = HubState.Janitor:Count(),
    }
end

function TelemetryEngine:Step(dt)
    self.FrameCounter = self.FrameCounter + 1
    self.FrameAccum = self.FrameAccum + dt
    self.SampleAccum = self.SampleAccum + dt

    if self.FrameAccum >= 0.35 then
        local avgDt = self.FrameAccum / math.max(1, self.FrameCounter)
        self.CurrentFPS = math.clamp(math.floor((1 / math.max(0.001, avgDt)) + 0.5), 1, 240)
        self.CurrentFrameMs = Utils.round(avgDt * 1000, 1)
        self.FrameCounter = 0
        self.FrameAccum = 0
    end

    local interval = math.max(0.5, HubState.Config.Telemetry.SampleIntervalSec or 1.0)
    if self.SampleAccum >= interval then
        self.SampleAccum = 0
        if not HubState.Config.Telemetry.Paused then
            self.CurrentPing = self:ReadPingMs()
            self.CurrentMemMB = self:ReadMemoryMB()
            self.FpsBuffer:Push(self.CurrentFPS)
            self.PingBuffer:Push(self.CurrentPing)
            self.MemBuffer:Push(self.CurrentMemMB)
            self.FrameMsBuffer:Push(self.CurrentFrameMs)
            self.OnSample:Fire({
                fps = self.CurrentFPS,
                ping = self.CurrentPing,
                mem = self.CurrentMemMB,
                frameMs = self.CurrentFrameMs,
            })
        end
        WebhookEngine:Step(self.CurrentFPS, self.CurrentPing, self.CurrentMemMB)
    end
end

-- ============================================================================
-- SECTION 9: STANDALONE FLOATING HUB TOGGLE BUTTON (Separate ScreenGui)
-- ============================================================================
-- Completely isolated from AkioHub_WindowGui; ZERO FX button included.
local StandaloneToggle = {}

function StandaloneToggle:Init(onToggleCallback)
    self.OnToggle = onToggleCallback
    local gui = UIKit.new("ScreenGui", {
        Name = HUB_META.ToggleGuiName,
        DisplayOrder = 95,
        IgnoreGuiInset = true,
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    }, PlayerGui)
    self.Gui = gui
    HubState.Janitor:Add(gui)

    local cfg = HubState.Config.HubButton
    local btn = UIKit.new("TextButton", {
        Name = "AkioHubToggleButton",
        BackgroundColor3 = hex("#101014"),
        BackgroundTransparency = 1 - Utils.clamp(cfg.IdleOpacity or 0.86, 0.25, 1),
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        Active = true,
        Position = UDim2.fromOffset(cfg.PositionX or 18, cfg.PositionY or 180),
        Size = UDim2.fromOffset(cfg.Size or 52, cfg.Size or 52),
        ZIndex = 20,
    }, gui)
    local corner = UIKit.corner(btn, 999)
    local stroke = UIKit.stroke(btn, hex("#FFFFFF"), 0.72, 1.2)
    local scale = UIKit.new("UIScale", { Scale = 1 }, btn)

    local sheen = UIKit.new("Frame", {
        BackgroundColor3 = hex("#FFFFFF"),
        BackgroundTransparency = 0,
        BorderSizePixel = 0,
        Size = UDim2.fromScale(1, 1),
        ZIndex = 20,
        Active = false,
    }, btn)
    local sheenCorner = UIKit.corner(sheen, 999)
    UIKit.glassSheen(sheen, 0.90, 1.0)

    local inner = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        ZIndex = 22,
    }, btn)

    local glyph = UIKit.label(inner, "◈", {
        Font = FONTS.Bold,
        Size = 20,
        Color = hex("#F5F5F7"),
        FrameSize = UDim2.fromScale(1, 1),
        XAlign = Enum.TextXAlignment.Center,
        ZIndex = 23,
    })

    local labelTxt = UIKit.label(inner, "Hub", {
        Font = FONTS.SemiBold,
        Size = 11.5,
        Color = hex("#F5F5F7"),
        FrameSize = UDim2.fromOffset(34, 20),
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 38, 0.5, 0),
        ZIndex = 23,
        Visible = false,
    })

    local dot = UIKit.new("Frame", {
        Name = "StatusDot",
        BackgroundColor3 = hex("#30D158"),
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(9, 9),
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -4, 0, 4),
        ZIndex = 25,
    }, btn)
    UIKit.corner(dot, 999)
    UIKit.stroke(dot, hex("#0B0B0E"), 0, 1.5)

    self.Button = btn
    self.Corner = corner
    self.SheenCorner = sheenCorner
    self.Stroke = stroke
    self.Scale = scale
    self.Glyph = glyph
    self.LabelTxt = labelTxt
    self.Dot = dot
    self.LastTap = 0

    -- Drag + Tap/Double-Tap separation logic
    local dragging = false
    local moved = false
    local dragInput = nil
    local dragStart = Vector2.new(0, 0)
    local startPos = Vector2.new(0, 0)

    local function snapToEdge()
        if not HubState.Config.HubButton.EdgeSnap then return end
        local vp = Utils.getViewport()
        local w = btn.AbsoluteSize.X
        local h = btn.AbsoluteSize.Y
        local x = btn.AbsolutePosition.X
        local y = Utils.clamp(btn.AbsolutePosition.Y, 16, math.max(24, vp.Y - h - 16))
        local targetX = (x + w * 0.5 < vp.X * 0.5) and 14 or math.max(14, vp.X - w - 14)
        HubState.Config.HubButton.PositionX = math.floor(targetX)
        HubState.Config.HubButton.PositionY = math.floor(y)
        tween(btn, { Position = UDim2.fromOffset(targetX, y) }, 0.24, Enum.EasingStyle.Back)
        ConfigStore:NotifyChange("HubButton.Position")
    end

    btn.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            moved = false
            dragInput = input
            dragStart = Vector2.new(input.Position.X, input.Position.Y)
            startPos = Vector2.new(btn.Position.X.Offset, btn.Position.Y.Offset)
            tween(scale, { Scale = 0.94 }, 0.09)
            tween(btn, { BackgroundTransparency = 0.04 }, 0.12)
        end
    end)

    HubState.Janitor:Add(UserInputService.InputChanged:Connect(function(input)
        if not dragging then return end
        if input.UserInputType == Enum.UserInputType.MouseMovement or input == dragInput then
            local delta = Vector2.new(input.Position.X, input.Position.Y) - dragStart
            if delta.Magnitude > 6 then
                moved = true
            end
            if moved and not HubState.Config.HubButton.LockPosition then
                local vp = Utils.getViewport()
                local nx = Utils.clamp(startPos.X + delta.X, 6, math.max(12, vp.X - btn.AbsoluteSize.X - 6))
                local ny = Utils.clamp(startPos.Y + delta.Y, 6, math.max(12, vp.Y - btn.AbsoluteSize.Y - 6))
                btn.Position = UDim2.fromOffset(nx, ny)
            end
        end
    end))

    HubState.Janitor:Add(UserInputService.InputEnded:Connect(function(input)
        if not dragging then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input == dragInput then
            dragging = false
            dragInput = nil
            tween(scale, { Scale = 1 }, 0.18, Enum.EasingStyle.Back)
            self:ApplyAppearance()
            if moved then
                if not HubState.Config.HubButton.LockPosition then
                    HubState.Config.HubButton.PositionX = math.floor(btn.Position.X.Offset)
                    HubState.Config.HubButton.PositionY = math.floor(btn.Position.Y.Offset)
                    snapToEdge()
                end
            else
                if HubState.Config.HubButton.DoubleTapToToggle then
                    local now = os.clock()
                    if (now - self.LastTap) <= 0.36 then
                        self.LastTap = 0
                        if self.OnToggle then self.OnToggle() end
                    else
                        self.LastTap = now
                        Overlay:Notify("Tap Again", "Double-tap enabled on Hub button", "info", 1.2)
                    end
                else
                    if self.OnToggle then self.OnToggle() end
                end
            end
        end
    end))

    btn.MouseEnter:Connect(function()
        tween(btn, { BackgroundTransparency = 0.04 }, 0.14)
        tween(stroke, { Transparency = 0.45 }, 0.14)
    end)
    btn.MouseLeave:Connect(function()
        if not dragging then
            self:ApplyAppearance()
        end
    end)

    self:ApplyAppearance()
end

function StandaloneToggle:ApplyAppearance()
    if not self.Button then return end
    local cfg = HubState.Config.HubButton
    local t = HubState.Theme
    local sz = Utils.clamp(cfg.Size or 52, 40, 72)
    local isWide = cfg.ShowLabel == true
    local width = isWide and (sz + 40) or sz

    self.Gui.Enabled = (cfg.Visible ~= false) and (not HubState.IsScreenshotHidden)
    self.Button.Size = UDim2.fromOffset(width, sz)
    self.Button.BackgroundColor3 = t.HeaderBg
    self.Button.BackgroundTransparency = 1 - Utils.clamp(cfg.IdleOpacity or 0.86, 0.25, 1)
    self.Stroke.Color = HubState.IsOpen and t.Accent or t.Stroke
    self.Stroke.Transparency = HubState.IsOpen and 0.48 or 0.78

    local radius = (cfg.Style == "Square") and 14 or 999
    self.Corner.CornerRadius = UDim.new(0, radius)
    self.SheenCorner.CornerRadius = UDim.new(0, radius)

    self.Glyph.TextColor3 = t.TextPrimary
    self.Glyph.Size = isWide and UDim2.fromOffset(sz - 8, sz) or UDim2.fromScale(1, 1)
    self.Glyph.Position = isWide and UDim2.fromOffset(4, 0) or UDim2.fromOffset(0, 0)
    self.LabelTxt.Visible = isWide
    self.LabelTxt.TextColor3 = t.TextPrimary
    self.Dot.Visible = cfg.ShowStatusDot ~= false
    self.Dot.BackgroundColor3 = (#WebhookEngine.Queue > 0) and t.Info or (HubState.IsOpen and t.Success or t.Neutral)
end

function StandaloneToggle:ResetPosition()
    HubState.Config.HubButton.PositionX = 18
    HubState.Config.HubButton.PositionY = 180
    if self.Button then
        tween(self.Button, { Position = UDim2.fromOffset(18, 180) }, 0.25, Enum.EasingStyle.Back)
    end
    ConfigStore:NotifyChange("HubButton.Position")
end

-- ============================================================================
-- SECTION 10: COMPACT OPTIONAL HUD STATUS CHIP (Altitude / FPS / Ping)
-- ============================================================================
local HudChip = {}

function HudChip:Init()
    local gui = self
    local holder = UIKit.new("Frame", {
        Name = "HudTelemetryChip",
        BackgroundColor3 = hex("#0D0D11"),
        BackgroundTransparency = 0.22,
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(0, 30),
        AutomaticSize = Enum.AutomaticSize.X,
        Position = UDim2.fromOffset(18, 18),
        Visible = HubState.Config.Telemetry.ShowHudChip == true,
        ZIndex = 40,
    }, Overlay.Gui)
    UIKit.corner(holder, 999)
    UIKit.stroke(holder, hex("#FFFFFF"), 0.80, 1)
    UIKit.padding(holder, 0, 12, 0, 12)

    local txt = UIKit.label(holder, "60 FPS  •  0 ms  •  0 m", {
        Font = FONTS.Mono,
        Size = 11,
        Color = hex("#F5F5F7"),
        AutoSize = Enum.AutomaticSize.X,
        Height = 30,
        ZIndex = 41,
    })

    gui.Frame = holder
    gui.Text = txt
end

function HudChip:Update(fps, ping, alt)
    if not self.Frame then return end
    local show = HubState.Config.Telemetry.ShowHudChip == true and (not HubState.IsScreenshotHidden)
    self.Frame.Visible = show
    if not show then return end
    if HubState.Config.Telemetry.ShowAltitude then
        self.Text.Text = string.format("%d FPS  •  %d ms  •  Alt %dm", fps, ping, alt)
    else
        self.Text.Text = string.format("%d FPS  •  %d ms", fps, ping)
    end
    local pos = HubState.Config.Telemetry.HudChipPosition or "TopLeft"
    if pos == "TopRight" then
        self.Frame.AnchorPoint = Vector2.new(1, 0)
        self.Frame.Position = UDim2.new(1, -18, 0, 18)
    elseif pos == "BottomLeft" then
        self.Frame.AnchorPoint = Vector2.new(0, 1)
        self.Frame.Position = UDim2.new(0, 18, 1, -18)
    else
        self.Frame.AnchorPoint = Vector2.new(0, 0)
        self.Frame.Position = UDim2.fromOffset(18, 18)
    end
end

-- ============================================================================
-- SECTION 11: SPOTLIGHT COMMAND PALETTE (Ctrl + K / Quick Jump)
-- ============================================================================
local Spotlight = {
    Commands = {},
}

function Spotlight:RegisterCommand(title, category, glyph, callback)
    table.insert(self.Commands, {
        Title = title,
        Category = category or "Action",
        Glyph = glyph or "◈",
        Callback = callback,
    })
end

function Spotlight:ClearCommands()
    table.clear(self.Commands)
end

function Spotlight:Open()
    Overlay:ShowModal("Spotlight Search  (Ctrl+K)", 520, 390, function(body, closeFn)
        local t = HubState.Theme
        local _, searchTb = UIKit.searchBar(body, "Jump to tab, preset, webhook action, or setting...", nil, 1)
        local listBox = UIKit.new("Frame", {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = 2,
            ZIndex = 164,
        }, body)
        UIKit.list(listBox, 6, Enum.FillDirection.Vertical)

        local function rebuild(query)
            for _, ch in ipairs(listBox:GetChildren()) do
                if ch:IsA("GuiObject") then ch:Destroy() end
            end
            local q = string.lower(tostring(query or ""))
            local shown = 0
            for _, cmd in ipairs(self.Commands) do
                local hay = string.lower(cmd.Title .. " " .. cmd.Category)
                if q == "" or string.find(hay, q, 1, true) then
                    shown = shown + 1
                    if shown > 24 then break end
                    local rowBtn = UIKit.new("TextButton", {
                        BackgroundColor3 = t.ElevatedBg,
                        BackgroundTransparency = 0.25,
                        BorderSizePixel = 0,
                        Text = "",
                        AutoButtonColor = false,
                        Size = UDim2.new(1, 0, 0, 42),
                        LayoutOrder = shown,
                        ZIndex = 165,
                    }, listBox)
                    UIKit.corner(rowBtn, 10)
                    UIKit.stroke(rowBtn, t.Stroke, 0.90, 1)
                    UIKit.padding(rowBtn, 0, 12, 0, 12)
                    UIKit.label(rowBtn, cmd.Glyph, {
                        Font = FONTS.Bold,
                        Size = 14,
                        Color = t.TextPrimary,
                        FrameSize = UDim2.fromOffset(24, 42),
                        XAlign = Enum.TextXAlignment.Center,
                        ZIndex = 166,
                    })
                    UIKit.label(rowBtn, cmd.Title, {
                        Font = FONTS.Medium,
                        Size = 12.5,
                        Color = t.TextPrimary,
                        FrameSize = UDim2.new(1, -110, 1, 0),
                        Position = UDim2.fromOffset(30, 0),
                        ZIndex = 166,
                    })
                    UIKit.label(rowBtn, string.upper(cmd.Category), {
                        Font = FONTS.SemiBold,
                        Size = 9.5,
                        Color = t.TextTertiary,
                        FrameSize = UDim2.fromOffset(72, 42),
                        AnchorPoint = Vector2.new(1, 0),
                        Position = UDim2.new(1, 0, 0, 0),
                        XAlign = Enum.TextXAlignment.Right,
                        ZIndex = 166,
                    })
                    rowBtn.MouseEnter:Connect(function()
                        tween(rowBtn, { BackgroundTransparency = 0.02 }, 0.12)
                    end)
                    rowBtn.MouseLeave:Connect(function()
                        tween(rowBtn, { BackgroundTransparency = 0.25 }, 0.14)
                    end)
                    rowBtn.MouseButton1Click:Connect(function()
                        closeFn()
                        if cmd.Callback then
                            cmd.Callback()
                        end
                    end)
                end
            end
            if shown == 0 then
                UIKit.label(listBox, "No matching commands found.", {
                    Font = FONTS.Regular,
                    Size = 12,
                    Color = t.TextTertiary,
                    Height = 36,
                    XAlign = Enum.TextXAlignment.Center,
                    ZIndex = 165,
                })
            end
        end

        searchTb:GetPropertyChangedSignal("Text"):Connect(function()
            rebuild(searchTb.Text)
        end)
        rebuild("")
        task.defer(function()
            if searchTb and searchTb.Parent then
                searchTb:CaptureFocus()
            end
        end)
    end)
end

-- ============================================================================
-- SECTION 12: MAIN HUB WINDOW SHELL (Sidebar + Bottom Tab Bar + Glass Blur)
-- ============================================================================
local HubShell = {
    Tabs = {},
    TabButtons = {},
    BottomButtons = {},
    Pages = {},
    NavSpec = {
        { Id = "Dashboard", Label = "Dashboard", Glyph = "⌂" },
        { Id = "Webhook", Label = "Webhook", Glyph = "↗" },
        { Id = "VisualFX", Label = "Visual & FX", Glyph = "◐" },
        { Id = "Explorer", Label = "Explorer", Glyph = "◎" },
        { Id = "Tools", Label = "Tools", Glyph = "⟁" },
        { Id = "Logs", Label = "Console", Glyph = "≡" },
        { Id = "Settings", Label = "Settings", Glyph = "⚙" },
    },
}

function HubShell:EnsureBackdropBlur()
    local existing = Lighting:FindFirstChild(HUB_META.FXTagPrefix .. "UIBlur")
    if existing and existing:IsA("BlurEffect") then
        self.Blur = existing
    else
        local b = Instance.new("BlurEffect")
        b.Name = HUB_META.FXTagPrefix .. "UIBlur"
        b.Size = 0
        b.Enabled = false
        b.Parent = Lighting
        self.Blur = b
    end
end

function HubShell:SyncBlur()
    if not self.Blur then return end
    local wantBlur = HubState.IsOpen and (not HubState.IsScreenshotHidden) and (HubState.Config.UI.BackdropBlur == true)
    if wantBlur then
        self.Blur.Enabled = true
        tween(self.Blur, { Size = Utils.clamp(HubState.Config.UI.BlurSize or 14, 2, 24) }, 0.25)
    else
        tween(self.Blur, { Size = 0 }, 0.2)
        task.delay(0.22, function()
            if self.Blur and self.Blur.Size <= 0.5 then
                self.Blur.Enabled = false
            end
        end)
    end
end

function HubShell:UpdateResponsiveLayout()
    if not self.Window then return end
    local vp = Utils.getViewport()
    local isCompact = vp.X < 740
    local cfgScale = Utils.clamp(HubState.Config.UI.WindowScale or 1.0, 0.72, 1.25)
    local targetW = isCompact and math.clamp(vp.X - 18, 310, 620) or math.clamp(HubState.Config.UI.WindowWidth or 920, 680, vp.X - 36)
    local targetH = isCompact and math.clamp(vp.Y - 90, 420, 740) or math.clamp(HubState.Config.UI.WindowHeight or 600, 440, vp.Y - 48)

    self.Window.Size = UDim2.fromOffset(targetW, targetH)
    local fitScaleX = (vp.X - 16) / math.max(1, targetW)
    local fitScaleY = (vp.Y - 24) / math.max(1, targetH)
    local effectiveScale = math.min(cfgScale, fitScaleX, fitScaleY)
    self.WinScale.Scale = Utils.clamp(effectiveScale, 0.65, 1.25)

    self.Sidebar.Visible = not isCompact
    self.BottomBar.Visible = isCompact
    if isCompact then
        self.ContentArea.Position = UDim2.fromOffset(0, 56)
        self.ContentArea.Size = UDim2.new(1, 0, 1, -(56 + 60))
    else
        self.ContentArea.Position = UDim2.fromOffset(206, 56)
        self.ContentArea.Size = UDim2.new(1, -206, 1, -72)
    end
end

function HubShell:SetOpen(openState)
    HubState.IsOpen = openState == true
    if self.Gui then
        self.Gui.Enabled = not HubState.IsScreenshotHidden
    end
    if self.Window then
        if HubState.IsOpen then
            self.Window.Visible = true
            self.Window.BackgroundTransparency = math.clamp(HubState.Config.UI.GlassOpacity + 0.08, 0.08, 0.45)
            tween(self.Window, { BackgroundTransparency = math.clamp(HubState.Config.UI.GlassOpacity, 0.04, 0.34) }, 0.22)
            self:UpdateResponsiveLayout()
        else
            tween(self.Window, { BackgroundTransparency = 0.45 }, 0.16)
            task.delay(0.17, function()
                if not HubState.IsOpen and self.Window then
                    self.Window.Visible = false
                end
            end)
        end
    end
    self:SyncBlur()
    StandaloneToggle:ApplyAppearance()
end

function HubShell:Toggle()
    self:SetOpen(not HubState.IsOpen)
end

function HubShell:SwitchTab(tabId)
    HubState.CurrentTab = tabId
    HubState.Config.UI.LastTab = tabId
    local t = HubState.Theme
    for id, page in pairs(self.Pages) do
        page.Visible = (id == tabId)
    end
    for _, spec in ipairs(self.NavSpec) do
        local active = (spec.Id == tabId)
        local sb = self.TabButtons[spec.Id]
        if sb then
            tween(sb.Frame, { BackgroundTransparency = active and 0.04 or 1 }, 0.18)
            sb.Frame.BackgroundColor3 = active and t.Accent or t.SidebarBg
            sb.Glyph.TextColor3 = active and t.InverseText or t.TextSecondary
            sb.Label.TextColor3 = active and t.InverseText or t.TextSecondary
            sb.Label.Font = active and FONTS.SemiBold or FONTS.Medium
        end
        local bb = self.BottomButtons[spec.Id]
        if bb then
            bb.Glyph.TextColor3 = active and t.Accent or t.TextTertiary
            bb.Label.TextColor3 = active and t.Accent or t.TextTertiary
            bb.Dot.Visible = active
        end
        if active then
            self.HeaderTitle.Text = spec.Label
            self.HeaderGlyph.Text = spec.Glyph
        end
    end
    ConfigStore:NotifyChange("UI.LastTab")
end

function HubShell:Init()
    self:EnsureBackdropBlur()
    local t = HubState.Theme
    local gui = UIKit.new("ScreenGui", {
        Name = HUB_META.WindowGuiName,
        DisplayOrder = 80,
        IgnoreGuiInset = true,
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    }, PlayerGui)
    self.Gui = gui
    HubState.Janitor:Add(gui)

    local win = UIKit.new("Frame", {
        Name = "MainWindow",
        BackgroundColor3 = t.WindowBg,
        BackgroundTransparency = math.clamp(HubState.Config.UI.GlassOpacity, 0.04, 0.34),
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(920, 600),
        ClipsDescendants = true,
        ZIndex = 10,
    }, gui)
    UIKit.corner(win, 22)
    UIKit.stroke(win, t.Stroke, 0.80, 1.2)
    local winScale = UIKit.new("UIScale", { Scale = 1 }, win)
    self.Window = win
    self.WinScale = winScale

    -- Subtle vertical glass sheen layer inside window frame
    local winSheen = UIKit.new("Frame", {
        BackgroundColor3 = t.GlassTint,
        BackgroundTransparency = 0,
        BorderSizePixel = 0,
        Size = UDim2.fromScale(1, 1),
        ZIndex = 10,
        Active = false,
    }, win)
    UIKit.corner(winSheen, 22)
    UIKit.glassSheen(winSheen, 0.955, 1.0)

    -- Left iOS-style Sidebar (Desktop / Tablet landscape)
    local sidebar = UIKit.new("Frame", {
        Name = "Sidebar",
        BackgroundColor3 = t.SidebarBg,
        BackgroundTransparency = 0.14,
        BorderSizePixel = 0,
        Size = UDim2.new(0, 206, 1, 0),
        ZIndex = 12,
    }, win)
    self.Sidebar = sidebar

    -- Sidebar right divider
    UIKit.new("Frame", {
        BackgroundColor3 = t.Divider,
        BackgroundTransparency = t.DividerAlpha,
        BorderSizePixel = 0,
        Size = UDim2.new(0, 1, 1, 0),
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        ZIndex = 14,
    }, sidebar)

    -- Brand header block inside Sidebar
    local brand = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 74),
        ZIndex = 13,
    }, sidebar)
    UIKit.padding(brand, 16, 14, 10, 14)

    local brandMark = UIKit.new("Frame", {
        BackgroundColor3 = t.Accent,
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(34, 34),
        Position = UDim2.fromOffset(0, 4),
        ZIndex = 14,
    }, brand)
    UIKit.corner(brandMark, 10)
    UIKit.label(brandMark, "◈", {
        Font = FONTS.Bold,
        Size = 18,
        Color = t.InverseText,
        FrameSize = UDim2.fromScale(1, 1),
        XAlign = Enum.TextXAlignment.Center,
        ZIndex = 15,
    })

    UIKit.label(brand, HUB_META.Name, {
        Font = FONTS.Bold,
        Size = 15,
        Color = t.TextPrimary,
        FrameSize = UDim2.new(1, -44, 0, 18),
        Position = UDim2.fromOffset(44, 4),
        ZIndex = 14,
    })
    UIKit.label(brand, "v" .. HUB_META.Version .. " • iOS Glass", {
        Font = FONTS.Regular,
        Size = 10.5,
        Color = t.TextTertiary,
        FrameSize = UDim2.new(1, -44, 0, 15),
        Position = UDim2.fromOffset(44, 22),
        ZIndex = 14,
    })

    local navWrap = UIKit.new("Frame", {
        Name = "NavList",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(0, 74),
        Size = UDim2.new(1, 0, 1, -138),
        ZIndex = 13,
    }, sidebar)
    UIKit.padding(navWrap, 4, 10, 8, 10)
    UIKit.list(navWrap, 4, Enum.FillDirection.Vertical)

    for idx, spec in ipairs(self.NavSpec) do
        local btn = UIKit.new("TextButton", {
            Name = "Nav_" .. spec.Id,
            BackgroundColor3 = t.SidebarBg,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Text = "",
            AutoButtonColor = false,
            Size = UDim2.new(1, 0, 0, 38),
            LayoutOrder = idx,
            ZIndex = 14,
        }, navWrap)
        UIKit.corner(btn, 10)

        local glyph = UIKit.label(btn, spec.Glyph, {
            Font = FONTS.Bold,
            Size = 14,
            Color = t.TextSecondary,
            FrameSize = UDim2.fromOffset(26, 38),
            Position = UDim2.fromOffset(10, 0),
            XAlign = Enum.TextXAlignment.Center,
            ZIndex = 15,
        })
        local lbl = UIKit.label(btn, spec.Label, {
            Font = FONTS.Medium,
            Size = 12.5,
            Color = t.TextSecondary,
            FrameSize = UDim2.new(1, -44, 1, 0),
            Position = UDim2.fromOffset(40, 0),
            ZIndex = 15,
        })
        self.TabButtons[spec.Id] = { Frame = btn, Glyph = glyph, Label = lbl }
        btn.MouseButton1Click:Connect(function()
            self:SwitchTab(spec.Id)
        end)
    end

    -- Sidebar Footer Profile Pill
    local profileBox = UIKit.new("Frame", {
        BackgroundColor3 = t.CardBg,
        BackgroundTransparency = 0.25,
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 12, 1, -12),
        Size = UDim2.new(1, -24, 0, 48),
        ZIndex = 14,
    }, sidebar)
    UIKit.corner(profileBox, 12)
    UIKit.stroke(profileBox, t.Stroke, 0.90, 1)
    local avatarImg = UIKit.new("ImageLabel", {
        BackgroundColor3 = t.ElevatedBg,
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(30, 30),
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 9, 0.5, 0),
        Image = "",
        ZIndex = 15,
    }, profileBox)
    UIKit.corner(avatarImg, 999)
    task.spawn(function()
        local ok, url = pcall(function()
            return Players:GetUserThumbnailAsync(LocalPlayer.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
        end)
        if ok and avatarImg and avatarImg.Parent then
            avatarImg.Image = url
        end
    end)
    UIKit.label(profileBox, LocalPlayer.DisplayName, {
        Font = FONTS.SemiBold,
        Size = 11.5,
        Color = t.TextPrimary,
        FrameSize = UDim2.new(1, -50, 0, 15),
        Position = UDim2.fromOffset(46, 9),
        ZIndex = 15,
    })
    UIKit.label(profileBox, HubState.UserRole .. " • @" .. LocalPlayer.Name, {
        Font = FONTS.Regular,
        Size = 9.5,
        Color = t.TextTertiary,
        FrameSize = UDim2.new(1, -50, 0, 14),
        Position = UDim2.fromOffset(46, 25),
        ZIndex = 15,
    })

    -- Top Frosted Header (Draggable!)
    local header = UIKit.new("Frame", {
        Name = "WindowHeader",
        BackgroundColor3 = t.HeaderBg,
        BackgroundTransparency = 0.22,
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(0, 0),
        Size = UDim2.new(1, 0, 0, 56),
        ZIndex = 11,
    }, win)
    UIKit.new("Frame", {
        BackgroundColor3 = t.Divider,
        BackgroundTransparency = t.DividerAlpha,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 1),
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        ZIndex = 14,
    }, header)

    -- Header title (shifts cleanly right when sidebar is visible via UI logic)
    local hdrContent = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(220, 0),
        Size = UDim2.new(1, -234, 1, 0),
        ZIndex = 13,
    }, header)
    self.HeaderContent = hdrContent

    self.HeaderGlyph = UIKit.label(hdrContent, "⌂", {
        Font = FONTS.Bold,
        Size = 15,
        Color = t.TextSecondary,
        FrameSize = UDim2.fromOffset(20, 56),
        ZIndex = 14,
    })
    self.HeaderTitle = UIKit.label(hdrContent, "Dashboard", {
        Font = FONTS.Bold,
        Size = 15.5,
        Color = t.TextPrimary,
        FrameSize = UDim2.new(0.45, 0, 1, 0),
        Position = UDim2.fromOffset(26, 0),
        ZIndex = 14,
    })

    -- Header Action Cluster (Spotlight Search, Quiet Toggle Pill, Minimize/Close)
    local hdrRight = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0.5, 0),
        Size = UDim2.fromOffset(200, 32),
        ZIndex = 14,
    }, hdrContent)
    local hrLayout = UIKit.list(hdrRight, 6, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right)
    hrLayout.VerticalAlignment = Enum.VerticalAlignment.Center

    self.HeaderStatusPill, self.HeaderStatusText = UIKit.badge(hdrRight, "Ready", t.Success, { Height = 22, Order = 1 })

    local searchBtn = UIKit.new("TextButton", {
        BackgroundColor3 = t.ElevatedBg,
        BackgroundTransparency = 0.15,
        BorderSizePixel = 0,
        Text = "⌕",
        Font = FONTS.Bold,
        TextSize = 14,
        TextColor3 = t.TextPrimary,
        Size = UDim2.fromOffset(30, 30),
        LayoutOrder = 2,
        ZIndex = 15,
    }, hdrRight)
    UIKit.corner(searchBtn, 999)
    UIKit.stroke(searchBtn, t.Stroke, 0.88, 1)
    searchBtn.MouseButton1Click:Connect(function()
        Spotlight:Open()
    end)

    local closeBtn = UIKit.new("TextButton", {
        BackgroundColor3 = t.ElevatedBg,
        BackgroundTransparency = 0.15,
        BorderSizePixel = 0,
        Text = "—",
        Font = FONTS.Bold,
        TextSize = 13,
        TextColor3 = t.TextSecondary,
        Size = UDim2.fromOffset(30, 30),
        LayoutOrder = 3,
        ZIndex = 15,
    }, hdrRight)
    UIKit.corner(closeBtn, 999)
    UIKit.stroke(closeBtn, t.Stroke, 0.88, 1)
    closeBtn.MouseButton1Click:Connect(function()
        self:SetOpen(false)
    end)

    -- Window dragging on header
    local winDragging = false
    local winDragStart = Vector2.new(0, 0)
    local winStartPos = UDim2.fromScale(0.5, 0.5)
    header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            winDragging = true
            winDragStart = Vector2.new(input.Position.X, input.Position.Y)
            winStartPos = win.Position
        end
    end)
    HubState.Janitor:Add(UserInputService.InputChanged:Connect(function(input)
        if winDragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = Vector2.new(input.Position.X, input.Position.Y) - winDragStart
            local scale = math.max(0.5, winScale.Scale)
            win.Position = UDim2.new(
                winStartPos.X.Scale,
                winStartPos.X.Offset + (delta.X / scale),
                winStartPos.Y.Scale,
                winStartPos.Y.Offset + (delta.Y / scale)
            )
        end
    end))
    HubState.Janitor:Add(UserInputService.InputEnded:Connect(function(input)
        if winDragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
            winDragging = false
        end
    end))

    -- Content host area for pages
    local content = UIKit.new("Frame", {
        Name = "ContentArea",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(206, 56),
        Size = UDim2.new(1, -206, 1, -72),
        ClipsDescendants = true,
        ZIndex = 12,
    }, win)
    self.ContentArea = content

    for _, spec in ipairs(self.NavSpec) do
        local page = UIKit.scrollPage(content, 12)
        page.Name = "Page_" .. spec.Id
        self.Pages[spec.Id] = page
    end

    -- Mobile Bottom Tab Bar (visible only on compact portrait screens)
    local bottomBar = UIKit.new("Frame", {
        Name = "MobileBottomBar",
        BackgroundColor3 = t.HeaderBg,
        BackgroundTransparency = 0.08,
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.new(1, 0, 0, 60),
        Visible = false,
        ZIndex = 16,
    }, win)
    UIKit.new("Frame", {
        BackgroundColor3 = t.Divider,
        BackgroundTransparency = t.DividerAlpha,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 1),
        ZIndex = 17,
    }, bottomBar)
    self.BottomBar = bottomBar

    local bCount = #self.NavSpec
    for idx, spec in ipairs(self.NavSpec) do
        local bb = UIKit.new("TextButton", {
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
            Size = UDim2.new(1 / bCount, 0, 1, 0),
            Position = UDim2.fromScale((idx - 1) / bCount, 0),
            ZIndex = 17,
        }, bottomBar)
        local g = UIKit.label(bb, spec.Glyph, {
            Font = FONTS.Bold,
            Size = 15,
            Color = t.TextTertiary,
            FrameSize = UDim2.new(1, 0, 0, 22),
            Position = UDim2.fromOffset(0, 10),
            XAlign = Enum.TextXAlignment.Center,
            ZIndex = 18,
        })
        local l = UIKit.label(bb, spec.Label, {
            Font = FONTS.Medium,
            Size = 8.5,
            Color = t.TextTertiary,
            FrameSize = UDim2.new(1, 0, 0, 14),
            Position = UDim2.fromOffset(0, 32),
            XAlign = Enum.TextXAlignment.Center,
            ZIndex = 18,
        })
        local activeDot = UIKit.new("Frame", {
            BackgroundColor3 = t.Accent,
            BorderSizePixel = 0,
            Size = UDim2.fromOffset(18, 3),
            AnchorPoint = Vector2.new(0.5, 0),
            Position = UDim2.new(0.5, 0, 0, 2),
            Visible = false,
            ZIndex = 18,
        }, bb)
        UIKit.corner(activeDot, 999)
        self.BottomButtons[spec.Id] = { Button = bb, Glyph = g, Label = l, Dot = activeDot }
        bb.MouseButton1Click:Connect(function()
            self:SwitchTab(spec.Id)
        end)
    end

    -- iOS Home Indicator pill along bottom of desktop window
    local homeBar = UIKit.new("Frame", {
        BackgroundColor3 = t.TextTertiary,
        BackgroundTransparency = 0.55,
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(124, 4),
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 103, 1, -6),
        ZIndex = 15,
    }, win)
    UIKit.corner(homeBar, 999)

    -- Keep header content margin aligned when switching compact <-> landscape
    local function syncHeaderMargin()
        local isCompact = Utils.getViewport().X < 740
        hdrContent.Position = isCompact and UDim2.fromOffset(16, 0) or UDim2.fromOffset(222, 0)
        hdrContent.Size = isCompact and UDim2.new(1, -30, 1, 0) or UDim2.new(1, -238, 1, 0)
        homeBar.Visible = not isCompact
    end

    local origResp = self.UpdateResponsiveLayout
    function self:UpdateResponsiveLayout()
        origResp(self)
        syncHeaderMargin()
    end

    if Workspace.CurrentCamera then
        HubState.Janitor:Add(Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
            self:UpdateResponsiveLayout()
        end))
    end

    self:UpdateResponsiveLayout()
    self:SwitchTab(HubState.Config.UI.LastTab or "Dashboard")
    self:SetOpen(HubState.Config.UI.OpenOnStart ~= false)
end

function HubShell:ResetWindowPosition()
    if self.Window then
        tween(self.Window, { Position = UDim2.fromScale(0.5, 0.5) }, 0.25, Enum.EasingStyle.Back)
    end
end

-- ============================================================================
-- SECTION 13: TAB BUILDERS — DASHBOARD & WEBHOOK STUDIO
-- ============================================================================
local Tabs = {}

function Tabs.buildDashboard(page)
    local t = HubState.Theme

    -- Hero Welcome Glass Card
    local heroCard, heroBody = UIKit.card(page, {
        Name = "DashboardHero",
        Order = 1,
        Padding = 16,
        Gap = 10,
    })

    local heroTop = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 56),
        LayoutOrder = 1,
    }, heroBody)

    local heroAvatar = UIKit.new("ImageLabel", {
        BackgroundColor3 = t.ElevatedBg,
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(52, 52),
        Position = UDim2.fromOffset(0, 2),
        Image = "",
    }, heroTop)
    UIKit.corner(heroAvatar, 14)
    UIKit.stroke(heroAvatar, t.Stroke, 0.80, 1)
    task.spawn(function()
        local ok, url = pcall(function()
            return Players:GetUserThumbnailAsync(LocalPlayer.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
        end)
        if ok and heroAvatar and heroAvatar.Parent then
            heroAvatar.Image = url
        end
    end)

    UIKit.label(heroTop, "Welcome back, " .. LocalPlayer.DisplayName, {
        Font = FONTS.Bold,
        Size = 16,
        Color = t.TextPrimary,
        FrameSize = UDim2.new(1, -170, 0, 22),
        Position = UDim2.fromOffset(66, 6),
    })
    local heroSub = UIKit.label(heroTop, "@" .. LocalPlayer.Name .. "  •  " .. HubState.ExperienceName, {
        Font = FONTS.Regular,
        Size = 11.5,
        Color = t.TextSecondary,
        FrameSize = UDim2.new(1, -170, 0, 18),
        Position = UDim2.fromOffset(66, 29),
    })

    local badgeWrap = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0.5, 0),
        Size = UDim2.fromOffset(105, 48),
    }, heroTop)
    local bList = UIKit.list(badgeWrap, 4, Enum.FillDirection.Vertical, Enum.HorizontalAlignment.Right)
    bList.VerticalAlignment = Enum.VerticalAlignment.Center
    UIKit.badge(badgeWrap, HubState.UserRole, t.Accent, { Solid = true, Height = 20, Order = 1 })
    UIKit.badge(badgeWrap, HubState.DeviceTier, t.TextSecondary, { Height = 18, Order = 2 })

    -- Hero Quick Stat Grid (4 columns responsive via UIGridLayout)
    local statGrid = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 72),
        LayoutOrder = 2,
    }, heroBody)
    UIKit.new("UIGridLayout", {
        CellSize = UDim2.new(0.25, -6, 0, 68),
        CellPadding = UDim2.fromOffset(8, 8),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, statGrid)

    local fpsTile = UIKit.statTile(statGrid, "FPS", "60", "16.6 ms frame", 1)
    local pingTile = UIKit.statTile(statGrid, "Ping", "0 ms", "Network latency", 2)
    local memTile = UIKit.statTile(statGrid, "Memory", "0 MB", "Client heap", 3)
    local upTile = UIKit.statTile(statGrid, "Session", "00:00", "Active uptime", 4)

    -- Live Telemetry Graphs Card
    local chartCard, chartBody = UIKit.card(page, {
        Name = "TelemetryCharts",
        Order = 2,
        Padding = 14,
        Gap = 10,
    })

    local chartHdr = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 26),
        LayoutOrder = 1,
    }, chartBody)
    UIKit.label(chartHdr, "Live Telemetry History", {
        Font = FONTS.SemiBold,
        Size = 13.5,
        Color = t.TextPrimary,
        FrameSize = UDim2.new(0.6, 0, 1, 0),
    })
    local chartMode = "FPS"
    local segHolder = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0.5, 0),
        Size = UDim2.fromOffset(185, 28),
    }, chartHdr)
    local mainChart = UIKit.liveChart(chartBody, 96, 44, t.Accent, "FPS")
    mainChart.Frame.LayoutOrder = 2

    local summaryLbl = UIKit.label(chartBody, "Min: —   •   Avg: —   •   Max: —   •   P95: —", {
        Font = FONTS.Mono,
        Size = 11,
        Color = t.TextSecondary,
        Height = 16,
        Order = 3,
    })

    local function refreshChart()
        local buf = TelemetryEngine.FpsBuffer
        local unit = "FPS"
        local fixedMax = nil
        local col = HubState.Theme.Accent
        if chartMode == "Ping" then
            buf = TelemetryEngine.PingBuffer
            unit = "ms"
            col = HubState.Theme.Info
        elseif chartMode == "Mem" then
            buf = TelemetryEngine.MemBuffer
            unit = "MB"
            col = HubState.Theme.Neutral
        else
            fixedMax = 120
        end
        mainChart:Update(buf:GetAll(), fixedMax, col)
        local st = buf:Stats()
        summaryLbl.Text = string.format(
            "Min: %.0f %s   •   Avg: %.1f %s   •   Max: %.0f %s   •   P95: %.0f %s",
            st.min, unit, st.avg, unit, st.max, unit, st.p95, unit
        )
    end

    UIKit.segmented(segHolder, { "FPS", "Ping", "Mem" }, "FPS", function(val)
        chartMode = val
        refreshChart()
    end, { Size = UDim2.fromScale(1, 1), FontSize = 10.5 })

    -- Quick Actions Grid
    UIKit.sectionHeader(page, "Quick Actions", "Instant access to key studio & webhook utilities", 3)
    local qaGrid = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 84),
        LayoutOrder = 4,
    }, page)
    UIKit.new("UIGridLayout", {
        CellSize = UDim2.new(0.25, -6, 0, 38),
        CellPadding = UDim2.fromOffset(8, 8),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, qaGrid)

    UIKit.button(qaGrid, "Test Webhook", {
        Variant = "Primary",
        Order = 1,
        OnClick = function()
            WebhookEngine:QueueEvent("ManualNote", {
                title = "◈  Dashboard Test Ping",
                message = "Manual verification event sent from AkioHub v6.0 Dashboard.",
                fps = TelemetryEngine.CurrentFPS,
                ping = TelemetryEngine.CurrentPing,
                memory = TelemetryEngine.CurrentMemMB,
            }, { Force = true, BypassDedupe = true })
        end,
    })
    UIKit.button(qaGrid, "Open FX Studio", {
        Variant = "Secondary",
        Order = 2,
        OnClick = function()
            HubShell:SwitchTab("VisualFX")
        end,
    })
    UIKit.button(qaGrid, "Restore Lighting", {
        Variant = "Secondary",
        Order = 3,
        OnClick = function()
            FXEngine:ApplyPreset("Original", false)
        end,
    })
    UIKit.button(qaGrid, "Spotlight (Ctrl+K)", {
        Variant = "Secondary",
        Order = 4,
        OnClick = function()
            Spotlight:Open()
        end,
    })
    UIKit.button(qaGrid, "Toggle Quiet Mode", {
        Variant = "Secondary",
        Order = 5,
        OnClick = function()
            HubState.Config.Webhook.QuietMode = not HubState.Config.Webhook.QuietMode
            ConfigStore:NotifyChange("Webhook.QuietMode")
            Overlay:Notify("Quiet Mode", HubState.Config.Webhook.QuietMode and "Enabled (Critical only)" or "Disabled", "webhook", 2.0)
        end,
    })
    UIKit.button(qaGrid, "Export Snapshot", {
        Variant = "Secondary",
        Order = 6,
        OnClick = function()
            local snap = TelemetryEngine:BuildSnapshot()
            Overlay:ShowTextExport("Telemetry Snapshot JSON", "Current live metrics snapshot formatted as JSON.", Utils.prettyJson(snap, 0))
        end,
    })
    UIKit.button(qaGrid, "Reset Hub Button", {
        Variant = "Secondary",
        Order = 7,
        OnClick = function()
            StandaloneToggle:ResetPosition()
            Overlay:Notify("Hub Button", "Floating toggle reset to left edge", "info", 1.8)
        end,
    })
    UIKit.button(qaGrid, "Save Config", {
        Variant = "Secondary",
        Order = 8,
        OnClick = function()
            local ok, info = ConfigStore:Save()
            Overlay:Notify(ok and "Config Saved" or "Save Failed", ok and (tostring(info) .. " bytes stored") or tostring(info), ok and "success" or "error", 2.2)
        end,
    })

    -- System Health & FX Status Split Group
    local _, statusBox = UIKit.insetGroup(page, "Live Status Summary", 5)
    local _, whSlot = UIKit.row(statusBox, "Webhook Engine", "Queue • Retry • Dedupe pipeline", { Icon = "↗", RightReserve = 120, Order = 1 })
    local _, whBadge = UIKit.badge(whSlot, "Dry-Run Ready", t.Success, { Height = 22 })
    whBadge.Parent.AnchorPoint = Vector2.new(1, 0.5)
    whBadge.Parent.Position = UDim2.new(1, 0, 0.5, 0)
    UIKit.divider(statusBox, 52, 2)

    local _, fxSlot = UIKit.row(statusBox, "Active Visual Preset", "Managed inside Visual & FX tab (no float button)", { Icon = "◐", RightReserve = 135, Order = 3 })
    local fxLabel = UIKit.label(fxSlot, HubState.Config.FX.ActivePreset, {
        Font = FONTS.SemiBold,
        Size = 11.5,
        Color = t.TextPrimary,
        FrameSize = UDim2.fromScale(1, 1),
        XAlign = Enum.TextXAlignment.Right,
    })
    UIKit.divider(statusBox, 52, 4)

    local _, srvSlot = UIKit.row(statusBox, "Server Population", "Players online in current instance", { Icon = "◎", RightReserve = 100, Order = 5 })
    local srvLabel = UIKit.label(srvSlot, tostring(#Players:GetPlayers()) .. " / " .. tostring(Players.MaxPlayers), {
        Font = FONTS.Mono,
        Size = 12,
        Color = t.TextPrimary,
        FrameSize = UDim2.fromScale(1, 1),
        XAlign = Enum.TextXAlignment.Right,
    })
    UIKit.divider(statusBox, 52, 6)

    local _, altSlot = UIKit.row(statusBox, "Character Altitude", "Y-axis elevation in studs", { Icon = "▲", RightReserve = 100, Order = 7 })
    local altLabel = UIKit.label(altSlot, "0 m", {
        Font = FONTS.Mono,
        Size = 12,
        Color = t.TextPrimary,
        FrameSize = UDim2.fromScale(1, 1),
        XAlign = Enum.TextXAlignment.Right,
    })

    -- Recent Activity Feed Card
    local feedCard, feedBody = UIKit.card(page, { Name = "RecentFeed", Order = 6, Padding = 14, Gap = 8 })
    UIKit.label(feedBody, "Recent Activity", {
        Font = FONTS.SemiBold,
        Size = 13,
        Color = t.TextPrimary,
        Height = 18,
        Order = 1,
    })
    local feedList = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 2,
    }, feedBody)
    UIKit.list(feedList, 5, Enum.FillDirection.Vertical)

    local function rebuildFeed()
        for _, ch in ipairs(feedList:GetChildren()) do
            if ch:IsA("GuiObject") then ch:Destroy() end
        end
        local all = Logger.Buffer:GetAll()
        local count = 0
        for i = #all, 1, -1 do
            local entry = all[i]
            if entry then
                count = count + 1
                if count > 5 then break end
                local r = UIKit.new("Frame", {
                    BackgroundColor3 = HubState.Theme.InputBg,
                    BackgroundTransparency = 0.4,
                    BorderSizePixel = 0,
                    Size = UDim2.new(1, 0, 0, 26),
                    LayoutOrder = count,
                }, feedList)
                UIKit.corner(r, 7)
                UIKit.padding(r, 0, 8, 0, 8)
                UIKit.label(r, entry.TimeText .. "  [" .. entry.Level .. "]  " .. entry.Message, {
                    Font = FONTS.Mono,
                    Size = 10.5,
                    Color = entry.Level == "ERROR" and HubState.Theme.Danger or (entry.Level == "WARN" and HubState.Theme.Warning or HubState.Theme.TextSecondary),
                    FrameSize = UDim2.fromScale(1, 1),
                })
            end
        end
        if count == 0 then
            UIKit.label(feedList, "No events logged yet.", { Font = FONTS.Regular, Size = 11.5, Color = HubState.Theme.TextTertiary, Height = 24 })
        end
    end

    TelemetryEngine.OnSample:Connect(function(sample)
        heroSub.Text = "@" .. LocalPlayer.Name .. "  •  " .. HubState.ExperienceName
        local fpsCol = sample.fps >= 50 and HubState.Theme.Success or (sample.fps >= 30 and HubState.Theme.Warning or HubState.Theme.Danger)
        local pingCol = sample.ping <= 100 and HubState.Theme.TextPrimary or (sample.ping <= 220 and HubState.Theme.Warning or HubState.Theme.Danger)
        fpsTile:SetValue(tostring(sample.fps), string.format("%.1f ms frame", sample.frameMs), fpsCol)
        pingTile:SetValue(tostring(sample.ping) .. " ms", "Data Ping", pingCol)
        memTile:SetValue(tostring(sample.mem) .. " MB", "Total client", HubState.Theme.TextPrimary)
        upTile:SetValue(Utils.formatDuration(os.clock() - HubState.SessionStartClock), "Live session", HubState.Theme.TextPrimary)

        local hTxt, hCol = WebhookEngine:GetHealthState()
        whBadge.Text = hTxt
        whBadge.TextColor3 = hCol
        whBadge.Parent.BackgroundColor3 = hCol
        HubShell.HeaderStatusText.Text = hTxt
        HubShell.HeaderStatusText.TextColor3 = hCol
        HubShell.HeaderStatusPill.BackgroundColor3 = hCol

        fxLabel.Text = HubState.Config.FX.ActivePreset .. (FXEngine.GuardSuspended and " (Guard)" or "")
        srvLabel.Text = tostring(#Players:GetPlayers()) .. " / " .. tostring(Players.MaxPlayers)
        local alt = TelemetryEngine:GetAltitude()
        altLabel.Text = tostring(alt) .. " m"
        refreshChart()
    end)

    Logger.OnAdded:Connect(rebuildFeed)
    rebuildFeed()
    heroCard.Name = "DashboardHero"
    chartCard.Name = "TelemetryCharts"
    feedCard.Name = "RecentFeed"
end

-- ============================================================================
-- SECTION 13B: OVERHAULED WEBHOOK STUDIO (Live Discord Embed Preview Card)
-- ============================================================================
function Tabs.buildWebhook(page)
    local t = HubState.Theme
    local cfg = HubState.Config.Webhook

    -- Top Status Banner + Sub-Tab Segmented Switch
    local topCard, topBody = UIKit.card(page, { Name = "WebhookHeaderCard", Order = 1, Padding = 14, Gap = 10 })
    local topRow = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 34),
        LayoutOrder = 1,
    }, topBody)
    UIKit.label(topRow, "Webhook Studio", {
        Font = FONTS.Bold,
        Size = 15,
        Color = t.TextPrimary,
        FrameSize = UDim2.new(0.55, 0, 1, 0),
    })
    local statusHolder = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0.5, 0),
        Size = UDim2.fromOffset(180, 26),
    }, topRow)
    local sList = UIKit.list(statusHolder, 6, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right)
    sList.VerticalAlignment = Enum.VerticalAlignment.Center
    local statePill, stateText = UIKit.badge(statusHolder, "Dry-Run Ready", t.Success, { Height = 22, Order = 1 })
    local queuePill, queueText = UIKit.badge(statusHolder, "Q: 0", t.TextSecondary, { Height = 22, Order = 2 })

    -- Analytics 4-tile strip
    local metricGrid = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 68),
        LayoutOrder = 2,
    }, topBody)
    UIKit.new("UIGridLayout", {
        CellSize = UDim2.new(0.25, -6, 0, 64),
        CellPadding = UDim2.fromOffset(8, 6),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, metricGrid)

    local mSent = UIKit.statTile(metricGrid, "Delivered", "0", "100% success", 1)
    local mLat = UIKit.statTile(metricGrid, "Avg Latency", "0 ms", "Rolling RTT", 2)
    local mRetry = UIKit.statTile(metricGrid, "429 Retries", "0", "Backoff handled", 3)
    local mDedupe = UIKit.statTile(metricGrid, "Deduplicated", "0", "Spam prevented", 4)

    -- Sub-page switcher
    local subPages = {}
    local subTabs = { "Studio", "Queue & Logs", "Rules & Triggers" }
    local activeSub = "Studio"

    local function switchSub(name)
        activeSub = name
        for k, f in pairs(subPages) do
            f.Visible = (k == name)
        end
    end

    UIKit.segmented(topBody, subTabs, activeSub, switchSub, { Order = 3, Size = UDim2.new(1, 0, 0, 32) })

    for _, stName in ipairs(subTabs) do
        local container = UIKit.new("Frame", {
            Name = "WHSub_" .. stName,
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = 2,
            Visible = (stName == activeSub),
        }, page)
        UIKit.list(container, 12, Enum.FillDirection.Vertical)
        subPages[stName] = container
    end

    -- ------------------------------------------------------------------------
    -- SUB-TAB 1: STUDIO (Live Discord Embed Preview + Composer + Templates)
    -- ------------------------------------------------------------------------
    local studio = subPages["Studio"]
    local previewEvent = "LevelUp"

    local previewCard, previewBody = UIKit.card(studio, { Name = "DiscordPreviewCard", Order = 1, Padding = 14, Gap = 10 })
    local prevHdr = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 26),
        LayoutOrder = 1,
    }, previewBody)
    UIKit.label(prevHdr, "LIVE DISCORD EMBED PREVIEW", {
        Font = FONTS.SemiBold,
        Size = 10.5,
        Color = t.TextTertiary,
        FrameSize = UDim2.new(0.55, 0, 1, 0),
    })
    local modeSegWrap = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0.5, 0),
        Size = UDim2.fromOffset(220, 26),
    }, prevHdr)

    -- Simulated Discord Message Bubble (Authentic Discord Dark #2B2D31)
    local discordOuter = UIKit.new("Frame", {
        Name = "DiscordBubble",
        BackgroundColor3 = hex("#1E1F22"),
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 2,
    }, previewBody)
    UIKit.corner(discordOuter, 12)
    UIKit.stroke(discordOuter, hex("#FFFFFF"), 0.90, 1)
    UIKit.padding(discordOuter, 12, 14, 12, 14)

    local botAvatar = UIKit.new("Frame", {
        BackgroundColor3 = hex("#2B2D31"),
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(34, 34),
        Position = UDim2.fromOffset(0, 2),
    }, discordOuter)
    UIKit.corner(botAvatar, 999)
    UIKit.stroke(botAvatar, hex("#FFFFFF"), 0.80, 1)
    UIKit.label(botAvatar, "◈", {
        Font = FONTS.Bold,
        Size = 16,
        Color = hex("#F5F5F7"),
        FrameSize = UDim2.fromScale(1, 1),
        XAlign = Enum.TextXAlignment.Center,
    })

    local msgCol = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(44, 0),
        Size = UDim2.new(1, -44, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
    }, discordOuter)
    UIKit.list(msgCol, 5, Enum.FillDirection.Vertical)

    local botNameRow = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 18),
        LayoutOrder = 1,
    }, msgCol)
    local botNameLbl = UIKit.label(botNameRow, cfg.BotUsername, {
        Font = FONTS.SemiBold,
        Size = 12.5,
        Color = hex("#F2F3F5"),
        AutoSize = Enum.AutomaticSize.X,
        Height = 18,
    })
    local appTag = UIKit.new("Frame", {
        BackgroundColor3 = hex("#5865F2"),
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(32, 14),
        Position = UDim2.fromOffset(124, 2),
    }, botNameRow)
    UIKit.corner(appTag, 4)
    UIKit.label(appTag, "APP", {
        Font = FONTS.Bold,
        Size = 8.5,
        Color = Color3.new(1, 1, 1),
        FrameSize = UDim2.fromScale(1, 1),
        XAlign = Enum.TextXAlignment.Center,
    })

    -- Discord Embed Card with left accent bar
    local embedCard = UIKit.new("Frame", {
        Name = "EmbedSurface",
        BackgroundColor3 = hex("#2B2D31"),
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 2,
        ClipsDescendants = true,
    }, msgCol)
    UIKit.corner(embedCard, 6)

    local embedStripe = UIKit.new("Frame", {
        Name = "AccentStripe",
        BackgroundColor3 = hex(cfg.AccentColorHex or "#E5E5EA"),
        BorderSizePixel = 0,
        Size = UDim2.new(0, 4, 1, 0),
    }, embedCard)

    local embedInner = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(14, 0),
        Size = UDim2.new(1, -24, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
    }, embedCard)
    UIKit.padding(embedInner, 10, 0, 10, 0)
    UIKit.list(embedInner, 5, Enum.FillDirection.Vertical)

    local embAuthor = UIKit.label(embedInner, "", { Font = FONTS.SemiBold, Size = 10.5, Color = hex("#DBDEE1"), Height = 14, Order = 1 })
    local embTitle = UIKit.label(embedInner, "", { Font = FONTS.Bold, Size = 13.5, Color = hex("#FFFFFF"), Height = 19, Order = 2 })
    local embDesc = UIKit.label(embedInner, "", { Font = FONTS.Regular, Size = 11.5, Color = hex("#DBDEE1"), AutoSize = Enum.AutomaticSize.Y, Order = 3 })
    local embFieldsGrid = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 4,
    }, embedInner)
    UIKit.new("UIGridLayout", {
        CellSize = UDim2.new(0.5, -6, 0, 38),
        CellPadding = UDim2.fromOffset(8, 6),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, embFieldsGrid)
    local embFooter = UIKit.label(embedInner, "", { Font = FONTS.Regular, Size = 10, Color = hex("#949BA4"), Height = 14, Order = 5 })

    -- Quota Meter Bar
    local quotaRow = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 26),
        LayoutOrder = 3,
    }, previewBody)
    local quotaLbl = UIKit.label(quotaRow, "Embed Budget: 0 / 6000 chars  •  0 / 25 fields", {
        Font = FONTS.Mono,
        Size = 10.5,
        Color = t.TextSecondary,
        FrameSize = UDim2.new(1, 0, 0, 14),
    })
    local quotaBar = UIKit.progressBar(quotaRow, 0, t.Success, 5)
    quotaBar.Frame.Position = UDim2.fromOffset(0, 18)

    local function stripMd(s)
        local cleaned = string.gsub(tostring(s or ""), "%*%*", "")
        cleaned = string.gsub(cleaned, "`", "")
        return cleaned
    end

    local function refreshEmbedPreview()
        local payload, validation = WebhookEngine:BuildPayload(previewEvent, {
            fps = TelemetryEngine.CurrentFPS,
            ping = TelemetryEngine.CurrentPing,
            memory = TelemetryEngine.CurrentMemMB,
        })
        local emb = payload.embeds and payload.embeds[1] or {}
        botNameLbl.Text = payload.username or "AkioHub Telemetry"
        local estNameW = math.clamp(#botNameLbl.Text * 6.8 + 10, 60, 210)
        appTag.Position = UDim2.fromOffset(estNameW, 2)

        embedStripe.BackgroundColor3 = hex(cfg.AccentColorHex == "#1C1C1E" and ((EVENT_META[previewEvent] and EVENT_META[previewEvent].Color) or "#E5E5EA") or cfg.AccentColorHex)

        embAuthor.Visible = emb.author ~= nil
        embAuthor.Text = emb.author and emb.author.name or ""
        embTitle.Visible = emb.title ~= nil
        embTitle.Text = emb.title or ""
        embDesc.Visible = emb.description ~= nil
        embDesc.Text = stripMd(emb.description or "")

        for _, ch in ipairs(embFieldsGrid:GetChildren()) do
            if ch:IsA("Frame") then ch:Destroy() end
        end
        if typeof(emb.fields) == "table" and #emb.fields > 0 then
            embFieldsGrid.Visible = true
            for i, f in ipairs(emb.fields) do
                if i > 6 then break end
                local cell = UIKit.new("Frame", {
                    BackgroundTransparency = 1,
                    LayoutOrder = i,
                }, embFieldsGrid)
                UIKit.label(cell, f.name, { Font = FONTS.Bold, Size = 10, Color = hex("#F2F3F5"), Height = 14 })
                UIKit.label(cell, stripMd(f.value), { Font = FONTS.Regular, Size = 10, Color = hex("#B5BAC1"), Height = 24, Position = UDim2.fromOffset(0, 14) })
            end
        else
            embFieldsGrid.Visible = false
        end

        embFooter.Visible = emb.footer ~= nil
        embFooter.Text = (emb.footer and emb.footer.text or "") .. (emb.timestamp and ("  •  Today at " .. Utils.localTimestamp(os.time())) or "")

        local ratio = validation.chars / HUB_META.DiscordMaxEmbedChars
        quotaLbl.Text = string.format("Embed Budget: %d / 6000 chars  •  %d / 25 fields", validation.chars, validation.fields)
        quotaBar:Set(ratio, ratio < 0.7 and HubState.Theme.Success or (ratio < 0.92 and HubState.Theme.Warning or HubState.Theme.Danger))
    end

    UIKit.segmented(modeSegWrap, { "Minimal", "Compact", "Detailed" }, cfg.PayloadMode, function(m)
        cfg.PayloadMode = m
        ConfigStore:NotifyChange("Webhook.PayloadMode")
        refreshEmbedPreview()
    end, { Size = UDim2.fromScale(1, 1), FontSize = 10 })

    -- Preview Event Picker Strip + Action Buttons
    local actionBar = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 34),
        LayoutOrder = 4,
    }, previewBody)
    UIKit.list(actionBar, 6, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Left)

    local previewChoices = { "LevelUp", "StreakMilestone", "Checkpoint", "PerformanceAlert", "Heartbeat" }
    for i, evName in ipairs(previewChoices) do
        UIKit.button(actionBar, string.gsub(evName, "Milestone", ""), {
            Variant = i == 1 and "Primary" or "Ghost",
            Width = 90,
            Height = 30,
            FontSize = 10.5,
            Order = i,
            OnClick = function()
                previewEvent = evName
                refreshEmbedPreview()
            end,
        })
    end

    local sendRow = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 36),
        LayoutOrder = 5,
    }, previewBody)
    UIKit.list(sendRow, 8, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Left)

    UIKit.button(sendRow, "Send Preview Event", {
        Variant = "Primary",
        Width = 152,
        Order = 1,
        OnClick = function()
            WebhookEngine:QueueEvent(previewEvent, {
                fps = TelemetryEngine.CurrentFPS,
                ping = TelemetryEngine.CurrentPing,
                memory = TelemetryEngine.CurrentMemMB,
            }, { Force = true, BypassDedupe = true })
        end,
    })
    UIKit.button(sendRow, "Inspect Raw JSON", {
        Variant = "Secondary",
        Width = 136,
        Order = 2,
        OnClick = function()
            local p = WebhookEngine:BuildPayload(previewEvent, {
                fps = TelemetryEngine.CurrentFPS,
                ping = TelemetryEngine.CurrentPing,
                memory = TelemetryEngine.CurrentMemMB,
            })
            Overlay:ShowTextExport("Webhook Payload JSON", "Ready for Discord POST / ServerScript RemoteEvent relay.", Utils.prettyJson(p, 0))
        end,
    })
    UIKit.button(sendRow, "Test Burst (x3)", {
        Variant = "Secondary",
        Width = 114,
        Order = 3,
        OnClick = function()
            WebhookEngine:QueueEvent("Checkpoint", { checkpoints = HubState.Config.Milestones.Checkpoints + 1 }, { Force = true, BypassDedupe = true })
            WebhookEngine:QueueEvent("StreakMilestone", { streak = HubState.Config.Milestones.Streak + 3 }, { Force = true, BypassDedupe = true })
            WebhookEngine:QueueEvent("LevelUp", { level = HubState.Config.Milestones.Level + 5 }, { Force = true, BypassDedupe = true })
        end,
    })

    -- Branding & Accent Swatches Card
    local _, brandBox = UIKit.insetGroup(studio, "Identity & Accent Color", 2)
    local botWrap = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 56), LayoutOrder = 1 }, brandBox)
    UIKit.padding(botWrap, 10, 14, 10, 14)
    UIKit.textInput(botWrap, "Bot Display Username", cfg.BotUsername, {
        OnFocusLost = function(txt)
            cfg.BotUsername = txt ~= "" and txt or "AkioHub Telemetry"
            ConfigStore:NotifyChange("Webhook.BotUsername")
            refreshEmbedPreview()
        end,
    })
    UIKit.divider(brandBox, 14, 2)

    local footWrap = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 54), LayoutOrder = 3 }, brandBox)
    UIKit.padding(footWrap, 8, 14, 10, 14)
    UIKit.textInput(footWrap, "Custom Footer Signature", cfg.FooterText, {
        OnFocusLost = function(txt)
            cfg.FooterText = txt
            ConfigStore:NotifyChange("Webhook.FooterText")
            refreshEmbedPreview()
        end,
    })
    UIKit.divider(brandBox, 14, 4)

    local swatchRow = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 48), LayoutOrder = 5 }, brandBox)
    UIKit.padding(swatchRow, 10, 14, 10, 14)
    UIKit.label(swatchRow, "Embed Accent", { Font = FONTS.Medium, Size = 12, Color = t.TextPrimary, FrameSize = UDim2.fromOffset(105, 28) })
    local swHolder = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(110, 0),
        Size = UDim2.new(1, -110, 0, 28),
    }, swatchRow)
    UIKit.list(swHolder, 8, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Left)
    for i, ec in ipairs(EMBED_COLORS) do
        local sw = UIKit.new("TextButton", {
            BackgroundColor3 = hex(ec.Hex),
            BorderSizePixel = 0,
            Text = "",
            AutoButtonColor = false,
            Size = UDim2.fromOffset(26, 26),
            LayoutOrder = i,
        }, swHolder)
        UIKit.corner(sw, 999)
        UIKit.stroke(sw, hex("#FFFFFF"), 0.65, 1.5)
        sw.MouseButton1Click:Connect(function()
            cfg.AccentColorHex = ec.Hex
            ConfigStore:NotifyChange("Webhook.AccentColorHex")
            refreshEmbedPreview()
            Overlay:Notify("Embed Color", ec.Name .. " (" .. ec.Hex .. ")", "webhook", 1.4)
        end)
    end

    -- Transport Mode & Remote Config
    local _, trBox = UIKit.insetGroup(studio, "Transport Pipeline (Security-First)", 3)
    local modeRow = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 50), LayoutOrder = 1 }, trBox)
    UIKit.padding(modeRow, 9, 14, 9, 14)
    UIKit.segmented(modeRow, { "DRY_RUN", "REMOTE_EVENT", "CUSTOM" }, cfg.TransportMode, function(m)
        cfg.TransportMode = m
        ConfigStore:NotifyChange("Webhook.TransportMode")
        Overlay:Notify("Webhook Transport", "Switched to " .. m, "webhook", 2.0)
    end, { Size = UDim2.fromScale(1, 1), FontSize = 10.5 })
    UIKit.divider(trBox, 14, 2)
    local remWrap = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 54), LayoutOrder = 3 }, trBox)
    UIKit.padding(remWrap, 10, 14, 10, 14)
    UIKit.textInput(remWrap, "ReplicatedStorage RemoteEvent Name (for REMOTE_EVENT)", cfg.RemoteName, {
        OnFocusLost = function(txt)
            cfg.RemoteName = txt ~= "" and txt or "AkioHubWebhookRemote"
            ConfigStore:NotifyChange("Webhook.RemoteName")
        end,
    })

    -- Custom Broadcast Message Composer
    local _, compBody = UIKit.card(studio, { Name = "CustomBroadcast", Order = 4, Padding = 14, Gap = 8 })
    UIKit.label(compBody, "Custom Broadcast Dispatcher", { Font = FONTS.SemiBold, Size = 13, Color = t.TextPrimary, Height = 18, Order = 1 })
    local _, titleInput = UIKit.textInput(compBody, "Optional custom title...", "", { Order = 2 })
    local _, msgInput = UIKit.textInput(compBody, "Write your Discord announcement / status note...", "", { MultiLine = true, Size = UDim2.new(1, 0, 0, 72), Order = 3 })
    UIKit.button(compBody, "Queue Custom Broadcast", {
        Variant = "Primary",
        Width = 175,
        Order = 4,
        OnClick = function()
            if #msgInput.Text == 0 then
                Overlay:Notify("Empty Message", "Type a message before dispatching", "warning", 1.8)
                return
            end
            WebhookEngine:QueueEvent("ManualNote", {
                title = titleInput.Text ~= "" and titleInput.Text or "≡  AkioHub Broadcast",
                message = msgInput.Text,
                fps = TelemetryEngine.CurrentFPS,
                ping = TelemetryEngine.CurrentPing,
                memory = TelemetryEngine.CurrentMemMB,
            }, { Force = true, BypassDedupe = true })
            msgInput.Text = ""
        end,
    })

    -- ------------------------------------------------------------------------
    -- SUB-TAB 2: QUEUE, LATENCY SPARKLINE & DELIVERY HISTORY
    -- ------------------------------------------------------------------------
    local qTab = subPages["Queue & Logs"]
    local _, latBody = UIKit.card(qTab, { Name = "LatencyCard", Order = 1, Padding = 14, Gap = 8 })
    UIKit.label(latBody, "Dispatch Latency Sparkline (ms)", { Font = FONTS.SemiBold, Size = 13, Color = t.TextPrimary, Height = 18, Order = 1 })
    local latChart = UIKit.liveChart(latBody, 76, 32, t.Info, "RTT")
    latChart.Frame.LayoutOrder = 2

    local qCtrl = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 36), LayoutOrder = 3 }, latBody)
    UIKit.list(qCtrl, 8, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Left)
    local pauseBtn
    pauseBtn = UIKit.button(qCtrl, WebhookEngine.QueuePaused and "Resume Queue" or "Pause Queue", {
        Variant = "Secondary",
        Width = 118,
        Order = 1,
        OnClick = function()
            WebhookEngine.QueuePaused = not WebhookEngine.QueuePaused
            pauseBtn.Text = WebhookEngine.QueuePaused and "Resume Queue" or "Pause Queue"
            if not WebhookEngine.QueuePaused then WebhookEngine:FlushNow() end
            WebhookEngine.OnUpdated:Fire()
        end,
    })
    UIKit.button(qCtrl, "Flush Now", { Variant = "Primary", Width = 96, Order = 2, OnClick = function() WebhookEngine:FlushNow() end })
    UIKit.button(qCtrl, "Clear Queue", { Variant = "Destructive", Width = 104, Order = 3, OnClick = function() WebhookEngine:ClearQueue() end })
    UIKit.button(qCtrl, "Clear Logs", { Variant = "Ghost", Width = 92, Order = 4, OnClick = function() WebhookEngine.History:Clear(); WebhookEngine.OnUpdated:Fire() end })

    local _, logBody = UIKit.card(qTab, { Name = "DeliveryHistoryCard", Order = 2, Padding = 14, Gap = 8 })
    UIKit.label(logBody, "Delivery History (tap row to inspect payload JSON)", { Font = FONTS.SemiBold, Size = 12.5, Color = t.TextPrimary, Height = 18, Order = 1 })
    local histList = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 2,
    }, logBody)
    UIKit.list(histList, 6, Enum.FillDirection.Vertical)

    local function rebuildWebhookView()
        local hTxt, hCol = WebhookEngine:GetHealthState()
        stateText.Text = hTxt
        stateText.TextColor3 = hCol
        statePill.BackgroundColor3 = hCol
        queueText.Text = "Q: " .. tostring(#WebhookEngine.Queue)

        local okTotal = WebhookEngine.Metrics.Sent + WebhookEngine.Metrics.DryRun
        mSent:SetValue(tostring(okTotal), string.format("%.0f%% success", WebhookEngine:GetSuccessRate()), HubState.Theme.Success)
        mLat:SetValue(string.format("%.0f ms", WebhookEngine:GetAverageLatency()), "Rolling RTT", HubState.Theme.TextPrimary)
        mRetry:SetValue(tostring(WebhookEngine.Metrics.Retried429), "429 backoff", WebhookEngine.Metrics.Retried429 > 0 and HubState.Theme.Warning or HubState.Theme.TextPrimary)
        mDedupe:SetValue(tostring(WebhookEngine.Metrics.Deduped), "Suppressed", HubState.Theme.TextPrimary)

        latChart:Update(WebhookEngine.LatencySeries:GetAll(), nil, HubState.Theme.Info)

        for _, ch in ipairs(histList:GetChildren()) do
            if ch:IsA("GuiObject") then ch:Destroy() end
        end
        local items = WebhookEngine.History:GetAll()
        local shown = 0
        for i = #items, 1, -1 do
            local entry = items[i]
            shown = shown + 1
            if shown > 24 then break end
            local rowBtn = UIKit.new("TextButton", {
                BackgroundColor3 = HubState.Theme.InputBg,
                BackgroundTransparency = 0.20,
                BorderSizePixel = 0,
                Text = "",
                AutoButtonColor = false,
                Size = UDim2.new(1, 0, 0, 46),
                LayoutOrder = shown,
            }, histList)
            UIKit.corner(rowBtn, 10)
            UIKit.stroke(rowBtn, HubState.Theme.Stroke, 0.90, 1)
            UIKit.padding(rowBtn, 0, 12, 0, 12)

            local stCol = HubState.Theme.Success
            if entry.Status == "FAILED" then stCol = HubState.Theme.Danger
            elseif entry.Status == "429 RETRY" or entry.Status == "RETRYING" then stCol = HubState.Theme.Warning
            elseif entry.Status == "DEDUPED" or entry.Status == "QUIET" then stCol = HubState.Theme.Neutral
            elseif entry.Status == "DRY-RUN" then stCol = HubState.Theme.Info end

            UIKit.label(rowBtn, entry.EventType .. "  •  " .. entry.PayloadMode, {
                Font = FONTS.SemiBold,
                Size = 12,
                Color = HubState.Theme.TextPrimary,
                FrameSize = UDim2.new(1, -110, 0, 18),
                Position = UDim2.fromOffset(0, 6),
            })
            UIKit.label(rowBtn, string.format("%s  •  %dms  •  %s", entry.TimeText, entry.LatencyMs, entry.Detail), {
                Font = FONTS.Mono,
                Size = 10,
                Color = HubState.Theme.TextSecondary,
                FrameSize = UDim2.new(1, -110, 0, 16),
                Position = UDim2.fromOffset(0, 24),
            })
            local b = UIKit.badge(rowBtn, entry.Status, stCol, { Height = 20 })
            b.AnchorPoint = Vector2.new(1, 0.5)
            b.Position = UDim2.new(1, 0, 0.5, 0)

            rowBtn.MouseButton1Click:Connect(function()
                local decoded = Utils.safeJsonDecode(entry.PayloadJson)
                local pretty = decoded and Utils.prettyJson(decoded, 0) or entry.PayloadJson
                Overlay:ShowTextExport(entry.EventType .. " [" .. entry.Status .. "]", entry.TimeText .. " • " .. entry.Detail, pretty)
            end)
        end
        if shown == 0 then
            UIKit.label(histList, "No deliveries recorded yet. Send a test event from Studio.", { Font = FONTS.Regular, Size = 11.5, Color = HubState.Theme.TextTertiary, Height = 30 })
        end
    end

    -- ------------------------------------------------------------------------
    -- SUB-TAB 3: RULES, QUIET MODE, PRIVACY MASKING & EVENT TRIGGERS
    -- ------------------------------------------------------------------------
    local rTab = subPages["Rules & Triggers"]
    local _, engineBox = UIKit.insetGroup(rTab, "Engine & Rate-Limit Protection", 1)
    UIKit.toggle(engineBox, "Enable Webhook Engine", "Master switch for all outbound webhook alerts", cfg.Enabled, function(v)
        cfg.Enabled = v; ConfigStore:NotifyChange("Webhook.Enabled"); WebhookEngine.OnUpdated:Fire()
    end, { Order = 1 })
    UIKit.divider(engineBox, 14, 2)
    UIKit.toggle(engineBox, "Deduplication Filter", "Suppress identical bursts within window", cfg.DedupeEnabled, function(v)
        cfg.DedupeEnabled = v; ConfigStore:NotifyChange("Webhook.DedupeEnabled")
    end, { Order = 3 })
    UIKit.divider(engineBox, 14, 4)
    UIKit.slider(engineBox, "Dedupe Window", 5, 180, cfg.DedupeWindowSec, 5, "s", function(v)
        cfg.DedupeWindowSec = v; ConfigStore:NotifyChange("Webhook.DedupeWindowSec")
    end, { Order = 5 })
    UIKit.divider(engineBox, 14, 6)
    UIKit.slider(engineBox, "Max Retries (429 / Transient)", 1, 8, cfg.MaxRetries, 1, "x", function(v)
        cfg.MaxRetries = v; ConfigStore:NotifyChange("Webhook.MaxRetries")
    end, { Order = 7 })
    UIKit.divider(engineBox, 14, 8)
    UIKit.slider(engineBox, "Simulate 429 Chance (Dry-Run Test)", 0, 100, cfg.Simulate429Chance, 5, "%", function(v)
        cfg.Simulate429Chance = v; ConfigStore:NotifyChange("Webhook.Simulate429Chance")
    end, { Order = 9 })

    local _, quietBox = UIKit.insetGroup(rTab, "Quiet Mode & Do Not Disturb", 2)
    UIKit.toggle(quietBox, "Quiet Mode", "Hold non-critical notifications silently", cfg.QuietMode, function(v)
        cfg.QuietMode = v; ConfigStore:NotifyChange("Webhook.QuietMode"); WebhookEngine.OnUpdated:Fire()
    end, { Order = 1 })
    UIKit.divider(quietBox, 14, 2)
    UIKit.toggle(quietBox, "Scheduled DND Hours", "Respect quiet window automatically", cfg.UseDndSchedule, function(v)
        cfg.UseDndSchedule = v; ConfigStore:NotifyChange("Webhook.UseDndSchedule")
    end, { Order = 3 })
    UIKit.divider(quietBox, 14, 4)
    UIKit.slider(quietBox, "DND Start Hour", 0, 23, cfg.DndStartHour, 1, ":00", function(v)
        cfg.DndStartHour = v; ConfigStore:NotifyChange("Webhook.DndStartHour")
    end, { Order = 5 })
    UIKit.divider(quietBox, 14, 6)
    UIKit.slider(quietBox, "DND End Hour", 0, 23, cfg.DndEndHour, 1, ":00", function(v)
        cfg.DndEndHour = v; ConfigStore:NotifyChange("Webhook.DndEndHour")
    end, { Order = 7 })

    local _, maskBox = UIKit.insetGroup(rTab, "Privacy & Data Masking", 3)
    UIKit.toggle(maskBox, "Mask Player Name", "Anonymize DisplayName & @Username", cfg.MaskPlayerName, function(v)
        cfg.MaskPlayerName = v; ConfigStore:NotifyChange("Webhook.MaskPlayerName"); refreshEmbedPreview()
    end, { Order = 1 })
    UIKit.divider(maskBox, 14, 2)
    UIKit.toggle(maskBox, "Mask UserId", "Redact numeric Roblox UserId", cfg.MaskUserId, function(v)
        cfg.MaskUserId = v; ConfigStore:NotifyChange("Webhook.MaskUserId"); refreshEmbedPreview()
    end, { Order = 3 })
    UIKit.divider(maskBox, 14, 4)
    UIKit.toggle(maskBox, "Mask Server JobId", "Keep only short edge tokens", cfg.MaskJobId, function(v)
        cfg.MaskJobId = v; ConfigStore:NotifyChange("Webhook.MaskJobId"); refreshEmbedPreview()
    end, { Order = 5 })
    UIKit.divider(maskBox, 14, 6)
    UIKit.toggle(maskBox, "Redact Coordinates", "Never attach raw XYZ coordinates", cfg.MaskCoordinates, function(v)
        cfg.MaskCoordinates = v; ConfigStore:NotifyChange("Webhook.MaskCoordinates"); refreshEmbedPreview()
    end, { Order = 7 })

    local _, trigBox = UIKit.insetGroup(rTab, "Event Triggers", 4)
    local triggerDefs = {
        { Key = "SessionStart", Title = "Session Started", Sub = "Notify when AkioHub initializes" },
        { Key = "LevelUp", Title = "Level-Up Milestones", Sub = "Fire on tracked level milestones" },
        { Key = "StreakMilestone", Title = "Streak Milestones", Sub = "Fire on streak milestones (3, 5, 10...)" },
        { Key = "Checkpoint", Title = "Checkpoint Reached", Sub = "Track mountain/obby checkpoints" },
        { Key = "PerformanceAlert", Title = "Performance Alert", Sub = "FPS drop or ping spike warning" },
        { Key = "FxChanged", Title = "Visual FX Preset Changed", Sub = "Log lighting changes from studio" },
        { Key = "PlayerJoin", Title = "Player Join Log", Sub = "Track new players joining server" },
        { Key = "PlayerLeave", Title = "Player Leave Log", Sub = "Track players exiting server" },
        { Key = "Heartbeat", Title = "Periodic Heartbeat", Sub = "Scheduled server status summary" },
    }
    for i, td in ipairs(triggerDefs) do
        UIKit.toggle(trigBox, td.Title, td.Sub, cfg.Triggers[td.Key] == true, function(v)
            cfg.Triggers[td.Key] = v
            ConfigStore:NotifyChange("Webhook.Triggers." .. td.Key)
        end, { Order = (i * 2) - 1 })
        if i < #triggerDefs then
            UIKit.divider(trigBox, 14, i * 2)
        end
    end

    WebhookEngine.OnUpdated:Connect(rebuildWebhookView)
    refreshEmbedPreview()
    rebuildWebhookView()
end

-- ============================================================================
-- SECTION 14: TAB BUILDERS — VISUAL FX, EXPLORER, TOOLS, LOGS, SETTINGS
-- ============================================================================

-- VISUAL & FX STUDIO (Strictly inside Hub panel — NO standalone FX button)
function Tabs.buildVisualFX(page)
    local t = HubState.Theme
    local cfg = HubState.Config.FX

    local _, bannerBody = UIKit.card(page, { Name = "FXBanner", Order = 1, Padding = 14, Gap = 8 })
    local top = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = 1 }, bannerBody)
    UIKit.label(top, "Visual & Shader Studio", { Font = FONTS.Bold, Size = 15, Color = t.TextPrimary, FrameSize = UDim2.new(0.6, 0, 1, 0) })
    local _, activeBadge = UIKit.badge(top, cfg.ActivePreset, t.Accent, { Solid = true, Height = 22 })
    activeBadge.Parent.AnchorPoint = Vector2.new(1, 0.5)
    activeBadge.Parent.Position = UDim2.new(1, 0, 0.5, 0)
    UIKit.label(bannerBody, "Integrated panel-only control • Floating FX button removed in v6.0 for a cleaner HUD.", {
        Font = FONTS.Regular, Size = 11.5, Color = t.TextSecondary, Height = 16, Order = 2,
    })

    local btnRow = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 3 }, bannerBody)
    UIKit.list(btnRow, 8, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Left)
    UIKit.button(btnRow, "Restore Original", {
        Variant = "Secondary", Width = 128, Order = 1,
        OnClick = function() FXEngine:ApplyPreset("Original") end,
    })
    UIKit.button(btnRow, "Save Custom Preset", {
        Variant = "Primary", Width = 148, Order = 2,
        OnClick = function()
            Overlay:ShowModal("Save Custom FX Preset", 380, 195, function(body, closeFn)
                local _, nameBox = UIKit.textInput(body, "e.g. Alpine Dusk v2", "", { Order = 1 })
                UIKit.button(body, "Save Current Sliders", {
                    Variant = "Primary", Size = UDim2.new(1, 0, 0, 36), Order = 2, ZIndex = 165,
                    OnClick = function()
                        local ok, err = FXEngine:SaveCustomPreset(nameBox.Text)
                        if ok then
                            Overlay:Notify("Preset Saved", nameBox.Text, "fx", 2.0)
                            closeFn()
                        else
                            Overlay:Notify("Error", tostring(err), "error", 2.0)
                        end
                    end,
                })
            end)
        end,
    })

    -- Preset Grid (10 Built-in Presets)
    UIKit.sectionHeader(page, "Built-In Shader Presets", "Tap any preset card to apply non-destructively", 2)
    local presetGrid = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 3,
    }, page)
    UIKit.new("UIGridLayout", {
        CellSize = UDim2.new(0.5, -5, 0, 58),
        CellPadding = UDim2.fromOffset(10, 8),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, presetGrid)

    local presetCards = {}
    for i, p in ipairs(FXEngine:GetPresetList()) do
        local btn = UIKit.new("TextButton", {
            BackgroundColor3 = t.CardBg,
            BackgroundTransparency = 0.14,
            BorderSizePixel = 0,
            Text = "",
            AutoButtonColor = false,
            LayoutOrder = i,
        }, presetGrid)
        UIKit.corner(btn, 12)
        local st = UIKit.stroke(btn, cfg.ActivePreset == p.Id and t.Accent or t.Stroke, cfg.ActivePreset == p.Id and 0.35 or 0.89, 1)
        UIKit.padding(btn, 8, 12, 8, 12)
        UIKit.label(btn, p.Name, { Font = FONTS.SemiBold, Size = 12.5, Color = t.TextPrimary, FrameSize = UDim2.new(1, -56, 0, 18), Position = UDim2.fromOffset(0, 2) })
        UIKit.label(btn, p.Subtitle, { Font = FONTS.Regular, Size = 10, Color = t.TextSecondary, FrameSize = UDim2.new(1, -56, 0, 16), Position = UDim2.fromOffset(0, 22) })
        local b = UIKit.badge(btn, p.Badge, cfg.ActivePreset == p.Id and t.Accent or t.TextTertiary, { Height = 18 })
        b.AnchorPoint = Vector2.new(1, 0.5)
        b.Position = UDim2.new(1, 0, 0.5, 0)
        presetCards[p.Id] = { Button = btn, Stroke = st, Badge = b }
        btn.MouseButton1Click:Connect(function()
            FXEngine:ApplyPreset(p.Id)
        end)
    end

    -- Custom Saved Presets List
    local customHolder = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 4,
    }, page)
    UIKit.list(customHolder, 6, Enum.FillDirection.Vertical)

    local function rebuildCustomPresets()
        for _, ch in ipairs(customHolder:GetChildren()) do
            if ch:IsA("GuiObject") then ch:Destroy() end
        end
        local names = {}
        for k, _ in pairs(cfg.CustomPresets) do table.insert(names, k) end
        table.sort(names)
        if #names == 0 then return end
        UIKit.sectionHeader(customHolder, "Your Saved Presets", nil, 1)
        for i, name in ipairs(names) do
            local r = UIKit.new("Frame", {
                BackgroundColor3 = HubState.Theme.GroupBg,
                BackgroundTransparency = 0.14,
                BorderSizePixel = 0,
                Size = UDim2.new(1, 0, 0, 42),
                LayoutOrder = i + 1,
            }, customHolder)
            UIKit.corner(r, 10)
            UIKit.stroke(r, HubState.Theme.Stroke, 0.89, 1)
            UIKit.padding(r, 0, 10, 0, 12)
            UIKit.label(r, name, { Font = FONTS.Medium, Size = 12, Color = HubState.Theme.TextPrimary, FrameSize = UDim2.new(1, -148, 1, 0) })
            local actions = UIKit.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(140, 28) }, r)
            UIKit.list(actions, 6, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right)
            UIKit.button(actions, "Apply", { Variant = "Primary", Width = 64, Height = 28, FontSize = 11, OnClick = function() FXEngine:ApplyPreset(name) end })
            UIKit.button(actions, "Del", { Variant = "Destructive", Width = 54, Height = 28, FontSize = 11, OnClick = function() FXEngine:DeleteCustomPreset(name); rebuildCustomPresets() end })
        end
    end

    -- Granular Sliders (Lighting & Post-FX)
    local function markManualAndApply()
        if cfg.ActivePreset == "Original" then cfg.ActivePreset = "Custom" end
        FXEngine:ApplyCurrentSliders()
        ConfigStore:NotifyChange("FX.Slider")
        activeBadge.Text = cfg.ActivePreset
    end

    local _, lightBox = UIKit.insetGroup(page, "Exposure & Color Grading", 5)
    local sExp = UIKit.slider(lightBox, "Exposure Compensation", -2, 2, cfg.Exposure, 0.05, "", function(v) cfg.Exposure = v; markManualAndApply() end, { Order = 1 })
    UIKit.divider(lightBox, 14, 2)
    local sBright = UIKit.slider(lightBox, "Brightness", 0, 4, cfg.Brightness, 0.05, "", function(v) cfg.Brightness = v; markManualAndApply() end, { Order = 3 })
    UIKit.divider(lightBox, 14, 4)
    local sCont = UIKit.slider(lightBox, "Contrast", -0.6, 0.8, cfg.Contrast, 0.02, "", function(v) cfg.Contrast = v; markManualAndApply() end, { Order = 5 })
    UIKit.divider(lightBox, 14, 6)
    local sSat = UIKit.slider(lightBox, "Saturation", -1, 0.8, cfg.Saturation, 0.02, "", function(v) cfg.Saturation = v; markManualAndApply() end, { Order = 7 })

    local _, atmoBox = UIKit.insetGroup(page, "Atmosphere, Bloom & Rays", 6)
    local sDens = UIKit.slider(atmoBox, "Atmosphere Density", 0, 0.85, cfg.AtmosphereDensity, 0.02, "", function(v) cfg.AtmosphereDensity = v; markManualAndApply() end, { Order = 1 })
    UIKit.divider(atmoBox, 14, 2)
    local sHaze = UIKit.slider(atmoBox, "Haze", 0, 5, cfg.Haze, 0.1, "", function(v) cfg.Haze = v; markManualAndApply() end, { Order = 3 })
    UIKit.divider(atmoBox, 14, 4)
    local sBloom = UIKit.slider(atmoBox, "Bloom Intensity", 0, 1.5, cfg.BloomIntensity, 0.02, "", function(v) cfg.BloomIntensity = v; markManualAndApply() end, { Order = 5 })
    UIKit.divider(atmoBox, 14, 6)
    local sRays = UIKit.slider(atmoBox, "SunRays Intensity", 0, 0.45, cfg.SunRaysIntensity, 0.01, "", function(v) cfg.SunRaysIntensity = v; markManualAndApply() end, { Order = 7 })
    UIKit.divider(atmoBox, 14, 8)
    UIKit.toggle(atmoBox, "Depth of Field", "Subtle background bokeh (heavier on mobile)", cfg.DepthOfFieldEnabled, function(v) cfg.DepthOfFieldEnabled = v; markManualAndApply() end, { Order = 9 })
    UIKit.divider(atmoBox, 14, 10)
    UIKit.toggle(atmoBox, "Global Shadows", "Disable for flatter, faster mobile rendering", cfg.GlobalShadows, function(v) cfg.GlobalShadows = v; markManualAndApply() end, { Order = 11 })

    local _, envBox = UIKit.insetGroup(page, "Time of Day, FOV & Performance Guards", 7)
    UIKit.toggle(envBox, "Override Clock Time", "Scrub local scene time freely", cfg.UseCustomClock, function(v) cfg.UseCustomClock = v; markManualAndApply() end, { Order = 1 })
    UIKit.divider(envBox, 14, 2)
    UIKit.slider(envBox, "Clock Time (Hours)", 0, 23.9, cfg.ClockTime, 0.1, "h", function(v) cfg.ClockTime = v; cfg.UseCustomClock = true; markManualAndApply() end, { Order = 3 })
    UIKit.divider(envBox, 14, 4)
    UIKit.toggle(envBox, "Auto Day-Cycle Preview", "Smoothly advance local time", cfg.AutoDayCycle, function(v) cfg.AutoDayCycle = v; if v then cfg.UseCustomClock = true end; ConfigStore:NotifyChange("FX.AutoDayCycle") end, { Order = 5 })
    UIKit.divider(envBox, 14, 6)
    UIKit.toggle(envBox, "Adaptive FPS Perf Guard", "Pause Bloom/Rays/DOF if FPS drops low", cfg.PerformanceGuard, function(v) cfg.PerformanceGuard = v; ConfigStore:NotifyChange("FX.PerformanceGuard") end, { Order = 7 })
    UIKit.divider(envBox, 14, 8)
    UIKit.slider(envBox, "Perf Guard Threshold", 15, 50, cfg.PerformanceGuardFPS, 1, " FPS", function(v) cfg.PerformanceGuardFPS = v; ConfigStore:NotifyChange("FX.PerformanceGuardFPS") end, { Order = 9 })
    UIKit.divider(envBox, 14, 10)
    UIKit.toggle(envBox, "Material Reflectance Guard", "Cap overly glossy parts with safe restore", cfg.MaterialGuardEnabled, function(v)
        cfg.MaterialGuardEnabled = v
        local changed = FXEngine:ApplyMaterialGuard()
        Overlay:Notify("Material Guard", v and ("Capped " .. tostring(changed) .. " glossy parts") or "Original reflectance restored", "fx", 2.0)
        ConfigStore:NotifyChange("FX.MaterialGuardEnabled")
    end, { Order = 11 })
    UIKit.divider(envBox, 14, 12)
    UIKit.toggle(envBox, "Override Camera FOV", "Enable custom field of view", cfg.UseCustomFOV, function(v) cfg.UseCustomFOV = v; markManualAndApply() end, { Order = 13 })
    UIKit.divider(envBox, 14, 14)
    UIKit.slider(envBox, "Camera FOV", 55, 95, cfg.FOV, 1, "°", function(v) cfg.FOV = v; cfg.UseCustomFOV = true; markManualAndApply() end, { Order = 15 })

    FXEngine.OnPresetChanged:Connect(function(newId)
        activeBadge.Text = newId
        sExp:Set(cfg.Exposure, false)
        sBright:Set(cfg.Brightness, false)
        sCont:Set(cfg.Contrast, false)
        sSat:Set(cfg.Saturation, false)
        sDens:Set(cfg.AtmosphereDensity, false)
        sHaze:Set(cfg.Haze, false)
        sBloom:Set(cfg.BloomIntensity, false)
        sRays:Set(cfg.SunRaysIntensity, false)
        for pid, refs in pairs(presetCards) do
            local sel = (pid == newId)
            refs.Stroke.Color = sel and HubState.Theme.Accent or HubState.Theme.Stroke
            refs.Stroke.Transparency = sel and 0.35 or 0.89
        end
        rebuildCustomPresets()
    end)

    rebuildCustomPresets()
end

-- PLAYERS & SERVER EXPLORER TAB
function Tabs.buildExplorer(page)
    local t = HubState.Theme

    -- Server Overview Card
    local _, srvBody = UIKit.card(page, { Name = "ServerInfoCard", Order = 1, Padding = 14, Gap = 8 })
    UIKit.label(srvBody, "Server & Experience Overview", { Font = FONTS.Bold, Size = 14.5, Color = t.TextPrimary, Height = 20, Order = 1 })
    local srvInfoLbl = UIKit.label(srvBody, "", { Font = FONTS.Mono, Size = 10.5, Color = t.TextSecondary, AutoSize = Enum.AutomaticSize.Y, Order = 2 })
    local srvBtns = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 3 }, srvBody)
    UIKit.list(srvBtns, 8, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Left)
    UIKit.button(srvBtns, "Scan Workspace", {
        Variant = "Secondary", Width = 128, Order = 1,
        OnClick = function()
            local c = TelemetryEngine:CollectWorkspaceCounts()
            Overlay:ShowTextExport(
                "Workspace Instance Summary",
                c.Sampled and "Sampled first 8,000 descendants for responsiveness." or "Complete Workspace scan.",
                Utils.prettyJson(c, 0)
            )
        end,
    })
    UIKit.button(srvBtns, "Copy Server JSON", {
        Variant = "Secondary", Width = 132, Order = 2,
        OnClick = function()
            Overlay:ShowTextExport("Server Metadata", "Current experience identifiers & population.", Utils.prettyJson(TelemetryEngine:BuildSnapshot(), 0))
        end,
    })
    UIKit.button(srvBtns, "Reset Camera", {
        Variant = "Ghost", Width = 110, Order = 3,
        OnClick = function()
            local cam = Workspace.CurrentCamera
            local char = LocalPlayer.Character
            if cam and char then
                local hum = char:FindFirstChildOfClass("Humanoid")
                if hum then cam.CameraSubject = hum end
            end
            Overlay:Notify("Camera Reset", "Returned camera to local character", "info", 1.6)
        end,
    })

    local function refreshServerText()
        local jobDisp = HubState.Config.Webhook.MaskJobId and Utils.maskMiddle(game.JobId ~= "" and game.JobId or "Studio", 4, 4) or (game.JobId ~= "" and game.JobId or "Studio-Local")
        srvInfoLbl.Text = string.format(
            "Experience : %s\nPlaceId    : %d   •   GameId: %d\nJobId      : %s\nPlayers    : %d / %d   •   Uptime: %s",
            HubState.ExperienceName, game.PlaceId, game.GameId, jobDisp,
            #Players:GetPlayers(), Players.MaxPlayers,
            Utils.formatDuration(os.clock() - HubState.SessionStartClock)
        )
    end

    -- Search + Sort controls
    local filterQuery = ""
    local sortMode = "Name"
    local _, searchTb = UIKit.searchBar(page, "Search player by name, @handle, or UserId...", nil, 2)
    local sortSeg = UIKit.segmented(page, { "Name", "Distance", "Age" }, "Name", nil, { Order = 3, Size = UDim2.new(1, 0, 0, 30) })

    local listContainer = UIKit.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 4,
    }, page)
    UIKit.list(listContainer, 7, Enum.FillDirection.Vertical)

    local function openInspector(plr)
        Overlay:ShowModal(plr.DisplayName .. "  (@" .. plr.Name .. ")", 440, 300, function(body, closeFn)
            local dist = 0
            local lc = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
            local tc = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
            if lc and tc then dist = math.floor((lc.Position - tc.Position).Magnitude + 0.5) end

            local meta = string.format(
                "UserId      : %d\nRole Tag    : %s\nAccount Age : %d days\nTeam        : %s\nDistance    : %d studs\nProfile URL : https://www.roblox.com/users/%d/profile",
                plr.UserId, Utils.getRoleForUser(plr.Name), plr.AccountAge or 0,
                plr.Team and plr.Team.Name or "None", dist, plr.UserId
            )
            UIKit.label(body, meta, { Font = FONTS.Mono, Size = 11, Color = HubState.Theme.TextSecondary, AutoSize = Enum.AutomaticSize.Y, Order = 1, ZIndex = 165 })

            local row = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 36), LayoutOrder = 2, ZIndex = 164 }, body)
            UIKit.list(row, 8, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Left)
            UIKit.button(row, "Spectate View", {
                Variant = "Primary", Width = 116, ZIndex = 165,
                OnClick = function()
                    local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
                    if hum and Workspace.CurrentCamera then
                        Workspace.CurrentCamera.CameraSubject = hum
                        Overlay:Notify("Spectating", "@" .. plr.Name .. " (use Reset Camera to return)", "info", 2.4)
                    end
                    closeFn()
                end,
            })
            UIKit.button(row, "Log to Webhook", {
                Variant = "Secondary", Width = 122, ZIndex = 165,
                OnClick = function()
                    WebhookEngine:QueueEvent("ManualNote", {
                        title = "◎  Player Inspection Note",
                        message = string.format("Inspected **%s** (`@%s`, %d days old, distance %d studs).", plr.DisplayName, plr.Name, plr.AccountAge or 0, dist),
                    }, { Force = true, BypassDedupe = true })
                    closeFn()
                end,
            })
            UIKit.button(row, "Copy JSON", {
                Variant = "Ghost", Width = 92, ZIndex = 165,
                OnClick = function()
                    Overlay:ShowTextExport("Player Metadata", "@" .. plr.Name, Utils.prettyJson({
                        name = plr.Name, displayName = plr.DisplayName, userId = plr.UserId,
                        accountAgeDays = plr.AccountAge, team = plr.Team and plr.Team.Name or "None",
                    }, 0))
                end,
            })
        end)
    end

    local function rebuildPlayers()
        refreshServerText()
        for _, ch in ipairs(listContainer:GetChildren()) do
            if ch:IsA("GuiObject") then ch:Destroy() end
        end
        local q = string.lower(filterQuery)
        local plrs = {}
        local lc = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        for _, p in ipairs(Players:GetPlayers()) do
            local hay = string.lower(p.Name .. " " .. p.DisplayName .. " " .. tostring(p.UserId))
            if q == "" or string.find(hay, q, 1, true) then
                local dist = 0
                local tc = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
                if lc and tc then dist = (lc.Position - tc.Position).Magnitude end
                table.insert(plrs, { Player = p, Distance = dist })
            end
        end
        table.sort(plrs, function(a, b)
            if sortMode == "Distance" then return a.Distance < b.Distance end
            if sortMode == "Age" then return (a.Player.AccountAge or 0) > (b.Player.AccountAge or 0) end
            return string.lower(a.Player.DisplayName) < string.lower(b.Player.DisplayName)
        end)

        for i, rec in ipairs(plrs) do
            local p = rec.Player
            local rowBtn = UIKit.new("TextButton", {
                BackgroundColor3 = HubState.Theme.CardBg,
                BackgroundTransparency = 0.14,
                BorderSizePixel = 0,
                Text = "",
                AutoButtonColor = false,
                Size = UDim2.new(1, 0, 0, 56),
                LayoutOrder = i,
            }, listContainer)
            UIKit.corner(rowBtn, 12)
            UIKit.stroke(rowBtn, HubState.Theme.Stroke, 0.90, 1)
            UIKit.padding(rowBtn, 0, 12, 0, 10)

            local thumb = UIKit.new("ImageLabel", {
                BackgroundColor3 = HubState.Theme.ElevatedBg,
                BorderSizePixel = 0,
                Size = UDim2.fromOffset(38, 38),
                AnchorPoint = Vector2.new(0, 0.5),
                Position = UDim2.new(0, 0, 0.5, 0),
                Image = "",
            }, rowBtn)
            UIKit.corner(thumb, 999)
            task.spawn(function()
                local ok, url = pcall(function()
                    return Players:GetUserThumbnailAsync(p.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
                end)
                if ok and thumb and thumb.Parent then thumb.Image = url end
            end)

            local tag = p == LocalPlayer and "YOU" or Utils.getRoleForUser(p.Name)
            UIKit.label(rowBtn, p.DisplayName, { Font = FONTS.SemiBold, Size = 12.5, Color = HubState.Theme.TextPrimary, FrameSize = UDim2.new(1, -150, 0, 18), Position = UDim2.fromOffset(48, 9) })
            UIKit.label(rowBtn, string.format("@%s  •  %d studs  •  %dd", p.Name, math.floor(rec.Distance + 0.5), p.AccountAge or 0), {
                Font = FONTS.Regular, Size = 10.5, Color = HubState.Theme.TextSecondary, FrameSize = UDim2.new(1, -150, 0, 16), Position = UDim2.fromOffset(48, 28),
            })
            local b = UIKit.badge(rowBtn, tag, p == LocalPlayer and HubState.Theme.Accent or HubState.Theme.Neutral, { Height = 20 })
            b.AnchorPoint = Vector2.new(1, 0.5)
            b.Position = UDim2.new(1, 0, 0.5, 0)

            rowBtn.MouseButton1Click:Connect(function()
                openInspector(p)
            end)
        end
    end

    searchTb:GetPropertyChangedSignal("Text"):Connect(function()
        filterQuery = searchTb.Text
        rebuildPlayers()
    end)
    sortSeg.Frame:GetChildren()
    -- Bind sort mode cleanly via refresh hook
    local origSortFrame = sortSeg.Frame
    for _, ch in ipairs(origSortFrame:GetChildren()) do
        if ch:IsA("TextButton") then
            ch.MouseButton1Click:Connect(function()
                sortMode = ch.Text
                rebuildPlayers()
            end)
        end
    end

    HubState.Janitor:Add(Players.PlayerAdded:Connect(function() task.wait(0.2); rebuildPlayers() end))
    HubState.Janitor:Add(Players.PlayerRemoving:Connect(function() task.wait(0.1); rebuildPlayers() end))
    rebuildPlayers()
end

-- TOOLS, MILESTONES & SCRATCHPAD TAB
function Tabs.buildTools(page)
    local t = HubState.Theme

    -- Camera & Showcase Tools
    local _, camBox = UIKit.insetGroup(page, "Camera, HUD & Showcase", 1)
    UIKit.toggle(camBox, "Floating Telemetry Chip", "Compact top pill showing FPS / Ping / Altitude", HubState.Config.Telemetry.ShowHudChip, function(v)
        HubState.Config.Telemetry.ShowHudChip = v
        ConfigStore:NotifyChange("Telemetry.ShowHudChip")
        HudChip:Update(TelemetryEngine.CurrentFPS, TelemetryEngine.CurrentPing, TelemetryEngine:GetAltitude())
    end, { Order = 1 })
    UIKit.divider(camBox, 14, 2)
    UIKit.toggle(camBox, "Show Altitude in HUD Chip", "Display Y elevation (great for mountain maps)", HubState.Config.Telemetry.ShowAltitude, function(v)
        HubState.Config.Telemetry.ShowAltitude = v
        ConfigStore:NotifyChange("Telemetry.ShowAltitude")
    end, { Order = 3 })
    UIKit.divider(camBox, 14, 4)
    local chipPosRow = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 48), LayoutOrder = 5 }, camBox)
    UIKit.padding(chipPosRow, 8, 14, 8, 14)
    UIKit.segmented(chipPosRow, { "TopLeft", "TopRight", "BottomLeft" }, HubState.Config.Telemetry.HudChipPosition, function(p)
        HubState.Config.Telemetry.HudChipPosition = p
        ConfigStore:NotifyChange("Telemetry.HudChipPosition")
        HudChip:Update(TelemetryEngine.CurrentFPS, TelemetryEngine.CurrentPing, TelemetryEngine:GetAltitude())
    end, { Size = UDim2.fromScale(1, 1), FontSize = 10.5 })
    UIKit.divider(camBox, 14, 6)
    local shotRow = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 48), LayoutOrder = 7 }, camBox)
    UIKit.padding(shotRow, 7, 14, 7, 14)
    UIKit.button(shotRow, "Screenshot Hide Mode (Press H to restore)", {
        Variant = "Secondary", Size = UDim2.new(1, 0, 0, 34),
        OnClick = function()
            HubState.IsScreenshotHidden = true
            HubShell:SetOpen(false)
            StandaloneToggle:ApplyAppearance()
            HudChip:Update(0, 0, 0)
        end,
    })

    -- Milestone & Streak Tracker (auto-hooks into WebhookEngine)
    local _, mileBody = UIKit.card(page, { Name = "MilestoneTracker", Order = 2, Padding = 14, Gap = 10 })
    UIKit.label(mileBody, "Milestone & Streak Tracker", { Font = FONTS.Bold, Size = 14, Color = t.TextPrimary, Height = 20, Order = 1 })
    local mGrid = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 68), LayoutOrder = 2 }, mileBody)
    UIKit.new("UIGridLayout", { CellSize = UDim2.new(0.333, -6, 0, 64), CellPadding = UDim2.fromOffset(8, 6), SortOrder = Enum.SortOrder.LayoutOrder }, mGrid)
    local lvTile = UIKit.statTile(mGrid, "Level", tostring(HubState.Config.Milestones.Level), "Auto alert step " .. tostring(HubState.Config.Webhook.LevelMilestoneStep), 1)
    local stTile = UIKit.statTile(mGrid, "Streak", tostring(HubState.Config.Milestones.Streak) .. "x", "Best: " .. tostring(HubState.Config.Milestones.BestStreak) .. "x", 2)
    local cpTile = UIKit.statTile(mGrid, "Checkpoints", tostring(HubState.Config.Milestones.Checkpoints), "Summit progress", 3)

    local function syncTiles()
        local ms = HubState.Config.Milestones
        lvTile:SetValue(tostring(ms.Level))
        stTile:SetValue(tostring(ms.Streak) .. "x", "Best: " .. tostring(ms.BestStreak) .. "x")
        cpTile:SetValue(tostring(ms.Checkpoints))
    end

    local mBtns = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 3 }, mileBody)
    UIKit.list(mBtns, 8, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Left)
    UIKit.button(mBtns, "+1 Level", {
        Variant = "Primary", Width = 96, Order = 1,
        OnClick = function()
            local ms = HubState.Config.Milestones
            ms.Level = ms.Level + 1
            syncTiles()
            ConfigStore:NotifyChange("Milestones.Level")
            local step = math.max(1, HubState.Config.Webhook.LevelMilestoneStep or 5)
            if ms.Level % step == 0 then
                WebhookEngine:QueueEvent("LevelUp", { level = ms.Level })
            end
        end,
    })
    UIKit.button(mBtns, "+1 Streak", {
        Variant = "Secondary", Width = 98, Order = 2,
        OnClick = function()
            local ms = HubState.Config.Milestones
            ms.Streak = ms.Streak + 1
            if ms.Streak > ms.BestStreak then ms.BestStreak = ms.Streak end
            syncTiles()
            ConfigStore:NotifyChange("Milestones.Streak")
            for _, target in ipairs(HubState.Config.Webhook.StreakMilestones or { 3, 5, 10, 25, 50, 100 }) do
                if ms.Streak == target then
                    WebhookEngine:QueueEvent("StreakMilestone", { streak = ms.Streak })
                    break
                end
            end
        end,
    })
    UIKit.button(mBtns, "+1 Checkpoint", {
        Variant = "Secondary", Width = 114, Order = 3,
        OnClick = function()
            local ms = HubState.Config.Milestones
            ms.Checkpoints = ms.Checkpoints + 1
            syncTiles()
            ConfigStore:NotifyChange("Milestones.Checkpoints")
            WebhookEngine:QueueEvent("Checkpoint", { checkpoints = ms.Checkpoints })
        end,
    })
    UIKit.button(mBtns, "Reset Streak", {
        Variant = "Ghost", Width = 96, Order = 4,
        OnClick = function()
            HubState.Config.Milestones.Streak = 0
            syncTiles()
            ConfigStore:NotifyChange("Milestones.Streak")
        end,
    })

    -- Personal Session Scratchpad / Notes
    local _, noteBody = UIKit.card(page, { Name = "SessionNotes", Order = 3, Padding = 14, Gap = 8 })
    UIKit.label(noteBody, "Session Notes & Scratchpad", { Font = FONTS.Bold, Size = 14, Color = t.TextPrimary, Height = 20, Order = 1 })
    local _, noteInput = UIKit.textInput(noteBody, "Add a reminder, bug note, or checkpoint coord note...", "", { Order = 2 })
    local notesList = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 4 }, noteBody)
    UIKit.list(notesList, 6, Enum.FillDirection.Vertical)

    local function rebuildNotes()
        for _, ch in ipairs(notesList:GetChildren()) do
            if ch:IsA("GuiObject") then ch:Destroy() end
        end
        local notes = HubState.Config.Notes
        for i = #notes, 1, -1 do
            local n = notes[i]
            local row = UIKit.new("Frame", {
                BackgroundColor3 = HubState.Theme.InputBg,
                BackgroundTransparency = 0.25,
                BorderSizePixel = 0,
                Size = UDim2.new(1, 0, 0, 42),
                LayoutOrder = (#notes - i) + 1,
            }, notesList)
            UIKit.corner(row, 10)
            UIKit.padding(row, 0, 8, 0, 12)
            UIKit.label(row, n.Text, { Font = FONTS.Regular, Size = 12, Color = HubState.Theme.TextPrimary, FrameSize = UDim2.new(1, -124, 0, 20), Position = UDim2.fromOffset(0, 4) })
            UIKit.label(row, n.Time or "", { Font = FONTS.Mono, Size = 9.5, Color = HubState.Theme.TextTertiary, FrameSize = UDim2.new(1, -124, 0, 14), Position = UDim2.fromOffset(0, 24) })
            local acts = UIKit.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(118, 28) }, row)
            UIKit.list(acts, 5, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right)
            UIKit.button(acts, "Send", { Variant = "Secondary", Width = 54, Height = 26, FontSize = 10.5, OnClick = function() WebhookEngine:QueueEvent("ManualNote", { title = "≡  Session Note", message = n.Text }, { Force = true, BypassDedupe = true }) end })
            UIKit.button(acts, "×", { Variant = "Destructive", Width = 34, Height = 26, FontSize = 12, OnClick = function() table.remove(notes, i); ConfigStore:NotifyChange("Notes"); rebuildNotes() end })
        end
        if #notes == 0 then
            UIKit.label(notesList, "No notes yet.", { Font = FONTS.Regular, Size = 11.5, Color = HubState.Theme.TextTertiary, Height = 24 })
        end
    end

    UIKit.button(noteBody, "Add Note", {
        Variant = "Primary", Width = 100, Order = 3,
        OnClick = function()
            if #noteInput.Text == 0 then return end
            table.insert(HubState.Config.Notes, { Text = noteInput.Text, Time = Utils.localTimestamp(os.time()) })
            noteInput.Text = ""
            ConfigStore:NotifyChange("Notes")
            rebuildNotes()
        end,
    })
    rebuildNotes()
end

-- DEVELOPER LOG CONSOLE TAB
function Tabs.buildLogs(page)
    local t = HubState.Theme
    local levelFilter = "ALL"
    local searchText = ""

    local _, topBody = UIKit.card(page, { Name = "LogsToolbar", Order = 1, Padding = 12, Gap = 8 })
    local ctrlRow = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 32), LayoutOrder = 1 }, topBody)
    UIKit.list(ctrlRow, 8, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Left)
    local pauseBtn
    pauseBtn = UIKit.button(ctrlRow, "Pause", {
        Variant = "Secondary", Width = 80, Height = 30, Order = 1,
        OnClick = function()
            Logger.Paused = not Logger.Paused
            pauseBtn.Text = Logger.Paused and "Resume" or "Pause"
        end,
    })
    UIKit.button(ctrlRow, "Clear", { Variant = "Destructive", Width = 78, Height = 30, Order = 2, OnClick = function() Logger:Clear() end })
    UIKit.button(ctrlRow, "Export Logs", {
        Variant = "Primary", Width = 106, Height = 30, Order = 3,
        OnClick = function()
            local lines = {}
            for _, e in ipairs(Logger.Buffer:GetAll()) do
                table.insert(lines, string.format("[%s] [%s] [%s] %s", e.TimeText, e.Level, e.Source, e.Message))
            end
            Overlay:ShowTextExport("AkioHub Console Logs", tostring(#lines) .. " buffered entries.", table.concat(lines, "\n"))
        end,
    })

    local _, searchTb = UIKit.searchBar(topBody, "Filter console logs...", nil, 2)
    UIKit.segmented(topBody, { "ALL", "INFO", "WEBHOOK", "FX", "WARN", "ERROR" }, "ALL", function(lv)
        levelFilter = lv
    end, { Order = 3, Size = UDim2.new(1, 0, 0, 30), FontSize = 9.5 })

    local _, optBox = UIKit.insetGroup(page, "Engine Log Hook", 2)
    UIKit.toggle(optBox, "Mirror Roblox LogService Output", "Capture client warnings & errors inside Console", HubState.Config.Telemetry.CaptureLogService, function(v)
        HubState.Config.Telemetry.CaptureLogService = v
        ConfigStore:NotifyChange("Telemetry.CaptureLogService")
    end, { Order = 1 })

    local _, logBody = UIKit.card(page, { Name = "LogListCard", Order = 3, Padding = 10, Gap = 4 })
    local listWrap = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y }, logBody)
    UIKit.list(listWrap, 4, Enum.FillDirection.Vertical)

    local function rebuildLogs()
        for _, ch in ipairs(listWrap:GetChildren()) do
            if ch:IsA("GuiObject") then ch:Destroy() end
        end
        local all = Logger.Buffer:GetAll()
        local q = string.lower(searchText)
        local count = 0
        for i = #all, 1, -1 do
            local e = all[i]
            local matchLvl = (levelFilter == "ALL") or (e.Level == levelFilter)
            local matchQ = q == "" or string.find(string.lower(e.Source .. " " .. e.Message), q, 1, true)
            if matchLvl and matchQ then
                count = count + 1
                if count > 80 then break end
                local col = HubState.Theme.TextSecondary
                if e.Level == "ERROR" then col = HubState.Theme.Danger
                elseif e.Level == "WARN" then col = HubState.Theme.Warning
                elseif e.Level == "WEBHOOK" then col = HubState.Theme.Info
                elseif e.Level == "FX" then col = HubState.Theme.Accent end
                local row = UIKit.new("Frame", {
                    BackgroundColor3 = HubState.Theme.InputBg,
                    BackgroundTransparency = 0.35,
                    BorderSizePixel = 0,
                    Size = UDim2.new(1, 0, 0, 26),
                    LayoutOrder = count,
                }, listWrap)
                UIKit.corner(row, 6)
                UIKit.padding(row, 0, 8, 0, 8)
                UIKit.label(row, string.format("%s  %-7s  [%s] %s", e.TimeText, e.Level, e.Source, e.Message), {
                    Font = FONTS.Mono, Size = 10, Color = col, FrameSize = UDim2.fromScale(1, 1),
                })
            end
        end
        if count == 0 then
            UIKit.label(listWrap, "No matching log entries.", { Font = FONTS.Regular, Size = 11.5, Color = HubState.Theme.TextTertiary, Height = 26 })
        end
    end

    searchTb:GetPropertyChangedSignal("Text"):Connect(function()
        searchText = searchTb.Text
        rebuildLogs()
    end)
    Logger.OnAdded:Connect(rebuildLogs)
    rebuildLogs()
end

-- SETTINGS, STANDALONE HUB BUTTON, PROFILES & DIAGNOSTICS TAB
function Tabs.buildSettings(page, rebuildCallback, destroyCallback)
    local t = HubState.Theme
    local uiCfg = HubState.Config.UI
    local btnCfg = HubState.Config.HubButton

    -- Standalone Floating Hub Button Controls
    local _, hbBox = UIKit.insetGroup(page, "Standalone Hub Button (Separated ScreenGui)", 1)
    UIKit.toggle(hbBox, "Show Floating Hub Button", "Independent toggle pill outside main panel", btnCfg.Visible, function(v)
        btnCfg.Visible = v; ConfigStore:NotifyChange("HubButton.Visible"); StandaloneToggle:ApplyAppearance()
    end, { Order = 1 })
    UIKit.divider(hbBox, 14, 2)
    UIKit.toggle(hbBox, "Show Text Label (Capsule)", "Display 'Hub' alongside the AkioHub icon", btnCfg.ShowLabel, function(v)
        btnCfg.ShowLabel = v; ConfigStore:NotifyChange("HubButton.ShowLabel"); StandaloneToggle:ApplyAppearance()
    end, { Order = 3 })
    UIKit.divider(hbBox, 14, 4)
    UIKit.toggle(hbBox, "Magnetic Edge Snap", "Snap neatly to left/right screen edge on release", btnCfg.EdgeSnap, function(v)
        btnCfg.EdgeSnap = v; ConfigStore:NotifyChange("HubButton.EdgeSnap")
    end, { Order = 5 })
    UIKit.divider(hbBox, 14, 6)
    UIKit.toggle(hbBox, "Lock Position", "Prevent accidental drag movement", btnCfg.LockPosition, function(v)
        btnCfg.LockPosition = v; ConfigStore:NotifyChange("HubButton.LockPosition")
    end, { Order = 7 })
    UIKit.divider(hbBox, 14, 8)
    UIKit.toggle(hbBox, "Double-Tap to Toggle", "Require two taps to open/close Hub", btnCfg.DoubleTapToToggle, function(v)
        btnCfg.DoubleTapToToggle = v; ConfigStore:NotifyChange("HubButton.DoubleTapToToggle")
    end, { Order = 9 })
    UIKit.divider(hbBox, 14, 10)
    UIKit.slider(hbBox, "Button Size", 42, 68, btnCfg.Size, 1, "px", function(v)
        btnCfg.Size = v; ConfigStore:NotifyChange("HubButton.Size"); StandaloneToggle:ApplyAppearance()
    end, { Order = 11 })
    UIKit.divider(hbBox, 14, 12)
    UIKit.slider(hbBox, "Idle Opacity", 0.35, 1.0, btnCfg.IdleOpacity, 0.05, "", function(v)
        btnCfg.IdleOpacity = v; ConfigStore:NotifyChange("HubButton.IdleOpacity"); StandaloneToggle:ApplyAppearance()
    end, { Order = 13 })
    UIKit.divider(hbBox, 14, 14)
    local styleRow = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 48), LayoutOrder = 15 }, hbBox)
    UIKit.padding(styleRow, 8, 14, 8, 14)
    UIKit.segmented(styleRow, { "Capsule", "Square" }, btnCfg.Style, function(s)
        btnCfg.Style = s; ConfigStore:NotifyChange("HubButton.Style"); StandaloneToggle:ApplyAppearance()
    end, { Size = UDim2.fromScale(1, 1) })
    UIKit.divider(hbBox, 14, 16)
    local resetPosRow = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 48), LayoutOrder = 17 }, hbBox)
    UIKit.padding(resetPosRow, 7, 14, 7, 14)
    UIKit.button(resetPosRow, "Reset Hub Button Position", {
        Variant = "Secondary", Size = UDim2.new(1, 0, 0, 34),
        OnClick = function() StandaloneToggle:ResetPosition() end,
    })

    -- Appearance & iOS Glassmorphism
    local _, appBox = UIKit.insetGroup(page, "Appearance & Glassmorphism", 2)
    local themeRow = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 50), LayoutOrder = 1 }, appBox)
    UIKit.padding(themeRow, 9, 14, 9, 14)
    UIKit.segmented(themeRow, { "Obsidian", "Titanium", "Midnight", "Graphite" }, uiCfg.Theme, function(th)
        uiCfg.Theme = th
        HubState.Theme = resolveActiveTheme()
        ConfigStore:NotifyChange("UI.Theme")
        if rebuildCallback then rebuildCallback() end
    end, { Size = UDim2.fromScale(1, 1), FontSize = 10.5 })
    UIKit.divider(appBox, 14, 2)
    local accentRow = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 48), LayoutOrder = 3 }, appBox)
    UIKit.padding(accentRow, 8, 14, 8, 14)
    UIKit.segmented(accentRow, { "Monochrome", "iOS Blue", "iOS Green", "Warm Silver" }, uiCfg.AccentMode, function(am)
        uiCfg.AccentMode = am
        HubState.Theme = resolveActiveTheme()
        ConfigStore:NotifyChange("UI.AccentMode")
        if rebuildCallback then rebuildCallback() end
    end, { Size = UDim2.fromScale(1, 1), FontSize = 10 })
    UIKit.divider(appBox, 14, 4)
    UIKit.slider(appBox, "Glass Translucency", 0.04, 0.34, uiCfg.GlassOpacity, 0.02, "", function(v)
        uiCfg.GlassOpacity = v
        if HubShell.Window then HubShell.Window.BackgroundTransparency = v end
        ConfigStore:NotifyChange("UI.GlassOpacity")
    end, { Order = 5 })
    UIKit.divider(appBox, 14, 6)
    UIKit.toggle(appBox, "Backdrop Blur Effect", "Frosted blur behind open window", uiCfg.BackdropBlur, function(v)
        uiCfg.BackdropBlur = v; HubShell:SyncBlur(); ConfigStore:NotifyChange("UI.BackdropBlur")
    end, { Order = 7 })
    UIKit.divider(appBox, 14, 8)
    UIKit.slider(appBox, "Blur Radius", 4, 24, uiCfg.BlurSize, 1, "px", function(v)
        uiCfg.BlurSize = v; HubShell:SyncBlur(); ConfigStore:NotifyChange("UI.BlurSize")
    end, { Order = 9 })
    UIKit.divider(appBox, 14, 10)
    UIKit.slider(appBox, "Window Scale", 0.75, 1.20, uiCfg.WindowScale, 0.05, "x", function(v)
        uiCfg.WindowScale = v; HubShell:UpdateResponsiveLayout(); ConfigStore:NotifyChange("UI.WindowScale")
    end, { Order = 11 })
    UIKit.divider(appBox, 14, 12)
    local animRow = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 48), LayoutOrder = 13 }, appBox)
    UIKit.padding(animRow, 8, 14, 8, 14)
    UIKit.segmented(animRow, { "Smooth", "Snappy", "Reduced" }, uiCfg.AnimationMode, function(m)
        uiCfg.AnimationMode = m; ConfigStore:NotifyChange("UI.AnimationMode")
    end, { Size = UDim2.fromScale(1, 1) })

    -- Profiles, Export/Import & Diagnostics
    local _, profBody = UIKit.card(page, { Name = "ProfilesCard", Order = 3, Padding = 14, Gap = 8 })
    UIKit.label(profBody, "Configuration & Diagnostics", { Font = FONTS.Bold, Size = 14, Color = t.TextPrimary, Height = 20, Order = 1 })
    local pRow = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 36), LayoutOrder = 2 }, profBody)
    UIKit.list(pRow, 8, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Left)
    UIKit.button(pRow, "Export Config", {
        Variant = "Primary", Width = 116, Order = 1,
        OnClick = function()
            Overlay:ShowTextExport("Export AkioHub Config JSON", "Save this backup to restore all settings later.", ConfigStore:ExportJson())
        end,
    })
    UIKit.button(pRow, "Import Config", {
        Variant = "Secondary", Width = 116, Order = 2,
        OnClick = function()
            Overlay:ShowModal("Import Config JSON", 520, 340, function(body, closeFn)
                local _, tb = UIKit.textInput(body, "Paste AkioHub JSON configuration here...", "", { MultiLine = true, Mono = true, Size = UDim2.new(1, 0, 0, 210), Order = 1 })
                UIKit.button(body, "Validate & Apply", {
                    Variant = "Primary", Size = UDim2.new(1, 0, 0, 36), Order = 2, ZIndex = 165,
                    OnClick = function()
                        local ok, err = ConfigStore:ImportJson(tb.Text)
                        if ok then
                            HubState.Config = ConfigStore.Data
                            HubState.Theme = resolveActiveTheme()
                            Overlay:Notify("Config Imported", "Reloading interface...", "success", 2.0)
                            closeFn()
                            if rebuildCallback then rebuildCallback() end
                        else
                            Overlay:Notify("Invalid JSON", tostring(err), "error", 2.6)
                        end
                    end,
                })
            end)
        end,
    })
    UIKit.button(pRow, "Diagnostics", {
        Variant = "Secondary", Width = 104, Order = 3,
        OnClick = function()
            local diag = {
                meta = HUB_META,
                device = HubState.DeviceTier,
                role = HubState.UserRole,
                janitorConnections = HubState.Janitor:Count(),
                signalCounts = {
                    ConfigChanged = ConfigStore.OnChanged:Count(),
                    WebhookUpdated = WebhookEngine.OnUpdated:Count(),
                    TelemetrySample = TelemetryEngine.OnSample:Count(),
                },
                webhookMetrics = WebhookEngine.Metrics,
                telemetry = TelemetryEngine:BuildSnapshot(),
            }
            Overlay:ShowTextExport("AkioHub Diagnostics Report", "Health & lifecycle snapshot.", Utils.prettyJson(diag, 0))
        end,
    })

    local dRow = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 36), LayoutOrder = 3 }, profBody)
    UIKit.list(dRow, 8, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Left)
    UIKit.button(dRow, "Factory Reset", {
        Variant = "Destructive", Width = 116, Order = 1,
        OnClick = function()
            Overlay:Confirm("Factory Reset?", "All custom presets, notes, and webhook preferences will reset to AkioHub v6.0 defaults.", "Reset", function()
                ConfigStore:Reset()
                HubState.Config = ConfigStore.Data
                HubState.Theme = resolveActiveTheme()
                FXEngine:RestoreOriginal()
                if rebuildCallback then rebuildCallback() end
            end, true)
        end,
    })
    UIKit.button(dRow, "Unload AkioHub", {
        Variant = "Destructive", Width = 128, Order = 2,
        OnClick = function()
            Overlay:Confirm("Unload AkioHub?", "This removes every GUI, restores original game lighting, and disconnects all listeners cleanly.", "Unload", function()
                if destroyCallback then destroyCallback() end
            end, true)
        end,
    })

    -- Version & Keyboard Shortcuts Reference Card
    local _, aboutBody = UIKit.card(page, { Name = "AboutCard", Order = 4, Padding = 14, Gap = 4 })
    UIKit.label(aboutBody, HUB_META.Name .. "  v" .. HUB_META.Version .. "  (" .. HUB_META.Edition .. ")", { Font = FONTS.Bold, Size = 13, Color = t.TextPrimary, Height = 18 })
    UIKit.label(aboutBody, "Build " .. HUB_META.Build .. "  •  By " .. HUB_META.Author .. "  •  Shortcuts: RightShift (Toggle) • Ctrl+K (Spotlight) • H (Screenshot Hide)", {
        Font = FONTS.Regular, Size = 10.5, Color = t.TextTertiary, AutoSize = Enum.AutomaticSize.Y,
    })
end

-- ============================================================================
-- SECTION 15: APPLICATION BOOTSTRAP, KEYBINDS & PUBLIC API
-- ============================================================================
local AkioHubApp = {}

function AkioHubApp:RegisterSpotlight()
    Spotlight:ClearCommands()
    for _, spec in ipairs(HubShell.NavSpec) do
        Spotlight:RegisterCommand("Go to " .. spec.Label, "Tab", spec.Glyph, function()
            HubShell:SetOpen(true)
            HubShell:SwitchTab(spec.Id)
        end)
    end
    for _, p in ipairs(FXEngine:GetPresetList()) do
        Spotlight:RegisterCommand("FX Preset: " .. p.Name, "Visual", "◐", function()
            FXEngine:ApplyPreset(p.Id)
        end)
    end
    Spotlight:RegisterCommand("Send Test Webhook", "Webhook", "↗", function()
        WebhookEngine:QueueEvent("ManualNote", { title = "◈  Spotlight Test", message = "Dispatched via Ctrl+K Spotlight." }, { Force = true, BypassDedupe = true })
    end)
    Spotlight:RegisterCommand("Toggle Quiet Mode", "Webhook", "●", function()
        HubState.Config.Webhook.QuietMode = not HubState.Config.Webhook.QuietMode
        ConfigStore:NotifyChange("Webhook.QuietMode")
        Overlay:Notify("Quiet Mode", HubState.Config.Webhook.QuietMode and "Enabled" or "Disabled", "webhook", 1.8)
    end)
    Spotlight:RegisterCommand("Flush Webhook Queue", "Webhook", "⚡", function()
        WebhookEngine:FlushNow()
    end)
    Spotlight:RegisterCommand("Reset Hub Button Position", "Hub", "◎", function()
        StandaloneToggle:ResetPosition()
    end)
    Spotlight:RegisterCommand("Reset Window Center", "Hub", "⌂", function()
        HubShell:ResetWindowPosition()
    end)
    Spotlight:RegisterCommand("Export Config JSON", "Config", "≡", function()
        Overlay:ShowTextExport("Export Config JSON", "Backup JSON", ConfigStore:ExportJson())
    end)
end

function AkioHubApp:BuildAllPages()
    local rebuildFn = function()
        self:ReloadTheme()
    end
    local destroyFn = function()
        self:Destroy()
    end

    Tabs.buildDashboard(HubShell.Pages["Dashboard"])
    Tabs.buildWebhook(HubShell.Pages["Webhook"])
    Tabs.buildVisualFX(HubShell.Pages["VisualFX"])
    Tabs.buildExplorer(HubShell.Pages["Explorer"])
    Tabs.buildTools(HubShell.Pages["Tools"])
    Tabs.buildLogs(HubShell.Pages["Logs"])
    Tabs.buildSettings(HubShell.Pages["Settings"], rebuildFn, destroyFn)
end

function AkioHubApp:ReloadTheme()
    local lastTab = HubState.CurrentTab
    local wasOpen = HubState.IsOpen
    for _, name in ipairs({ HUB_META.WindowGuiName, HUB_META.ToggleGuiName, HUB_META.OverlayGuiName }) do
        local old = PlayerGui:FindFirstChild(name)
        if old then old:Destroy() end
    end
    Overlay:Init()
    HudChip:Init()
    StandaloneToggle:Init(function() HubShell:Toggle() end)
    HubShell:Init()
    self:BuildAllPages()
    HubShell:SwitchTab(lastTab or "Dashboard")
    HubShell:SetOpen(wasOpen)
    self:RegisterSpotlight()
end

function AkioHubApp:Start()
    Logger:Info("BOOT", "Initializing " .. HUB_META.Name .. " v" .. HUB_META.Version .. " (" .. HubState.DeviceTier .. ")")
    FXEngine:BackupOriginals()
    task.spawn(function()
        HubState.ExperienceName = Utils.getExperienceName()
    end)

    -- Ensure stale tagged effects from previous crashes are cleaned cleanly
    for _, name in ipairs({ HUB_META.WindowGuiName, HUB_META.ToggleGuiName, HUB_META.OverlayGuiName }) do
        local old = PlayerGui:FindFirstChild(name)
        if old then old:Destroy() end
    end

    Overlay:Init()
    HudChip:Init()
    StandaloneToggle:Init(function() HubShell:Toggle() end)
    HubShell:Init()
    self:BuildAllPages()
    self:RegisterSpotlight()

    -- Re-apply saved FX preset safely if not Original
    if HubState.Config.FX.ActivePreset and HubState.Config.FX.ActivePreset ~= "Original" then
        task.defer(function()
            FXEngine:ApplyCurrentSliders()
        end)
    end

    -- Runtime loop (Heartbeat)
    HubState.Janitor:Add(RunService.Heartbeat:Connect(function(dt)
        TelemetryEngine:Step(dt)
        FXEngine:Step(dt, TelemetryEngine.CurrentFPS)
        HudChip:Update(TelemetryEngine.CurrentFPS, TelemetryEngine.CurrentPing, TelemetryEngine:GetAltitude())
        StandaloneToggle:ApplyAppearance()
    end))

    -- Keyboard Shortcuts
    HubState.Janitor:Add(UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if gameProcessed then return end
        local key = input.KeyCode
        if key == Enum.KeyCode.RightShift then
            HubState.IsScreenshotHidden = false
            HubShell:Toggle()
        elseif key == Enum.KeyCode.K and (UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)) then
            if HubState.IsScreenshotHidden then HubState.IsScreenshotHidden = false; HubShell:SetOpen(true) end
            Spotlight:Open()
        elseif key == Enum.KeyCode.H then
            HubState.IsScreenshotHidden = not HubState.IsScreenshotHidden
            HubShell:SetOpen(not HubState.IsScreenshotHidden)
            StandaloneToggle:ApplyAppearance()
            HudChip:Update(TelemetryEngine.CurrentFPS, TelemetryEngine.CurrentPing, TelemetryEngine:GetAltitude())
        end
    end))

    -- Optional LogService mirror
    HubState.Janitor:Add(LogService.MessageOut:Connect(function(msg, msgType)
        if not HubState.Config.Telemetry.CaptureLogService then return end
        if string.find(msg, "^%[AkioHub") then return end
        local lvl = "INFO"
        if msgType == Enum.MessageType.MessageWarning then lvl = "WARN"
        elseif msgType == Enum.MessageType.MessageError then lvl = "ERROR" end
        Logger:Push(lvl, "ROBLOX", Utils.truncate(msg, 180))
    end))

    -- Optional player join/leave webhook triggers
    HubState.Janitor:Add(Players.PlayerAdded:Connect(function(plr)
        if HubState.Config.Webhook.Triggers.PlayerJoin then
            WebhookEngine:QueueEvent("PlayerJoin", {
                playerName = plr.Name,
                displayName = plr.DisplayName,
                userId = plr.UserId,
                message = string.format("**%s** (`@%s`) joined the server.", plr.DisplayName, plr.Name),
            })
        end
    end))
    HubState.Janitor:Add(Players.PlayerRemoving:Connect(function(plr)
        if HubState.Config.Webhook.Triggers.PlayerLeave then
            WebhookEngine:QueueEvent("PlayerLeave", {
                playerName = plr.Name,
                displayName = plr.DisplayName,
                userId = plr.UserId,
                message = string.format("**%s** (`@%s`) left the server.", plr.DisplayName, plr.Name),
            })
        end
    end))

    -- Fire SessionStart welcome event
    if HubState.Config.Webhook.Triggers.SessionStart then
        WebhookEngine:QueueEvent("SessionStart", {
            fps = TelemetryEngine.CurrentFPS,
            ping = TelemetryEngine.CurrentPing,
            memory = TelemetryEngine.CurrentMemMB,
        })
    end

    Overlay:Notify(
        "AkioHub v" .. HUB_META.Version .. " Ready",
        "Standalone Hub pill active • FX inside Panel only",
        "success",
        3.2
    )
    Logger:Info("BOOT", "Ready. Standalone FX button disabled per spec (SHOW_STANDALONE_FX_BUTTON = false).")
end

function AkioHubApp:Destroy()
    pcall(function() FXEngine:RestoreOriginal() end)
    pcall(function()
        if HubShell.Blur and HubShell.Blur.Parent then
            HubShell.Blur:Destroy()
        end
    end)
    pcall(function() HubState.Janitor:Cleanup() end)
    for _, name in ipairs({ HUB_META.WindowGuiName, HUB_META.ToggleGuiName, HUB_META.OverlayGuiName }) do
        local old = PlayerGui:FindFirstChild(name)
        if old then pcall(function() old:Destroy() end) end
    end
    _G.AkioHubInstance = nil
end

-- Public API handle for external scripts / game modules
local AkioHubAPI = {
    Version = HUB_META.Version,
    Open = function() HubShell:SetOpen(true) end,
    Close = function() HubShell:SetOpen(false) end,
    Toggle = function() HubShell:Toggle() end,
    SwitchTab = function(_, id) HubShell:SwitchTab(id) end,
    ApplyPreset = function(_, id) return FXEngine:ApplyPreset(id) end,
    RestoreFX = function() FXEngine:RestoreOriginal() end,
    Notify = function(_, title, body, kind, dur) Overlay:Notify(title, body, kind, dur) end,
    QueueWebhook = function(_, eventType, data, opts) return WebhookEngine:QueueEvent(eventType, data, opts) end,
    SetWebhookTransport = function(_, fn) return WebhookEngine:SetTransport(fn) end,
    SetMilestone = function(_, key, val)
        if HubState.Config.Milestones[key] ~= nil then
            HubState.Config.Milestones[key] = val
            ConfigStore:NotifyChange("Milestones." .. key)
        end
    end,
    GetState = function() return TelemetryEngine:BuildSnapshot() end,
    Destroy = function() AkioHubApp:Destroy() end,
}

_G.AkioHubInstance = AkioHubAPI
AkioHubApp:Start()

return AkioHubAPI
