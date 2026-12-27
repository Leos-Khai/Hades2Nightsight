-- A plain menu: a list of rows, read by screens.lua like the game's own menus.
local M = {}

local ROWS, ROW_HEIGHT, TOP = 14, 55, 150

-- The game finds button functions by name among its own globals.
function game.NightsightClose(screen)
	OnScreenCloseStarted(screen)
	CloseScreen(GetAllIds(screen.Components), 0.05)
	OnScreenCloseFinished(screen)
	ShowCombatUI(screen.Name)
end

function game.NightsightPress(screen, button)
	button.Press(screen, button)
end

M.close = game.NightsightClose

-- Each row has a text, and a press function unless it is only there to be read. The cursor starts on row number first.
function M.open(name, rows, first)
	local screen = { Name = name, BlockPause = true, Components = {}, OpenSound = "/SFX/Menu Sounds/BrokerMenuOpen",
		GamepadNavigation = { FreeFormSelectWrapY = false, FreeFormSelectStepDistance = 8, FreeFormSelectSuccessDistanceStep = 8,
			FreeFormSelectRepeatDelay = 0.6, FreeFormSelectRepeatInterval = 0.1 } }
	local components = screen.Components
	OnScreenOpened(screen)
	HideCombatUI(name)
	SetGamepadNavigation(screen)
	components.Background = CreateScreenComponent({ Name = "rectangle01", Group = "Menu_UI" })
	SetScale({ Id = components.Background.Id, Fraction = 4 })
	SetColor({ Id = components.Background.Id, Color = { 0, 0, 0, 1 } })
	components.CloseButton = CreateScreenComponent({ Name = "ButtonClose", Group = "Menu_UI_Backing", Scale = 0.7, X = ScreenCenterX, Y = 980 })
	components.CloseButton.OnPressedFunctionName = "NightsightClose"
	components.CloseButton.ControlHotkeys = { "Cancel" }
	components.CloseButton.MouseControlHotkeys = { "Cancel" }

	local columns = math.ceil(#rows / ROWS)
	local width = math.min(600, 1800 / columns)
	for i, row in ipairs(rows) do
		local column = math.floor((i - 1) / ROWS)
		local button = CreateScreenComponent({ Name = "ButtonDefault", Group = "Menu_UI_Rewards", Scale = 0.8,
			X = ScreenCenterX + (column - (columns - 1) / 2) * width, Y = TOP + (i - 1) % ROWS * ROW_HEIGHT })
		button.Screen, button.Press = screen, row.press
		if row.press then button.OnPressedFunctionName = "NightsightPress" end
		button.OnMouseOverFunctionName = "GenericMouseOverPresentation"
		AttachLua({ Id = button.Id, Table = button })
		CreateTextBox({ Id = button.Id, Text = row.text, FontSize = 20, Color = Color.White, Font = "P22UndergroundSCMedium",
			Justification = "Center" })
		components["Item" .. i] = button
	end
	wait(0.1)
	TeleportCursor({ DestinationId = (components["Item" .. first] or components.Item1).Id, ForceUseCheck = true })
	HandleScreenInput(screen)
end

return M
