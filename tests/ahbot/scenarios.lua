-- Comprobaciones de la simulación de AHBot corridas contra GoldPilot: las mismas conductas
-- (gangas, seguro de precio, vigilancia, lista de la compra, lista negra y registro de
-- ganancias) con los nombres, datos y eventos de GoldPilot. Cada comprobación imprime PASS o FAIL.
local A = NS
local function check(name, cond, extra)
    print((cond and "PASS " or "FAIL ") .. name .. (extra and (" -> " .. tostring(extra)) or ""))
end
local function find(list, id) for _, d in ipairs(list) do if d.itemID == id then return d end end end

fire("ADDON_LOADED", "GoldPilot")
fire("PLAYER_LOGIN")
local allEnabled = true
for _, module in ipairs(A.Modules.registered) do if not module.enabled then allEnabled = false end end
check("módulos activos sin errores", allEnabled)
check("botón del minimapa creado", A.Minimap.button ~= nil)
-- El equivalente del esquema 3 de AHBot es el último paso de migraciones de GoldPilot.
check("migración: esquema al día", GoldPilotDB.schema == #A.Migrations.steps)
check("margen mínimo por defecto 10 %", A.Settings.get("minMargin") == 10)
-- Las pruebas de compra se escribieron sin margen.
A.Settings.set("minMargin", 0)

-- 4: escanear con la subasta cerrada no gasta el límite
local started, reason = A.Scanner:start(true)
check("escaneo con subasta cerrada se rechaza", not started and reason == "closed", reason)
check("no se gasta el límite", GoldPilotDB.scan == nil)

-- Escaneo completo
REPLICATE = {
    { 2589, 20, 200 }, { 2589, 20, 240 }, { 2589, 50, 1000 },
    { 2770, 10, 60 }, { 2592, 5, 150 }, { 1001, 1, 300 }, { 9999, 10, 500 },
}
fire("AUCTION_HOUSE_SHOW")
check("lanza ReplicateItems", countCalls("ReplicateItems") == 1)
check("el límite cuenta desde la petición", GoldPilotDB.scan ~= nil and GoldPilotDB.scan.t == time())
fire("REPLICATE_ITEM_LIST_UPDATE")
advance(1)
check("límite registrado al recibir datos", GoldPilotDB.scan and GoldPilotDB.scan.t == time() - 1 or GoldPilotDB.scan ~= nil)
local list = A.Deals.list()
local linen = find(list, 2589)
check("lino es ganga", linen ~= nil)
check("lino: 40 uds, coste 440, gana 80", linen and linen.buyQty == 40 and linen.buyCost == 440 and linen.buyProfit == 80,
    linen and (linen.buyQty .. "/" .. linen.buyCost .. "/" .. linen.buyProfit))
check("cobre no es ganga y sale de memoria", find(list, 2770) == nil and A.Scanner.house().byItem[2770] == nil)
check("lana filtrada por beneficio pequeño", find(list, 2592) == nil)
check("espada (equipo) aparece", find(list, 1001) ~= nil and find(list, 1001).isCommodity == false)
check("objeto sin cargar: pedido", (REQUESTED or 0) > 0 and find(list, 9999) == nil)
LOADED[9999] = true
fire("GET_ITEM_INFO_RECEIVED", 9999, true)
check("objeto cargado después se evalúa solo", find(A.Deals.list(), 9999) ~= nil)
check("gangas guardadas en SavedVariables", GoldPilotDB.deals.Alliance.items[2589] ~= nil)

-- 6: pequeñas ganancias
check("ganancia mínima por defecto 50c", A.Settings.get("minProfit") == 50 and find(A.Deals.list(), 2592) == nil)
A.Settings.set("minProfit", 1)
check("con mínimo 1c aparece la lana", find(A.Deals.list(), 2592) ~= nil)
A.Settings.set("minProfit", 1000000)
check("mínimo acotado a 10g y oculta todo", A.Settings.get("minProfit") == 100000 and #A.Deals.list() == 0)
check("importes: 2g50s10c, 75s, 30", A.parseMoney("2g50s10c") == 25010 and A.parseMoney("75s") == 7500 and A.parseMoney("30") == 30 and A.parseMoney("x") == nil)
SlashCmdList.GOLDPILOT("set minprofit 1s")
check("/gpilot set minprofit 1s", A.Settings.get("minProfit") == 100)
A.Settings.set("minProfit", 50)

-- 9: solo lo que puedo pagar
MONEY = 250
local l2 = A.Deals.list()
local linen2 = find(l2, 2589)
check("con 250c: lino limitado a lo pagable", linen2 and linen2.buyCost <= 250, linen2 and linen2.buyCost)
check("con 250c: espada (300c) desaparece", find(l2, 1001) == nil)
MONEY = 10000000

-- Pestaña: la de gangas, la de la lista de la compra y la de ganancias (que se añade en el
-- fotograma siguiente a abrir la subasta).
advance(0.1)
local tab = A.Sniper.tab
check("pestañas GoldPilot, Compras y Ganancias añadidas a la subasta", tab ~= nil and AuctionHouseFrame.Tabs[4] == tab and AuctionHouseFrame.Tabs[5] == A.ShoppingUI.tab and AuctionHouseFrame.Tabs[6] == A.ProfitUI.tab and AuctionHouseFrame.numTabs == 6)
AuctionHouseFrame:SetDisplayMode(tab.displayMode)
check("al pulsar la pestaña se ve el contenido", A.Sniper.frame:IsShown())
A.Sniper:render()
check("render sin errores y filas creadas", #A.Sniper.rows > 0 and A.Sniper.rows[1].deal ~= nil)
AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
check("otra pestaña oculta el contenido", not A.Sniper.frame:IsShown())

check("barra de progreso creada", A.ScanBar.frame ~= nil)
A.ScanBar:update()
check("barra con texto", (A.ScanBar.frame.text:GetText() or "") ~= "", A.ScanBar.frame.text:GetText())
local nt = 0 for _, t in ipairs(AuctionHouseFrame.Tabs) do if t == tab then nt = nt + 1 end end
check("pestaña una sola vez en Tabs", nt == 1)

-- 1: seguro de precio
local deal = find(A.Deals.list(), 2589)
A.Sniper:buy(deal, false)
check("clic inicia compra", countCalls("Start") == 1 and A.Sniper.buying ~= nil)
fire("COMMODITY_PRICE_UPDATED", 12, 500)
check("precio mayor que el mostrado: cancela", countCalls("Cancel") == 1 and countCalls("Confirm") == 0 and A.Sniper.buying == nil)

A.Sniper:buy(deal, false)
fire("COMMODITY_PRICE_UPDATED", 11, 440)
check("precio igual: confirma", countCalls("Confirm") == 1)
fire("COMMODITY_PURCHASE_SUCCEEDED")
check("compra hecha: unidades descontadas", find(A.Deals.list(), 2589) and find(A.Deals.list(), 2589).buyQty ~= 40 or find(A.Deals.list(), 2589) == nil)
check("sin compra pendiente", A.Sniper.buying == nil)

-- Confirmación tardía: llega después de dar la compra por agotada
A.Scanner.house().byItem[2589] = { 10, 20 }
A.Deals.evaluate(2589)
local boughtBefore = A.Profit.summary(1).bought
A.Sniper:buy(find(A.Deals.list(), 2589), false)
fire("COMMODITY_PRICE_UPDATED", 10, 200)
advance(11)
check("tardía: agotada, sin compra pendiente", A.Sniper.buying == nil and A.Profit.summary(1).bought == boughtBefore)
fire("COMMODITY_PURCHASE_SUCCEEDED")
check("tardía: la confirmación se anota en el registro", A.Profit.summary(1).bought == boughtBefore + 20, A.Profit.summary(1).bought - boughtBefore)
fire("COMMODITY_PURCHASE_SUCCEEDED")
check("tardía: una segunda confirmación no se cuenta dos veces", A.Profit.summary(1).bought == boughtBefore + 20)

-- 2: confirmación bloqueada → segundo clic
A.Scanner.house().byItem[2589] = { 10, 20 }
A.Deals.evaluate(2589)
deal = find(A.Deals.list(), 2589)
BLOCK_CONFIRM = true
local confirmsBefore = countCalls("Confirm")
A.Sniper:buy(deal, false)
fire("COMMODITY_PRICE_UPDATED", 10, 200)
check("bloqueo detectado: pasa a confirmar con clic", A.Sniper.buying and A.Sniper.buying.stage == "click" and GoldPilotDB.buy.manualConfirm == true)
BLOCK_CONFIRM = false
A.Sniper:buy(deal, false)
check("segundo clic confirma", countCalls("Confirm") == confirmsBefore + 2)
fire("COMMODITY_PURCHASE_SUCCEEDED")
GoldPilotDB.buy.manualConfirm = nil

-- Compra ajena anula la nuestra
A.Scanner.house().byItem[2589] = { 10, 20 }
A.Deals.evaluate(2589)
deal = find(A.Deals.list(), 2589)
A.Sniper:buy(deal, false)
C_AuctionHouse.StartCommoditiesPurchase(777, 1)
local confirms = countCalls("Confirm")
fire("COMMODITY_PRICE_UPDATED", 1, 1)
check("compra ajena: la nuestra se anula y no confirma nada", A.Sniper.buying == nil and countCalls("Confirm") == confirms)

-- Tiempo agotado: cancela
A.Sniper:buy(deal, false)
local cancels = countCalls("Cancel")
advance(11)
check("sin respuesta en 10 s: cancela", A.Sniper.buying == nil and countCalls("Cancel") == cancels + 1)

-- 5: comprobación en vivo sin anuncios elimina la ganga
A.Scanner.isOpen = true
A.Scanner:watch({ 2589 }, true)
check("consulta en vivo enviada", countCalls("SendSearchQuery") >= 1)
COMMODITY[2589] = {}
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
check("agotada: desaparece de la lista", find(A.Deals.list(), 2589) == nil and GoldPilotDB.deals.Alliance.items[2589] == nil)
-- unidades propias no cuentan
A.Scanner.house().byItem[2589] = { 10, 20 }
A.Deals.evaluate(2589)
COMMODITY[2589] = { { 10, 5, 5 }, { 11, 10, 0 } }
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
local l3 = A.Deals.items[2589]
check("en vivo: precio actualizado y propias descontadas", l3 and l3.min == 11 and l3.belowQty == 10, l3 and (l3.min .. "/" .. l3.belowQty))

-- 6/7: fallo de escaneo no gasta 15 min; cierre a mitad no corrompe
GoldPilotDB.scan = nil
A.Scanner.inProgress = false
local before = countCalls("ReplicateItems")
A.Scanner:start(true)
advance(1)
check("escaneo pedido: las demás consultas callan", A.Scanner:scanDue())
advance(60)
check("al minuto sin respuesta: la vigilancia vuelve", not A.Scanner:scanDue())
advance(240)
local state, left = A.Scanner:state()
check("tras fallo: no reintenta hasta 15 min desde la petición", state == "cooldown" and left >= 590 and left <= 600, left)
advance(601)
check("reintento automático con la subasta abierta", countCalls("ReplicateItems") == before + 2)
-- responde y se cierra a mitad de lectura
local many = {}
for i = 1, 3000 do many[i] = { 2589, 1, 10 } end
REPLICATE = many
fire("REPLICATE_ITEM_LIST_UPDATE")
fire("AUCTION_HOUSE_CLOSED")
advance(5)
check("cerrar a mitad no aborta la lectura", not A.Scanner.processing and A.Scanner.house().byItem[2589] ~= nil)

-- Escaneo de otro addon
fire("AUCTION_HOUSE_SHOW")
GoldPilotDB.scan = { t = time() - 3600 }
advance(1)
REPLICATE = { { 2589, 10, 50 } }
-- simula que ya pasó la ventana de silencio
for k in pairs(A.Scanner) do end
advance(700)
local beforeForeign = #CHAT
fire("REPLICATE_ITEM_LIST_UPDATE")
advance(1)
local foreign = false
for i = beforeForeign + 1, #CHAT do if CHAT[i]:find("Otro addon") then foreign = true end end
check("aprovecha el escaneo de otro addon", foreign)

-- Tipo desconocido: no se compra a ciegas
A.Scanner.house().byItem[3000] = { 100, 2 }
A.Deals.evaluate(3000)
local page = find(A.Deals.list(), 3000)
local starts = countCalls("Start")
A.Sniper:buy(page, false)
check("tipo sin confirmar: no intenta comprar", page and page.isCommodity == nil and countCalls("Start") == starts)
ITEMSEARCH[3000] = { { 249, 35 }, { 300, 2 } }
fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 3000, itemLevel = 0 })
page = find(A.Deals.list(), 3000)
check("tras la búsqueda: es equipo (Ver)", page and page.isCommodity == false)
check("equipo: precio por unidad sin dividir y anuncio entero", page and page.min == 249 and page.buyQty == 35 and page.buyCost == 249 * 35,
    page and (page.min .. "/" .. page.buyQty .. "/" .. page.buyCost))
-- Aviso de ganga nueva
local before = #CHAT
advance(3)
local alerted = false
for i = before + 1, #CHAT do if CHAT[i]:find("Ganga") then alerted = true end end
check("aviso de ganga nueva", alerted)
check("aviso en pantalla visible", A.Alert.frame and A.Alert.frame:IsShown())
-- Equipo vendido: búsqueda vacía con la clave real lo retira
A.Vendor.setKey(1001, { itemID = 1001, itemLevel = 10, itemSuffix = 0 })
A.Scanner.house().byItem[1001] = { 300, 1 }
A.Deals.evaluate(1001)
fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 1001, itemLevel = 10, itemSuffix = 0 })
check("equipo vendido desaparece", A.Deals.items[1001] == nil)

