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

--// Teleports Tab (World 1 + World 2: Auto Teleport Portal + Auto Buy Berurutan + Masuk Pulau)
TeleportTab:CreateSection("Portals & Teleports (W1 & W2)")

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local function waitPath(root, ...)
    local cur = root
    for _, name in ipairs({ ... }) do
        cur = cur and cur:WaitForChild(name, 10)
        if not cur then return nil end
    end
    return cur
end

local okDC, DataController = pcall(function()
    return require(RS.Controllers.Core.DataController)
end)

local function getProfileData()
    if not (okDC and type(DataController) == "table" and type(DataController.GetReplica) == "function") then
        return nil
    end
    local ok, rep = pcall(DataController.GetReplica)
    if ok and type(rep) == "table" and type(rep.Data) == "table" then
        return rep.Data
    end
    return nil
end

-- World 1 Remotes
local IslandService = waitPath(RS, "RemoteServices", "IslandService")
local W1UnlockRequested = IslandService and waitPath(IslandService, "RE", "IslandUnlockRequested")
local W1UnlockResult = IslandService and waitPath(IslandService, "RE", "IslandUnlockResult")
local W1Travel = IslandService and waitPath(IslandService, "RF", "Travel")

-- World 2 (TimeRift) Remotes
local RiftIslandService = waitPath(RS, "RemoteServices", "TimeRiftIslandService")
local W2UnlockRequested = RiftIslandService and waitPath(RiftIslandService, "RE", "IslandUnlockRequested")
local W2UnlockResult = RiftIslandService and waitPath(RiftIslandService, "RE", "IslandUnlockResult")
local W2Travel = RiftIslandService and waitPath(RiftIslandService, "RF", "Travel")

local okICfg, IslandConfig = pcall(function()
    return require(RS.Shared.Progression.IslandConfig)
end)
local okLandings, IslandLandings = pcall(function()
    return require(RS.Shared.Progression.IslandLandings)
end)
local okRCfg, RiftIslandConfig = pcall(function()
    return require(RS.Shared.Progression.RiftIslandConfig)
end)

--// Helpers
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

local function getHRP()
    local lp = Players.LocalPlayer
    local char = lp and lp.Character
    return char and char:FindFirstChild("HumanoidRootPart")
end

local function getCurrentWorld()
    local lp = Players.LocalPlayer
    local attr = lp and lp:GetAttribute("World")
    if attr == "TimeRift" then return "TimeRift" end
    if attr == "Main" then return "Main" end
    local hrp = getHRP()
    if hrp and hrp.Position.Z > 3000 then return "TimeRift" end
    return "Main"
end

local function getPlayerCoins(worldKey)
    worldKey = worldKey or getCurrentWorld()

    local data = getProfileData()
    local curr = data and data.Currencies
    if type(curr) == "table" then
        local key = (worldKey == "TimeRift") and "RiftCoins" or "Coins"
        if type(curr[key]) == "number" then
            return curr[key]
        end
    end

    local lp = Players.LocalPlayer
    local ls = lp and lp:FindFirstChild("leaderstats")
    if ls then
        local names = (worldKey == "TimeRift")
            and { "RiftCoins", "Rift Coins" }
            or { "Coins", "Taps" }
        for _, name in ipairs(names) do
            local stat = ls:FindFirstChild(name)
            if stat and type(stat.Value) == "number" then
                return stat.Value
            end
        end
    end
    return nil
end

local function isDistanceError(err)
    if not err then return false end
    local low = string.lower(tostring(err))
    return string.find(low, "far") ~= nil
        or string.find(low, "near") ~= nil
        or string.find(low, "close") ~= nil
        or string.find(low, "range") ~= nil
        or string.find(low, "distance") ~= nil
end

--// Data pulau World 1 & World 2
local worldEntries = { Main = {}, TimeRift = {} }
local portalByWorldId = {}
local portalByName = {}

if okICfg and type(IslandConfig) == "table" and type(IslandConfig.Islands) == "table" then
    for key, info in pairs(IslandConfig.Islands) do
        if type(info) == "table" then
            local id = info.IslandName or key
            local price = tonumber(info.Price) or 0
            local order = tonumber(info.Order) or 999
            local landing = okLandings and type(IslandLandings) == "table" and IslandLandings[id]
            local landingPos = type(landing) == "table" and typeof(landing.Position) == "Vector3" and landing.Position or nil
            local entry = {
                world = "Main",
                key = "Main:" .. id,
                id = id,
                portalName = info.PortalName or id,
                price = price,
                order = order,
                landingPos = landingPos,
                label = "[W1] " .. id .. (price > 0 and (" • " .. formatHugeNumber(price)) or " (Free)"),
            }
            table.insert(worldEntries.Main, entry)
            portalByWorldId[entry.key] = entry
            portalByName[id] = entry
        end
    end
end

if okRCfg and type(RiftIslandConfig) == "table" and type(RiftIslandConfig.Islands) == "table" then
    for key, info in pairs(RiftIslandConfig.Islands) do
        if type(info) == "table" then
            local id = info.IslandName or key
            local price = tonumber(info.Price) or 0
            local order = tonumber(info.Order) or 999
            local landingPos = type(info.Landing) == "table" and typeof(info.Landing.Position) == "Vector3" and info.Landing.Position or nil
            local entry = {
                world = "TimeRift",
                key = "TimeRift:" .. id,
                id = id,
                portalName = info.PortalName or id,
                price = price,
                order = order,
                landingPos = landingPos,
                label = "[W2] " .. id .. (price > 0 and (" • " .. formatHugeNumber(price)) or " (Free)"),
            }
            table.insert(worldEntries.TimeRift, entry)
            portalByWorldId[entry.key] = entry
            portalByName[id] = entry
        end
    end
end

for _, list in pairs(worldEntries) do
    table.sort(list, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.price < b.price
    end)
end

local portalOptions = {}
local portalLabelToEntry = {}
for _, wKey in ipairs({ "Main", "TimeRift" }) do
    for _, entry in ipairs(worldEntries[wKey]) do
        table.insert(portalOptions, entry.label)
        portalLabelToEntry[entry.label] = entry
    end
end

--// State Teleports
local selectedPortalLabel = portalOptions[1]
local autoBuySelectedPortal = false
local autoBuyAllPortals = false
local autoPortalDelay = 3.0
local afterPortalBuyDelay = 4.5
local unlockedPortals = {}
local notifiedPortalWait = {}
local lastPurchaseError = {}

