local ObsidianUI, GameInfo = ...

local Window = ObsidianUI:CreateWindow({
    Name = "Obsidian Hub",
    Subtitle = (GameInfo and GameInfo.Name) or "v1.0",
    ToggleKey = Enum.KeyCode.K,
})

local HomeTab = Window:CreateTab("Home")
local FarmTab = Window:CreateTab("Auto Farm")
local EggTab = Window:CreateTab("Egg")
local TeleportTab = Window:CreateTab("Teleports")
local EventTab = Window:CreateTab("Event")
local SettingsTab = Window:CreateTab("Settings")

--// Home Tab
HomeTab:CreateSection("Overview")
HomeTab:CreateProfileCard()

HomeTab:CreateButton({
    Name = "Reset Character",
    Description = "Respawns your local player character",
    Callback = function()
        local player = game:GetService("Players").LocalPlayer
        if player and player.Character then
            player.Character:BreakJoints()
        end
    end,
})

--// Auto Farm Tab
FarmTab:CreateSection("Automation")

local TapRequested = game:GetService("ReplicatedStorage").RemoteServices.TapService.RE.TapRequested
local autoTapEnabled = false
local autoTapDelay = 0.1
local tapSeq = 0

FarmTab:CreateToggle({
    Name = "Auto Tap",
    Description = "Otomatis tap untuk menambah taps/coin",
    Default = false,
    Callback = function(enabled)
        autoTapEnabled = enabled
        if not enabled then return end
        task.spawn(function()
            while autoTapEnabled do
                tapSeq = tapSeq + 1
                local ok, err = pcall(function()
                    TapRequested:FireServer({
                        ClientSequence = tapSeq,
                        Auto = false,
                        Source = "screen",
                    })
                end)
                if not ok then
                    warn("[Obsidian Hub] Auto Tap error: " .. tostring(err))
                    task.wait(1)
                end
                task.wait(autoTapDelay)
            end
        end)
    end,
})

--// Auto Rebirth (Best Unlocked + Selectable dari RebirthConfig)
local RebirthServiceRE = game:GetService("ReplicatedStorage").RemoteServices.RebirthService.RE
local RebirthRequested = RebirthServiceRE.RebirthRequested
local RebirthResult = RebirthServiceRE:FindFirstChild("RebirthResult")

local okRCfg, RebirthConfig = pcall(function()
    return require(game:GetService("ReplicatedStorage").Shared.Progression.RebirthConfig)
end)
local okBtnCfg, RebirthButtonConfig = pcall(function()
    return require(game:GetService("ReplicatedStorage").Shared.Progression.RebirthButtonConfig)
end)

local function formatShortRebirth(n)
    n = tonumber(n) or 0
    if n >= 1e12 then
        return (string.format("%.2fT", n / 1e12):gsub("%.?0+T$", "T"))
    elseif n >= 1e9 then
        return (string.format("%.2fB", n / 1e9):gsub("%.?0+B$", "B"))
    elseif n >= 1e6 then
        return (string.format("%.2fM", n / 1e6):gsub("%.?0+M$", "M"))
    elseif n >= 1e3 then
        return (string.format("%.1fK", n / 1e3):gsub("%.0K$", "K"))
    end
    return tostring(math.floor(n))
end

local rebirthMaxIndex = (okBtnCfg and type(RebirthButtonConfig) == "table" and tonumber(RebirthButtonConfig.MaximumLaunchOptions)) or 18
local rebirthOptions = { "Best Rebirth" }
local rebirthLabelToIndex = {}

for i = 1, rebirthMaxIndex do
    local amt = i
    if okRCfg and type(RebirthConfig) == "table" and type(RebirthConfig.GetAmountFromIndex) == "function" then
        local okA, val = pcall(RebirthConfig.GetAmountFromIndex, i)
        if okA and type(val) == "number" then
            amt = val
        end
    end
    local label = "+" .. formatShortRebirth(amt) .. (amt == 1 and " Rebirth" or " Rebirths")
    table.insert(rebirthOptions, label)
    rebirthLabelToIndex[label] = i