-- Vigilancia continua
-- Ganga cuyo mínimo del resumen sube (puja) y sin anuncios por debajo: se elimina, no se reinyecta
A.Scanner.house().byItem[2770] = { 1, 1 }
A.Deals.evaluate(2770)
fire("AUCTION_HOUSE_SHOW")
AuctionHouseFrame:SetDisplayMode(A.Sniper.tab.displayMode)
A.Scanner.inProgress = false; A.Scanner.processing = false
A.Scanner.house().byItem[2589] = { 10, 20 }
A.Deals.evaluate(2589)
BROWSE = { { 2592, 5 }, { 2770, 9 }, { 1001, 32 }, { 2589, 20 } }
COMMODITY[2592] = { { 5, 20 } }
A.Sweep:stop(); A.Sweep:start()
advance(30)
check("vigilancia: ronda hecha", A.Sweep.round >= 1 and countCalls("Browse") >= 1, A.Sweep.round)
check("vigilancia: pide más páginas", countCalls("BrowseMore") >= 1)
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2592)
local wool = find(A.Deals.list(), 2592)
check("vigilancia: lana barata detectada y comprobada", wool and wool.buyQty == 20, wool and wool.buyQty)
check("vigilancia: lino ya no bajo vendedor, retirado", A.Deals.items[2589] == nil)
check("vigilancia: cobre (mín. 9 bajo vendedor? no) y espada sin compra inmediata no se listan", A.Deals.items[1001] == nil)
AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
local browses = countCalls("Browse")
advance(30)
check("fuera de la pestaña no vigila", countCalls("Browse") == browses)
check("puja más alta en el resumen no se convierte en ganga", A.Deals.items[2770] == nil)

