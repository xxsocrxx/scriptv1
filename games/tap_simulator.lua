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

--// Auto Rebirth (Best Rebirth via RebirthController + Selectable)
local RebirthServiceRE = game:GetService("ReplicatedStorage").RemoteServices.RebirthService.RE
local RebirthRequested = RebirthServiceRE.RebirthRequested

local okRCfg, RebirthConfig = pcall(function()
    return require(game:GetService("ReplicatedStorage").Shared.Progression.RebirthConfig)
end)
local okBtnCfg, RebirthButtonConfig = pcall(function()
    return require(game:GetService("ReplicatedStorage").Shared.Progression.RebirthButtonConfig)
end)
local okRCtrl, RebirthController = pcall(function()
    return require(game:GetService("ReplicatedStorage").Controllers.Game.RebirthController)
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
local rebirthAmountToIndex = {}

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
    rebirthAmountToIndex[amt] = i
end

local selectedRebirth = "Best Rebirth"
local autoRebirthEnabled = false
local autoRebirthDelay = 0.8

local function getBestRebirthIndex()
    if okRCtrl and type(RebirthController) == "table" and type(RebirthController.GetBestAffordableOption) == "function" then
        local ok, btn, amt = pcall(RebirthController.GetBestAffordableOption)
        if ok and btn then
            local row = btn.Parent and btn.Parent.Parent
            local idxFromName = row and tonumber(row.Name)
            if idxFromName and idxFromName >= 1 then
                return idxFromName
            end
            if type(amt) == "number" and rebirthAmountToIndex[amt] then
                return rebirthAmountToIndex[amt]
            end
        end
    end
    return nil
end

FarmTab:CreateDropdown({
    Name = "Select Rebirth",
    Options = rebirthOptions,
    Default = selectedRebirth,
    Callback = function(option)
        selectedRebirth = option
    end,
})

FarmTab:CreateToggle({
    Name = "Auto Rebirth",
    Description = "Otomatis rebirth ke opsi terbaik yang mampu dibeli",
    Default = false,
    Callback = function(enabled)
        autoRebirthEnabled = enabled
        if not enabled then return end
        task.spawn(function()
            while autoRebirthEnabled do
                local targetIdx
                if selectedRebirth == "Best Rebirth" then
                    targetIdx = getBestRebirthIndex()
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
