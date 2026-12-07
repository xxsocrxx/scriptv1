--[[
    Obsidian Hub — Main Game Loader
    VALID -> Load UI + Script Game | TIDAK VALID -> Kick
]]

local Players = game:GetService("Players")

local BASE_URL = "https://raw.githubusercontent.com/xxsocrxx/scriptv1/refs/heads/main/"
local UI_PATH = "ui.lua"

local SupportedGames = {
    [10629695169] = {
        Name = "Tap Simulator Reborn", -- boleh kamu ganti sesuai nama gamenya
        Script = "games/tap_simulator.lua",
    },
}

local function kickPlayer(reason)
    local lp = Players.LocalPlayer
    if not lp then
        Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
        lp = Players.LocalPlayer
    end
    lp:Kick(reason)
end

local function fetchAndCompile(relativePath)
    local url = BASE_URL .. relativePath .. "?t=" .. tostring(tick())
    local okHttp, raw = pcall(function()
        return game:HttpGet(url)
    end)
    if not okHttp or type(raw) ~= "string" or #raw == 0 then
        return nil, "Gagal download: " .. tostring(relativePath)
    end

    local fn, compileErr = loadstring(raw)
    if not fn then
        return nil, "Compile error (" .. tostring(relativePath) .. "): " .. tostring(compileErr)
    end

    return fn, nil
end

-- 1) Deteksi game saat ini
local currentGame = SupportedGames[game.GameId] or SupportedGames[game.PlaceId]

if not currentGame then
    kickPlayer(
        "\n[Obsidian Hub]\nGame ini tidak terdaftar di dalam daftar script.\n"
        .. "GameId: " .. tostring(game.GameId) .. " | PlaceId: " .. tostring(game.PlaceId)
    )
    return
end

-- 2) Load UI Library
local uiFn, uiErr = fetchAndCompile(UI_PATH)
if not uiFn then
    warn("[Obsidian Hub] " .. tostring(uiErr))
    return
end

local okUI, ObsidianUI = pcall(uiFn)
if not okUI or type(ObsidianUI) ~= "table" then
    warn("[Obsidian Hub] UI Library gagal dimuat: " .. tostring(ObsidianUI))
    return
end

-- 3) Load script khusus game
local gameFn, gameErr = fetchAndCompile(currentGame.Script)
if not gameFn then
    warn("[Obsidian Hub] " .. tostring(gameErr))
    return
end

local okRun, runErr = pcall(gameFn, ObsidianUI, currentGame)
if not okRun then
    warn("[Obsidian Hub] Error menjalankan " .. tostring(currentGame.Name) .. ": " .. tostring(runErr))
end