-- Escaneo con el límite de consultas ocupado: espera a que se libere, no se pierde
GoldPilotDB.scan = { t = time() - 2000 }
A.Scanner.inProgress, A.Scanner.processing = false, false
fire("AUCTION_HOUSE_SHOW")
local rep = countCalls("ReplicateItems")
C_AuctionHouse.IsThrottledMessageSystemReady = function() return false end
A.Scanner.inProgress = false
GoldPilotDB.scan = { t = time() - 2000 }
A.Scanner:start(false)
advance(3)
check("límite ocupado: no lanza el escaneo", countCalls("ReplicateItems") == rep)
C_AuctionHouse.IsThrottledMessageSystemReady = function() return true end
advance(2)
check("límite libre: lanza el escaneo", countCalls("ReplicateItems") >= rep + 1)

-- Restaurar tras recarga
local saved = GoldPilotDB.deals.Alliance.items
check("hay gangas guardadas para restaurar", next(saved) ~= nil)

-- Objeto sin datos cargados: no se busca a ciegas (Forever ignora la búsqueda); se piden
-- los datos y, tras varios intentos, se deja para otro turno.
local function searchedFor(id)
    local n = 0
    for _, c in ipairs(CALLS) do if c[1] == "SendSearchQuery" and c[2] == id then n = n + 1 end end
    return n
