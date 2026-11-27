# TODO

## Alta

- [ ] Programa local (`.agents/plans/goldpilot-app/`): tarea programada, botón «Actualizar precios» con la antigüedad de los datos y, antes de distribuirlo, revisar las condiciones de uso de la API de Blizzard y empaquetarlo.
- [ ] Probar en juego los precios del programa: tooltip de un objeto sin escanear y `/gpilot diag`.
- [ ] Blackwater: el programa local no baja la casa neutral porque el addon no guarda precios con esa clave.
- [ ] Rotación en Gangas: tus ventas, devoluciones y unidades en venta dentro del addon; calibrar los niveles de rotación con una semana de datos.
- [ ] Probar en juego: Comercio, ventas a vendedor, «Cancelar» en Mis subastas y quitar objetos de Mi lista.
- [ ] Mi lista: los nombres salen centrados; alinearlos a la izquierda.

## Media

- [ ] Rutas por valor y nivel de profesión, terreno recorrido y grabar la ruta propia.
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
- Automatizar acciones de subasta: requiere clic del jugador y rozaría las normas.
- Base de precios empaquetada en el addon: datos viejos presentados como actuales.
- Rotación estimada con la API de Blizzard y un recolector en un VPS: haría depender el addon de un servidor privado y no serviría a quien lo descargue.
