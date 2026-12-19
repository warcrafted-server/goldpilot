# TODO

## Alta

- [ ] Probar en el juego la 0.42.0 (ver [docs/COMPROBACIONES.md](docs/COMPROBACIONES.md))

- [ ] Probar en juego Mis subastas en vivo, también con equipo de sufijo

- [ ] Averiguar de dónde salió la referencia de 40 cobres «observado» para la «Gran maza de madera de abedul de poder» (se vende a más de 9 platas): tras vender equipo, mirar `GoldPilotDB.diag.venta` (id, clave, enlace, referencia). Revisar también la referencia del tooltip y de Ahora para equipo con sufijo.
- [ ] Probar en juego 0.36.1: el asistente de venta lee el mínimo de otros con equipo de sufijo y no sugiere precio sin él.
- [ ] Programa local (`.agents/plans/goldpilot-app/`): antes de distribuirlo, revisar las condiciones de uso de la API de Blizzard y empaquetarlo.
- [ ] Probar en juego los precios del programa: tooltip de un objeto sin escanear, `/gpilot diag`, botón y antigüedad.
- [ ] Blackwater: el programa local no baja la casa neutral porque el addon no guarda precios con esa clave.
- [ ] Probar en juego: Comercio, ventas a vendedor y «Cancelar» en Mis subastas.

- [ ] Probar en juego las tarjetas de Ahora para vender ya o esperar con varios días de datos de la aplicación.

## Media

- [ ] Leer `GoldPilotDB.diag.ofertas` tras un escaneo (`/gpilot diag ofertas` y `/reload`) y ajustar los umbrales con el reparto real de motivos.
- [ ] «Qué fabricar», pendiente: probar en el juego (abrir una profesión, visitar vendedores de componentes y mirar la pestaña Fabricar); botón para añadir los reactivos a GP Compras; integrarlo en Ahora; confirmar con el usuario las decisiones de valoración (producto al mínimo de subasta con aviso de precio hundido; bolsas con dos cifras; fianza fuera).
- [ ] Auditoría 2026-12-19 sin aplicar: guardas de combate en el redibujado de Sniper/Shopping, `AuctionTabs` y `ScanBar` (riesgo bajo: la subasta casi no se usa en combate); poda de `GoldPilotDB.ledger` (cuidado: alimenta el FIFO de Comercio); reserva de una variante `itemID:bonus` que hereda la del objeto base (un test sugiere que puede ser intencionado); `Profit.unsold` tras la medianoche; ROI de Ganancias con pérdidas incluidas.

- [ ] Mis subastas: comprobar en el juego si `GetOwnedAuctionInfo().buyoutAmount` de una pila que no es commodity ya es precio por unidad (el Scanner lo da por hecho y Mis subastas lo divide por la cantidad). Uno de los dos está mal; sin el dato real no se toca. Salió en la auditoría de Gemini del 2026-12-03.
- [ ] Auditoría (2026-12-03), no arreglado: posible carrera entre `Scanner:findKey` y la vigilancia si el servidor entrega las respuestas del resumen desordenadas. No está demostrada: al empezar la búsqueda la vigilancia se para y cada búsqueda nueva sustituye a la anterior. Vigilar si se pierden gangas tras buscar un equipo con variantes.
- [ ] Prueba «Routes procesa 600 puntos… en menos de 1,5 segundos» (tests/test_trail_route.lua): depende de la velocidad del equipo y falla con el PC cargado. Medir de otra forma o subir el margen.
- [ ] Traducciones automáticas (deDE, frFR, itIT, ptBR, ruRU, koKR, zhCN, zhTW): revisarlas con hablantes nativos cuando haya quien.
- [ ] Ejecutar /gpilot diag recetas en el juego y diseñar «Qué fabricar» con el resultado


- [ ] Ruta compacta (0.30.0): probar en juego antes de publicarla. Supone un nodo en cada posición conocida y topa en 24 paradas, así que la vuelta puede salir demasiado corta.
- [ ] Rutas: modo subir nivel, velocidad con montura y grabar la ruta propia.
- [ ] Probar en juego el terreno recorrido y el camino dibujado.
- [ ] Diagnóstico pendiente en juego: botín de mineral y correos de subastas canceladas a mano.
- [ ] Probar la casa de subastas neutral.
- [ ] PocketBank: acordar una API pública mínima (existencias por personaje) para que GoldPilot no duplique datos, y que PocketBank pueda mostrar valores de GoldPilot (requiere permiso para tocarlo).
- [ ] wowdata: importar los nodos observados por GoldPilot (`importar_obs.py`) para sustituir las semillas de Classic (requiere permiso para tocarlo).
## Pendiente de decisión del autor

- [ ] Pasar las decisiones «propuesta» de [docs/DECISIONES.md](docs/DECISIONES.md) a «aceptada» o cambiarlas.

## Baja

- [ ] Precio externo de otros addons: no se usa Auctionator ni TSM; solo se revisará más adelante si hay demanda.

## Descartado

- Tiempos de reaparición de nodos: la observación propia no los predice con muchos jugadores por capa (D8).
- Escaneo de resumen como el de Auctionator: el completo da también la mediana, en 30-40 s sin tirones.
- Automatizar acciones de subasta: requiere clic del jugador y rozaría las normas. Nunca un bot fuera del juego.
- Rama `addon-0.41-comprar-siguiente`: la sustituye la compra a un clic de AHBot (0.42.0).
- Comprar en la subasta para vender al vendedor como fuente de oro: medido el 2026-11-29, los bots lo dejan a 1 cobre del precio de vendedor (≈0,15 o por casa). Se mantiene la sección, pero no se invierte más en ella.
- Base de precios empaquetada en el addon: datos viejos presentados como actuales.
- Rotación estimada con la API de Blizzard y un recolector en un VPS: haría depender el addon de un servidor privado y no serviría a quien lo descargue.
