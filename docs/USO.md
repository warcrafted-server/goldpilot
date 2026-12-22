# Uso de GoldPilot Forever

Guía detallada del addon. Para instalarlo y para la visión del producto, consulta el [README](../README.md) y la [propuesta](PROPUESTA.md).

## Órdenes

- `/gpilot` o `/gpilot window`: abre o cierra la ventana principal.
- `/gpilot help`: muestra la ayuda; `/gpilot version`, la versión.
- `/gpilot scan`: lanza un escaneo completo de la subasta abierta.
- `/gpilot lista` o `/gpilot lista <enlace o id> <precio> <cantidad>`: abre GP Compras o añade un objeto a la lista de la compra.
- `/gpilot negra`: abre la ventana de la lista negra (también con el botón «Lista negra» de las pestañas GoldPilot, GP Compras y GP Ganancias).
- `/gpilot ganancias`: abre GP Ganancias en la subasta o la página Ganancias de la ventana.
- `/gpilot watch <enlace>`: sigue o deja de seguir un objeto.
- `/gpilot ledger`: resume las operaciones del mes; `/gpilot bags`, el valor estimado de las bolsas.
- `/gpilot session [end]` y `/gpilot hud`: consultan o cierran la sesión de recolección y muestran u ocultan su panel.
- `/gpilot route`: resume el estado de la ruta; `/gpilot minimap`, muestra u oculta el botón del minimapa.
- `/gpilot set [<clave> on|off|valor]`: lista los ajustes o cambia uno.
- `/gpilot diag [ah|recetas|ofertas|vendedor|fabricar|bolsas]`: genera un diagnóstico del cliente y de las ventanas abiertas. `ofertas` cuenta, tras un escaneo, por qué los anuncios bajo el vendedor no llegan a la lista. `bolsas` vuelca los marcos, botones y monedas de las bolsas al abrir la subasta.

## Tooltips

Pasa el cursor por un objeto compatible para ver su precio de vendedor y, si se ha observado, su precio de subasta, la antigüedad y la recomendación. Si tienes ejemplares, una línea indica cuántos llevas (con el banco) y cuántos hay en toda la cuenta. El tooltip es compacto (la subasta justo debajo del precio de venta del juego, en verde si es la mejor opción); mantén **Mayús** para ver el desglose por personaje (con el color de su clase) y el último precio visto. Las líneas se pueden activar o desactivar en Ajustes.

## La subasta

GoldPilot tiene un único acceso a la subasta: el escaneo completo, las consultas de precios y la vigilancia pasan por la misma cola. Las consultas forzadas (tras una compra) van primero; después las urgentes (gangas nuevas), las gangas a la vista y, por último, los precios del tooltip, las bolsas y el banco.

### Escaneo completo

- Al abrir la subasta, GoldPilot hace un escaneo completo si la casilla de Ajustes está activa (lo está por defecto): descarga el listado entero en 30-40 s y de ahí salen los precios y las medianas.
- El servidor permite uno cada 15 minutos, contados desde la petición. Una barra fina junto a la subasta muestra el progreso y cuándo estará disponible el siguiente; un clic en ella lo pide.
- `/gpilot scan` lo lanza a mano con la subasta abierta. Si otro addon lanza un escaneo, GoldPilot aprovecha sus datos.
- Al terminar, el chat muestra `Subasta: N objetos leídos` y la vigilancia empieza a trabajar con lo leído.

### Vigilancia continua

Con una pestaña de GoldPilot a la vista y la vigilancia activada, GoldPilot recorre el resumen de la subasta por precio: lo que baja del precio de vendedor se comprueba al momento, lo que sube se corrige o se retira, y lo que ya no aparece se da por vendido. No consulta nada cuando la pestaña no está a la vista, para no pisar al jugador ni a otros addons.

### Comprar: pestaña GoldPilot

La pestaña **GoldPilot** de la subasta lista las gangas por beneficio: objetos por debajo del precio de vendedor que dejan al menos la ganancia y el margen mínimos de Ajustes. Las que aún no se han comprobado en vivo salen en gris.

- **Comprar** paga como máximo el coste mostrado; si el precio sube antes de confirmarse, la compra se cancela sola. **Mayús** compra una sola unidad.
- En equipo, el clic compra el anuncio más barato entero, al precio mostrado. Si el juego no deja comprar equipo desde GoldPilot, el botón **Ver** lo abre en la pestaña Comprar.
- Los objetos que aún no se han vendido al mercader salen marcados **sin probar** y la compra se limita al tope de la página Subasta.
- **Lista negra**: lo que el mercader no compra no vuelve a salir. Entra sola al intentar venderlo (si a los 3 segundos sigue en la bolsa, el mercader no lo ha querido; lo comprado con GoldPilot pasa a pérdidas). El botón **Lista negra** de las pestañas GoldPilot, GP Compras y GP Ganancias abre su ventana: buscador por nombre para añadir, un botón donde soltar un objeto de las bolsas y la lista con **Quitar**. **Ctrl+clic derecho** sobre un objeto (filas de esas pestañas, bolsas, enlaces del chat) lo añade sin abrirla.
- Un aviso arriba en la pantalla y la barra de progreso informan de las gangas nuevas y del escaneo.