end

local selectedRebirth = "Best Rebirth"
local autoRebirthEnabled = false
local autoRebirthDelay = 1
local lockedFallbackIdx = nil

local function getPlayerRebirthCount()
    local lp = game:GetService("Players").LocalPlayer
    if not lp then return 0 end
    local ls = lp:FindFirstChild("leaderstats")
    if ls then
        for _, name in ipairs({ "Rebirths", "Rebirth" }) do
            local stat = ls:FindFirstChild(name)
            if stat and type(stat.Value) == "number" then
                return stat.Value
            end
        end
    end
    return tonumber(lp:GetAttribute("Rebirths")) or 0
end

local function getBestUnlockedIndex()
    local lp = game:GetService("Players").LocalPlayer
    local rebirthCount = getPlayerRebirthCount()

    if okBtnCfg and type(RebirthButtonConfig) == "table" then
        for _, fnName in ipairs({ "GetUnlockedCount", "GetOptionCount" }) do
            local fn = RebirthButtonConfig[fnName]
            if type(fn) == "function" then
                local ok1, c1 = pcall(fn, rebirthCount)
                if ok1 and type(c1) == "number" and c1 >= 1 then
                    return math.clamp(math.floor(c1), 1, rebirthMaxIndex)
                end
                local ok2, c2 = pcall(fn, lp)
                if ok2 and type(c2) == "number" and c2 >= 1 then
                    return math.clamp(math.floor(c2), 1, rebirthMaxIndex)
                end
            end
        end
    end

    if lockedFallbackIdx then
        return math.clamp(lockedFallbackIdx, 1, rebirthMaxIndex)
    end
    return 1
end

-- Pantau hasil RebirthResult supaya tahu jika berhasil atau jika index terkunci
if RebirthResult then
    RebirthResult.OnClientEvent:Connect(function(res)
        if not autoRebirthEnabled or type(res) ~= "table" then return end
        local err = res.Error or res.Reason or res.Message
        if res.Success == false and type(err) == "string" then
            local low = string.lower(err)
            if string.find(low, "lock") or string.find(low, "unlock") then
                local cur = lockedFallbackIdx or getBestUnlockedIndex()
                if cur > 1 then
                    lockedFallbackIdx = cur - 1
                end
            end
        elseif res.Success == true then
            lockedFallbackIdx = nil -- reset biar cek ulang kalau tombol baru terbuka
        end
    end)
end

FarmTab:CreateDropdown({
    Name = "Select Rebirth",
    Options = rebirthOptions,
    Default = selectedRebirth,
    Callback = function(option)
        selectedRebirth = option
        lockedFallbackIdx = nil
    end,
})

FarmTab:CreateToggle({
    Name = "Auto Rebirth",
    Description = "Best Rebirth menunggu sampai Taps cukup untuk tombol tertinggi",
    Default = false,
    Callback = function(enabled)
        autoRebirthEnabled = enabled
        lockedFallbackIdx = nil
        if not enabled then return end
        task.spawn(function()
            while autoRebirthEnabled do
                local targetIdx
                if selectedRebirth == "Best Rebirth" then
                    targetIdx = getBestUnlockedIndex()
                else
                    targetIdx = rebirthLabelToIndex[selectedRebirth]
                end

                if targetIdx then
                    pcall(function()
                        RebirthRequested:FireServer({ Index = targetIdx })
                    end)
                end
                task.wait(autoRebirthDelay)
            end
        end)
    end,
})

--// Egg Tab
EggTab:CreateSection("Auto Hatch")

--// Teleports Tab
TeleportTab:CreateSection("Portals & Teleports")

--// Event Tab
EventTab:CreateSection("Rewards")

--// Settings Tab
SettingsTab:CreateSection("Interface")

SettingsTab:CreateLabel({
    Text = "Press K anytime to open or close this window.",
    Style = "Default",
})

SettingsTab:CreateLabel({
    Text = "Click - in the topbar to minimize to the live FPS & Ping pill.",
    Style = "Default",
})