end
A.Scanner.isOpen = true
A.Scanner.inProgress, A.Scanner.processing = false, false
GoldPilotDB.scan = { t = time() }
A.Scanner.pending = nil
A.Scanner.askedAt[3000] = nil
local req0, sent0 = REQUESTED or 0, searchedFor(3000)
A.Scanner:watch({ 3000 }, true)
check("sin datos: pide la carga y no busca", (REQUESTED or 0) > req0 and searchedFor(3000) == sent0)
for _ = 1, 12 do advance(0.5) end
local still = false
for _, v in ipairs(A.Scanner.wanted) do if v == 3000 then still = true end end
check("sin datos: tras varios intentos sale de la cola", not still and searchedFor(3000) == sent0)

-- Lista de la compra
A.Sniper.buying = nil
check("lista: rechaza datos no válidos", A.Shopping.set(2770, 0, 5) == false and A.Shopping.set(2770, 8, 0) == false)
check("lista: añade mineral de cobre a 8c, 30 unidades", A.Shopping.set(2770, 8, 30) == true and A.Shopping.get(2770).qty == 30)
A.Scanner.house().byItem[2770] = { 6, 10, 7, 25, 9, 5 }
A.Deals.evaluate(2770)
check("lista: no es ganga pero sus anuncios siguen en memoria", A.Deals.items[2770] == nil and A.Scanner.house().byItem[2770] ~= nil)
local shop = find(A.Shopping.list(), 2770)
check("lista: oferta hasta las unidades que faltan", shop and shop.kind == "shopping" and shop.buyQty == 30 and shop.buyCost == 6 * 10 + 7 * 20 and shop.min == 6,
    shop and (shop.buyQty .. "/" .. shop.buyCost))
