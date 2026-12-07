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

--// Teleports Tab (IslandConfig + Travel + Auto Buy Selected / All Portal)
TeleportTab:CreateSection("Portals & Teleports")

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")

local IslandService = RS.RemoteServices.IslandService
local IslandUnlockRequested = IslandService.RE.IslandUnlockRequested
local IslandUnlockResult = IslandService.RE:FindFirstChild("IslandUnlockResult")
local IslandTravel = IslandService.RF.Travel

local okICfg, IslandConfig = pcall(function()
    return require(RS.Shared.Progression.IslandConfig)
end)
local okLandings, IslandLandings = pcall(function()
    return require(RS.Shared.Progression.IslandLandings)
end)
local okWCfg, WorldConfig = pcall(function()
    return require(RS.Shared.Progression.WorldConfig)
end)

local function formatHugeNumber(n)
    n = tonumber(n) or 0
    local suffixes = {
        { 1e24, "Sp" }, { 1e21, "Sx" }, { 1e18, "Qi" }, { 1e15, "Qa" },
        { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" },
    }
    for _, s in ipairs(suffixes) do
        if n >= s[1] then
            return (string.format("%.2f" .. s[2], n / s[1]):gsub("%.?0+" .. s[2] .. "$", s[2]))
        end
    end
    return tostring(math.floor(n))
end

local function getPlayerCoins()
    local lp = Players.LocalPlayer
    if not lp then return nil end

    if okWCfg and type(WorldConfig) == "table" and type(WorldConfig.GetCoins) == "function" then
        local okC, val = pcall(WorldConfig.GetCoins, lp)
        if okC and type(val) == "number" then
            return val
        end
    end

    local ls = lp:FindFirstChild("leaderstats")
    if ls then
        for _, name in ipairs({ "Coins", "Taps" }) do
            local stat = ls:FindFirstChild(name)
            if stat and type(stat.Value) == "number" then
                return stat.Value
            end
        end
    end
    return nil
end

local portalEntries = {}
if okICfg and type(IslandConfig) == "table" and type(IslandConfig.Islands) == "table" then
    for key, info in pairs(IslandConfig.Islands) do
        if type(info) == "table" then
            local id = info.IslandName or key
            local price = tonumber(info.Price) or 0
            local order = tonumber(info.Order) or 999
            local label = id .. (price > 0 and (" • " .. formatHugeNumber(price)) or " (Free)")
            table.insert(portalEntries, {
                id = id,
                portalName = info.PortalName or id,
                price = price,
                order = order,
                label = label,
            })
        end
    end
end

table.sort(portalEntries, function(a, b)
    if a.order ~= b.order then
        return a.order < b.order
    end
    return a.price < b.price
end)

local portalOptions = {}
local portalLabelToEntry = {}
for _, entry in ipairs(portalEntries) do
    table.insert(portalOptions, entry.label)
    portalLabelToEntry[entry.label] = entry
end

local selectedPortalLabel = portalOptions[1]
local autoBuySelectedPortal = false
local autoBuyAllPortals = false
local autoPortalDelay = 1.5
local unlockedPortals = {}
local notifiedPortalWait = {}
local portalPosCache = {}
local lastPurchaseError = {}

local function getHRP()
    local char = Players.LocalPlayer.Character
    return char and char:FindFirstChild("HumanoidRootPart")
end

-- Kandidat posisi dekat portal (urut dari yang paling mungkin)
local function getPortalPositions(entry)
    local list = {}

    local cached = portalPosCache[entry.id]
    if not (cached and cached.Parent) then
        cached = nil
        for _, nm in ipairs({ entry.portalName, entry.id }) do
            for _, d in ipairs(workspace:GetDescendants()) do
                if d.Name == nm and (d:IsA("BasePart") or d:IsA("Model")) then
                    cached = d
                    break
                end
            end
            if cached then break end
        end
        portalPosCache[entry.id] = cached
    end
    if cached then
        local ok, pos = pcall(function()
            return cached:IsA("Model") and cached:GetPivot().Position or cached.Position
        end)
        if ok and typeof(pos) == "Vector3" then
            table.insert(list, pos)
        end
    end

    if okLandings and type(IslandLandings) == "table" then
        local landing = IslandLandings[entry.id]
        if type(landing) == "table" then
            if typeof(landing.From) == "Vector3" then table.insert(list, landing.From) end
            if typeof(landing.Position) == "Vector3" then table.insert(list, landing.Position) end
        end
    end

    return list
end

local function travelToPortal(entry)
    if not entry then return false end
    local ok, res = pcall(function()
        return IslandTravel:InvokeServer(entry.id)
    end)
    if ok and (res == true or (type(res) == "table" and res.Success ~= false)) then
        return true
    end
    -- Fallback ke IslandLandings
    if okLandings and type(IslandLandings) == "table" then
        local landing = IslandLandings[entry.id]
        local pos = type(landing) == "table" and landing.Position
        local hrp = getHRP()
        if hrp and typeof(pos) == "Vector3" then
            hrp.CFrame = CFrame.new(pos + Vector3.new(0, 4, 0))
            return true
        end
    end
    return false
end

-- Dengarkan hasil unlock dari server
if IslandUnlockResult then
    IslandUnlockResult.OnClientEvent:Connect(function(res)
        if type(res) ~= "table" then return end
        local name = res.IslandName or res.Island or res.Name
        if res.Success == true and name then
            unlockedPortals[name] = true
            notifiedPortalWait[name] = nil
            lastPurchaseError[name] = nil
            Window:Notify({
                Title = "Portal Unlocked",
                Content = "Berhasil membuka pulau: " .. tostring(name),
                Style = "Success",
            })
            -- Langsung masuk ke pulau yang baru terbuka
            for _, entry in ipairs(portalEntries) do
                if entry.id == name then
                    task.delay(0.25, function()
                        travelToPortal(entry)
                    end)
                    break
                end
            end
        elseif res.Success == false and name then
            local err = tostring(res.Error or res.Reason or res.Message or "")
            lastPurchaseError[name] = err ~= "" and err or "unknown"
            local low = string.lower(err)
            if string.find(low, "already") or string.find(low, "owned") then
                unlockedPortals[name] = true
            end
        end
    end)
end

local function tryBuyPortal(entry, notifyIfPoor)
    if not entry or unlockedPortals[entry.id] then
        return false
    end

    local coins = getPlayerCoins()
    if coins ~= nil and entry.price > 0 and coins < entry.price then
        if notifyIfPoor and not notifiedPortalWait[entry.id] then
            notifiedPortalWait[entry.id] = true
            Window:Notify({
                Title = "Coin Belum Cukup",
                Content = entry.id .. " butuh " .. formatHugeNumber(entry.price) .. " (punya: " .. formatHugeNumber(coins) .. "). Menunggu coin cukup...",
                Style = "Warning",
            })
        end
        return false
    end

    local hrp = getHRP()
    if not hrp then return false end

    local positions = getPortalPositions(entry)
    if #positions == 0 then positions = { false } end

    for _, pos in ipairs(positions) do
        for attempt = 1, 3 do
            if unlockedPortals[entry.id] then break end
            hrp = getHRP()
            if not hrp then return false end

            if pos then
                local yOff = ({ 4, 2, 0 })[attempt]
                hrp.CFrame = CFrame.new(pos + Vector3.new(0, yOff, 0))
                task.wait(0.3)
            end

            lastPurchaseError[entry.id] = nil
            pcall(function()
                IslandUnlockRequested:FireServer({
                    Action = "Purchase",
                    Island = entry.id,
                })
            end)

            local t = 0
            while t < 1.2 and not unlockedPortals[entry.id] and not lastPurchaseError[entry.id] do
                task.wait(0.1)
                t = t + 0.1
            end

            if unlockedPortals[entry.id] then break end

            local err = lastPurchaseError[entry.id]
            if err and not string.find(string.lower(err), "far") then
                return false -- error lain (bukan TooFar), stop
            end
        end
        if unlockedPortals[entry.id] then break end
    end

    -- Tidak kembali ke posisi lama; listener otomatis travel masuk pulau
    return unlockedPortals[entry.id] == true
end

TeleportTab:CreateDropdown({
    Name = "Select Portal",
    Options = portalOptions,
    Default = selectedPortalLabel,
    Callback = function(option)
        selectedPortalLabel = option
        notifiedPortalWait = {}
    end,
})

TeleportTab:CreateButton({
    Name = "Teleport to Selected Portal",
    Description = "Langsung teleport ke pulau yang dipilih",
    Callback = function()
        local entry = portalLabelToEntry[selectedPortalLabel]
        if entry then
            travelToPortal(entry)
        end
    end,
})

TeleportTab:CreateToggle({
    Name = "Auto Buy Selected Portal",
    Description = "Teleport ke portal, beli saat coin cukup, lalu masuk pulau",
    Default = false,
    Callback = function(enabled)
        autoBuySelectedPortal = enabled
        if not enabled then return end
        notifiedPortalWait = {}
        task.spawn(function()
            while autoBuySelectedPortal do
                local entry = portalLabelToEntry[selectedPortalLabel]
                if entry and not unlockedPortals[entry.id] then
                    tryBuyPortal(entry, true)
                end
                task.wait(autoPortalDelay)
            end
        end)
    end,
})

TeleportTab:CreateToggle({
    Name = "Auto Buy All / Best Portal",
    Description = "Buka semua pulau berurutan saat coin cukup",
    Default = false,
    Callback = function(enabled)
        autoBuyAllPortals = enabled
        if not enabled then return end
        notifiedPortalWait = {}
        task.spawn(function()
            while autoBuyAllPortals do
                local remaining = 0
                local notifiedOnce = false
                for _, entry in ipairs(portalEntries) do
                    if not autoBuyAllPortals then break end
                    if not unlockedPortals[entry.id] then
                        remaining = remaining + 1
                        local sent = tryBuyPortal(entry, not notifiedOnce)
                        if not sent then
                            notifiedOnce = true
                        end
                        task.wait(0.25)
                    end
                end
                if remaining == 0 then
                    Window:Notify({
                        Title = "Auto Buy Portal",
                        Content = "Semua pulau sudah terbuka!",
                        Style = "Success",
                    })
                    break
                end
                task.wait(autoPortalDelay)
            end
        end)
    end,
})

--// Custom Locations + Auto Teleport
TeleportTab:CreateSection("Custom Locations")

-- ✏️ TAMBAHKAN LOKASIMU DI SINI
local CustomLocations = {
    { Name = "Spawn", Position = Vector3.new(0, 5, 0) },
    -- { Name = "Egg Area", Position = Vector3.new(100, 5, -50) },
}

local LocationOptions, LocationByName = {}, {}
for _, loc in ipairs(CustomLocations) do
    table.insert(LocationOptions, loc.Name)
    LocationByName[loc.Name] = loc
end

local selectedLocation = LocationOptions[1]
local autoTeleportEnabled = false
local autoTeleportDelay = 3
local autoTeleportCycle = false

local function teleportToPosition(pos)
    local hrp = getHRP()
    if hrp and typeof(pos) == "Vector3" then
        hrp.CFrame = CFrame.new(pos + Vector3.new(0, 3, 0))
        return true
    end
    return false
end

TeleportTab:CreateDropdown({
    Name = "Select Location",
    Options = LocationOptions,
    Default = selectedLocation,
    Callback = function(option)
        selectedLocation = option
    end,
})

TeleportTab:CreateButton({
    Name = "Teleport to Location",
    Description = "Teleport sekali ke lokasi yang dipilih",
    Callback = function()
        local loc = LocationByName[selectedLocation]
        if loc then teleportToPosition(loc.Position) end
    end,
})

TeleportTab:CreateButton({
    Name = "Copy Current Position",
    Description = "Copy Vector3 posisi sekarang untuk dimasukkan ke CustomLocations",
    Callback = function()
        local hrp = getHRP()
        if not hrp then return end
        local p = hrp.Position
        local str = string.format("Vector3.new(%.1f, %.1f, %.1f)", p.X, p.Y, p.Z)
        if setclipboard then setclipboard(str) end
        Window:Notify({ Title = "Position", Content = str, Style = "Success" })
    end,
})

TeleportTab:CreateToggle({
    Name = "Cycle All Locations",
    Description = "Off: tetap di lokasi terpilih. On: keliling semua lokasi",
    Default = false,
    Callback = function(v) autoTeleportCycle = v end,
})

TeleportTab:CreateToggle({
    Name = "Auto Teleport",
    Description = "Teleport berulang ke lokasi custom",
    Default = false,
    Callback = function(enabled)
        autoTeleportEnabled = enabled
        if not enabled then return end
        task.spawn(function()
            while autoTeleportEnabled do
                if autoTeleportCycle then
                    for _, loc in ipairs(CustomLocations) do
                        if not autoTeleportEnabled then break end
                        teleportToPosition(loc.Position)
                        task.wait(autoTeleportDelay)
                    end
                else
                    local loc = LocationByName[selectedLocation]
                    if loc then teleportToPosition(loc.Position) end
                    task.wait(autoTeleportDelay)
                end
                if #CustomLocations == 0 then task.wait(1) end
            end
        end)
    end,
})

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