local W1PortalFallback = {
    ["Sky Island"]   = { Vector3.new(9.7, -496.0, -1641.7) },
    ["Autumn"]       = { Vector3.new(-30.1, -496.5, -1642.9), Vector3.new(31.4, -52.2, -1807.0) },
    ["Mushroom"]     = { Vector3.new(-70.1, -495.8, -1642.9), Vector3.new(-23.8, 879.7, -1686.1) },
    ["Desert"]       = { Vector3.new(-110.1, -496.5, -1643.5) },
    ["Crystal Cave"] = { Vector3.new(16.0, -462.4, -1592.2) },
    ["Volcano"]      = { Vector3.new(-71.9, -464.0, -1591.1) },
    ["Shadow Realm"] = { Vector3.new(-28.0, -464.0, -1592.1) },
    ["Heaven"]       = { Vector3.new(-115.8, -464.0, -1591.1) },
}

local W2PortalFallback = {
    ["Prehistoric Island"] = { Vector3.new(-44.8, 521.4, 6764.4) },
    ["Ice Age"]            = { Vector3.new(-3.3, 521.4, 6764.4), Vector3.new(1048.9, 895.6, 7153.5) },
    ["Medieval Island"]    = { Vector3.new(38.5, 521.4, 6764.4) },
    ["Wild West"]          = { Vector3.new(-37.4, 547.9, 6690.0) },
    ["Pirate Island"]      = { Vector3.new(-2.5, 547.9, 6701.3) },
    ["Steampunk Island"]   = { Vector3.new(30.0, 547.9, 6690.5) },
}

local function pivotOf(inst)
    if not inst then return nil end
    local target = inst:FindFirstChild("Portal") or inst
    local ok, pos = pcall(function()
        return target:IsA("Model") and target:GetPivot().Position or target.Position
    end)
    if ok and typeof(pos) == "Vector3" then return pos end
    return nil
end

local function getPortalPositions(entry)
    local list = {}

    if entry.world == "TimeRift" then
        local w2 = workspace:FindFirstChild("World2")
        if w2 then
            local spawnF = w2:FindFirstChild("World 2 Spawn")
            local futureF = spawnF and spawnF:FindFirstChild("Future")
            local platF = futureF and futureF:FindFirstChild("PortalPlatforms")
            local p1 = pivotOf(platF and platF:FindFirstChild(entry.portalName))
            if p1 then table.insert(list, p1) end

            local nextF = w2:FindFirstChild("NextPortals")
            local p2 = pivotOf(nextF and nextF:FindFirstChild(entry.portalName))
            if p2 then table.insert(list, p2) end
        end
        if #list == 0 and W2PortalFallback[entry.id] then
            for _, v in ipairs(W2PortalFallback[entry.id]) do
                table.insert(list, v)
            end
        end
    else
        local portalsRoot = workspace:FindFirstChild("Portals")
        local portalsFolder = portalsRoot and portalsRoot:FindFirstChild("Portals")
        local p1 = pivotOf(portalsFolder and portalsFolder:FindFirstChild(entry.portalName))
        if p1 then table.insert(list, p1) end

        local nextRoot = workspace:FindFirstChild("NextPortals")
        local p2 = pivotOf(nextRoot and nextRoot:FindFirstChild(entry.portalName))
        if p2 then table.insert(list, p2) end

        if #list == 0 and W1PortalFallback[entry.id] then
            for _, v in ipairs(W1PortalFallback[entry.id]) do
                table.insert(list, v)
            end
        end
    end

    return list
end

local function entryIndex(entry)
    local list = entry and worldEntries[entry.world]
    if not list then return 0 end
    for i, e in ipairs(list) do
        if e.id == entry.id then return i end
    end
    return 0
end

local function markOwned(worldKey, entryOrName)
    local list = worldEntries[worldKey]
    if not list then return end
    local idx = 0
    for i, e in ipairs(list) do
        if e == entryOrName or e.id == entryOrName then idx = i break end
    end
    for i = 1, idx do
        unlockedPortals[list[i].key] = true
        notifiedPortalWait[list[i].key] = nil
    end
end

local function isIslandOwned(entry)
    if not entry then return false end
    if unlockedPortals[entry.key] then return true end

    local data = getProfileData()
    local prog = data and data.Progression
    local unlocked = prog and prog.UnlockedIslands
    if type(unlocked) == "table" and (unlocked[entry.id] == true or unlocked[entry.portalName] == true) then
        markOwned(entry.world, entry)
        return true
    end
    return false
end

