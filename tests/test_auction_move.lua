local function setup(addon, mock)
    mock.combat = false
    GoldPilotDB, GoldPilotCharDB = {}, {}
    AuctionHouseFrame = CreateFrame("Frame")
    addon.Modules:enableAll()
    return AuctionHouseFrame
end

return {
    ["la ventana de la subasta se arrastra y vuelve donde se dejó"] = function(addon, mock)
        local frame = setup(addon, mock)
        mock.fire("AUCTION_HOUSE_SHOW")
        assert(frame.scripts.OnDragStart and frame.scripts.OnDragStop, "se puede arrastrar")
        frame.scripts.OnDragStart(frame)
        frame.left, frame.top = 300.4, 700.6
        frame.scripts.OnDragStop(frame)
        assert(GoldPilotCharDB.ahWindow.x == 300 and GoldPilotCharDB.ahWindow.y == 701)
        frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
        mock.fire("AUCTION_HOUSE_SHOW")
        assert(frame.point[1] == "TOPLEFT" and frame.point[3] == "BOTTOMLEFT" and frame.x == 300 and frame.y == 701)
        AuctionHouseFrame = nil
    end,
    ["desactivar el ajuste olvida la posición y no deja arrastrar"] = function(addon, mock)
        local frame = setup(addon, mock)
        GoldPilotCharDB.ahWindow = { x = 10, y = 20 }
        mock.fire("AUCTION_HOUSE_SHOW")
        addon.Settings.set("ahMove", false)
        assert(GoldPilotCharDB.ahWindow == nil)
        frame.scripts.OnDragStart(frame)
        frame.left, frame.top = 1, 2
        frame.scripts.OnDragStop(frame)
        assert(GoldPilotCharDB.ahWindow == nil)
        AuctionHouseFrame = nil
    end,
}
