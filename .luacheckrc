std = "lua51"
max_line_length = false
self = false
exclude_files = { "tests/", "tools/", "companion/", "dist/", ".agents/", "tmp*/", "goldpilot-test-*/", "companion-fixture-*/", "test-temp/" }

-- Globales que escribe el addon.
globals = {
    "GoldPilotCharDB",
    "GoldPilotDB",
    "SLASH_GOLDPILOT1",
    "SLASH_GOLDPILOT2",
    "SlashCmdList",
    "UISpecialFrames",
}

-- API y marcos del cliente de WoW Forever.
read_globals = {
    "STANDARD_TEXT_FONT",
    "AddonCompartmentFrame",
    "AuctionHouseFavoriteContextMenu",
    "AuctionHouseFrameDisplayMode",
    "BANK_CONTAINER",
    "BreakUpLargeNumbers",
    "C_AddOns",
    "C_AuctionHouse",
    "C_Container",
    "C_Timer",
    "ClearCursor",
    "CreateFrame",
    "Enum",
    "GameFontHighlight",
    "GameTooltip",
    "GetAddOnMetadata",
    "GetCursorInfo",
    "GetCursorPosition",
    "GetLocale",
    "GetMouseButtonClicked",
    "GetTime",
    "HandleModifiedItemClick",
    "ITEM_QUALITY_COLORS",
    "InCombatLockdown",
    "IsShiftKeyDown",
    "Minimap",
    "NUM_BANKBAGSLOTS",
    "NUM_TOTAL_EQUIPPED_BAG_SLOTS",
    "PanelTemplates_DeselectTab",
    "PanelTemplates_SelectTab",
    "PanelTemplates_SetNumTabs",
    "PanelTemplates_TabResize",
    "SOUNDKIT",
    "TomTom",
    "TooltipDataProcessor",
    "TooltipUtil",
    "UIParent",
    "UpdateUIPanelPositions",
    "UseContainerItem",
    "WorldMapFrame",
    "date",
    "debugprofilestop",
    "hooksecurefunc",
    "time",
    "tinsert",
}