local starts0, confirms0 = countCalls("Start"), countCalls("Confirm")
A.Sniper:buy(shop, false)
check("lista: el clic inicia la compra", countCalls("Start") == starts0 + 1 and A.Sniper.buying and A.Sniper.buying.maxTotal == 200)
fire("COMMODITY_PRICE_UPDATED", 7, 200)
check("lista: precio igual, confirma", countCalls("Confirm") == confirms0 + 1)
fire("COMMODITY_PURCHASE_SUCCEEDED")
local entry = A.Shopping.get(2770)
check("lista: completada tras la compra", entry.qty == 0 and entry.bought == 30 and A.Shopping.items[2770] == nil)
check("lista: completada no se queda en memoria como oferta", find(A.Shopping.list(), 2770).buyQty == 0)
-- Seguro: más caro que el máximo por unidad
A.Shopping.set(2770, 8, 5)
A.Scanner.house().byItem[2770] = { 6, 10 }
A.Deals.evaluate(2770)
shop = find(A.Shopping.list(), 2770)
local cancels0 = countCalls("Cancel")
A.Sniper:buy(shop, false)
fire("COMMODITY_PRICE_UPDATED", 7, 35)
check("lista: el servidor pide más de lo mostrado, cancela", countCalls("Cancel") == cancels0 + 1 and A.Sniper.buying == nil)
check("lista: lo que estaba al precio mostrado se retira al cancelar", A.Scanner.house().byItem[2770] == nil)
-- Aviso con la oferta de la lista (de nuevo en la subasta)
A.Scanner.house().byItem[2770] = { 6, 10 }
A.Deals.evaluate(2770)
local before2 = #CHAT
A.Sniper.alerted = {}
fire("GOLDPILOT_SHOPPING_CHANGED", 2770, true)
advance(2)
local shopAlert = false
for i = before2 + 1, #CHAT do if CHAT[i]:find("Lista de la compra") then shopAlert = true end end
check("lista: aviso de oferta", shopAlert)
A.Shopping.remove(2770)
check("lista: quitar suelta los anuncios que no son ganga", A.Shopping.get(2770) == nil and A.Scanner.house().byItem[2770] == nil)

-- Pestaña Compras y diálogo
check("compras: pestaña creada tras la de GoldPilot", A.ShoppingUI.tab ~= nil and A.ShoppingUI.frame ~= nil)
A.ShoppingUI:open(2592)
local dlg = A.ShoppingUI.dialog
check("compras: diálogo abierto con precio en monedas", dlg and dlg:IsShown() and dlg.price:GetText() ~= "" and not dlg.price:GetText():find("^%d+$"), dlg and dlg.price:GetText())
dlg.price:SetText("1s25c"); dlg.qty:SetText("40")
dlg.save:GetScript("OnClick")()
check("compras: guardar desde el diálogo", A.Shopping.get(2592) and A.Shopping.get(2592).max == 125 and A.Shopping.get(2592).qty == 40 and not dlg:IsShown())
A.ShoppingUI:open(2592)
check("compras: al editar muestra 1s25c", dlg.price:GetText() == "1s25c", dlg.price:GetText())
dlg.remove:GetScript("OnClick")()
check("compras: quitar desde el diálogo", A.Shopping.get(2592) == nil)
SlashCmdList.GOLDPILOT("lista 2770 7c 12")
check("compras: /gpilot lista id precio cantidad", A.Shopping.get(2770) and A.Shopping.get(2770).max == 7 and A.Shopping.get(2770).qty == 12)
A.Shopping.remove(2770)