local function firstUnownedUpTo(worldKey, maxIdx)
    local list = worldEntries[worldKey] or {}
    for i = 1, math.min(maxIdx or #list, #list) do
        local e = list[i]
        if not isIslandOwned(e) then
            return e
        end
    end
    return nil
end

local function travelToPortal(entry)
    if not entry then return false end
    local hrp = getHRP()
    if hrp and entry.landingPos then
        hrp.CFrame = CFrame.new(entry.landingPos + Vector3.new(0, 4, 0))
        return true
    end
    return false
end

local function bindUnlockResult(remote, worldKey)
    if not remote then return end
    remote.OnClientEvent:Connect(function(res)
        if type(res) ~= "table" then return end
        if res.Action ~= "Purchase" then return end
        local name = res.IslandName or res.Island or res.Name
        if not name then return end
        local pKey = worldKey .. ":" .. tostring(name)

        if res.Success == true then
            markOwned(worldKey, name)
            lastPurchaseError[pKey] = nil
            Window:Notify({
                Title = "Portal Unlocked",
                Content = "Berhasil membuka pulau: " .. tostring(name),
                Style = "Success",
            })
            local entry = portalByWorldId[pKey]
            if entry then
                task.delay(0.6, function() travelToPortal(entry) end)
            end
        elseif res.Success == false then
            if res.Unlocked == true then
                markOwned(worldKey, name)
                lastPurchaseError[pKey] = nil
                return
            end
            local err = tostring(res.Error or res.Reason or res.Message or "")
            lastPurchaseError[pKey] = err ~= "" and err or "unknown"
            local low = string.lower(err)
            if string.find(low, "already") or string.find(low, "owned") then
                markOwned(worldKey, name)
            end
        end
    end)
end

bindUnlockResult(W1UnlockResult, "Main")
bindUnlockResult(W2UnlockResult, "TimeRift")

local function tryBuyPortal(entry, notifyIfPoor)
    if not entry then return false end
    if isIslandOwned(entry) then return false end

    local unlockRE = (entry.world == "TimeRift") and W2UnlockRequested or W1UnlockRequested
    if not unlockRE then return false end

    local coins = getPlayerCoins(entry.world)
    if coins ~= nil and entry.price > 0 and coins < entry.price then
        if notifyIfPoor and not notifiedPortalWait[entry.key] then
            notifiedPortalWait[entry.key] = true
            Window:Notify({
                Title = "Coin Belum Cukup",
                Content = entry.id .. " butuh " .. formatHugeNumber(entry.price) .. " (punya: " .. formatHugeNumber(coins) .. "). Menunggu coin cukup...",
                Style = "Warning",
            })
        end
        return false
    end

    if not getHRP() then return false end

    local positions = getPortalPositions(entry)
    if #positions == 0 then positions = { false } end

    for _, pos in ipairs(positions) do
        local tries = pos and 3 or 1
        for attempt = 1, tries do
            if isIslandOwned(entry) then return true end
            local hrp = getHRP()
            if not hrp then return false end

            if pos then
                local dest = pos + Vector3.new(0, ({ 4, 2, 0 })[attempt], 0)
                if (hrp.Position - dest).Magnitude > 6 then
                    hrp.CFrame = CFrame.new(dest)
                    task.wait(0.6)
                end
            end

            lastPurchaseError[entry.key] = nil
            pcall(function()
                unlockRE:FireServer({ Action = "Purchase", Island = entry.id })
            end)

            local t = 0
            while t < 1.5 and not isIslandOwned(entry) and not lastPurchaseError[entry.key] do
                task.wait(0.1)
                t = t + 0.1
            end

            if isIslandOwned(entry) then return true end

            local err = lastPurchaseError[entry.key]
            if err and not isDistanceError(err) then
                return false
            end
        end
    end

    return isIslandOwned(entry)
end

--// UI Teleports
TeleportTab:CreateDropdown({
    Name = "Select Portal",
    Options = portalOptions,
    Default = selectedPortalLabel,
    Callback = function(option)
        selectedPortalLabel = option
        notifiedPortalWait = {}
    end,
})

TeleportTab:CreateToggle({
    Name = "Auto Buy Selected Portal",
    Description = "Beli berurutan sampai portal terpilih (skip otomatis portal yang sudah dimiliki)",
    Default = false,
    Callback = function(enabled)
        autoBuySelectedPortal = enabled
        if not enabled then return end
        notifiedPortalWait = {}
        task.spawn(function()
            while autoBuySelectedPortal do
                local sel = portalLabelToEntry[selectedPortalLabel]
                local target = sel and firstUnownedUpTo(sel.world, entryIndex(sel))
                if not target then
                    Window:Notify({ Title = "Auto Buy Portal", Content = "Portal terpilih sudah terbuka!", Style = "Success" })
                    break
                end
                local bought = tryBuyPortal(target, true)
                task.wait(bought and afterPortalBuyDelay or autoPortalDelay)
            end
        end)
    end,
})

TeleportTab:CreateToggle({
    Name = "Auto Buy All / Best Portal",
    Description = "Beli semua pulau yang belum terbuka di World ini secara berurutan (anti-lag)",
    Default = false,
    Callback = function(enabled)
        autoBuyAllPortals = enabled
        if not enabled then return end
        notifiedPortalWait = {}
        task.spawn(function()
            while autoBuyAllPortals do
                local curWorld = getCurrentWorld()
                local list = worldEntries[curWorld] or {}
                local target = firstUnownedUpTo(curWorld, #list)
                if not target then
                    Window:Notify({
                        Title = "Auto Buy Portal",
                        Content = "Semua pulau di " .. (curWorld == "TimeRift" and "World 2" or "World 1") .. " sudah terbuka!",
                        Style = "Success",
                    })
                    break
                end
                local bought = tryBuyPortal(target, true)
                task.wait(bought and afterPortalBuyDelay or autoPortalDelay)
            end
        end)
    end,
})

--// Auto Farm Tab -> Treasure Map (Teleport 1x ke X + Jalan 10 Stud Tanpa Lompat + 100% Perfect Dig)
FarmTab:CreateSection("Treasure Map")

local TreasureHuntService = waitPath(RS, "RemoteServices", "TreasureHuntService")
local THBegin = TreasureHuntService and waitPath(TreasureHuntService, "RF", "Begin")
local THHit = TreasureHuntService and waitPath(TreasureHuntService, "RF", "Hit")
local THCancel = TreasureHuntService and waitPath(TreasureHuntService, "RF", "Cancel")
local THUseMap = TreasureHuntService and waitPath(TreasureHuntService, "RF", "UseMap")
local THEnded = TreasureHuntService and TreasureHuntService:FindFirstChild("RE")
    and TreasureHuntService.RE:FindFirstChild("Ended")

local okTHCfg, TreasureHuntConfig = pcall(function()
    return require(RS.Shared.Minigames.TreasureHuntConfig)
end)
local okDigCfg, DigConfig = pcall(function()
    return require(RS.Shared.Minigames.DigConfig)
end)

local autoTreasureEnabled = false
local selectedMapBatch = "1"
local activeDigSessionId = nil
local digEndedFlag = false

if THEnded then
    THEnded.OnClientEvent:Connect(function()
        digEndedFlag = true
        activeDigSessionId = nil
    end)
end

local function fmtTbl(t)
    if type(t) ~= "table" then return tostring(t) end
    local p = {}
    for k, v in pairs(t) do table.insert(p, tostring(k) .. "=" .. tostring(v)) end
    return "{" .. table.concat(p, ", ") .. "}"
end

local function getTreasureState()
    local data = getProfileData()
    local th = data and data.TreasureHunt
    local owned = data and data.Items and data.Items.Owned
    local maps = (type(owned) == "table" and tonumber(owned.TreasureMap)) or 0
    local active = false
    if type(th) == "table" then
        if okTHCfg and type(TreasureHuntConfig) == "table" and type(TreasureHuntConfig.HasMap) == "function" then
            local okH, v = pcall(TreasureHuntConfig.HasMap, th)
            active = okH and v == true
        else
            active = th.Held == true and th.Island ~= nil and th.Island ~= ""
        end
    end
    return th, maps, active
end

local function pickMapAmount(ownedCount)
    if selectedMapBatch == "Max" then
        if ownedCount >= 25 then return 25 end
        if ownedCount >= 10 then return 10 end
        return 1
    end
    local want = tonumber(selectedMapBatch) or 1
    if ownedCount >= want then return want end
    if ownedCount >= 10 then return 10 end
    return 1
end

local function hasGroundAt(spot)
    local char = Players.LocalPlayer and Players.LocalPlayer.Character
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = char and { char } or {}
    return workspace:Raycast(spot + Vector3.new(0, 6, 0), Vector3.new(0, -18, 0), params) ~= nil
end

local function walkToPoint(targetPos, stopDist, maxTime)
    local lp = Players.LocalPlayer
    local char = lp and lp.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then
        task.wait(0.35)
        return
    end
    hum:MoveTo(targetPos)
    local t = 0
    while t < (maxTime or 1.3) and autoTreasureEnabled do
        local hrp = getHRP()
        if not hrp then break end
        local d = Vector3.new(hrp.Position.X - targetPos.X, 0, hrp.Position.Z - targetPos.Z).Magnitude
        if d <= (stopDist or 2.2) then break end
        hum:MoveTo(targetPos)
        task.wait(0.1)
        t = t + 0.1
    end
end

-- Teleport 1x saja ke X (jika jauh), tidak dipanggil ulang saat sudah di dekat X
local function teleportOnceToX(th, spot)
    local lp = Players.LocalPlayer
    local char = lp and lp.Character
    local hrp = getHRP()
    if not (char and hrp and typeof(spot) == "Vector3") then return false end

    if (hrp.Position - spot).Magnitude <= 12 and hasGroundAt(spot) then
        return true
    end

    if not hasGroundAt(spot) then
        pcall(function()
            if lp and lp.RequestStreamAroundAsync then
                lp:RequestStreamAroundAsync(spot)
            end
        end)
        hrp.Anchored = true
        char:PivotTo(CFrame.new(spot + Vector3.new(0, 3, 0)))
        local t = 0
        while t < 2.0 and not hasGroundAt(spot) and autoTreasureEnabled do
            task.wait(0.15)
            t = t + 0.15
        end
        hrp.Anchored = false
        if not hasGroundAt(spot) and th and th.Island and portalByName[th.Island] then
            travelToPortal(portalByName[th.Island])
            task.wait(0.8)
            char = lp.Character
            hrp = getHRP()
            if not (char and hrp) then return false end
        end
    end

    hrp.Anchored = false
    char:PivotTo(CFrame.new(spot + Vector3.new(0, 3, 0)))
    task.wait(0.2)
    return true
end

-- Jalan 10 stud keluar dari X lalu jalan balik ke X (tanpa lompat & tanpa teleport)
local function walkStepToX(spot, offsetVec)
    walkToPoint(spot + (offsetVec or Vector3.new(10, 0, 0)), 2.2, 1.3)
    walkToPoint(spot, 2.0, 1.3)
    task.wait(0.15)
end

local function runPerfectDigSession(th)
    if not (THBegin and THHit and okTHCfg and type(TreasureHuntConfig) == "table") then
        return false
    end
    if type(th) ~= "table" or type(th.X) ~= "number" or type(th.Y) ~= "number" or type(th.Z) ~= "number" then
        return false
    end

    local spot = Vector3.new(th.X, th.Y, th.Z)

    -- 1) Teleport 1x ke X
    if not teleportOnceToX(th, spot) then
        return false
    end

    -- 2) Jalan 10 stud keluar lalu jalan balik ke X (tanpa lompat)
    local walkOffsets = {
        Vector3.new(10, 0, 0),
        Vector3.new(0, 0, 10),
        Vector3.new(-10, 0, 0),
    }
    walkStepToX(spot, walkOffsets[1])

    -- 3) Coba Begin; kalau gagal karena ping/delay, HANYA jalan ulang (tidak teleport ulang)
    local res = nil
    for attempt = 1, 3 do
        if not autoTreasureEnabled then break end
        digEndedFlag = false
        local okB, r = pcall(function()
            return THBegin:InvokeServer()
        end)
        if okB and type(r) == "table" and not r.Error and r.Ok ~= false and r.Success ~= false then
            res = r
            break
        end
        local hrp = getHRP()
        if not hrp or (hrp.Position - spot).Magnitude > 20 then
            teleportOnceToX(th, spot)
        end
        walkStepToX(spot, walkOffsets[(attempt % #walkOffsets) + 1])
    end

    if type(res) ~= "table" then
        return false
    end

    local sessionId = res.Id or res.SessionId or (type(res.Session) == "table" and (res.Session.Id or res.Session.SessionId))
    local round = res.Round or (type(res.Session) == "table" and res.Session.Round)
    if not (sessionId and type(round) == "table") then
        return false
    end

    activeDigSessionId = sessionId
    local minInterval = (okDigCfg and type(DigConfig) == "table" and tonumber(DigConfig.MinHitInterval)) or 0.16
    local lastHitTime = 0
    local hitsDone = 0

    while autoTreasureEnabled and not digEndedFlag and type(round) == "table" do
        local hitTime = nil
        local waitStart = tick()
        while autoTreasureEnabled and not digEndedFlag and (tick() - waitStart) < 12 do
            local now = workspace:GetServerTimeNow()
            local epoch = tonumber(round.Epoch) or 0
            if now >= epoch and (now - lastHitTime) >= (minInterval + 0.02) then
                local isPerf = false
                if type(TreasureHuntConfig.IsPerfect) == "function" then
                    local okP, val = pcall(TreasureHuntConfig.IsPerfect, round, now)
                    isPerf = okP and val == true
                elseif okDigCfg and type(DigConfig) == "table" and type(DigConfig.Cursor) == "function" then
                    local okC, cur = pcall(DigConfig.Cursor, round, now)
                    if okC and type(cur) == "number" and round.Center and round.Width then
                        isPerf = math.abs(cur - round.Center) <= (round.Width * (TreasureHuntConfig.PerfectShare or 0.4) / 2)
                    end
                end
                if isPerf then
                    hitTime = now
                    break
                end
            end
            RunService.Heartbeat:Wait()
        end

        if not hitTime or not autoTreasureEnabled or digEndedFlag then
            break
        end

        lastHitTime = hitTime
        local okH, hitRes = pcall(function()
            return THHit:InvokeServer(sessionId, round.Sequence, hitTime)
        end)

        if not okH or type(hitRes) ~= "table" then
            break
        end

        hitsDone = hitsDone + 1

        if hitRes.Ok == false or hitRes.Success == false or hitRes.Done or hitRes.Completed or hitRes.Finished or hitRes.Ended then
            break
        end

        local nextRound = hitRes.Round or hitRes.NextRound
        if type(nextRound) ~= "table" then
            break
        end
        round = nextRound
    end

    if not autoTreasureEnabled and activeDigSessionId and THCancel then
        local sid = activeDigSessionId
        activeDigSessionId = nil
        pcall(function() THCancel:InvokeServer(sid) end)
    end
    activeDigSessionId = nil

    if hitsDone > 0 then
        local _, leftMaps = getTreasureState()
        Window:Notify({
            Title = "Treasure Dug!",
            Content = "Perfect Dig selesai di " .. tostring(th.Island or "Map") .. " (" .. hitsDone .. "x Hit) • Sisa map: " .. tostring(leftMaps),
            Style = "Success",
        })
    end
    return hitsDone > 0
end

FarmTab:CreateDropdown({
    Name = "Treasure Map Amount",
    Options = { "1", "10", "25", "Max" },
    Default = "1",
    Callback = function(option)
        selectedMapBatch = option
    end,
})

FarmTab:CreateToggle({
    Name = "Auto Treasure Map (Perfect Dig)",
    Description = "Teleport 1x ke X, jalan 10 stud tanpa lompat, lalu 100% Perfect Dig",
    Default = false,
    Callback = function(enabled)
        autoTreasureEnabled = enabled
        if not enabled then
            local hrp = getHRP()
            if hrp then hrp.Anchored = false end
            if activeDigSessionId and THCancel then
                local sid = activeDigSessionId
                activeDigSessionId = nil
                task.spawn(function()
                    pcall(function() THCancel:InvokeServer(sid) end)
                end)
            end
            return
        end

        task.spawn(function()
            local warnedEmpty = false
            while autoTreasureEnabled do
                local th, mapCount, hasActive = getTreasureState()

                if not hasActive then
                    if mapCount <= 0 then
                        if not warnedEmpty then
                            warnedEmpty = true
                            Window:Notify({
                                Title = "Treasure Map",
                                Content = "Treasure Map habis. Menunggu map baru...",
                                Style = "Warning",
                            })
                        end
                        task.wait(3)
                    elseif THUseMap then
                        warnedEmpty = false
                        local amt = pickMapAmount(mapCount)
                        local okU, uRes = pcall(function()
                            return THUseMap:InvokeServer(amt)
                        end)
                        if not okU or (type(uRes) == "table" and (uRes.Ok == false or uRes.Success == false or uRes.Error)) then
                            local msg = type(uRes) == "table" and (uRes.Reason or uRes.Error or uRes.Message)
                            if msg then
                                Window:Notify({ Title = "Treasure Map", Content = tostring(msg), Style = "Warning" })
                            end
                            task.wait(3)
                        else
                            local t = 0
                            while t < 2.5 and autoTreasureEnabled do
                                local _, _, act = getTreasureState()
                                if act then break end
                                task.wait(0.15)
                                t = t + 0.15
                            end
                        end
                    else
                        task.wait(2)
                    end
                else
                    warnedEmpty = false
                    runPerfectDigSession(th)
                    task.wait(1.0)
                end
            end
        end)
    end,
})
--// Egg Tab (Auto Hatch: katalog egg W1 & W2 otomatis, auto pindah pulau + teleport)
EggTab:CreateSection("Auto Hatch")

local EggService = RS:WaitForChild("RemoteServices", 10)
    and RS.RemoteServices:WaitForChild("EggService", 10)
local EggHatchRequested = EggService and EggService:WaitForChild("RE", 10)
    and EggService.RE:WaitForChild("EggHatchRequested", 10)
local EggHatchResult = EggService and EggService:FindFirstChild("RE")
    and EggService.RE:FindFirstChild("EggHatchResult")
local StopOfflineHatch = EggService and EggService:FindFirstChild("RE")
    and EggService.RE:FindFirstChild("StopOfflineHatch")

if not EggHatchRequested then
    warn("[Obsidian Hub] EggHatchRequested tidak ditemukan")
end

local HatchCounts = { 8, 3, 1 }
local eggSeq = 0
local selectedEggLabel = nil
local selectedHatchMode = "1"
local autoHatchEnabled = false
local hatchDelay = 0.3
local lastHatchResult = nil
local debugPrinted = 0

local BaseHubW1 = Vector3.new(9.7, -496.0, -1641.7)
local BaseHubW2 = Vector3.new(-3.0, 493.8, 7009.0)

local EggCache = {
    Pumpkin  = Vector3.new(-134.8, 885.7, -1725.3),
    Mushroom = Vector3.new(-5.9, 2032.5, -1924.8),
    Mycelium = Vector3.new(-21.3, 2032.5, -1931.8),
    Cactus   = Vector3.new(-202.5, 3632.5, -1862.8),
}

local okLE, LaunchEggConfig = pcall(function()
    return require(RS.Shared.Pets.LaunchEggConfig)
end)

local w1Eggs, w2Eggs, specialEggs = {}, {}, {}

if okLE and type(LaunchEggConfig) == "table" then
    for key, cfg in pairs(LaunchEggConfig) do
        if type(key) == "string" and type(cfg) == "table" and type(cfg.Pets) == "table" then
            local skip = cfg.Retired or cfg.ShowcaseOnly or cfg.Limited or key == "Test"
            if not skip then
                local wKey = (cfg.World == "TimeRift") and "TimeRift" or "Main"
                local entry = cfg.Island and portalByWorldId[wKey .. ":" .. cfg.Island] or nil
                local special = (cfg.Isolated == true) or (cfg.Island ~= nil and entry == nil)
                local info = {
                    key = key,
                    price = tonumber(cfg.Price) or 0,
                    world = wKey,
                    island = entry,
                    special = special,
                    order = entry and entryIndex(entry) or 0,
                }
                if special then
                    info.label = "[Special] " .. key .. " • " .. formatHugeNumber(info.price)
                    table.insert(specialEggs, info)
                elseif wKey == "TimeRift" then
                    info.label = "[W2] " .. key .. " • " .. formatHugeNumber(info.price)
                        .. " [" .. (entry and entry.id or "Spawn") .. "]"
                    table.insert(w2Eggs, info)
                else
                    info.label = "[W1] " .. key .. " • " .. formatHugeNumber(info.price)
                        .. " [" .. (entry and entry.id or "Spawn") .. "]"
                    table.insert(w1Eggs, info)
                end
            end
        end
    end
end

local function sortEggList(list)
    table.sort(list, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        if a.price ~= b.price then return a.price < b.price end
        return a.key < b.key
    end)
end
sortEggList(w1Eggs)
sortEggList(w2Eggs)
sortEggList(specialEggs)

local eggOptions, eggByLabel = {}, {}
for _, list in ipairs({ w1Eggs, w2Eggs, specialEggs }) do
    for _, info in ipairs(list) do
        table.insert(eggOptions, info.label)
        eggByLabel[info.label] = info
    end
end
selectedEggLabel = eggOptions[1]

local function getEggPosition(eggName)
    local root = workspace:FindFirstChild("Eggs")
    local folder = root and root:FindFirstChild(eggName)
    if not folder then return nil end
    local part = folder:FindFirstChild("Egg") or folder
    local ok, pos = pcall(function()
        return part:IsA("Model") and part:GetPivot().Position or part.Position
    end)
    if ok and typeof(pos) == "Vector3" then return pos end
    return nil
end

local function scanLoadedEggs()
    local root = workspace:FindFirstChild("Eggs")
    if not root then return end
    for _, child in ipairs(root:GetChildren()) do
        local pos = getEggPosition(child.Name)
        if pos then EggCache[child.Name] = pos end
    end
end

local lastEggTravel = {}

local function goToEggArea(info)
    if info.special then return end
    local hrp = getHRP()
    if not hrp then return end
    if lastEggTravel[info.key] and tick() - lastEggTravel[info.key] < 8 then return end

    local cached = EggCache[info.key]
    if cached and (hrp.Position - cached).Magnitude < 500 then return end

    lastEggTravel[info.key] = tick()

    if info.island then
        local lp = info.island.landingPos
        if not (typeof(lp) == "Vector3" and (hrp.Position - lp).Magnitude < 600) then
            travelToPortal(info.island, info.key)
        end
    else
        local hub = (info.world == "TimeRift") and BaseHubW2 or BaseHubW1
        if (hrp.Position - hub).Magnitude > 400 then
            hrp.CFrame = CFrame.new(hub + Vector3.new(0, 4, 0))
        end
    end

    local t = 0
    while t < 5 and not getEggPosition(info.key) do
        task.wait(0.2)
        t = t + 0.2
    end
end

local function ensureNearEgg(info, tight)
    local pos = getEggPosition(info.key)
    if pos then
        EggCache[info.key] = pos
    else
        goToEggArea(info)
        pos = getEggPosition(info.key) or EggCache[info.key]
    end

    local hrp = getHRP()
    if not (pos and hrp) then return false end
    local limit = tight and 6 or 18
    if (hrp.Position - pos).Magnitude > limit then
        local offset = tight and Vector3.new(0, 3, 0) or Vector3.new(0, 3, 7)
        hrp.CFrame = CFrame.new(pos + offset)
        task.wait(0.3)
    end
    return true
end

if EggHatchResult then
    EggHatchResult.OnClientEvent:Connect(function(res)
        lastHatchResult = res
        if debugPrinted < 5 then
            debugPrinted = debugPrinted + 1
            if type(res) == "table" then
                local t = {}
                for k, v in pairs(res) do table.insert(t, tostring(k) .. "=" .. tostring(v)) end
                print("[Obsidian Hub] EggHatchResult {" .. table.concat(t, ", ") .. "}")
            else
                print("[Obsidian Hub] EggHatchResult " .. tostring(res))
            end
        end
    end)
end

local function resultFailed(res)
    if type(res) ~= "table" then return false end
    return res.Success == false or res.Ok == false or res.Error ~= nil or res.Reason ~= nil
end

local function stopServerHatch()
    if StopOfflineHatch then
        pcall(function() StopOfflineHatch:FireServer() end)
    end
end

local function fireHatch(eggName, count)
    if not autoHatchEnabled then return false, "stopped" end
    if not EggHatchRequested then return false, "no remote" end
    eggSeq = eggSeq + 1
    lastHatchResult = nil
    EggHatchRequested:FireServer({
        Egg = eggName,
        Count = count,
        Seq = eggSeq,
        Auto = true,
    })

    local t = 0
    while t < 3 and lastHatchResult == nil do
        task.wait(0.05)
        t = t + 0.05
    end

    local res = lastHatchResult
    if res == nil then return true, nil end
    if resultFailed(res) then
        return false, tostring(res.Error or res.Reason or "failed")
    end
    return true, nil
end

--// UI Egg
EggTab:CreateDropdown({
    Name = "Select Egg",
    Options = eggOptions,
    Default = selectedEggLabel,
    Callback = function(option)
        selectedEggLabel = option
    end,
})

EggTab:CreateDropdown({
    Name = "Hatch Amount",
    Options = { "1", "3", "8", "Max" },
    Default = "1",
    Callback = function(option)
        selectedHatchMode = option
    end,
})

EggTab:CreateButton({
    Name = "Teleport to Selected Egg",
    Description = "Pindah pulau (kalau perlu) lalu teleport ke egg yang dipilih",
    Callback = function()
        local info = selectedEggLabel and eggByLabel[selectedEggLabel]
        if not info then
            Window:Notify({ Title = "Teleport Egg", Content = "Pilih egg dulu.", Style = "Warning" })
            return
        end
        task.spawn(function()
            lastEggTravel[info.key] = nil
            local found = ensureNearEgg(info, false)
            Window:Notify({
                Title = "Teleport Egg",
                Content = found and ("Teleport ke " .. info.key)
                    or ("Posisi " .. info.key .. " belum ditemukan" .. (info.special and " (egg khusus: datangi areanya dulu)" or ", coba dekati areanya sekali")),
                Style = found and "Success" or "Warning",
            })
        end)
    end,
})

EggTab:CreateToggle({
    Name = "Auto Hatch",
    Description = "Auto pindah pulau + teleport ke egg, lalu hatch (Max = jumlah terbesar yang mampu dibayar)",
    Default = false,
    Callback = function(enabled)
        autoHatchEnabled = enabled
        if not enabled then
            stopServerHatch()
            return
        end
        task.spawn(function()
            local loops = 0
            local lastGoodIdx = 1
            local tight = false
            local warnedMissing = false
            while autoHatchEnabled do
                local info = selectedEggLabel and eggByLabel[selectedEggLabel]
                if not info then
                    task.wait(1)
                else
                    loops = loops + 1
                    local found = ensureNearEgg(info, tight)
                    if not found and not info.special then
                        if not warnedMissing then
                            warnedMissing = true
                            Window:Notify({
                                Title = "Auto Hatch",
                                Content = "Posisi " .. info.key .. " belum ditemukan. Coba dekati area egg sekali.",
                                Style = "Warning",
                            })
                        end
                        task.wait(2)
                    else
                        warnedMissing = false

                        if selectedHatchMode == "Max" then
                            if loops % 8 == 1 then lastGoodIdx = 1 end
                            local coins = getPlayerCoins(info.world)
                            local hatched, tried = false, false
                            for i = lastGoodIdx, #HatchCounts do
                                if not autoHatchEnabled then break end
                                local c = HatchCounts[i]
                                local affordable = (coins == nil) or (info.price <= 0) or (coins >= info.price * c)
                                if affordable then
                                    tried = true
                                    local ok, err = fireHatch(info.key, c)
                                    if ok then
                                        lastGoodIdx = i
                                        hatched = true
                                        tight = false
                                        break
                                    elseif isDistanceError(err) then
                                        tight = true
                                        ensureNearEgg(info, true)
                                        break
                                    end
                                end
                            end
                            if not hatched then task.wait(tried and 1 or 1.5) end
                        else
                            local ok, err = fireHatch(info.key, tonumber(selectedHatchMode) or 1)
                            if ok then
                                tight = false
                            elseif isDistanceError(err) then
                                tight = true
                            elseif err ~= "stopped" then
                                task.wait(1)
                            end
                        end
                        task.wait(hatchDelay)
                    end
                end
            end
            stopServerHatch()
        end)
    end,
})

-- Simpan posisi egg yang termuat saat kamu berpindah area
task.spawn(function()
    while true do
        task.wait(5)
        pcall(scanLoadedEggs)
    end
end)

--// Event Tab (Advent Calendar Christmas: Auto Claim + Auto Restore Missed Days + Live Status)
EventTab:CreateSection("Advent Calendar (Christmas)")

local AdventService = waitPath(RS, "RemoteServices", "AdventCalendarService")
local AdventOpen = AdventService and waitPath(AdventService, "RF", "Open")
local AdventRestore = AdventService and waitPath(AdventService, "RF", "Restore")
local AdventSync = AdventService and waitPath(AdventService, "RF", "Sync")

local okAdvCfg, AdventConfig = pcall(function()
    return require(RS.Shared.Game.AdventCalendarConfig)
end)

local autoClaimAdvent = false
local autoRestoreAdvent = false

local function getAdventServerNow()
    if AdventSync then
        pcall(function() AdventSync:InvokeServer() end)
    end
    return workspace:GetServerTimeNow()
end

local function isAdventDayOpened(openedMask, day)
    openedMask = tonumber(openedMask) or 0
    if okAdvCfg and type(AdventConfig) == "table" and type(AdventConfig.IsOpened) == "function" then
        local ok, v = pcall(AdventConfig.IsOpened, openedMask, day)
        if ok and type(v) == "boolean" then return v end
    end
    return bit32.band(openedMask, bit32.lshift(1, day - 1)) ~= 0
end

local function getAdventToday(now)
    if okAdvCfg and type(AdventConfig) == "table" and type(AdventConfig.Today) == "function" then
        local ok, d = pcall(AdventConfig.Today, now)
        if ok and type(d) == "number" then return d end
    end
    if okAdvCfg and type(AdventConfig) == "table" and type(AdventConfig.StartsAt) == "number" then
        return math.floor((now - AdventConfig.StartsAt) / 86400) + 1
    end
    return 0
end

local function getThawGoal()
    return (okAdvCfg and type(AdventConfig) == "table" and tonumber(AdventConfig.ThawGoal)) or 50
end

local function getThawProgress(data, adv)
    local goal = getThawGoal()
    if okAdvCfg and type(AdventConfig) == "table" and type(AdventConfig.ThawProgress) == "function" then
        local ok, val = pcall(AdventConfig.ThawProgress, data, adv)
        if ok and type(val) == "number" then return val, goal end
    end
    if type(adv) ~= "table" or (tonumber(adv.ThawBase) or -1) < 0 then
        return 0, goal
    end
    local opened = tonumber(data and data.Statistics and data.Statistics.EggsOpened) or 0
    local prog = math.clamp(math.floor(opened) - (tonumber(adv.ThawBase) or 0), 0, goal)
    return prog, goal
end

local function isAdventResultOk(res)
    if res == true then return true end
    if type(res) == "table" then
        return res.Ok == true or res.Success == true or (res.Error == nil and res.Reason == nil)
    end
    return false
end

local adventGuiLabel = nil

local function setLabelText(lbl, text)
    if adventGuiLabel and adventGuiLabel.Parent then
        adventGuiLabel.Text = text
        return
    end

    local roots = {}
    pcall(function() if gethui then table.insert(roots, gethui()) end end)
    pcall(function() table.insert(roots, game:GetService("CoreGui")) end)
    local pg = Players.LocalPlayer and Players.LocalPlayer:FindFirstChild("PlayerGui")
    if pg then table.insert(roots, pg) end

    for _, root in ipairs(roots) do
        local ok, list = pcall(function() return root:GetDescendants() end)
        if ok and list then
            for _, d in ipairs(list) do
                if d:IsA("TextLabel") and d.Text == "Status Restore: Memuat..." then
                    adventGuiLabel = d
                    d.Text = text
                    return
                end
            end
        end
    end

    if type(lbl) == "table" then
        for _, m in ipairs({ "Set", "SetText", "Update", "UpdateText" }) do
            if type(lbl[m]) == "function" then
                pcall(lbl[m], text)
                pcall(lbl[m], lbl, text)
                return
            end
        end
    elseif typeof(lbl) == "Instance" then
        local tl = lbl:IsA("TextLabel") and lbl or lbl:FindFirstChildWhichIsA("TextLabel", true)
        if tl then
            adventGuiLabel = tl
            tl.Text = text
        end
    end
end

local adventStatusLabel = nil

local function updateAdventStatusLabel()
    local data = getProfileData()
    local adv = data and data.AdventCalendar
    if type(adv) ~= "table" then
        setLabelText(adventStatusLabel, "Status Restore: Data Advent belum termuat...")
        return
    end

    local now = workspace:GetServerTimeNow()
    local maxDays = (okAdvCfg and type(AdventConfig) == "table" and tonumber(AdventConfig.DoorCount)) or 25
    local today = math.clamp(getAdventToday(now), 0, maxDays)
    local openedMask = tonumber(adv.Opened) or 0

    local nextMissed = nil
    local missedTotal = 0
    for day = 1, today - 1 do
        if not isAdventDayOpened(openedMask, day) then
            missedTotal = missedTotal + 1
            if not nextMissed then
                nextMissed = day
            end
        end
    end

    if not nextMissed then
        setLabelText(adventStatusLabel, "Status Restore: Semua missed days sudah di-claim!")
        return
    end

    local prog, goal = getThawProgress(data, adv)
    local need = math.max(0, goal - prog)
    if need <= 0 then
        setLabelText(
            adventStatusLabel,
            string.format("Day %d SIAP restore! (%d/%d Egg) • Sisa %d hari terlewat", nextMissed, prog, goal, missedTotal)
        )
    else
        setLabelText(
            adventStatusLabel,
            string.format("Day %d belum di-claim (sisa %d hari) • Syarat: Hatch %d/%d Egg (kurang %d)", nextMissed, missedTotal, prog, goal, need)
        )
    end
end

local function checkAndClaimAdvent(includeRestore)
    if not AdventOpen then return end
    local data = getProfileData()
    local adv = data and data.AdventCalendar
    if type(adv) ~= "table" then return end

    local now = getAdventServerNow()
    local maxDays = (okAdvCfg and type(AdventConfig) == "table" and tonumber(AdventConfig.DoorCount)) or 25
    local today = math.clamp(getAdventToday(now), 0, maxDays)
    if today <= 0 then return end

    local openedMask = tonumber(adv.Opened) or 0

    for _, day in ipairs({ today, today - 1 }) do
        if day >= 1 and not isAdventDayOpened(openedMask, day) then
            local ok, res = pcall(function()
                return AdventOpen:InvokeServer(day)
            end)
            if ok and isAdventResultOk(res) then
                Window:Notify({
                    Title = "Advent Calendar",
                    Content = "Berhasil claim hadiah Day " .. tostring(day) .. "!",
                    Style = "Success",
                })
                task.wait(0.4)
            end
        end
    end

    if includeRestore and AdventRestore then
        data = getProfileData()
        adv = data and data.AdventCalendar
        openedMask = (type(adv) == "table" and tonumber(adv.Opened)) or openedMask
        for day = 1, today - 1 do
            if not autoRestoreAdvent then break end
            if not isAdventDayOpened(openedMask, day) then
                local prog, goal = getThawProgress(data, adv)
                if prog < goal then
                    break
                end
                local ok, res = pcall(function()
                    return AdventRestore:InvokeServer(day)
                end)
                if ok and isAdventResultOk(res) then
                    Window:Notify({
                        Title = "Advent Calendar",
                        Content = "Berhasil restore hadiah Day " .. tostring(day) .. "!",
                        Style = "Success",
                    })
                    task.wait(0.5)
                    data = getProfileData()
                    adv = data and data.AdventCalendar
                    openedMask = (type(adv) == "table" and tonumber(adv.Opened)) or openedMask
                else
                    break
                end
            end
        end
    end

    updateAdventStatusLabel()
end

EventTab:CreateToggle({
    Name = "Auto Claim Advent Calendar",
    Description = "Otomatis claim hadiah harian Christmas Advent Calendar saat waktunya tiba",
    Default = false,
    Callback = function(enabled)
        autoClaimAdvent = enabled
        if not enabled then return end
        task.spawn(function()
            while autoClaimAdvent do
                pcall(checkAndClaimAdvent, autoRestoreAdvent)
                for _ = 1, 20 do
                    if not autoClaimAdvent then break end
                    task.wait(1)
                end
            end
        end)
    end,
})

EventTab:CreateToggle({
    Name = "Auto Restore Missed Days",
    Description = "Otomatis claim hari terlewat begitu syarat thaw (50 egg) terpenuhi",
    Default = false,
    Callback = function(enabled)
        autoRestoreAdvent = enabled
        if not enabled then return end
        task.spawn(function()
            while autoRestoreAdvent do
                if not autoClaimAdvent then
                    pcall(checkAndClaimAdvent, true)
                end
                for _ = 1, 10 do
                    if not autoRestoreAdvent then break end
                    task.wait(1)
                end
            end
        end)
    end,
})

adventStatusLabel = EventTab:CreateLabel({
    Text = "Status Restore: Memuat...",
    Style = "Default",
})

-- Update status live tiap 2 detik (hanya baca Replica lokal, 0 remote)
task.spawn(function()
    while true do
        pcall(updateAdventStatusLabel)
        task.wait(2)
    end
end)

--// Settings Tab
SettingsTab:CreateSection("Anti-AFK")

local VirtualUser = game:GetService("VirtualUser")
local antiAfkEnabled = true
local antiAfkConn = nil

local function setAntiAfk(enabled)
    antiAfkEnabled = enabled
    if enabled then
        if not antiAfkConn then
            local lp = Players.LocalPlayer
            if lp then
                antiAfkConn = lp.Idled:Connect(function()
                    if not antiAfkEnabled then return end
                    pcall(function()
                        VirtualUser:CaptureController()
                        VirtualUser:ClickButton2(Vector2.new())
                    end)
                end)
            end
        end
    else
        if antiAfkConn then
            antiAfkConn:Disconnect()
            antiAfkConn = nil
        end
    end
end

-- Otomatis aktif saat script di-load
setAntiAfk(true)

SettingsTab:CreateToggle({
    Name = "Anti-AFK",
    Description = "Mencegah kick/restart otomatis setelah 20 menit diam (otomatis ON saat load)",
    Default = true,
    Callback = function(enabled)
        setAntiAfk(enabled)
    end,
})

SettingsTab:CreateSection("Interface")

SettingsTab:CreateLabel({
    Text = "Press K anytime to open or close this window.",
    Style = "Default",
})

SettingsTab:CreateLabel({
    Text = "Click - in the topbar to minimize to the live FPS & Ping pill.",
    Style = "Default",
})