### Lista de la compra: pestaña GP Compras

Cada objeto de la lista guarda un precio máximo por unidad y las unidades que quieres. Se añade con **Alt+clic derecho** sobre un objeto (bolsas o resultados de la pestaña Comprar), con el botón **+ Lista** de la ficha de un objeto en Comprar, o arrastrándolo al botón Añadir. Clic derecho en una fila para editar el máximo y la cantidad.

La columna «Faltan» descuenta lo comprado y el botón de compra usa el mismo seguro de precio que las gangas. La vigilancia avisa cuando algo baja de tu máximo. Las compras de la lista no cuentan como negocio en Ganancias.

### Ganancias: pestaña GP Ganancias

La pestaña **GP Ganancias** de la subasta y la página **Ganancias** de `/gpilot` muestran el registro del negocio: invertido, vendido al vendedor, ganancia, rendimiento y pérdidas de hoy, esta semana, este mes, 7 y 30 días, y por objetos, por semanas o por meses (13 de cada).

Solo se anotan las gangas compradas con GoldPilot y las unidades de esos objetos vendidas al mercader. Lo de la lista de la compra no cuenta. Vende con clic derecho: arrastrar el objeto al mercader no se anota.

### Mis subastas

En la pestaña Subastas, **Mis subastas** marca tus anuncios rebajados, los que van bien y los vendidos, y permite cancelar los rebajados con doble confirmación. Comprueba en vivo el precio actual de otros vendedores, también por variante del equipo, y te dice al momento si te han rebajado y a cuánto volver a ponerla.

### Bolsas y marcas

Al abrir la subasta se abren tus bolsas si está activo el ajuste «Abrir las bolsas al abrir la subasta» (pestaña Subasta de Ajustes; activo por defecto). Al cerrarla no se cierran las bolsas: lo decides tú.

Si el ajuste «Marcar con una moneda lo que conviene subastar» está activo (también por defecto), cada objeto de las bolsas que conviene vender en la subasta lleva una moneda en la esquina superior derecha de su icono. Las marcas se actualizan al cambiar las bolsas o al registrar precios nuevos, y desaparecen al cerrar la subasta.

### Vender

Al poner un objeto para vender en la subasta, el asistente muestra referencias, ofertas de otros vendedores, precio sugerido, neto y depósito, y permite rellenar el precio; tú decides si lo publicas.

GoldPilot mide solo la tarifa real del depósito de cada duración al abrir la subasta, con un objeto apilable no ligado de tus bolsas, y también la aprende de cada depósito real que calcula el asistente. La tarifa medida de la duración elegida en Ajustes es la que usa «Fabricar» para avisar si los depósitos de republicar se comerían la ganancia; si esa duración aún no se ha medido, no avisa y la ganancia no cambia.

## La ventana `/gpilot`

Tiene siete pestañas: Ahora, Inventario, Comercio, Ganancias, Zonas, Fabricar y Ajustes.

