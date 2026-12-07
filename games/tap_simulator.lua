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

--// Auto Best Rebirth (1 Toggle — Selalu tunggu & rebirth di opsi tertinggi yang terbuka)
local RebirthRequested = game:GetService("ReplicatedStorage").RemoteServices.RebirthService.RE.RebirthRequested
local okRCtrl, RebirthController = pcall(function()
    return require(game:GetService("ReplicatedStorage").Controllers.Game.RebirthController)
end)

local autoBestRebirth = false
local autoRebirthDelay = 0.5

local function getHighestUnlockedRebirthIndex()
    local lp = game:GetService("Players").LocalPlayer
    local pg = lp and lp:FindFirstChild("PlayerGui")
    local optionsFolder = pg
        and pg:FindFirstChild("RightHud")
        and pg.RightHud:FindFirstChild("Main")
        and pg.RightHud.Main:FindFirstChild("RightUI")
        and pg.RightHud.Main.RightUI:FindFirstChild("Rebirths")
        and pg.RightHud.Main.RightUI.Rebirths:FindFirstChild("List")
        and pg.RightHud.Main.RightUI.Rebirths.List:FindFirstChild("Options")

    local highestIdx = nil
    if optionsFolder then
        for _, row in ipairs(optionsFolder:GetChildren()) do
            local idx = tonumber(row.Name)
            if idx and row:IsA("GuiObject") and row.Visible then
                -- Cek apakah row ini terkunci (ada icon Lock yang Visible)
                local isLocked = false
                for _, d in ipairs(row:GetDescendants()) do
                    if d:IsA("GuiObject") and d.Visible and string.find(string.lower(d.Name), "lock") then
                        isLocked = true
                        break
                    end
                end
                if not isLocked and (not highestIdx or idx > highestIdx) then
                    highestIdx = idx
                end
            end
        end
    end

    -- Fallback kalau menu Rebirths belum ter-render sama sekali
    if not highestIdx and okRCtrl and type(RebirthController) == "table" and type(RebirthController.GetBestAffordableOption) == "function" then
        local ok, btn = pcall(RebirthController.GetBestAffordableOption)
        if ok and btn and btn.Parent and btn.Parent.Parent then
            highestIdx = tonumber(btn.Parent.Parent.Name)
        end
    end

    return highestIdx or 1
end

FarmTab:CreateToggle({
    Name = "Auto Best Rebirth",
    Description = "Terus rebirth di opsi tertinggi yang terbuka (menunggu sampai coin cukup)",
    Default = false,
    Callback = function(enabled)
        autoBestRebirth = enabled
        if not enabled then return end
        task.spawn(function()
            while autoBestRebirth do
                local bestIdx = getHighestUnlockedRebirthIndex()
                pcall(function()
                    RebirthRequested:FireServer({ Index = bestIdx })
                end)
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
