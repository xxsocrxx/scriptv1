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

--// Egg Tab (Auto Hatch: deteksi egg otomatis, auto pindah pulau, 1 / 3 / 8 / Max)
EggTab:CreateSection("Auto Hatch")

local EggService = RS:WaitForChild("RemoteServices", 10)
    and RS.RemoteServices:WaitForChild("EggService", 10)
local EggHatchRequested = EggService and EggService:WaitForChild("RE", 10)
    and EggService.RE:WaitForChild("EggHatchRequested", 10)
local EggHatchResult = EggService and EggService:FindFirstChild("RE")
    and EggService.RE:FindFirstChild("EggHatchResult")

if not EggHatchRequested then
    warn("[Obsidian Hub] EggHatchRequested tidak ditemukan")
end

local HatchCounts = { 8, 3, 1 }
local eggSeq = 0
local selectedEgg = nil
local selectedHatchMode = "1"
local autoHatchEnabled = false
local hatchDelay = 0.3
local lastHatchResult = nil
local debugPrinted = 0

--// Cache egg: nama -> { pos = Vector3, island = entry|nil }
local EggCache = {
    Pumpkin  = { pos = Vector3.new(-134.8, 885.7, -1725.3) },
    Mushroom = { pos = Vector3.new(-5.9, 2032.2, -1924.8) },
    Mycelium = { pos = Vector3.new(-21.1, 2033.0, -1931.9) },
}

-- Tentukan pulau egg dari posisi (landing terdekat dengan ketinggian mirip)
local function islandForPos(pos)
    local best, bestD
    if okLandings and type(IslandLandings) == "table" then
        for _, e in ipairs(portalEntries) do
            local l = IslandLandings[e.id]
            local p = type(l) == "table" and l.Position
            if typeof(p) == "Vector3" and math.abs(p.Y - pos.Y) < 200 then
                local d = (p - pos).Magnitude
                if not bestD or d < bestD then
                    best, bestD = e, d
                end
            end
        end
    end
    return best
end

local function cacheEgg(name, pos)
    EggCache[name] = { pos = pos, island = islandForPos(pos) }
end

for name, info in pairs(EggCache) do
    info.island = islandForPos(info.pos)
end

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

-- Scan egg yang sedang dimuat -> masuk cache; kembalikan daftar nama (urut pulau)
local function scanEggs()
    local root = workspace:FindFirstChild("Eggs")
    if root then
        for _, child in ipairs(root:GetChildren()) do
            local pos = getEggPosition(child.Name)
            if pos then cacheEgg(child.Name, pos) end
        end
    end
    local names = {}
    for name in pairs(EggCache) do table.insert(names, name) end
    table.sort(names, function(a, b)
        local ia = EggCache[a].island and entryIndex(EggCache[a].island) or 0
        local ib = EggCache[b].island and entryIndex(EggCache[b].island) or 0
        if ia ~= ib then return ia < ib end
        return a < b
    end)
    return names
end

--// Pindah pulau dengan verifikasi (hanya RF.Travel)
local function travelStrict(entry)
    local landing = okLandings and type(IslandLandings) == "table" and IslandLandings[entry.id]
    local target = type(landing) == "table" and landing.Position or nil
    if not (IslandTravel and typeof(target) == "Vector3") then return false end
    pcall(function() IslandTravel:InvokeServer(entry.id) end)
    task.wait(0.8)
    local hrp = getHRP()
    return hrp ~= nil and (hrp.Position - target).Magnitude < 250
end

local lastEggTravel = {}

local function goToEggIsland(eggName)
    local info = EggCache[eggName]
    if not (info and info.island) then return end
    local hrp = getHRP()
    if not hrp then return end
    if (hrp.Position - info.pos).Magnitude < 500 then return end -- sudah di pulau itu
    if lastEggTravel[eggName] and tick() - lastEggTravel[eggName] < 8 then return end
    lastEggTravel[eggName] = tick()

    travelToPortal(info.island)

    -- tunggu egg dimuat (streaming)
    local t = 0
    while t < 4 and not getEggPosition(eggName) do
        task.wait(0.2)
        t = t + 0.2
    end