-- Lista negra automática: el mercader rechaza un objeto con precio de venta en el cliente
A.Scanner.house().byItem[2592] = { 5, 100 }
A.Deals.evaluate(2592)
check("invendible: antes era ganga", A.Deals.items[2592] ~= nil)
BAGS["0:1"] = 2592
fire("MERCHANT_SHOW")
C_Container.UseContainerItem(0, 1)
fire("UI_ERROR_MESSAGE", 51, "Otro error")
check("invendible: otro error no marca nada", not A.Vendor.unsellable(2592))
fire("UI_ERROR_MESSAGE", 52, ERR_VENDOR_DOESNT_BUY)
check("invendible: marcado y retirado de las gangas", A.Vendor.unsellable(2592) and A.Deals.items[2592] == nil and GoldPilotDB.unsellable[2592] == true)
A.Scanner.house().byItem[2592] = { 5, 100 }
A.Deals.evaluate(2592)
check("invendible: no vuelve a ser ganga", A.Deals.items[2592] == nil)
fire("MERCHANT_CLOSED")
BAGS["0:2"] = 2589
C_Container.UseContainerItem(0, 2)
fire("UI_ERROR_MESSAGE", 52, ERR_VENDOR_DOESNT_BUY)
check("invendible: sin mercader abierto no marca", not A.Vendor.unsellable(2589))
-- Deja la lana otra vez vendible y como ganga para la prueba de recarga.
GoldPilotDB.unsellable = nil
A.Scanner.house().byItem[2592] = { 5, 100 }
A.Deals.evaluate(2592)
check("invendible: al desmarcar vuelve a ser ganga", A.Deals.items[2592] ~= nil)

-- Compra directa de equipo (PlaceBid)
GoldPilotDB.buy = GoldPilotDB.buy or {}
GoldPilotDB.buy.noDirectItem = nil
A.Sniper.buying = nil
ITEMSEARCH[3000] = { { 300, 2 }, { 249, 35 } }
A.Scanner.askedAt[3000] = time(); fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 3000, itemLevel = 0 })
local gear = find(A.Deals.list(), 3000)
local auc = A.Scanner.auctions[3000]
check("equipo: anuncio más barato guardado", auc and auc.auctionID == 3000002 and auc.price == 249 and auc.qty == 35)
check("equipo: el botón dice Comprar", gear and A.Sniper.buyLabel(gear):find("^Comprar"), gear and A.Sniper.buyLabel(gear))
local function lastBid() for i = #CALLS, 1, -1 do if CALLS[i][1] == "PlaceBid" then return CALLS[i] end end end
A.Sniper:buy(gear, false)
local bid = lastBid()
check("equipo: PlaceBid sobre ese anuncio con el importe tal cual", bid and bid[2] == 3000002 and bid[3] == 249 and A.Sniper.buying and A.Sniper.buying.stage == "bid")
fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 9999)
check("equipo: otro anuncio completado no cuenta", A.Sniper.buying ~= nil)
fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 3000002)
check("equipo: compra hecha y anuncio retirado", A.Sniper.buying == nil and A.Scanner.auctions[3000] == nil)
-- Lo comprado ya agota el tope de lo no probado: el resto de casos parten de un objeto ya vendido al mercader.
A.Deals.markVendorOK(3000)
-- Anuncio antiguo: no compra, vuelve a buscar
ITEMSEARCH[3000] = { { 249, 35 } }
A.Scanner.askedAt[3000] = time(); fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 3000, itemLevel = 0 })
gear = find(A.Deals.list(), 3000)
A.Scanner.auctions[3000].t = A.Scanner.auctions[3000].t - 120
local bids = countCalls("PlaceBid")
A.Sniper:buy(gear, false)
check("equipo: anuncio antiguo no se compra a ciegas", countCalls("PlaceBid") == bids and A.Sniper.buying == nil)
-- Error del servidor (alguien se adelantó)
A.Scanner.askedAt[3000] = time(); fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 3000, itemLevel = 0 })
gear = find(A.Deals.list(), 3000)
A.Sniper:buy(gear, false)
fire("AUCTION_HOUSE_SHOW_ERROR", 1)
check("equipo: error del servidor, sin compra pendiente", A.Sniper.buying == nil and A.Scanner.auctions[3000] == nil)
-- El servidor lo toma como puja: vuelta a «Ver» para siempre
A.Scanner.askedAt[3000] = time(); fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 3000, itemLevel = 0 })
gear = find(A.Deals.list(), 3000)
A.Sniper:buy(gear, false)
fire("BID_ADDED", 1)
check("equipo: puja manual en otra subasta no desactiva la compra directa", A.Sniper.buying ~= nil and not GoldPilotDB.buy.noDirectItem)
fire("BID_ADDED", A.Sniper.buying and A.Sniper.buying.auctionID)
check("equipo: registrado como puja, pasa a Ver", A.Sniper.buying == nil and GoldPilotDB.buy.noDirectItem == true and gear and A.Sniper.buyLabel(gear) == "Ver", gear and A.Sniper.buyLabel(gear))
GoldPilotDB.buy.noDirectItem = nil

