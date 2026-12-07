local ObsidianUI, GameInfo = ...

local Window = ObsidianUI:CreateWindow({
    Name = "Obsidian Hub",
    Subtitle = (GameInfo and GameInfo.Name) or "Test",
    ToggleKey = Enum.KeyCode.K,
})

local HomeTab = Window:CreateTab("Home")
HomeTab:CreateSection("Test Loader")
HomeTab:CreateProfileCard()
HomeTab:CreateLabel({
    Text = "VALID! Berhasil load dari games/tap_simulator.lua",
    Style = "Success",
})

Window:Notify({
    Title = "Loader VALID",
    Content = "Berhasil mendeteksi game: " .. tostring(GameInfo and GameInfo.Name or "Unknown"),
    Style = "Success",
})