end

-- Dekati egg (pindah pulau dulu bila perlu); tidak teleport kalau sudah dekat
local function ensureNearEgg(eggName, tight)
    local pos = getEggPosition(eggName)
    if pos then
        cacheEgg(eggName, pos)
    else
        goToEggIsland(eggName)
        pos = getEggPosition(eggName) or (EggCache[eggName] and EggCache[eggName].pos)
    end

    local hrp = getHRP()
    if not (pos and hrp) then return end
    local limit = tight and 6 or 18
    if (hrp.Position - pos).Magnitude > limit then
        local offset = tight and Vector3.new(0, 3, 0) or Vector3.new(0, 3, 7)
        hrp.CFrame = CFrame.new(pos + offset)
        task.wait(0.3)
    end
end

--// Hasil hatch dari server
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

local function fireHatch(eggName, count)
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

--// UI
local eggOptions = scanEggs()
selectedEgg = eggOptions[1]

local eggDropdown = EggTab:CreateDropdown({
    Name = "Select Egg",
    Options = eggOptions,
    Default = selectedEgg,
    Callback = function(option)
        selectedEgg = option
    end,
})

local function refreshEggDropdown()
    eggOptions = scanEggs()
    if not selectedEgg or not EggCache[selectedEgg] then
        selectedEgg = eggOptions[1]
    end
    for _, m in ipairs({ "Refresh", "SetOptions", "UpdateOptions" }) do
        if type(eggDropdown) == "table" and type(eggDropdown[m]) == "function" then
            pcall(eggDropdown[m], eggDropdown, eggOptions)
            break
        end
    end
end

EggTab:CreateButton({
    Name = "Refresh Egg List",
    Description = "Scan egg di area sekarang & gabungkan dengan egg yang sudah tersimpan",
    Callback = function()
        refreshEggDropdown()
        Window:Notify({
            Title = "Egg List",
            Content = #eggOptions .. " egg: " .. table.concat(eggOptions, ", "),
            Style = "Success",
        })
    end,
})