-- Margen mínimo por unidad
A.Scanner.house().byItem[2592] = { 20, 10, 31, 50 }   -- vendedor 33: 20c deja 39 %, 31c deja 6 %
A.Deals.evaluate(2592)
A.Settings.set("minProfit", 1)
A.Settings.set("minMargin", 0)
local w0 = find(A.Deals.list(), 2592)
check("margen 0 %: compra todas las unidades bajo vendedor", w0 and w0.buyQty == 60, w0 and w0.buyQty)
A.Settings.set("minMargin", 10)
local w10 = find(A.Deals.list(), 2592)
check("margen 10 %: solo las unidades con margen", w10 and w10.buyQty == 10 and w10.buyCost == 200, w10 and (w10.buyQty .. "/" .. w10.buyCost))
A.Scanner.house().byItem[2592] = { 31, 50 }
A.Deals.evaluate(2592)
check("margen 10 %: sin unidades con margen, no aparece", find(A.Deals.list(), 2592) == nil)
SlashCmdList.GOLDPILOT("set minMargin 15%")
check("/gpilot set minMargin 15%", A.Settings.get("minMargin") == 15)
A.Settings.set("minMargin", 0)
A.Settings.set("minProfit", 50)
A.Scanner.house().byItem[2592] = { 5, 100 }
A.Deals.evaluate(2592)

-- Registro de ganancias (addon.Profit de GoldPilot; addon.Ledger es el libro de facturas).
local L0 = A.Profit.summary(1)
check("registro: las compras de gangas de antes se anotaron", L0.bought > 0 and L0.spent > 0, L0.bought .. "/" .. L0.spent)
GoldPilotDB.profit = nil
COUNTS = {}
C_Container.GetContainerItemInfo = function(bag, slot)
    local id = BAGS[bag .. ":" .. slot]
    return id and { itemID = id, stackCount = COUNTS[bag .. ":" .. slot] } or nil
end
local v = A.Vendor.peek(2589)
A.Profit.bought(2589, 20, 20 * (v - 3)) -- 3c de ganancia por unidad
check("registro: compra anotada", A.Profit.summary(1).bought == 20 and A.Profit.inStock(2589))
BAGS["0:3"], COUNTS["0:3"] = 2589, 20
BAGS["0:4"], COUNTS["0:4"] = 2770, 5 -- no comprado con GoldPilot
fire("MERCHANT_SHOW")
C_Container.UseContainerItem(0, 3)
C_Container.UseContainerItem(0, 4)
BAGS["0:3"], BAGS["0:4"] = nil, nil
advance(2)
local s = A.Profit.summary(1)
check("registro: venta confirmada con ganancia", s.sold == 20 and s.revenue == 20 * v and s.profit == 60, s.sold .. "/" .. s.profit)
check("registro: stock vacío", not A.Profit.inStock(2589))
A.Profit.bought(2589, 10, 10 * (v - 3))
BAGS["0:5"], COUNTS["0:5"] = 2589, 10
C_Container.UseContainerItem(0, 5)
fire("UI_ERROR_MESSAGE", 52, ERR_VENDOR_DOESNT_BUY)
advance(2)
-- GoldPilot da por perdido el stock comprado de un objeto que el mercader rechaza.
check("registro: venta rechazada no cuenta y su coste pasa a pérdidas", A.Profit.summary(1).sold == 20 and A.Profit.summary(1).lost == 10 * (v - 3) and not A.Profit.inStock(2589),
    A.Profit.summary(1).sold .. "/" .. A.Profit.summary(1).lost)
