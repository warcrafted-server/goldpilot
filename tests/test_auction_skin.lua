return {
    ["AuctionSkin: crea piezas nativas y usa fondo neutro sin atlas"] = function(addon, mock)
        local oldTexture = C_Texture
        C_Texture = nil
        local parent = CreateFrame("Frame", nil, UIParent)
        local panel = addon.AuctionSkin.Panel(parent)
        assert(#panel.nineSlice == 8)
        assert(panel.background.color[1] == 0.06 and panel.background.color[2] == 0.06
            and panel.background.color[3] == 0.06)

        local header = addon.AuctionSkin.Header(parent, {
            { key = "name", label = "Objeto", width = 100 },
            { key = "price", label = "Precio", width = 80, justify = "RIGHT", order = "desc" },
        })
        assert(#header.buttons == 2 and header.name.column.key == "name")
        assert(header.price.sortArrow:IsShown())
        assert(header.price.label:GetText() == "Precio")
        assert(header.price.label.wordWrap == false, "el rótulo de la cabecera se mantiene en una línea")
        assert(header.price.label.point[4] == -16, "el rótulo deja sitio para la flecha")

        local row = addon.AuctionSkin.Row(parent)
        assert(row:GetHeight() == 21 and row.selection.color[1] == 0.06 and row.highlight.color[1] == 0.06)
        local scroll = addon.AuctionSkin.ScrollBar(parent)
        assert(scroll.thumb and #scroll.arrows == 2 and scroll.thumb.color[1] == 0.55)
        scroll:SetRange(20, 5)
        scroll.arrows[2].scripts.OnClick(scroll.arrows[2])
        assert(scroll:GetValue() == 1)
        local called = false
        local button = addon.AuctionSkin.Button(parent, "Actualizar", 90, function() called = true end)
        assert(button.template == "UIPanelButtonTemplate" and button:GetText() == "Actualizar")
        button.scripts.OnClick(button)
        assert(called)
        local empty = addon.AuctionSkin.EmptyText(parent, "Sin resultados")
        assert(empty:GetText() == "Sin resultados" and empty.color[2] == 0.82)
        C_Texture = oldTexture
    end,

    ["AuctionSkin: usa atlas del cliente cuando están disponibles"] = function(addon, mock)
        local oldTexture = C_Texture
        C_Texture = { GetAtlasInfo = function(name)
            return { file = 1234, leftTexCoord = 0, rightTexCoord = 1,
                topTexCoord = 0, bottomTexCoord = 1, width = 64, height = 64 }
        end }
        local panel = addon.AuctionSkin.Panel(CreateFrame("Frame", nil, UIParent))
        assert(panel.background.atlas == "auctionhouse-background-index")
        assert(panel.nineSlice[1].atlas == "UI-Frame-InnerTopLeft")
        C_Texture = oldTexture
    end,
}
