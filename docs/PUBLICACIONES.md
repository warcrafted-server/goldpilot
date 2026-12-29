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
| 0.58.1 | 18ff514 | Bolsas: diagnóstico de las monedas de las bolsas (/gpilot diag bolsas) | no | no |
| 0.59.0 | 60d8ace | lista de la compra con Alt+clic derecho y cuadro de oro por hora con aspecto del juego (traído de Uniframe) | por confirmar | no |
| 0.59.1 | 49c11f5 | Tooltip sin tirones en equipo sin precio: índice de variantes por objeto | por confirmar | no |
| 0.60.0 | 1738ea0 | Pestañas laterales en la ventana /gpilot, como la ficha del personaje | por confirmar | no |
| 0.61.0 | 77d1314 | colores de las ventanas del juego en lugar del marrón | por confirmar | no |
| 0.61.1 | 251f860 | Pestañas laterales: icono dentro del filete y recortado con la máscara del juego | por confirmar | no |
| 0.62.0 | f9f5f8c | tooltip compacto con cantidades en bolsas, banco y cuenta | por confirmar | no |
| 0.62.1 | 7316123 | tooltip compacto con un dato por fila y sin repetir el precio de vendedor | por confirmar | no |
| 0.62.2 | 15fe48a | tooltip más corto, vendedor y subasta juntos y mejor opción en color | por confirmar | no |
| 0.62.3 | 08973ab | subasta bajo el precio de venta del juego y filas alineadas a la izquierda | por confirmar | no |
| 0.62.4 | 164afe5 | precios del tooltip alineados a la derecha, también el precio de venta del juego | por confirmar | no |
| 0.62.5 | d016ebb | icono de moneda dentro del cuadro y precio de venta del juego a la derecha | por confirmar | no |
| 0.63.0 | 3e01348 | nombres de personaje del tooltip con el color de su clase | por confirmar | no |
| 0.63.1 | 235a8fb | subasta del tooltip sobre el total de la pila, como el precio de venta | por confirmar | no |
| 0.63.2 | 0866e00 | precios por unidad con el total de la pila en Mayús y sin solape en tooltips estrechos | por confirmar | no |
| 0.63.3 | 960e113 | el texto del precio de venta reserva ancho para que el precio no lo pise | por confirmar | no |
| 0.64.0 | 94fa190 | ventana con el fondo, los paneles y la paleta de la ventana de profesiones | por confirmar | no |
| 0.64.1 | 3610226 | listas y buscador con las piezas del juego | por confirmar | no |
| 0.65.0 | b3abefa | kit de widgets nativos, selectores desplegables, cabeceras de resumen y buscadores del juego | por confirmar | no |
| 0.66.0 | 632f560 | pestaña Ahora con lista nativa de secciones y ficha | por confirmar | no |
| 0.66.1 | 67aa282 | selectores con menú de opciones y cabeceras de sección sin color | por confirmar | no |
| 0.66.2 | 0816446 | el texto del selector sale de la opción marcada | por confirmar | no |
| 0.66.3 | b28fe9c | en Fabricar la fila de selectores no queda bajo el retrato | por confirmar | no |
| 0.67.0 | 0838598 | pestaña Inventario con lista nativa de secciones y ficha | por confirmar | no |
| 0.68.0 | ff1557c | pestaña Comercio con lista nativa de secciones y ficha | por confirmar | no |
| 0.69.0 | 919450b | pestaña Zonas con lista nativa de secciones y ficha | por confirmar | no |
| 0.70.0 | 0c374a4 | Fabricar sin las vistas Sube habilidad y Plan de subida | por confirmar | no |
| 0.71.0 | b7be9d8 | Fabricar con lista nativa, flechitas de dificultad y ficha con secciones | por confirmar | no |
| 0.71.1 | 293c414 | ventana más grande, selector de lote claro y fichas sin cabeceras vacías | por confirmar | no |
| 0.71.2 | 7d895b7 | corrige el tooltip del selector de compras de Fabricar | por confirmar | no |
| 0.72.0 | 7107c85 | kit de aspecto de subasta y tabla de Ganancias nativa | por confirmar | no |
| 0.72.1 | db0e957 | el fondo de subasta no tapa los botones y las cifras de Ganancias tienen franja | por confirmar | no |
| 0.73.0 | 813e2f9 | pestaña GoldPilot de la subasta con el aspecto de Subastas | por confirmar | no |
| 0.74.0 | fd89049 | GP Compras con el aspecto de las listas de Subastas | por confirmar | no |
| 0.75.0 | 62af635 | Ajustes y Lista negra con piezas del juego | por confirmar | no |
| 0.76.0 | 52a0240 | botín medio por criatura en el tooltip | por confirmar | no |
| 0.76.1 | 46d1f0a | el generador de recetas acepta la venta limitada | por confirmar | no |
| 0.77.0 | f44abc2 | fondos propios en las fichas de Ahora, Inventario, Comercio y Zonas | por confirmar | no |
| 0.77.1 | 778ff5f | cabeceras, lista negra, fondos y selectores de Fabricar | por confirmar | no |
| 0.78.0 | 5e9e470 | cifras enmarcadas, Ajustes como el resto y todas las profesiones en Fabricar | por confirmar | no |
| 0.78.1 | 6c1741f | fondos más atenuados | por confirmar | no |
| 0.79.0 | a5e270b | Ganancias en marrón, cabeceras de la subasta a todo el ancho y fondo de oficio en Fabricar | por confirmar | no |
| 0.80.0 | 75ff0ed | barra de cifras unificada bajo el logo, mismo marrón en Ganancias y Ajustes y fondo propio en Fabricar | por confirmar | no |
| 0.80.1 | 89750d0 | GoldPilot 0.80.1: menos recálculos en las pestañas | por confirmar | no |
| 0.80.2 | e27aa5a | GoldPilot 0.80.2: cabeceras de columna como las de la subasta | por confirmar | no |
| 0.80.3 | 45f66d2 | GoldPilot 0.80.3: relleno y separación de las cabeceras | por confirmar | no |
| 0.80.4 | 5043e76 | GoldPilot 0.80.4: fondo propio de Fabricar | por confirmar | no |
| 0.80.5 | 8204e3f | GoldPilot 0.80.5: recuadro de lista, resalte, fondo de Fabricar y cifras de Ganancias | por confirmar | no |
| 0.80.6 | f95bd58 | icono nuevo pintado al estilo del juego | por confirmar | no |
| 0.80.7 | 5b7c276 | GoldPilot 0.80.7: oro por hora más pequeño y sin cantidades cortadas | por confirmar | no |
| 0.80.8 | f735cab | oro por hora en una línea dentro de la barra secundaria de Uniframe | por confirmar | no |
| 0.80.9 | f6fe8fe | vuelven las dos líneas del oro por hora en la barra secundaria de Uniframe | por confirmar | no |
| 0.80.10 | fc19fd6 | Comercio prepara la ficha solo del objeto seleccionado | por confirmar | no |
| 0.80.11 | 87202d1 | Marcar en el mapa funciona sin otro addon | no | no |
| 0.80.12 | | Marcar en el mapa lo abre y señala el sitio | no | no |
| 0.80.13 | pendiente | Icono nítido en el minimapa y botón con nombre | no | no |
| 0.80.14 | dd67954 | Arreglos de la auditoría antes de publicar | no | no |
| 0.81.0 | aa17ebb | reúne todo desde la 0.26.0, con un solo tag | sí | sí (30-12-2026, en revisión de CurseForge) |

Sugerencia: no publicar una versión hasta que esté probada en el juego. Si se encuentra un fallo en una versión preparada pero aún sin publicar, se corrige en la siguiente y se publican juntas, o se salta la defectuosa sin tag. Ninguna versión publicada se retira.

Las notas de cada versión están en `docs/notas/X.Y.Z.md` y el CI las junta al publicar: las de la versión del tag y todas las posteriores al último tag publicado, de la más nueva a la más vieja. Así, si se publica una versión saltándose otras sin publicar, CurseForge recibe también las notas de esas versiones.