- **Ahora** reúne consejos para vender, recoger correo y revisar objetos guardados en otros personajes. Con la aplicación de escritorio en marcha unos días, avisa de qué tienes en las bolsas que hoy vale bastante más o menos de lo habitual, para venderlo ya o esperar. Selecciona una tarjeta para ver el motivo y los objetos más valiosos; desde las tarjetas de venta puedes abrir Inventario. El botón de ámbito cambia entre el personaje actual y toda la cuenta.
- **Inventario** muestra el valor neto de lo vendible, el valor si todo se vende al vendedor, los objetos sin precio y las observaciones viejas. Filtra por nombre, oculta reservados y selecciona un objeto para ver cantidades por personaje y ubicación, precios y recomendación. Reservar aparta toda la cantidad (Mayús reserva una unidad más); Seguir añade el objeto a las consultas de subasta.
- **Comercio** reúne ventas, compras y devoluciones agrupadas por objeto: filtra por personaje o cuenta y por los últimos 7 días, 30 días o todo el historial, y resume los precios medios, la ganancia de reventa, las ventas al vendedor de lo comprado, las existencias sin vender y el balance.
- **Ganancias** es el mismo informe de la pestaña GP Ganancias, con la ventana abierta.
- **Zonas** reúne el oro por hora medido de cada zona y el historial de sesiones; crea una ruta compacta de recolección de hierbas y minerales que busca una zona rentable para una vuelta de 5 a 15 minutos. Se dibuja en el mapa del mundo, sigue tu posición, resalta la siguiente parada, puede marcarla en TomTom y ajusta el valor de los puntos con las visitas con y sin nodo.
- **Fabricar** dice qué recetas que ya sabes dejan oro: coste de los reactivos (lo más barato entre la subasta y el vendedor), ingreso neto del producto con la comisión de la casa descontada y ganancia, comprando todo o con lo que ya tienes en bolsas. «Más oro» ordena por ganancia; «Sube habilidad» enseña las recetas naranjas, amarillas y verdes, ordenadas por lo que cuesta cada punto, con los puntos que quedan. El selector «Venta: mejor / Venta: solo vendedor» decide si el producto se valora con la mejor opción entre la subasta y el vendedor o solo con el precio del vendedor. El selector de cantidad «x1 / x5 / hasta gris» elige cuántas fabricaciones se preparan, y el botón «+ GP Compras» añade a la lista de la compra los reactivos de subasta que faltan para esa cantidad (sumando a lo que ya hubiera y con un 20 % de margen sobre su precio); no compra nada. La vista «Plan de subida» propone qué recetas fabricar y cuántas veces para subir la profesión hasta un objetivo: el selector de cantidad pasa a ser el objetivo («+5», «+10» o «máximo») y la lista muestra un paso por fila con la receta y, a la derecha, «xN · desde-hasta». Empieza por la receta con mejor ganancia por punto y la agota hasta que se vuelve gris antes de pasar a la siguiente. El detalle resume la habilidad actual, la alcanzada y el objetivo, las fabricaciones totales, el coste o la ganancia neta aproximada (se supone que el color de la receta no cambia dentro de cada tramo), los reactivos a comprar en subasta con sus unidades y, si no llega al objetivo, el nivel al que llegas y el aviso de visitar al instructor; debajo queda el detalle normal de la receta del paso elegido. En esta vista, «+ GP Compras» añade todos los reactivos del plan. El detalle muestra los reactivos separados en «Al vendedor» y «En subasta». También avisa si el producto está saturado (muchas unidades a la venta), si los depósitos de republicar se comerían una ganancia pequeña y si algún reactivo tiene un anuncio suelto muy barato (cebo), marcando ese reactivo en su sección. Las recetas se guardan al abrir cada profesión una vez, y los precios de los componentes de vendedor (hilo, tintes) se aprenden al visitar a cada vendedor; hasta entonces salen «sin precio». Si algún reactivo lo sabe fabricar el personaje y sus materiales salen más baratos que comprarlo, se valora por ese coste y el detalle muestra en «Lo fabricas tu» sus subreactivos y de dónde salen.
- **Ajustes** se divide en General y Subasta. General tiene el botón del minimapa, las líneas del tooltip, el asistente de venta, Mis subastas, los precios de la aplicación (con su antigüedad y el botón «Actualizar precios») y las opciones de recolección (panel de sesión, TomTom y recordar el terreno). Subasta tiene las pestañas de GoldPilot, el escaneo completo al abrir, la vigilancia continua, la ganancia mínima, el margen mínimo, el tope sin probar, «Solo lo que puedo pagar», el aviso sonoro, «Mover la ventana de la subasta» (se arrastra y se abre donde la dejaste; al desactivarlo vuelve a su sitio), «Abrir las bolsas al abrir la subasta» y «Marcar con una moneda lo que conviene subastar». Los tres valores se ajustan con un deslizador y un valor exacto. En Subasta también está el selector «Duración de tus subastas» (corta, media o larga; por defecto, la más corta), con la tarifa real del depósito de esa duración en porcentaje o «sin medir: abre la subasta» si aún no se ha medido; se mide sola al abrir la subasta.

Cualquier botín de nodos y criaturas (desuello incluido) abre un panel movible con el oro por hora de la sesión; pasa a pausa si dejas de recoger y resume la sesión en el chat al terminar. El panel se muestra u oculta con la casilla de Ajustes. Tras 20 minutos activos, Ahora añade el consejo de tu mejor zona.

## Si venías de AHBot

GoldPilot absorbe AHBot: ya no hacen falta los dos addons. En el primer inicio de sesión, deja **AHBot activo** para que el juego cargue sus datos; GoldPilot importa una vez su lista de la compra, su registro de ganancias y su lista negra, y lo dice en el chat. Después desactiva AHBot: si los dos están activos a la vez, los dos consultan la subasta y se pisan.