EggTab:CreateButton({
    Name = "Scan All Islands",
    Description = "Kunjungi tiap pulau yang sudah terbuka untuk mendeteksi egg-nya, lalu kembali",
    Callback = function()
        task.spawn(function()
            local hrp = getHRP()
            local startCF = hrp and hrp.CFrame
            local visited = 0
            for _, entry in ipairs(portalEntries) do
                if not travelStrict(entry) then break end -- berhenti di pulau yang belum terbuka
                visited = visited + 1
                task.wait(2.5) -- tunggu egg di-stream
                scanEggs()
            end
            hrp = getHRP()
            if hrp and startCF then hrp.CFrame = startCF end
            refreshEggDropdown()
            Window:Notify({
                Title = "Scan Islands",
                Content = visited .. " pulau dipindai. Egg: " .. table.concat(eggOptions, ", "),
                Style = "Success",
            })
        end)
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

EggTab:CreateToggle({
    Name = "Auto Hatch",
    Description = "Auto pindah pulau + teleport ke egg, lalu hatch (Max = jumlah terbesar yang bisa)",
    Default = false,
    Callback = function(enabled)
        autoHatchEnabled = enabled
        if not enabled then return end
        task.spawn(function()
            local loops = 0
            local lastGoodIdx = 1
            local tight = false
            while autoHatchEnabled do
                if not selectedEgg then
                    selectedEgg = scanEggs()[1]
                    task.wait(1)
                else
                    loops = loops + 1
                    ensureNearEgg(selectedEgg, tight)

                    if selectedHatchMode == "Max" then
                        if loops % 8 == 1 then lastGoodIdx = 1 end
                        local hatched = false
                        for i = lastGoodIdx, #HatchCounts do
                            if not autoHatchEnabled then break end
                            local ok, err = fireHatch(selectedEgg, HatchCounts[i])
                            if ok then
                                lastGoodIdx = i
                                hatched = true
                                tight = false
                                break
                            elseif err and string.find(string.lower(err), "far") then
                                tight = true
                                ensureNearEgg(selectedEgg, true)
                                break
                            end
                        end
                        if not hatched then task.wait(1) end
                    else
                        local ok, err = fireHatch(selectedEgg, tonumber(selectedHatchMode) or 1)
                        if ok then
                            tight = false
                        elseif err and string.find(string.lower(err), "far") then
                            tight = true
                        else
                            task.wait(1)
                        end
                    end
                    task.wait(hatchDelay)
                end
            end
        end)
    end,
})

-- Cache egg otomatis saat kamu berpindah area (tanpa perlu klik apa pun)
task.spawn(function()
    while true do
        task.wait(5)
        pcall(scanEggs)
    end
end)l + Auto Buy Selected / All Portal)
--// Teleports Tab (Auto Teleport Portal + Auto Buy Berurutan + Masuk Pulau)
TeleportTab:CreateSection("Portals & Teleports")

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")

local function waitPath(root, ...)
    local cur = root
    for _, name in ipairs({ ... }) do
        cur = cur and cur:WaitForChild(name, 10)
        if not cur then return nil end
    end
    return cur
end

local IslandService = waitPath(RS, "RemoteServices", "IslandService")
local IslandUnlockRequested = IslandService and waitPath(IslandService, "RE", "IslandUnlockRequested")
local IslandUnlockResult = IslandService and waitPath(IslandService, "RE", "IslandUnlockResult")
local IslandTravel = IslandService and waitPath(IslandService, "RF", "Travel")

if not (IslandUnlockRequested and IslandTravel) then
    warn("[Obsidian Hub] IslandService remote tidak ditemukan")
end

local okICfg, IslandConfig = pcall(function()
    return require(RS.Shared.Progression.IslandConfig)
end)
local okLandings, IslandLandings = pcall(function()
    return require(RS.Shared.Progression.IslandLandings)
end)
local okWCfg, WorldConfig = pcall(function()
    return require(RS.Shared.Progression.WorldConfig)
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

--// Data pulau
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

--// State
local selectedPortalLabel = portalOptions[1]
local autoBuySelectedPortal = false
local autoBuyAllPortals = false
local autoPortalDelay = 1.5
local unlockedPortals = {}
local notifiedPortalWait = {}
local lastPurchaseError = {}

-- Fallback posisi gerbang portal (hasil scan)
local PortalFallback = {
    ["Sky Island"]   = { Vector3.new(9.7, -496.0, -1641.7) },
    ["Autumn"]       = { Vector3.new(-30.1, -496.5, -1642.9), Vector3.new(31.4, -52.2, -1807.0) },
    ["Mushroom"]     = { Vector3.new(-70.1, -495.8, -1642.9), Vector3.new(-23.8, 879.7, -1686.1) },
    ["Desert"]       = { Vector3.new(-110.1, -496.5, -1643.5) },
    ["Crystal Cave"] = { Vector3.new(16.0, -462.4, -1592.2) },
    ["Volcano"]      = { Vector3.new(-71.9, -464.0, -1591.1) },
    ["Shadow Realm"] = { Vector3.new(-28.0, -464.0, -1592.1) },
    ["Heaven"]       = { Vector3.new(-115.8, -464.0, -1591.1) },
}

local function pivotOf(inst)
    if not inst then return nil end
    local ok, pos = pcall(function()
        return inst:IsA("Model") and inst:GetPivot().Position or inst.Position
    end)
    if ok and typeof(pos) == "Vector3" then return pos end
    return nil
end

-- Kandidat posisi dekat gerbang portal (urut dari yang paling mungkin)
local function getPortalPositions(entry)
    local list = {}

    local portalsRoot = workspace:FindFirstChild("Portals")
    local portalsFolder = portalsRoot and portalsRoot:FindFirstChild("Portals")
    local p1 = pivotOf(portalsFolder and portalsFolder:FindFirstChild(entry.portalName))
    if p1 then table.insert(list, p1) end

    local nextRoot = workspace:FindFirstChild("NextPortals")
    local p2 = pivotOf(nextRoot and nextRoot:FindFirstChild(entry.portalName))
    if p2 then table.insert(list, p2) end

    if #list == 0 and PortalFallback[entry.id] then
        for _, v in ipairs(PortalFallback[entry.id]) do
            table.insert(list, v)
        end
    end

    return list
end

local function entryIndex(entry)
    for i, e in ipairs(portalEntries) do
        if e.id == entry.id then return i end
    end
    return 0
end

-- Tandai portal ini dan semua sebelumnya sudah dimiliki (wajib berurutan)
local function markOwned(entryOrName)
    local idx = 0
    for i, e in ipairs(portalEntries) do
        if e == entryOrName or e.id == entryOrName then idx = i break end
    end
    for i = 1, idx do
        unlockedPortals[portalEntries[i].id] = true
        notifiedPortalWait[portalEntries[i].id] = nil
    end
end

-- Cek kepemilikan dari data player (best-effort, tanpa teleport)
local function scanOwnedFromData(entry)
    local lp = Players.LocalPlayer
    if not lp then return false end
    local function match(s)
        s = string.lower(tostring(s))
        return s == string.lower(entry.id) or s == string.lower(entry.portalName)
    end
    for k, v in pairs(lp:GetAttributes()) do
        if match(k) and v == true then return true end
    end
    for _, fname in ipairs({ "Islands", "UnlockedIslands", "IslandsUnlocked", "Data", "PlayerData" }) do
        local f = lp:FindFirstChild(fname)
        if f then
            local c = f:FindFirstChild(entry.id) or f:FindFirstChild(entry.portalName)
            if c and (not c:IsA("ValueBase") or c.Value == true or (type(c.Value) == "number" and c.Value > 0)) then
                return true
            end
        end
    end
    return false
end

-- Portal pertama (urut Order) yang belum dibeli, sampai batas index
local function firstUnownedUpTo(maxIdx)
    for i = 1, math.min(maxIdx or #portalEntries, #portalEntries) do
        local e = portalEntries[i]
        if not unlockedPortals[e.id] then
            if scanOwnedFromData(e) then
                markOwned(e)
            else
                return e
            end
        end
    end
    return nil
end

--// Masuk / teleport ke pulau (terverifikasi)
local function travelToPortal(entry)
    if not entry then return false end

    local landing = okLandings and type(IslandLandings) == "table" and IslandLandings[entry.id]
    local target = type(landing) == "table" and landing.Position or nil
    if typeof(target) ~= "Vector3" then target = nil end

    local function arrived()
        local hrp = getHRP()
        return hrp and target and (hrp.Position - target).Magnitude < 250
    end

    -- 1) RF.Travel (coba nama pulau, lalu PortalName kalau beda)
    if IslandTravel then
        local args = { entry.id }
        if entry.portalName ~= entry.id then table.insert(args, entry.portalName) end
        for _, arg in ipairs(args) do
            local ok, res = pcall(function()
                return IslandTravel:InvokeServer(arg)
            end)
            task.wait(0.6)
            if arrived() then return true end
            -- Kalau tidak ada posisi tujuan untuk diverifikasi, percaya balasan server
            if ok and not target and (res == true or (type(res) == "table" and res.Success ~= false)) then
                return true
            end
        end
    end

    -- 2) Fallback: teleport langsung ke titik tujuan pulau
    local hrp = getHRP()
    if hrp and target then
        hrp.CFrame = CFrame.new(target + Vector3.new(0, 4, 0))
        return true
    end

    return false
end

--// Hasil unlock dari server
if IslandUnlockResult then
    IslandUnlockResult.OnClientEvent:Connect(function(res)
        if type(res) ~= "table" then return end
        local name = res.IslandName or res.Island or res.Name
        if res.Success == true and name then
            markOwned(name)
            lastPurchaseError[name] = nil
            Window:Notify({
                Title = "Portal Unlocked",
                Content = "Berhasil membuka pulau: " .. tostring(name),
                Style = "Success",
            })
            for _, entry in ipairs(portalEntries) do
                if entry.id == name then
                    task.delay(0.25, function() travelToPortal(entry) end)
                    break
                end
            end
        elseif res.Success == false and name then
            local err = tostring(res.Error or res.Reason or res.Message or "")
            lastPurchaseError[name] = err ~= "" and err or "unknown"
            local low = string.lower(err)
            if string.find(low, "already") or string.find(low, "owned") then
                markOwned(name)
            end
        end
    end)
end

--// Beli portal (tanpa teleport dulu; teleport ke gerbang hanya jika TooFar)
local function tryBuyPortal(entry, notifyIfPoor)
    if not entry then return false end
    if unlockedPortals[entry.id] then return true end
    if not IslandUnlockRequested then return false end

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

    if not getHRP() then return false end

    local candidates = { false }
    for _, p in ipairs(getPortalPositions(entry)) do table.insert(candidates, p) end

    for _, pos in ipairs(candidates) do
        local tries = pos and 3 or 1
        for attempt = 1, tries do
            if unlockedPortals[entry.id] then return true end
            local hrp = getHRP()
            if not hrp then return false end

            if pos then
                hrp.CFrame = CFrame.new(pos + Vector3.new(0, ({ 4, 2, 0 })[attempt], 0))
                task.wait(0.3)
            end

            lastPurchaseError[entry.id] = nil
            pcall(function()
                IslandUnlockRequested:FireServer({ Action = "Purchase", Island = entry.id })
            end)

            local t = 0
            while t < 1.2 and not unlockedPortals[entry.id] and not lastPurchaseError[entry.id] do
                task.wait(0.1)
                t = t + 0.1
            end

            if unlockedPortals[entry.id] then return true end

            local err = lastPurchaseError[entry.id]
            if err and not string.find(string.lower(err), "far") then
                return false -- coin kurang / prasyarat / error lain: berhenti
            end
        end
    end

    return unlockedPortals[entry.id] == true
end

--// UI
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
    Description = "Teleport ke pulau yang dipilih (terverifikasi + fallback)",
    Callback = function()
        local entry = portalLabelToEntry[selectedPortalLabel]
        if not entry then
            Window:Notify({ Title = "Teleport", Content = "Pilih portal dulu.", Style = "Warning" })
            return
        end
        task.spawn(function()
            local ok = travelToPortal(entry)
            Window:Notify({
                Title = "Teleport",
                Content = ok and ("Teleport ke " .. entry.id) or ("Gagal teleport ke " .. entry.id),
                Style = ok and "Success" or "Warning",
            })
        end)
    end,
})

