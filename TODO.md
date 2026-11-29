# TODO

## Alta

- [ ] Unir a master el addon 0.40.0 y 0.41.0 (worktree `wt-addon`, commits 7a0f216-68d7425) cuando el autor no esté jugando, y reiniciar el juego (hay un archivo Lua nuevo).
- [ ] Probar en juego el botón «Comprar siguiente» (0.41.0) con un material barato y con un objeto: que cada compra pida su clic, que cancele si el precio sube y que no compre variantes de equipo.
- [ ] Probar en juego «Vender al vendedor» con las subastas del programa (0.40.0) y que `GoldPilotDB.vendorPrices` se rellene.

- [ ] Probar en juego el precio en vivo de Gangas y Mi lista

- [ ] Probar en juego el tope de compra de Gangas

- [ ] Probar en juego Mis subastas en vivo, también con equipo de sufijo

- [ ] Averiguar de dónde salió la referencia de 40 cobres «observado» para la «Gran maza de madera de abedul de poder» (se vende a más de 9 platas): tras vender equipo, mirar `GoldPilotDB.diag.venta` (id, clave, enlace, referencia). Revisar también la referencia del tooltip y de Ahora para equipo con sufijo.
- [ ] Probar en juego 0.36.1: el asistente de venta lee el mínimo de otros con equipo de sufijo y no sugiere precio sin él.
- [ ] Programa local (`.agents/plans/goldpilot-app/`): antes de distribuirlo, revisar las condiciones de uso de la API de Blizzard y empaquetarlo.
- [ ] Probar en juego los precios del programa: tooltip de un objeto sin escanear, `/gpilot diag`, botón y antigüedad.
- [ ] Blackwater: el programa local no baja la casa neutral porque el addon no guarda precios con esa clave.
- [ ] Probar en juego Mi lista con precios de la aplicación sin escaneo, el asterisco y el aviso.
- [ ] Probar en juego: Comercio, ventas a vendedor, «Cancelar» en Mis subastas y quitar objetos de Mi lista.

- [ ] Probar en juego las tarjetas de Ahora para vender ya o esperar con varios días de datos de la aplicación.

## Media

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
- Automatizar acciones de subasta: requiere clic del jugador y rozaría las normas. Lo permitido es una compra por clic (botón «Comprar siguiente», 0.41.0); nunca un bot fuera del juego.
- Comprar en la subasta para vender al vendedor como fuente de oro: medido el 2026-11-29, los bots lo dejan a 1 cobre del precio de vendedor (≈0,15 o por casa). Se mantiene la sección, pero no se invierte más en ella.
- Base de precios empaquetada en el addon: datos viejos presentados como actuales.
- Rotación estimada con la API de Blizzard y un recolector en un VPS: haría depender el addon de un servidor privado y no serviría a quien lo descargue.