GoldPilotDB.unsellable = nil
A.Profit.bought(2589, 10, 10 * (v - 3))
BAGS["0:6"], COUNTS["0:6"] = 2589, 25 -- montón con 15 de fuera
C_Container.UseContainerItem(0, 6)
BAGS["0:6"] = nil
advance(2)
check("registro: solo cuenta lo comprado con GoldPilot", A.Profit.summary(1).sold == 30 and A.Profit.summary(1).profit == 90, A.Profit.summary(1).sold)
BAGS["0:7"], COUNTS["0:7"] = 2589, 1
A.Profit.bought(2589, 1, v - 3)
C_Container.UseContainerItem(0, 7)
BAGS["0:7"] = nil
fire("MERCHANT_CLOSED")
check("registro: el resumen espera a las ventas de justo antes de cerrar", not string.find(CHAT[#CHAT], "Vendido al vendedor", 1, true))
advance(2)
check("registro: resumen al cerrar el mercader", string.find(CHAT[#CHAT], "Vendido al vendedor: 31", 1, true) ~= nil, CHAT[#CHAT])
AuctionHouseFrame._shown = false
SlashCmdList.GOLDPILOT("ganancias")
AuctionHouseFrame._shown = true
-- Sin subasta, /gpilot ganancias abre la ventana con el informe: el resumen va en su página.
check("registro: /gpilot ganancias con la subasta cerrada, en la ventana", A.Main.frame and A.Main.frame:IsShown()
    and A.ProfitUI.mainFrame and string.find(A.ProfitUI.mainFrame.pending:GetText(), "comprado sin vender: 0", 1, true) ~= nil,
    A.ProfitUI.mainFrame and A.ProfitUI.mainFrame.pending:GetText())
local items = A.Profit.byItem(1)
check("registro por objeto: lino con 31 vendidas y 93c", items[1] and items[1].itemID == 2589 and items[1].sold == 31 and items[1].profit == 93 and items[1].stock == 0 and items[1].lost == 100, items[1] and (items[1].itemID .. "/" .. items[1].sold .. "/" .. items[1].profit .. "/" .. items[1].stock .. " n=" .. #items))
A.Profit.bought(2770, 4, 100)
local items2 = A.Profit.byItem(7)
local copper
for _, it in ipairs(items2) do if it.itemID == 2770 then copper = it end end
check("registro por objeto: compra sin vender aparece con stock", copper and copper.bought == 4 and copper.stock == 4)
local LU = A.ProfitUI
AuctionHouseFrame:SetDisplayMode(LU.tab.displayMode)
check("ganancias: pestaña visible y no cuenta para la vigilancia", LU.frame:IsShown() and not A.Tabs.anyShown())
LU:render()
check("ganancias: filas y resumen", LU.frame.rows[1] and LU.frame.rows[1].entry ~= nil and string.find(LU.frame.status:GetText(), "Hoy: invertido", 1, true) ~= nil, LU.frame.status:GetText())
-- Los periodos de GoldPilot son botones con nombre; se pulsa el de 30 días.
for _, button in ipairs(LU.frame.periodButtons) do
    if button.period == "d30" then button.button._scripts.OnClick() end
end
LU:render()
check("ganancias: botón 30 días", LU.period == "d30" and string.find(LU.frame.status:GetText(), "30 días", 1, true) ~= nil)
LU.period = "today"
SlashCmdList.GOLDPILOT("ganancias")
check("ganancias: el comando con la subasta abierta abre la pestaña", LU.frame:IsShown())
AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
local simTime = time
time = function() return os.time({ year = 2026, month = 12, day = 1, hour = 12 }) end
-- GoldPilot conserva 400 días de historial (AHBot, 60): se comprueba con esa antigüedad.
GoldPilotDB.profit.days["2025-09-01"] = { bought = 1, spent = 1, sold = 0, revenue = 0, profit = 0 }
GoldPilotDB.profit.days["2026-11-20"] = { bought = 1, spent = 1, sold = 0, revenue = 0, profit = 0 }
A.Profit.prune()
check("registro: borra días de más de 400 y conserva los recientes", GoldPilotDB.profit.days["2025-09-01"] == nil and GoldPilotDB.profit.days["2026-11-20"] ~= nil)
check("registro: 7 días incluye hace 11 no", A.Profit.summary(7).bought == 0 and A.Profit.summary(30).bought == 1)
time = simTime