TeleportTab:CreateToggle({
    Name = "Auto Buy Selected Portal",
    Description = "Beli berurutan sampai portal terpilih (yang sudah dibeli di-skip tanpa teleport)",
    Default = false,
    Callback = function(enabled)
        autoBuySelectedPortal = enabled
        if not enabled then return end
        notifiedPortalWait = {}
        task.spawn(function()
            while autoBuySelectedPortal do
                local sel = portalLabelToEntry[selectedPortalLabel]
                local target = sel and firstUnownedUpTo(entryIndex(sel))
                if not target then
                    Window:Notify({ Title = "Auto Buy Portal", Content = "Portal terpilih sudah terbuka!", Style = "Success" })
                    break
                end
                tryBuyPortal(target, true)
                task.wait(autoPortalDelay)
            end
        end)
    end,
})

TeleportTab:CreateToggle({
    Name = "Auto Buy All / Best Portal",
    Description = "Beli portal berikutnya yang belum terbuka secara berurutan",
    Default = false,
    Callback = function(enabled)
        autoBuyAllPortals = enabled
        if not enabled then return end
        notifiedPortalWait = {}
        task.spawn(function()
            while autoBuyAllPortals do
                local target = firstUnownedUpTo(#portalEntries)
                if not target then
                    Window:Notify({ Title = "Auto Buy Portal", Content = "Semua pulau sudah terbuka!", Style = "Success" })
                    break
                end
                tryBuyPortal(target, true)
                task.wait(autoPortalDelay)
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
