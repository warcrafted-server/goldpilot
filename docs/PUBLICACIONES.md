# Cola de publicación en CurseForge

Cada versión es un commit completo en `master`: lleva `VERSION`, el TOC, el CHANGELOG y su nota en `docs/notas/`. Se publican **en orden**, de una en una. Para publicar una, se crea el tag sobre **su** commit y se sube con aprobación:

```
git tag v0.15.7 751f102
git push origin v0.15.7
```

El CI (`release.yml`) empaqueta exactamente ese commit y sube a CurseForge las notas generadas desde ese commit. Que `master` ya vaya por delante no afecta. Después de publicar una versión, marca aquí la fecha.

| Versión | Commit | Qué trae | Probada en el juego | Publicada |
|---|---|---|---|---|
| 0.15.6 | dd1e53e | Primera versión | sí | 2026-11-25 |
| 0.15.7 | 751f102 | Ahora: tarjeta de correo sin oro con recuento | no | no |
| 0.16.0 | 9b20bcc | Barra de progreso del escaneo y aviso al interrumpirlo | no | no |
| 0.16.1 | 830935e | Escaneo programado al acabar el límite de 15 min | barra sí; inicio automático no | 2026-11-26 (incluye 0.15.7 y 0.16.0) |
| 0.16.2 | bbc3914 | Barra con porcentaje y segundos también en la espera | no | 2026-11-27 (en v0.25.2) |
| 0.16.3 | 6f9d9e1 | Interno: temporizadores cancelables y mensajes entre módulos | no | 2026-11-27 (en v0.25.2) |
| 0.16.4 | 7951ef1 | Barra del escaneo a la derecha y «(est.)» en lugar de ~ | no | 2026-11-27 (en v0.25.2) |
| 0.16.5 | bff2de6 | Herramientas: notas de versión por archivo y generación en el CI | no hace falta | 2026-11-27 (en v0.25.2) |
| 0.16.6 | eee07f2 | Barra del escaneo con ancho según el texto | no | 2026-11-27 (en v0.25.2) |
| 0.17.0 | fcf0d4c | Ajustes declarativos, `/gpilot set` y ajuste de precios de la aplicación | no | 2026-11-27 (en v0.25.2) |
| 0.17.1 | 5989952 | Diagnóstico `/gpilot diag ah` | sí | 2026-11-27 (en v0.25.2) |
| 0.17.2 | 0bfb777 | Pausa de la cola de precios al comprar o vender (no estorba tus compras) | no | 2026-11-27 (en v0.25.2) |
| 0.18.0 | 2904367 | Asistente de venta en la subasta (precio sugerido, neto, «Usar este precio») | sí | 2026-11-27 (en v0.25.2) |
| 0.18.1 | 919453a | Aspecto del asistente de venta (fuera de la ventana, ajustado, confianza en palabras) | sí | 2026-11-27 (en v0.25.2) |
| 0.18.2 | edb6bf0 | Depósito del asistente de venta también con equipo | sí | 2026-11-27 (en v0.25.2) |
| 0.19.0 | 6068ce4 | Mis subastas: rebajadas, bien y vendidas, con cancelar | vista; cancelar no | 2026-11-27 (en v0.25.2) |
| 0.19.1 | 0e81777 | Estilo de GoldPilot en los recuadros de subasta y acentos corregidos | sí | 2026-11-27 (en v0.25.2) |
| 0.19.2 | 59645be | Precio del vendedor en el aviso y nombres más anchos | sí | 2026-11-27 (en v0.25.2) |
| 0.20.0 | 6f44be7 | Gangas en la pestaña Comprar | sí | 2026-11-27 (en v0.25.2) |
| 0.20.1 | 314d39d | Gangas: el clic carga los precios del objeto | sí | 2026-11-27 (en v0.25.2) |
| 0.21.0 | 3a973d2 | Gangas útiles: dos secciones, «Paga hasta», comprobación en vivo y filtro | sí | 2026-11-27 (en v0.25.2) |
| 0.21.1 | 97a18f4 | Gangas: reventa realista según el mercado actual | sí | 2026-11-27 (en v0.25.2) |
| 0.22.0 | 742fe40 | Gangas: casilla «Solo lo que puedo pagar» | sí | 2026-11-27 (en v0.25.2) |
| 0.23.0 | 369d172 | Pestaña Comercio: compras, ventas, ganancia de reventa y sin vender | no | 2026-11-27 (en v0.25.2) |
| 0.24.0 | c6eeb0f | Ventas a vendedor de lo comprado en subasta | no | 2026-11-27 (en v0.25.2) |
| 0.25.0 | 40ef396 | Mi lista de la compra con precio máximo y avisos | sí | 2026-11-27 (en v0.25.2) |
| 0.25.1 | 64795c2 | Mi lista: botones visibles | sí | 2026-11-27 (en v0.25.2) |
| 0.25.2 | f07257e | Mi lista: sin restos al quitar el último objeto | no | 2026-11-27 (incluye desde la 0.16.2) |
| 0.25.3 | c47d023 | Mis subastas: nombres estables durante el escaneo y mínimo sin cortar | no | 2026-11-28 (en v0.25.4) |
| 0.25.4 | c5a52db | URGENTE: asistente de venta sin sugerencias a ciegas con equipo de sufijo (aparte, sobre 0.25.3) | no | 2026-11-28 |
| 0.26.0 | 8437e40 | Precios del programa local opcional en tooltip, valoración y diagnóstico | no | 2026-12-02 |
| 0.27.0 | df92a69 | Gangas: columna de rotación y salidas estimadas (requiere el programa local) | no | no |
| 0.28.0 | 65abe6f | Botón «Actualizar precios» y antigüedad de los datos (requiere el programa local) | no | no |
| 0.28.1 | 3a5b9eb | Mi lista: nombres alineados a la izquierda | no | no |
| 0.28.2 | d59e163 | Rotación con 4 horas observadas (requiere el programa local) | no | no |
| 0.29.0 | 2910b57 | Gangas: tus ventas y devoluciones y unidades en venta al abrir un objeto | no | no |
| 0.30.0 | 542a58e | Ruta de recolección compacta (probar en juego antes: puede salir demasiado corta) | no | no |
| 0.30.1 | 6c6e9b7 | Interfaz más fluida con los datos del programa | no | no |
| 0.31.0 | 08d21a6 | Terreno recorrido: rutas por lo ya pisado y camino en el mapa | no | no |
| 0.32.0 | a110320 | Ahora: vender ya o esperar (requiere el programa local 0.5.0) | no | no |
| 0.33.0 | 0a9c169 | Gangas sin escanear (requiere el programa local 0.5.0) | no | no |
| 0.34.0 | 8fb18ba | Mi lista con los precios de la aplicación (requiere el programa local) | no | no |
| 0.35.0 | cf8a1e1 | Diagnóstico de recetas (/gpilot diag recetas) | no | no |
| 0.36.0 | d020fb6 | Cita de la API de Blizzard y caducidad a 30 días (publicar junto a las que requieren el programa) | no | no |
| 0.36.1 | 062312c | URGENTE: asistente de venta sugería precios muy bajos con equipo de sufijo | no | no |
| 0.37.0 | 2269396 | Precio en vivo en Gangas y Mi lista | no | no |
| 0.38.0 | d5760ee | Mis subastas en vivo | no | no |
| 0.39.0 | 1903912 | Gangas: tope de compra por rotación (requiere el programa local) | no | no |
| 0.40.0 | ed46771 | Gangas: ofertas al vendedor con los datos del programa y precio de vendedor guardado (requiere el programa local) | no | no |
| 0.41.0 | 6c4222e | Comercio: Libro y Comercio en una sola pestaña | no | no |
| 0.42.0 | 8dc80a0 | Fusión de AHBot: un único acceso a la subasta, compra a un clic para vender al vendedor, lista de la compra e informe de ganancias | no | no |
| 0.42.1 | dd81106 | Correcciones de la 0.42.0: pestañas, logo, equipo con variantes y error al publicar | no | no |
| 0.42.2 | 0d360cc | La comprobación tras una compra cancelada no espera a la cola de fondo | no | no |
| 0.43.0 | c34fdb1 | Ventana de la subasta movible | no | no |
| 0.43.1 | 62de5bd | La ganga se retira al cancelar por el seguro de precio | no | no |
| 0.44.0 | ec416e5 | Lista negra a mano y rechazo del mercader detectado por la bolsa | no | no |
| 0.45.0 | 69e6678 | Ventana de la lista negra con buscador y Ctrl+clic derecho | no | no |
| 0.45.1 | 5299b44 | Revisión interna con luacheck, sin cambios para el jugador | no | no |
| 0.46.0 | da49552 | Doce idiomas del cliente y README en inglés | no | no |
| 0.46.1 | b16eb68 | Mercader: sin lista negra por error con ventanas de confirmación; la recompra deshace la ganancia | no | no |
| 0.46.2 | fbb11e3 | Compras: seguro con precio 0, sin compras dobles y compra en vuelo al cerrar | no | no |
| 0.46.3 | cccdd69 | Robustez: eventos, registro, clic derecho del minimapa y pestañas | no | no |
| 0.46.4 | 2461dfc | Vigilancia: no borra gangas al cortar la ronda; cola de la subasta | no | no |
| 0.46.5 | 6617378 | Migraciones: copia de seguridad profunda y modo seguro | no | no |
| 0.46.6 | 379e7af | Combate: sin ventanas en combate | no | no |
| 0.46.7 | cf7e717 | Rendimiento: barra de escaneo, Mis subastas y buscador de la lista negra | no | no |
| 0.46.8 | 9e49b74 | Tope acumulado de lo no probado y poda de datos guardados | no | no |
| 0.51.6 | b99ee02 | Fabricar: correcciones de base (recetas, bolsas y banco, precios e historial) | no | no |
| 0.52.0 | afac859 | Fabricar: «Sube habilidad» incluye verdes, ordena por coste por punto y avisa del stock limitado | no | no |
| 0.53.0 | d75c521 | Fabricar: selector de venta, cantidades x1/x5/hasta gris, botón + GP Compras y reactivos por procedencia | no | no |
| 0.54.0 | 7ce0e04 | Fabricar: avisos de producto saturado, depósito en riesgo y reactivo con anuncio cebo; el equipo suma las unidades de sus variantes | no | no |
| 0.55.0 | bebe2b7 | Fabricar: los reactivos que sabes fabricar se valoran por el coste de sus materiales si sale más barato que comprarlos | no | no |
| 0.56.0 | 97d22e0 | Fabricar: vista «Plan de subida» con los pasos, el resumen y los reactivos del plan para + GP Compras | no | no |
| 0.57.0 | 96acba6 | Subasta: tarifa real del depósito medida con el juego y selector de duración para el aviso de Fabricar | no | no |
| 0.58.0 | 802b616 | Subasta: abre las bolsas al abrirla y marca con una moneda lo que conviene subastar | no | no |
| 0.58.1 | pendiente | Bolsas: diagnóstico de las monedas de las bolsas (/gpilot diag bolsas) | no | no |

Sugerencia: no publicar una versión hasta que esté probada en el juego. Si se encuentra un fallo en una versión preparada pero aún sin publicar, se corrige en la siguiente y se publican juntas, o se salta la defectuosa sin tag. Ninguna versión publicada se retira.

Las notas de cada versión están en `docs/notas/X.Y.Z.md` y el CI las junta al publicar: las de la versión del tag y todas las posteriores al último tag publicado, de la más nueva a la más vieja. Así, si se publica una versión saltándose otras sin publicar, CurseForge recibe también las notas de esas versiones.
