# Changelog

Formato basado en [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/) y [SemVer](https://semver.org/lang/es/).

## [Sin publicar]

## [0.81.0] - 2026-12-30

Primera entrega desde la 0.26.0: reúne todo lo posterior. «Lo que viene» de la ventana «Acerca de» al día.

### Añadido
- Aviso de versión nueva: si alguien de tu hermandad o de tu grupo lleva una más nueva, sale un punto en el botón del minimapa y se dice cuál al pasar el ratón. Solo viaja el número de versión, entre jugadores, y se apaga en las opciones.
- Al pasar el ratón por lo que el addon pone en pantalla, el recuadro dice de qué addon es.
- Botón «Terminar sesión» en Zonas → Sesiones.
- «Ahora» avisa del correo que está a punto de caducar.
- «Acerca de», en las opciones: la página del addon en la web, dónde mandar sugerencias y lo que viene.

### Cambiado
- En el recuadro de un objeto, los precios van juntos y las cantidades aparte, debajo. Con PocketBank, las cantidades las enseña solo él.
- Los ajustes están en los del juego (Esc → Opciones → AddOns), con sus mismos valores. También se abren con clic derecho en el botón del minimapa.
- «Comercio» y «Ganancias» son una sola página, «Negocio», con un botón para cada una. La ventana pasa de siete pestañas a cinco.
- El diagnóstico y la recarga de precios se hacen con un botón en las opciones, sin escribir comandos.
- La opción del botón del minimapa y la de Uniframe son la misma, si lo tienes.
- Catálogo de recetas al día con el juego: 232 recetas más, con dónde se consiguen.
- En la lista de addons del juego, todos los de Campfire Addons salen juntos, y al pasar el ratón por encima se ve la dirección de la web.
- «GoldPilot Market (datos)» sale plegado dentro de GoldPilot.
- El precio del equipo que no es tuyo se olvida a los 7 días sin verlo, en lugar de a los 30. Lo tuyo conserva su historial.
- La limpieza de precios al entrar al juego es más rápida.
- «Ganancias» y «Mis subastas» trabajan menos mientras están abiertas.

### Corregido
- Al actualizar desde la 0.26.0, el equipo reservado sigue reservado y «Solo lo que puedo pagar» conserva lo que elegiste.
- El equipo que consigues o sigues durante la partida guarda su historial de precios sin tener que recargar.
- «Terminar sesión» en Zonas avisa cuando la sesión es demasiado corta para guardarse.
- En Inventario, una búsqueda sin resultados ya no pide abrir la subasta.
- El aviso de precios de vendedor anotados sale solo cuando hay alguno nuevo, no cada vez que hablas con el mismo.
- Los precios del escaneo en la subasta neutral ya no se mezclan con los de tu facción.
- El banco guardado se pone al día al meter o sacar objetos, no solo al abrirlo.
- Tras un escaneo completo ya no se pierde el precio de los materiales de tus recetas.
- La lista de la compra descuenta una sola vez lo que ya tienes, aunque el material se use en varios pasos.
- «Te falta aprender» respeta el modo de venta elegido, y los avisos de Fabricar solo salen si hay alguno.
- El asistente de venta encuentra siempre los precios guardados del objeto y no sugiere nada si no puede leer la subasta.
- El recuadro de las criaturas cuenta la subasta sin la comisión y sin los objetos que no se pueden subastar.
- El recuadro de los objetos sin precio enseña también sus marcas, y todos sus textos salen en tu idioma.
- La lista negra mira también la bolsa de reactivos.

## [0.80.13] - 2026-12-27

Parche: icono del minimapa.

### Corregido
- El icono del minimapa se ve nítido.
- El botón del minimapa tiene nombre, para que lo reconozcan los addons que recogen los iconos.

## [0.80.12] - 2026-12-27

Parche: la marca se ve.

### Corregido
- «Marcar en el mapa» (Fabricar) abre el mapa del mundo por esa zona y un aro dorado señala el sitio unos segundos. Antes la marca se ponía sin enseñar dónde.

## [0.80.11] - 2026-12-26

Parche: marcar un sitio funciona sin ningún otro addon.

### Corregido
- «Marcar en el mapa» (Fabricar) y la siguiente parada de la ruta usan la marca del propio juego si no hay ningún navegador. Antes, sin otro addon, solo salían las coordenadas en el chat y la ruta no marcaba nada. La marca que hayas puesto tú no se toca.

## [0.80.10] - 2026-12-24

Parche: solo rendimiento.

### Corregido
- Comercio: la ficha de cada objeto se prepara al seleccionarlo y no toda la lista en cada refresco, que recorría el libro de cuentas entero una vez por objeto.

## [0.80.9] - 2026-12-24

Parche: recupera información del cuadro de oro por hora.

### Corregido
- En la barra secundaria de Uniframe vuelven las dos líneas: oro por hora y, debajo, lo recogido y el tiempo de la sesión.

## [0.80.8] - 2026-12-24

Parche: solo aspecto dentro de Uniframe.

### Cambiado
- Oro por hora en una sola línea cuando va en la barra secundaria de Uniframe; lo ganado en la sesión pasa al tooltip.

## [0.80.7] - 2026-12-23

Versión de parche: aspecto y corrección.

### Cambiado
- El cuadro de oro por hora es más pequeño.

### Corregido
- Las cantidades grandes salían cortadas en el cuadro de oro por hora.

## [0.80.6] - 2026-12-23

Versión de parche: aspecto.

### Cambiado
- Icono nuevo, pintado al estilo de los iconos del juego.

## [0.80.5] - 2026-12-23

Versión de parche: aspecto.

### Corregido
- La lista de Ganancias, Compras y gangas va en un recuadro con borde bajo las cabeceras, como en la subasta.
- Pasar el ratón por una cabecera ya no pinta una franja azul sobre el rótulo.
- Fabricar muestra siempre su ilustración propia, también con una receta seleccionada.
- En Ganancias las cifras van en un solo recuadro, a todo el ancho.

## [0.80.4] - 2026-12-23

Versión de parche: aspecto.

### Cambiado
- Fabricar tiene una ilustración de fondo propia, con la misma intensidad que las demás fichas.

## [0.80.3] - 2026-12-23

Versión de parche: aspecto.

### Corregido
- Las cabeceras de columna tienen el relleno marrón de la casa de subastas y una sola línea entre columnas.

## [0.80.2] - 2026-12-23

Versión de parche: aspecto.

### Corregido
- Las cabeceras de columna de Ganancias, Compras y la lista de gangas son como las de la casa de subastas: pegadas, sin huecos, abiertas por abajo y con el rótulo a la izquierda.

## [0.80.1] - 2026-12-23

Versión de parche: rendimiento.

### Corregido
- Las pestañas agrupan las notificaciones de objetos cargados y reutilizan cálculos hasta que cambian sus datos.
- Los eventos seguidos producen un único refresco y el diagnóstico registra los recálculos por pestaña y causa.

## [0.80.0] - 2026-12-23

Versión menor: corrige la posición de las cifras y los controles en las pestañas principales y unifica las fichas.

### Cambiado
- Las pestañas principales alinean la barra de cifras y los controles debajo del retrato y del corte del marco.
- Fabricar usa una ficha propia y un selector de cantidad más ancho; Ajustes usa botones nativos para cambiar de página.
- Ganancias y Ajustes usan el fondo liso de las fichas de detalle.

### Corregido
- Los separadores de las cifras quedan entre cada valor y las columnas de Ganancias caben en español.
- Zonas muestra un icono de mapa si falta el de la ficha y Ganancias carga los nombres de objetos pendientes sin repetir solicitudes.
- Los selectores y el botón Lista negra de Ganancias quedan visibles sobre sus fondos.

## [0.79.0] - 2026-12-23

Versión menor: correcciones visuales en Ganancias, cabeceras de subasta e ilustración de Fabricar.

### Cambiado
- Ganancias de la ventana principal usa paneles nativos marrones.

### Corregido
- Las cabeceras de la subasta mantienen sus rótulos en una línea, dejan sitio a la flecha y llenan el ancho disponible.
- Fabricar muestra la ilustración del oficio de cada receta seleccionada.

## [0.78.1] - 2026-12-23

Versión de parche: fondos.

### Corregido
- Las ilustraciones de las fichas quedan más atenuadas, como las de profesiones.

## [0.78.0] - 2026-12-23

Versión menor: mejoras visuales y todas las profesiones en Fabricar.

### Añadido
- Fabricar permite consultar las recetas y los planos pendientes de todas las profesiones.

### Cambiado
- Las cifras de cabecera y Ajustes adoptan paneles y cabeceras nativas.
- La referencia al depósito se muestra completa bajo el selector de duración.

## [0.77.1] - 2026-12-23

Versión de parche: correcciones vistas en el juego.

### Corregido
- Cabeceras de columna de la subasta sin corchetes ni franja azul al pasar el ratón.
- La lista negra se abre por delante de la ventana principal.
- Los fondos de las fichas compiten menos con el texto.
- Fabricar no ofrece ventanas sin nombre («0/0») como profesión y sus selectores dicen qué hacen.

## [0.77.0] - 2026-12-23

Versión menor: fondos propios en las fichas.

### Añadido
- Ilustraciones propias en las fichas de Ahora, Inventario, Comercio y Zonas.

## [0.76.1] - 2026-12-23

Versión de parche: herramienta de datos.

### Corregido
- El generador de recetas acepta el origen `limitado` de wowdata (venta limitada), que antes descartaba. Los datos no cambian hoy.

## [0.76.0] - 2026-12-23

Versión menor: botín medio por criatura en su tooltip.

### Añadido
- El tooltip de cada criatura muestra el botín medio por cadáver saqueado, con una estimación de subasta cuando hay referencias recientes.
- Ajuste para activar o desactivar el botín medio por criatura.

## [0.75.0] - 2026-12-23

Versión menor: nueva presentación de Ajustes y Lista negra.

### Cambiado
- Ajustes y Lista negra usan paneles y controles del juego con fondo neutro.

## [0.74.0] - 2026-12-23

Versión menor: nueva presentación de GP Compras.

### Cambiado
- GP Compras adopta el aspecto de las listas nativas de la casa de subastas.

## [0.73.0] - 2026-12-23

Versión menor: nueva presentación de la pestaña GoldPilot de la casa de subastas.

### Cambiado
- La pestaña de gangas adopta el aspecto de las listas nativas de la casa de subastas.

## [0.72.1] - 2026-12-23

Versión de parche: ajuste visual de Ganancias.

### Corregido
- El panel de fondo de las pestañas de subasta quedaba al mismo nivel que los botones y desplegables y les tapaba la caja; ahora queda debajo.
- Las cifras de resumen de Ganancias tienen una franja de fondo y ya no flotan.

## [0.72.0] - 2026-12-23

Versión menor: kit reutilizable con el aspecto de las listas nativas de la casa de subastas y nueva presentación de Ganancias.

### Añadido
- `UI/AuctionSkin.lua`: paneles, cabeceras, filas, barras de desplazamiento, botones y avisos vacíos con el aspecto de la casa de subastas.

### Cambiado
- Ganancias usa panel, cabecera y filas nativas; el periodo se elige con un desplegable y se conservan los datos, agrupación, lista negra, ayuda y tooltips.

## [0.71.2] - 2026-12-23

Versión de parche: corrige un error de Lua.

### Corregido
- El tooltip del selector de compras de Fabricar daba un error de Lua al pasar el ratón: `GameTooltip:SetText` de este cliente recibía el ajuste de línea en el lugar de la opacidad.

## [0.71.1] - 2026-12-23

Versión de parche: ajuste visual y de etiquetas.

### Cambiado
- La ventana principal se amplía y las listas, fichas y métricas aprovechan el espacio disponible.
- El selector de Fabricar explica las cantidades que añade a GP Compras y muestra una ayuda contextual.

### Corregido
- La ficha de Fabricar no muestra la cabecera de Subasta si no hay una línea de ingresos.

## [0.71.0] - 2026-12-23

Versión menor: nueva presentación de Fabricar con la lista nativa y un marcador de subida de habilidad.

### Añadido
- La lista nativa admite un marcador opcional con flecha, color y ayuda contextual.

### Cambiado
- Fabricar usa secciones plegables, filas grises, una ficha con secciones y botones estándar del juego. Se conservan los filtros, el cálculo, GP Compras, los precios, las rutas y el bloqueo en combate.

## [0.70.0] - 2026-12-23

Versión menor: se retiran funciones de profesiones de GoldPilot antes de 1.0.0, un cambio incompatible que corresponde a una versión menor.

### Eliminado
- Las vistas «Sube habilidad» y «Plan de subida», el coste por punto y la métrica «Suben habilidad».

### Cambiado
- Fabricar conserva «Rentables» y «Por conseguir»; se reorganizó la fila de selectores.


## [0.69.0] - 2026-12-23

Versión menor: nueva presentación de la pestañ Zonas con la lista nativa.

### Cambiado
- Zonas usa secciones plegables y ficha de detalle en las vistas de zonas y sesiones. Se conservan selectores, rutas, métricas, selección y bloqueo en combate.


## [0.68.0] - 2026-12-23

Versión menor: nueva presentación de la pestaña Comercio con la lista nativa.

### Cambiado
- Comercio usa secciones plegables y una ficha de detalle con el botón de uso personal y la nota de cálculo. Se conservan los filtros, el periodo, el ámbito, la búsqueda, la selección, los mensajes de vacío y el bloqueo en combate.

## [0.67.0] - 2026-12-23

Versión menor: nueva presentación de la pestaña Inventario con la lista nativa.

### Cambiado
- La pestaña Inventario usa la lista nativa con secciones plegables por acción (subasta, vendedor, sin precio y datos viejos) y ficha de detalle: cada fila lleva el icono del objeto, el nombre, la cantidad y el valor; Reservar y Vigilar pasan a botones de la ficha. Se conservan el ámbito, los filtros, la selección, los totales, el mensaje de vacío y el bloqueo en combate.

## [0.66.3] - 2026-12-23

Versión de parche: ajuste de posición.

### Corregido
- En Fabricar, el selector de oficio quedaba debajo del retrato de la ventana; la fila de selectores y el buscador se desplazan a la derecha.

## [0.66.2] - 2026-12-23

Versión de parche: corrige el texto de los selectores.

### Corregido
- Los desplegables mostraban la casilla vacía tras elegir una opción: el selector ya no pisa `SetText` y el texto sale de la opción marcada, como en AllLearn.

## [0.66.1] - 2026-12-23

Versión de parche: corrige los selectores desplegables y quita los colores propios de las cabeceras de sección de Ahora.

### Corregido
- Los selectores de GoldPilot vuelven a funcionar en el juego: muestran el texto actual, abren un menú con sus opciones y elegir una aplica el cambio igual que antes.
- Las cabeceras de sección de la pestaña Ahora usan el dorado estándar del juego, sin color propio.

### Cambiado
- Los selectores usan `SetOptions` con el menú desplegable nativo en el cliente con plantilla y el respaldo mantiene el ciclo al hacer clic.

## [0.66.0] - 2026-12-23

Versión menor: nueva presentación de la pestaña Ahora con el kit nativo y piezas nuevas del kit.

### Añadido
- `UI/Graphics.lua` con las piezas gráficas del detalle nativo (escena, rejilla de iconos, barras y tarjetas), y `Widgets.CreateScroll`, `Widgets.CreateEmptyState` y `Widgets.TryCreateFrame` para completar el kit nativo.

### Cambiado
- La pestaña Ahora usa la lista nativa con secciones plegables y ficha de detalle: las tarjetas se agrupan por tipo con su recuento y color, las filas llevan icono, título, subtítulo y ganancia, y los botones de acción pasan a la ficha. Se conservan el ámbito, el aviso de mercado, la selección y el mensaje de vacío.

## [0.65.0] - 2026-12-23

Versión menor: añade el kit de widgets nativos y pasa resúmenes, selectores y buscadores al aspecto del juego sin romper compatibilidad.

### Añadido
- Kit de widgets nativos del juego (`Native`, `NativeList` y `WidgetsNative`) con el recorte de atlas por archivo (`atlasAsFile`) para que el recorte de las ilustraciones y fondos no se desplace en este cliente.

### Cambiado
- Los selectores desplegables usan `WowStyle1DropdownTemplate` cuando el cliente lo trae, con el selector anterior como respaldo y la misma API para las pestañas.
- Las cabeceras de resumen usan las letras de las cabeceras nativas, sin degradado marrón ni línea dorada.
- Todos los buscadores usan `SearchBoxTemplate`, incluida la lista de la compra.

## [0.64.1] - 2026-12-23

Versión de parche: ajuste visual.

### Cambiado
- Listas y buscador con las piezas del juego: filas iluminadas y seleccionadas como en la ventana de profesiones, letra gris claro sin sombra y buscador con la lupa y el botón de borrar del juego.

## [0.64.0] - 2026-12-23

Versión menor: nuevo aspecto de la ventana.

### Cambiado
- La ventana de GoldPilot tiene el fondo, los paneles y los colores de la ventana de profesiones del juego, sin azul.

## [0.63.3] - 2026-12-22

Versión de parche: segundo intento contra el solape del precio de venta.

### Corregido
- El precio de venta recolocado a la derecha seguía pisando la etiqueta en tooltips estrechos, porque el cuadro se ajusta al texto de la izquierda. Ahora ese texto reserva con espacios el ancho que necesita el precio.

## [0.63.2] - 2026-12-22

Versión de parche: precios por unidad y arreglo del solape en tooltips estrechos.

### Cambiado
- El tooltip enseña por unidad el «Precio de venta» (el juego suma toda la pila) y la subasta. Con Mayús y una pila, se añaden el total de la pila en venta y en subasta («Vendedor ×20», «Subasta ×20»).

### Corregido
- En tooltips estrechos (por ejemplo el de comparación de equipo) el precio de venta pisaba el texto «Precio de venta»: se vuelve a medir el cuadro tras recolocar el precio.

## [0.63.1] - 2026-12-22

Versión de parche: los precios de subasta del tooltip van sobre la misma base que el precio de venta del juego.

### Corregido
- Con una pila en las bolsas, «Subasta» y «Último visto» multiplican por sus unidades (se indica «Subasta ×20»), igual que el «Precio de venta» del juego, que suma toda la pila. Antes comparaba la pila entera con una sola unidad.

## [0.63.0] - 2026-12-22

Versión menor: añade un dato guardado por personaje (compatible: los que no lo tienen salen sin color).

### Añadido
- Los nombres de personaje del desglose del tooltip (con Mayús) salen con el color de su clase, el de las placas. La clase se guarda al escanear las bolsas, así que cada personaje se colorea tras entrar con él una vez.

## [0.62.5] - 2026-12-22

Versión de parche: corrige la alineación de 0.62.4 tras verla en el juego.

### Corregido
- El icono de moneda de los precios ya no se sale del borde del cuadro del tooltip.
- El «Precio de venta» del juego, que este cliente dibuja como texto con las monedas dentro, se parte en etiqueta y precio para ponerlo también en la columna derecha.

## [0.62.4] - 2026-12-22

Versión de parche: alinea los precios del tooltip.

### Cambiado
- Los precios del tooltip («Subasta» y «Último visto») llevan la etiqueta a la izquierda y el importe a la derecha, y el «Precio de venta» del juego se recoloca a la misma columna derecha cuando el cliente lo dibuja con su marco de dinero (sin probar en el juego).

## [0.62.3] - 2026-12-22

Versión de parche: ajusta el formato del tooltip de 0.62.2.

### Cambiado
- Se quita la fila «Vendedor», que repetía el «Precio de venta» del juego. «Subasta» va justo debajo de él, y todas las filas van pegadas a la izquierda con el mismo formato (sin columna derecha) para que los precios se lean alineados.

## [0.62.2] - 2026-12-22

Versión de parche: recorta y ordena el tooltip de 0.62.0 y 0.62.1.

### Cambiado
- Tooltip más corto: «Tienes», «Cuenta», «Vendedor» y «Subasta» en filas contiguas para comparar los dos precios, con la mejor opción en color (verde la subasta, ámbar el vendedor) en lugar de una fila de consejo.
- Con Mayús solo se añaden el desglose por personaje y el último precio visto. Se quitan del tooltip la cabecera «GoldPilot», «En venta», la tendencia y la comisión.
- Un objeto ligado solo muestra las cantidades.

## [0.62.1] - 2026-12-22

Versión de parche: reordena lo que 0.62.0 añadió al tooltip.

### Cambiado
- Tooltip compacto con cada dato en su fila (etiqueta a la izquierda y valor a la derecha): «Tienes», «Cuenta», «Subasta» y «Mejor opción». Se quita la fila de vendedor, que el juego ya muestra como «Precio de venta».

## [0.62.0] - 2026-12-22

Versión menor: cambia lo que se ve en el tooltip de objeto, sin tocar datos ni ajustes.

### Añadido
- Línea de cantidades en el tooltip: «Tienes N (banco M) · Cuenta T», a partir de las bolsas y el banco guardados de cada personaje. Con Mayús, el desglose por personaje.

### Cambiado
- Tooltip compacto: sin Mayús son dos líneas (cantidades y precio de subasta · vendedor · consejo), sin cabecera ni línea en blanco. Con Mayús aparece el detalle de antes (último visto, mediana, en venta, tendencia, comisión).

## [0.61.1] - 2026-12-22

Versión de parche: solo corrige el dibujo de las pestañas.

### Corregido
- Pestañas laterales con el filete del borde bien marcado: el icono va dentro del marco y la máscara del juego lo recorta con el bisel, en lugar de taparlo y salirse por las esquinas.

## [0.61.0] - 2026-12-22

Versión menor: cambia los colores de la ventana, sin tocar datos ni ajustes.

### Cambiado
- Colores de las ventanas del juego en lugar del marrón y el beige: fondos azul oscuro de tooltip, bordes grises y texto gris claro. Se mantienen los dorados, los verdes de beneficio, los rojos de pérdida y la caja dorada de «cómo conseguirlo».

## [0.60.0] - 2026-12-22

Versión menor: cambia el aspecto de las pestañas de la ventana, sin tocar datos ni ajustes.

### Cambiado
- Pestañas de la ventana `/gpilot` en columna a la derecha, con icono y el nombre en su tooltip, como las de la ficha del personaje y las de AllRounder y AllLearn (antes iban debajo de la ventana).

## [0.59.1] - 2026-12-22

Versión de parche: corrige un problema de rendimiento sin cambiar el comportamiento.

### Corregido
- Tirones al pasar el ratón por equipo sin precio de su variante exacta (por ejemplo, el Colgante de Myzrael): el tooltip recorría la tabla de precios entera del reino varias veces por segundo para buscar la variante más barata. Ahora usa un índice de variantes por objeto que se crea una vez y se amplía al grabar precios.

## [0.59.0] - 2026-12-22

Versión menor: cambia el atajo para añadir a la lista de la compra y el aspecto del cuadro de oro por hora (traído de Uniframe).

### Cambiado
- Lista de la compra: se añade con Alt+clic derecho sobre un objeto, en vez de Mayús+clic derecho. Mayús es del juego (comprar varias en el vendedor, separar montones) y Ctrl es de la lista negra.
- Cuadro de oro por hora de la recolección: aspecto de los tooltips del juego (fondo azul oscuro, borde gris, letra de Blizzard), 150×46 y sin botón X; el clic derecho lo oculta (vuelve con `/gpilot hud`). Los objetos sin precio solo se cuentan en su tooltip.


## [0.58.1] - 2026-12-19

Versión parche: diagnóstico de las monedas de las bolsas.

### Añadido
- `/gpilot diag bolsas` guarda en GoldPilotDB.diag.bolsas el estado de los marcos y botones de las bolsas y de sus monedas, y avisa en el chat de escribir `/reload` para escribirlo en el disco.

## [0.58.0] - 2026-12-19

Versión menor: las bolsas se abren con la subasta y marcan lo que conviene subastar.

### Añadido
- Al abrir la subasta se abren las bolsas si el ajuste «Abrir las bolsas al abrir la subasta» está activo (lo está por defecto). Al cerrarla no se cierran las bolsas: lo decide el jugador.
- Cada objeto de las bolsas que conviene subastar lleva una moneda en la esquina superior derecha de su icono. La marca se actualiza al cambiar las bolsas o al registrar precios nuevos y desaparece al cerrar la subasta.
- En Ajustes (pestaña Subasta), las casillas «Abrir las bolsas al abrir la subasta» y «Marcar con una moneda lo que conviene subastar», ambas activas por defecto.

## [0.57.0] - 2026-12-19

Versión menor: tarifa real del depósito de subasta medida con el juego.

### Añadido
- En Ajustes (pestaña Subasta), el selector «Duración de tus subastas» elige corta, media o larga (por defecto, la más corta) y muestra junto a él la tarifa real del depósito de esa duración en porcentaje, o «sin medir: abre la subasta» si aún no se ha medido.
- GoldPilot mide sola la tarifa real del depósito de cada duración al abrir la subasta, con un objeto apilable no ligado de tus bolsas, y también la aprende de cada depósito real que calcula el asistente de venta. Las tarifas medidas salen en el diagnóstico de la subasta.

### Cambiado
- En «Fabricar», el aviso de depósito usa la tarifa real medida de la duración elegida en Ajustes en lugar de una estimación inventada; si esa duración aún no se ha medido, no avisa. La ganancia no cambia.

## [0.56.0] - 2026-12-19

Versión menor: nueva vista «Plan de subida» en «Fabricar».

### Añadido
- En «Fabricar», la vista «Plan de subida» propone qué recetas fabricar y cuántas veces para subir la profesión hasta un objetivo («+5», «+10» o «máximo») gastando lo mínimo. Usa primero la receta con mejor ganancia por punto hasta que se vuelve gris y después pasa a la siguiente; es una aproximación, porque se supone que el color de la receta no cambia dentro de cada tramo.
- La lista muestra un paso por fila con el nombre de la receta y, a la derecha, cuántas fabricaciones y desde qué habilidad hasta cuál sube. El detalle resume la habilidad actual, la alcanzada y el objetivo, las fabricaciones totales, el coste o ganancia neta aproximada y los reactivos a comprar en subasta con sus unidades; avisa de a qué nivel llegas si no basta para el objetivo.
- El botón «+ GP Compras» en la vista del plan añade todos los reactivos que necesita, sumando a lo que ya hubiera en la lista.

## [0.55.0] - 2026-12-19

Versión menor: en «Fabricar», los reactivos que el personaje sabe fabricar se valoran por lo que cuesta fabricarlos si sale más barato que comprarlos.

### Añadido
- En «Fabricar», un reactivo que el personaje sabe fabricar (barras, cuero curtido, telas, etc.) se valora por el coste de sus materiales si sale más barato que comprarlo en la subasta o al vendedor; si fabricarlo sale más caro, se sigue comprando. Incluye los intermedios de cualquier profesión del mismo personaje.
- El detalle muestra una sección «Lo fabricas tu» con esos reactivos, sus subreactivos y de dónde salen, y marca «sube habilidad» si la receta intermedia la sube. También avisa de que el coste es el de sus materiales.
- El botón «+ GP Compras» añade los materiales de subasta que faltan para fabricar los intermedios, descontando lo que ya tienes en bolsas.
- El diagnóstico de «Fabricar» indica la fuente de cada reactivo y, si es fabricado, la receta intermedia.

## [0.54.0] - 2026-12-19

Versión menor: avisos de mercado en «Fabricar».

### Añadido
- En «Fabricar», las recetas avisan si hay muchas unidades del producto a la venta (producto saturado), si los depósitos de volver a publicar se comerían la ganancia cuando no se vende a la primera y si algún reactivo tiene un anuncio suelto muy barato (anuncio cebo). Esos avisos también añaden « !» a la cifra en la lista, y el reactivo con anuncio cebo se marca en su sección.
- El diagnóstico de «Fabricar» incluye si el producto está saturado, el depósito en riesgo y su importe, y si hay reactivo con anuncio cebo.

### Cambiado
- En el equipo, la valoración del producto suma las unidades de todas sus variantes a la venta para decidir si hay pocas unidades o está saturado.

## [0.53.0] - 2026-12-19

Versión menor: «Fabricar» elige la venta, prepara varias fabricaciones y añade los reactivos a GP Compras.

### Añadido
- En «Fabricar», el selector «Venta: mejor» / «Venta: solo vendedor» permite valorar el producto solo con el precio del vendedor, sin usar la subasta.
- Selector de cantidad «x1», «x5» y «hasta gris» para elegir cuántas fabricaciones se preparan.
- Botón «+ GP Compras»: añade a la lista de la compra los reactivos de subasta que faltan para la cantidad elegida, con un margen del 20 % sobre su precio y sumando a lo que ya hubiera en la lista. No compra nada automáticamente.
- El detalle separa los reactivos en «Al vendedor» y «En subasta» y solo muestra las secciones que tienen algo.

## [0.52.0] - 2026-12-19

Versión menor: «Sube habilidad» ordena por coste por punto.

### Añadido
- La vista «Sube habilidad» incluye también las recetas verdes y ordena por lo que cuesta cada punto de habilidad, según la probabilidad aproximada de subirlo (naranjas 100 %, amarillas 75 %, verdes 25 %).
- El detalle muestra el coste aproximado por punto, los puntos que quedan hasta que la receta se vuelve gris y un aviso si algún reactivo del vendedor tiene stock limitado.
- Las filas con algún aviso (precio hundido, inflado, pocas unidades, falta de stock o stock limitado del vendedor) llevan « !» tras la cifra.
- Las recetas que producen una cantidad variable se valoran con la media de unidades producidas.
- El diagnóstico de «Fabricar» incluye la probabilidad de subir punto, el coste por punto, los puntos que quedan y el stock limitado.

### Cambiado
- «Sube habilidad» ordena por coste por punto en lugar de por ganancia, para subir gastando lo mínimo.

## [0.51.6] - 2026-12-19

Versión de parche: correcciones de base de «Fabricar».

### Corregido
- Las recetas guardadas ya no se pierden al escanear las bolsas: se conservan al actualizar el dinero o el inventario.
- El historial largo de precios guarda también el producto y los reactivos de las recetas guardadas.
- «Fabricar» cuenta lo que tienes en bolsas y en el banco, también los objetos guardados por variante («id:bonus»).
- La valoración de productos de equipo deja de mezclar los precios de variantes distintas.
- Los productos ligados al recoger solo se valoran por su precio de vendedor, nunca por la subasta.
- Las recetas se vuelven a leer antes al cambiar la lista de la profesión (cada 5 segundos en vez de cada 30).
- La pestaña «Fabricar» se actualiza al cambiar las bolsas o las habilidades.
- El diagnóstico de «Fabricar» ya no mezcla las unidades que faltan en la subasta con los reactivos sin precio.

## [0.51.5] - 2026-12-19

Versión de parche: tooltip de equipo en las profesiones.

### Corregido
- El equipo seguía sin precio de subasta en la ventana de profesión: la subasta de Forever lo guarda con el id a secas y el enlace de la receta trae una variante. Si no hay datos de esa variante, se usa el precio del id a secas (o el de la variante más barata), atenuado.

## [0.51.4] - 2026-12-19

Versión de parche: tooltip de equipo en las profesiones.

### Corregido
- Los tooltips del equipo dentro de la ventana de profesión seguían sin precio de subasta: sus enlaces llevan otros bonus que los de la subasta. Si no hay datos de esa variante exacta, se muestra, atenuado, el precio de la variante más barata observada.

## [0.51.3] - 2026-12-19

Versión de parche: tooltip de equipo.

### Corregido
- El tooltip de un objeto de equipo sin variante en su enlace (receta, tienda) mostraba «sin precio observado» porque la subasta lo guarda por variante («id:bonus»). Ahora muestra, atenuado, el precio de la variante más barata observada.

## [0.51.2] - 2026-12-19

Versión de parche: «Fabricar» deja de fiarse de precios sueltos.

### Corregido
- Si el último mínimo de subasta del producto supera el doble de lo habitual de los últimos 7 días (una sola unidad a precio de fantasía), se valora a lo habitual y el detalle lo avisa.
- El detalle avisa también si quedan pocas unidades del producto a la venta o si falta stock de algún reactivo en la subasta.
- `/gpilot diag fabricar` incluye el último mínimo, lo habitual y los avisos.

## [0.51.1] - 2026-12-19

Versión de parche: correcciones de «Fabricar».

### Corregido
- La lectura de los precios del vendedor prueba también la API clásica y otro modo de obtener el objeto de cada fila. Al abrir un vendedor, GoldPilot avisa en el chat de cuántos precios ha anotado, o de que no ha podido.
- El producto de una receta que solo está en la subasta por variantes (equipo con «id:bonus») se valora con la variante más barata y se marca, en vez de quedarse sin precio o caer al precio de vendedor.
- Las recetas que suben habilidad llevan, en la lista, el color de su dificultad (naranja, amarillo, verde) y una flecha, como en la profesión.
- El detalle indica cuánto hace del dato más antiguo usado en el cálculo.

### Añadido
- `/gpilot diag vendedor` y `/gpilot diag fabricar`: guardan lo que da el juego en la ventana de un vendedor y el desglose de cada receta (reactivos, origen y fecha de cada precio) para comprobar las cifras.

## [0.51.0] - 2026-12-19

Versión menor: pestaña «Fabricar».

### Añadido
- Pestaña «Fabricar» en la ventana de `/gpilot` (entre Zonas y Ajustes): para cada profesión guardada, lista las recetas que sabes ordenadas por ganancia, con el detalle del coste de cada reactivo, el ingreso neto y la ganancia con y sin lo que ya tienes en bolsas, el aviso de precio hundido y la marca de las que suben habilidad. La vista «Sube habilidad» muestra solo las naranjas y amarillas, de menor a mayor pérdida.
- Traducciones del texto nuevo en los 10 idiomas del addon (las de idiomas distintos del español usan el texto en inglés hasta que se revisen).

## [0.50.0] - 2026-12-19

Versión menor: motor de «Qué fabricar» (aún sin pantalla).

### Añadido
- Cálculo de cada receta aprendida: coste de los reactivos (lo más barato entre la subasta y el vendedor, con alternativas), ingreso del producto (subasta con la comisión real de la casa descontada, o vendedor si paga más), ganancia comprando todo y con lo que ya tienes en bolsas, aviso de precio hundido y si sube habilidad. Se ordena por oro y las recetas sin datos de precio quedan al final.

## [0.49.0] - 2026-12-19

Versión menor: segundo dato para «Qué fabricar» (aún sin pantalla).

### Añadido
- Al abrir un vendedor, GoldPilot anota lo que cobra por cada objeto (precio por unidad y si su stock es ilimitado) en `GoldPilotDB.vendorBuy`, sin contar lo que se paga con monedas especiales. Sirve para valorar los reactivos que solo vende un vendedor, como el hilo.

## [0.48.0] - 2026-12-19

Versión menor: base de datos para «Qué fabricar» (aún sin pantalla).

### Añadido
- Al abrir una profesión, GoldPilot guarda las recetas que ya sabes (producto, cantidad, reactivos con sus alternativas, dificultad, si suben habilidad) y tu habilidad, por personaje y profesión, en `GoldPilotDB.chars[personaje].recipes`. Solo las que dan un objeto y cuyos reactivos son objetos.

## [0.47.1] - 2026-12-19

Versión de parche: solo cambia el aspecto.

### Cambiado
- Rediseño visual unificado (estilo «Boceto 1») en Widgets, Ajustes en dos columnas, Ahora, Inventario, Comprar, Compras, barra de escaneo, asistente de venta, Mis subastas, Ganancias, Comercio, pines del mapa, tooltip y HUD de sesión. Sin cambios en la lógica de compra, venta ni datos.

## [0.47.0] - 2026-12-19

Versión menor: añade un diagnóstico, sin cambiar el comportamiento.

### Añadido
- `/gpilot diag ofertas`: explica, tras un escaneo, por qué los objetos con anuncios por debajo del vendedor no llegan a la lista (margen mínimo, tope de objetos sin probar, ganancia pequeña, oro o tope parcial, datos del objeto sin cargar, lista negra o precio de vendedor nulo) y guarda ejemplos de cada motivo en `GoldPilotDB.diag.ofertas` para ajustar los umbrales con datos reales.

## [0.46.13] - 2026-12-19

Versión de parche: textos y sugerencia de venta.

### Corregido
- Los textos de las ventanas usan la fuente del cliente en vez de una fija, para que se vean bien en coreano y chino (ahora que GoldPilot tiene traducciones a esos idiomas).
- La sugerencia de venta usa la comisión real de la casa de subastas si se conoce, y un mínimo nulo ya no se toma como precio de partida.

## [0.46.12] - 2026-12-19

Versión de parche: robustez de órdenes y datos.

### Corregido
- Los importes escritos a mano son estrictos: «-5g» o «2g50x» ya no se aceptan como 5 de oro o 2 de oro.
- En modo seguro (si falla la actualización de los datos guardados) las órdenes que escriben datos (`set`, `watch`, `lista`, `session`, `route`) y la importación de AHBot no hacen nada.
- La poda de precios elimina también las entradas dañadas sin última observación.

## [0.46.11] - 2026-12-19

Versión de parche: correcciones del vendedor.

### Corregido
- Un objeto de la lista negra ya no se recomienda vender al vendedor en tooltips, Inventario, Ahora ni asistente de venta, aunque el cliente muestre un precio.
- Recomprar al vendedor antes de que se confirme la venta (menos de un segundo) ya no deshace otra venta ni lo marca después como rechazado.

### Cambiado
- Menos trabajo al cargar datos de objetos: la caché de precios de vendedor se invalida por objeto sin recorrerla entera.

## [0.46.10] - 2026-12-19

Versión de parche: corrige un riesgo en la vigilancia.

### Corregido
- La vigilancia ya no borra todas las gangas ni la lista de la compra si una ronda recibe una respuesta que no era el resumen de la subasta (por ejemplo la búsqueda por nombre de un equipo con variantes): una ronda entera que ve menos del 30 % de los objetos de la anterior se descarta sin retirar nada.
- La vigilancia ignora las respuestas del resumen mientras se busca la clave de un equipo.

## [0.46.9] - 2026-12-19

Versión de parche: solo cambia el diagnóstico.

### Cambiado
- `/gpilot diag recetas` toma primero las recetas que ya sabes (hasta 4) y vuelca de ellas el esquema completo, con los reactivos de cada ranura, que antes se perdían al aplanar las tablas.

## [0.46.8] - 2026-12-03

### Corregido
- El tope de compra de un objeto sin probar con el mercader cuenta lo ya comprado: varios clics seguidos ya no lo superan.
- Los datos guardados ya no crecen sin límite: se olvidan los enlaces de equipo que no se ven desde hace 30 días (salvo lo que tienes, en stock, en gangas o en la lista) y los precios de vendedor se limitan a 5000.

## [0.46.7] - 2026-12-03

### Cambiado
- Menos trabajo en segundo plano: la barra de escaneo se refresca una vez por segundo cuando no escanea, Mis subastas no repite consultas sin cambios y el buscador de la lista negra no recorre todo en cada letra.

## [0.46.6] - 2026-12-03

### Corregido
- En combate, Ctrl o Mayús+clic derecho sobre un objeto ya no abre ventanas: la lista negra se apunta igual y la ventana se abre al salir de combate.
- Los paneles de Mis subastas y del asistente de venta se ocultan bien si cierras la subasta en combate.

## [0.46.5] - 2026-12-03

### Corregido
- Si una actualización de los datos guardados falla, la copia de seguridad conserva de verdad el estado anterior y GoldPilot entra en modo seguro sin seguir escribiendo datos (solo quedan el diagnóstico y el botón del minimapa).
- Una entrada dañada en datos muy antiguos ya no hace fallar la actualización.

## [0.46.4] - 2026-12-03

### Corregido
- La vigilancia ya no borra gangas caras al cortar una ronda por precio antes de llegar a ellas.
- Si el cliente no acepta la página siguiente del resumen, la vigilancia lo reintenta al momento en vez de quedarse 15 s parada.
- La cola de consultas de la subasta no sigue trabajando tras cerrarla y usa la clave exacta del equipo con nivel o sufijo.

## [0.46.3] - 2026-12-03

### Corregido
- Un error de Lua si un módulo dejaba de escuchar un evento mientras se repartía.
- Los mensajes del registro ya no fallan con valores vacíos.
- El clic derecho del botón del minimapa (diagnóstico) funciona.
- Desactivar las pestañas de GoldPilot con una de ellas abierta ya no puede dar error.

## [0.46.2] - 2026-12-03

### Corregido
- El seguro de precio cancela también una compra con precio 0 o sin precio.
- Sin compras dobles: si una compra ya enviada se da por agotada, no se puede empezar otra hasta que llega su confirmación o pasa un minuto.
- Cerrar la subasta con una compra en camino ya no la pierde: si se completa, se anota.

## [0.46.1] - 2026-12-03

### Corregido
- La lista negra automática ya no marca por error un objeto vendible: si al vender sale una ventana de confirmación del juego o se cierra el mercader antes de comprobarlo, no cuenta como rechazo.
- Recomprar al mercader algo vendido deshace también la venta en el informe de ganancias, no solo en el libro.

## [0.46.0] - 2026-12-02

### Añadido
- GoldPilot habla los 12 idiomas del cliente: a inglés y español se suman alemán, francés, italiano, portugués de Brasil, ruso, coreano y chino simplificado y tradicional (enGB y esMX usan inglés y español). Son traducciones automáticas sin revisar por hablantes nativos. La descripción del addon también está en todos.
- README en inglés (`README.en.md`).

## [0.45.1] - 2026-12-02

### Cambiado
- Código revisado con luacheck (`.luacheckrc` y paso en el CI): variables sin usar o repetidas y nombres que tapaban otros. Sin cambios para el jugador.

## [0.45.0] - 2026-12-02

### Añadido
- Ventana de la lista negra: buscador por nombre entre los objetos que conoce GoldPilot (último escaneo, gangas, lista de la compra, ganancias y bolsas), botón donde soltar un objeto y la lista con «Quitar». Se abre con el botón «Lista negra» de las pestañas GoldPilot, GP Compras y GP Ganancias.
- Ctrl+clic derecho sobre un objeto lo añade a la lista negra: filas de GoldPilot, GP Compras y GP Ganancias, bolsas y enlaces del chat. Solo añade; quitar se hace en la ventana.

### Cambiado
- `/gpilot negra` abre la ventana en lugar de poner o quitar objetos por orden.

## [0.44.0] - 2026-12-02

### Añadido
- Lista negra a mano: Ctrl+clic derecho en una ganga de la pestaña GoldPilot, o `/gpilot negra <enlace o id>` (la misma orden la quita y, sin objeto, muestra la lista).

### Corregido
- La lista negra automática no funcionaba en Forever: el juego no da el error de rechazo que esperaba. Ahora, si un objeto sigue en la bolsa 3 segundos después de vendérselo al mercader, va a la lista negra y lo comprado con GoldPilot pasa a pérdidas. Los mensajes de error del mercader se guardan en el diagnóstico.
- La lista de objetos ya probados con el vendedor salía del libro antiguo, que anotaba como vendido lo que el mercader rechazaba (el polvo cegador quedaba como probado y se saltaba el tope). Se vacía una vez: cada objeto vuelve a probarse con su primera venta real.

## [0.43.1] - 2026-12-01

### Corregido
- Si el seguro de precio cancela una compra, la ganga se retira al momento (lo que había a ese precio ya no existe) y vuelve solo si la comprobación en vivo la encuentra; antes se podía volver a pulsar y fallar otra vez.

## [0.43.0] - 2026-12-01

### Añadido
- La ventana de la subasta se puede arrastrar y vuelve donde la dejaste (por personaje). Ajuste «Mover la ventana de la subasta» en la página Subasta; al desactivarlo vuelve a su sitio.

## [0.42.2] - 2026-12-01

### Corregido
- Tras una compra cancelada por el seguro de precio, la fila se vuelve a comprobar al momento; con la 0.42.1 esperaba hasta un minuto y seguía mostrando el precio viejo.

## [0.42.1] - 2026-12-01

### Corregido
- Abrir Ganancias con `/gpilot ganancias` o los Ajustes desde la pestaña de la subasta marca también su pestaña en la ventana (antes quedaba marcada la anterior).
- El logo de la ventana ya no tapa el principio de Ganancias ni los botones General y Subasta de Ajustes.
- Equipo con variantes (sufijos) que se quedaba en «Comprobando…»: si la búsqueda no encuentra anuncios, GoldPilot busca el objeto por su nombre para dar con la variante más barata y comprueba esa.
- Las consultas a la subasta esperan mientras está abierta la ficha de compra o venta de Blizzard, para no provocar su error al publicar (`itemKeyInfo` nil).

## [0.42.0] - 2026-12-01

### Añadido
- Ajustes con deslizador y valor exacto, y página Subasta en la pestaña Ajustes.
- Gangas bajo el precio de vendedor (de AHBot) con margen y ganancia mínimos, y tope de compra para objetos que aún no has vendido al vendedor.
- Lista negra automática de lo que el mercader no compra.
- Vigilancia continua de la subasta con la pestaña abierta: lo que baja del precio de vendedor se comprueba al momento y lo vendido se retira.
- Pestaña GoldPilot en la subasta: gangas bajo el precio de vendedor y compra a un clic con seguro de precio (cancela si el servidor pide más), avisos y barra de progreso del escaneo.
- Pestaña GP Ganancias (en la subasta y en la ventana de GoldPilot): invertido, vendido al vendedor, ganancia, rendimiento y pérdidas, de hoy, esta semana, este mes, 7 y 30 días, y por objetos, por semanas o por meses (13 de cada).
- Si AHBot está instalado y activo al entrar la primera vez, GoldPilot importa una vez su lista de la compra, su registro de ganancias y su lista negra, y avisa de que conviene desactivarlo después.

### Cambiado
- Un único acceso a la subasta (el de AHBot): el escaneo completo cuenta el límite de 15 min desde la petición, no lanza otras consultas en su primer minuto y aprovecha el de otros addons; los precios del tooltip, las bolsas y Mis subastas se piden por la misma cola, después de lo urgente.
- La lista de la compra (antes «Mi lista») tiene cantidad y su propia pestaña GP Compras en la subasta; se compra con el mismo botón y seguro de precio, y la vigilancia avisa cuando algo baja de tu máximo.

### Eliminado
- Panel de Gangas junto a la pestaña Comprar, gangas de reventa bajo la mediana, tope por rotación y «Mi lista» antigua (las sustituyen las pestañas de compra portadas de AHBot).

### Corregido
- Una venta al vendedor que el mercader rechaza ya no se anota en el libro.

## [0.41.0] - 2026-11-30

### Cambiado
- Libro y Comercio se unen en una sola pestaña Comercio: período, personaje o cuenta, filtros de reventa y el desglose de cada venta en la misma ficha.

## [0.40.0] - 2026-11-29

### Corregido
- Gangas: las subastas de la aplicación (programa) nunca salían en «Vender al vendedor (seguro)».

### Añadido
- Gangas guarda el precio de vendedor del juego de cada objeto para reutilizarlo y para que lo lea el programa local.

## [0.39.0] - 2026-11-28

### Añadido
- Gangas dice cuántas unidades comprar como mucho en cada reventa, según lo que se vende en dos días y lo que ya tienes; si ya tienes bastantes, la ganga no sale.

## [0.38.0] - 2026-11-28

### Cambiado
- Mis subastas comprueba en la subasta el precio actual de cada una de tus subastas, también por variante del equipo, y avisa al momento si te han rebajado y a cuánto volver a ponerla.

## [0.37.0] - 2026-11-28

### Añadido
- Gangas y Mi lista comprueban en la subasta el precio de cada fila visible y lo actualizan cada pocos segundos; las gangas que dejan de serlo desaparecen.

## [0.36.1] - 2026-11-28

### Corregido
- Asistente de venta: con equipo de sufijo (por ejemplo «de poder») no leía los anuncios de la subasta y sugería a ciegas un precio guardado que podía ser muy inferior al real. Ahora lee la lista con la clave completa del objeto y nunca sugiere precio sin el mínimo actual de la subasta; si no lo tiene, lo avisa y desactiva «Usar este precio».

## [0.36.0] - 2026-11-28

### Añadido
- Ajustes cita a Blizzard como fuente de los precios de la aplicación.

### Cambiado
- Los precios de la aplicación se dejan de usar a los 30 días y los textos nombran la API de Blizzard.

## [0.35.0] - 2026-11-28

### Añadido
- `/gpilot diag recetas` guarda qué API de recetas ofrece el cliente y sus resultados para diseñar «Qué fabricar».

## [0.34.0] - 2026-11-28

### Añadido
- Mi lista muestra y avisa con los precios recientes de la aplicación cuando no hay una observación propia reciente; los identifica con un asterisco.

## [0.33.0] - 2026-11-28

### Añadido
- Gangas encuentra ofertas con los precios de la aplicación de escritorio aunque no hayas escaneado; salen en azul y se comprueban al abrirlas.


## [0.32.0] - 2026-11-28

### Añadido
- La pestaña Ahora avisa de qué objetos de las bolsas están bastante por encima o por debajo de su precio habitual, para venderlos ya o esperar.

## [0.31.0] - 2026-11-28

### Añadido
- GoldPilot recuerda por dónde pasas al recolectar o seguir una ruta; las rutas prefieren ese terreno, dibujan el camino y marcan en rojo lo que no has pisado. Hace falta usarlo un tiempo y se puede apagar en Ajustes > Recordar por dónde paso.

## [0.30.1] - 2026-11-28

### Corregido
- Con datos del programa opcional, Gangas, Ahora y Ajustes recorrían todos sus objetos cada vez que se dibujaban.

## [0.30.0] - 2026-11-28

### Cambiado
- Zonas elige un circuito compacto y rentable de 5 a 15 minutos, e incluye los nodos cercanos a sus tramos.

## [0.29.0] - 2026-11-28

### Añadido
- Gangas muestra las ventas y devoluciones propias de los últimos 30 días y las unidades observadas en venta al abrir un objeto.

## [0.28.2] - 2026-11-27

### Cambiado
- Rotación en Gangas: basta con 4 horas observadas (antes, 12); el programa calcula con todas las disponibles en los últimos 30 días.

## [0.28.1] - 2026-11-27

### Corregido
- Mi lista: los nombres de los objetos salían centrados; ahora van alineados a la izquierda.

## [0.28.0] - 2026-11-27

### Añadido
- Botón para recargar los precios del programa opcional y mostrar su antigüedad.

## [0.27.0] - 2026-11-27

### Añadido
- Gangas muestra una estimación de rotación y salidas diarias del programa opcional.

## [0.26.0] - 2026-11-27

### Añadido
- Precios del programa opcional (`GoldPilot_Market`): se usan cuando no hay un precio observado reciente, y el tooltip los marca como «de la aplicación».
- `/gpilot diag` indica si los datos del programa están cargados, su formato, su antigüedad y los objetos por casa.

## [0.25.4] - 2026-11-28

### Corregido
- Asistente de venta: con equipo de sufijo (por ejemplo «de poder») no leía los anuncios de la subasta y sugería a ciegas un precio guardado que podía ser muy inferior al real. Ahora lee la lista con la clave completa del objeto y nunca sugiere precio sin el mínimo actual de la subasta; si no lo tiene, lo avisa y desactiva «Usar este precio». Publicada aparte sobre la 0.25.3; el mismo arreglo está en la 0.36.1.

## [0.25.3] - 2026-11-27

### Corregido
- Mis subastas: durante el escaneo ya no alterna entre los nombres y el código interno de los objetos.
- Mis subastas: el precio mínimo ya no sale cortado.

## [0.25.2] - 2026-11-27

### Corregido
- Mi lista: al quitar el último objeto, la fila antigua quedaba superpuesta al mensaje de lista vacía.

## [0.25.1] - 2026-11-27

### Corregido
- Mi lista: los botones «Añadir a mi lista», «Guardar precio» y «Quitar» no se veían.

## [0.25.0] - 2026-11-27

### Añadido: Mi lista de la compra en la pestaña Comprar: precio máximo por objeto, marca lo que está a tu precio y avisa en el chat.

## [0.24.0] - 2026-11-27

### Añadido
- Libro y Comercio cuentan las ventas a un vendedor de objetos comprados en la subasta, incluida la recompra.

## [0.23.0] - 2026-11-27

### Añadido
- Pestaña Comercio: precio medio de compra y venta de cada objeto, ganancia de reventa, lo que queda sin vender y balance total, con opción de apartar los objetos de uso propio.

## [0.22.0] - 2026-11-27

### Añadido
- Gangas: casilla «Solo lo que puedo pagar», activada de serie.

## [0.21.1] - 2026-11-27

### Corregido
- Gangas: la reventa ya no promete ganancias con precios de días anteriores si el mercado ha bajado, y al abrir un objeto avisa cuando otro vendedor a un precio parecido impide ganar.
- Gangas: las cantidades grandes ya no salen cortadas.

## [0.21.0] - 2026-11-27

### Añadido
- Gangas: secciones de reventa y de vendedor, precio máximo a pagar, comprobación en vivo del objeto abierto y casilla para incluir las ganancias pequeñas.

### Cambiado
- Gangas ya no muestra por defecto beneficios de menos de 50 cobres.

### Corregido
- «hace hace» en la antigüedad de los precios y caracteres rotos al recortar nombres con acentos.

## [0.20.1] - 2026-11-27

### Corregido
- Gangas: al hacer clic en un objeto se cargan sus precios; si hace falta usar el buscador, la búsqueda se lanza sola.

## [0.20.0] - 2026-11-27

### Añadido
- Gangas: en la pestaña Comprar, GoldPilot señala los objetos más baratos de lo que valen (vendedor o reventa) y los abre con un clic.
- Ajuste «Gangas en la subasta».

## [0.19.2] - 2026-11-27

### Cambiado
- El asistente de venta muestra cuánto paga el vendedor cuando aconseja venderle a él.
- Mis subastas deja más sitio a los nombres de los objetos.

## [0.19.1] - 2026-11-27

### Cambiado
- Los recuadros de venta y de Mis subastas tienen el mismo estilo que la ventana de GoldPilot, y Mis subastas muestra cada subasta en una sola línea.

### Corregido
- Mis subastas mostraba «?» en lugar de acentos y signos.

## [0.19.0] - 2026-11-27

### Añadido
- Mis subastas: en la pestaña Subastas, GoldPilot señala las subastas que te han rebajado con el precio que conviene ahora, las que van bien y las vendidas, y permite cancelar las rebajadas con confirmación.
- Ajuste «Asistente de Mis subastas».

## [0.18.2] - 2026-11-27

### Corregido
- El asistente de venta muestra el depósito también con equipo y otros objetos que no son materiales.

## [0.18.1] - 2026-11-27

### Cambiado
- El recuadro del asistente de venta va fuera de la ventana de la subasta para no tapar la lista de precios, se ajusta a su contenido, alinea las cantidades y muestra la confianza en palabras.

## [0.18.0] - 2026-11-27

### Añadido
- Asistente de venta: al poner un objeto en la ventana de venta de la subasta, GoldPilot muestra la referencia, el mínimo de otros vendedores, el precio sugerido y lo que cobrarás, con un botón para usar ese precio.
- Ajuste «Asistente de venta en la subasta».

## [0.17.2] - 2026-11-27

### Corregido
- Las consultas de precios en segundo plano se pausan mientras compras o vendes en la subasta, para no estorbar tus búsquedas ni tus compras.

### Añadido
- El diagnóstico `/gpilot diag ah` registra también los errores de la subasta.

## [0.17.1] - 2026-11-26

### Añadido
- `/gpilot diag ah`: diagnóstico de la ventana de subasta (funciones, paneles y eventos) para preparar el asistente de venta.

## [0.17.0] - 2026-11-26

### Añadido
- Ajustes definidos en un solo sitio: la pestaña Ajustes se genera sola y `/gpilot set` los lista y cambia.
- Ajuste «Usar precios de la aplicación de escritorio», preparado para la futura aplicación.

## [0.16.6] - 2026-11-26

### Corregido
- Barra del escaneo: se ensancha con el texto para que no se salga del recuadro.

## [0.16.5] - 2026-11-26

### Cambiado
- Decisión D6 aceptada: precio en vivo desde el juego, historial desde la aplicación y botón para recargar.
- Notas de versión en docs/notas/X.Y.Z.md; el CI genera las de CurseForge con todas las versiones desde el último tag publicado.

## [0.16.4] - 2026-11-26

### Corregido
- Barra del escaneo: a la derecha bajo la subasta, sin tapar las pestañas, y sin el símbolo `~` que la fuente del juego no tiene.

### Añadido
- docs/PUBLICACIONES.md: cola de versiones preparadas con su commit, para publicarlas en orden en CurseForge.

## [0.16.3] - 2026-11-26

### Añadido
- docs/PUBLICACIONES.md: cola de versiones preparadas con su commit, para publicarlas en orden en CurseForge.

### Cambiado
- Temporizadores cancelables y mensajes internos entre módulos; el escaneo completo y su barra los usan.

## [0.16.2] - 2026-11-26

### Cambiado
- La barra del escaneo muestra siempre el porcentaje y los segundos que lleva; mientras espera al servidor, el porcentaje es una estimación según el escaneo anterior.

## [0.16.1] - 2026-11-26

### Corregido
- Abrir la subasta durante el límite de 15 minutos ya no deja el escaneo completo olvidado: avisa de la hora, muestra la cuenta atrás y empieza solo si la subasta sigue abierta.

## [0.16.0] - 2026-11-26

### Añadido
- Barra con el porcentaje del escaneo completo junto a la subasta.

### Corregido
- Cerrar la subasta a mitad del escaneo avisa de la interrupción en lugar de perderlo en silencio; el aviso del límite de 15 minutos dice a qué hora se podrá volver a escanear.

## [0.15.7] - 2026-11-26

### Cambiado
- Capturas de Libro y del tooltip con el aspecto actual y sin nombres de personajes.

### Corregido
- Ahora: la tarjeta de correo sin oro muestra cuántos correos hay, mantiene la confianza en su sitio y, si no hay lista, pide abrir el buzón.

## [0.15.6] - 2026-11-25

Parche: el paquete deja de incluir datos de terceros; la ruta funciona igual con los nodos propios.

### Eliminado
- `Data/Generated/NodeSeeds.lua` sale del TOC y del repositorio: venía de wowdata con datos de Questie y de una lista de origen sin verificar. El generador lo escribe ahora en `Data/Local/` (ignorada) y solo lo carga el TOC de desarrollo.

### Cambiado
- Capturas para la ficha de CurseForge en `docs/img/capturas/` (tooltip, Ahora, Inventario, Libro, Zonas y la ruta en el mapa), recortadas y sin nombres de personajes; sustituyen a `tooltip-objeto.png`.

## [0.15.5] - 2026-11-25

Parche: cambia la estructura del repositorio, no el addon instalado.

### Cambiado
- El addon pasa de la subcarpeta `GoldPilot/` a la raíz del repositorio, como los demás addons; `.pkgmeta` ya no usa `move-folders`.
- `GoldPilotDev.toc` carga los archivos sin prefijo y su icono apunta a `AddOns/GoldPilotDev`.
- `tools/empaquetar.py` genera el mismo contenido que el empaquetador de CurseForge (carpeta `GoldPilot/` con TOC, código, `LICENSE`, `README.md` y `CHANGELOG.md`).

## [0.15.4] - 2026-11-25

Parche: solo documentación, sin cambios en el addon.

### Cambiado
- Puesta al día de `README.md`, `TODO.md`, la ficha de CurseForge (`docs/CURSEFORGE.md`) y las notas de publicación (`docs/RELEASE_NOTES.md`) para la primera versión publicada.
- `docs/COMPROBACIONES.md`: lista corta de pruebas imprescindibles antes de publicar.

## [0.15.3] - 2026-11-25

Parche: segunda pasada visual y correcciones de texto, sin función nueva.

### Cambiado
- Los selectores de ámbito, periodo y vista son oscuros y con flecha; los botones rojos quedan solo para acciones. En Ahora, el de ámbito pasa arriba, como en el resto.
- La ficha tiene el mismo borde que la lista, ahora bronce, y la barra de desplazamiento solo aparece si hace falta.
- Ajustes en dos columnas: General y Recolección, y Tooltip.
- Zonas: el tiempo activo y las sesiones se alinean como el resto de datos. Tooltip: la comisión supuesta ya no repite la palabra.

### Corregido
- Ahora: con un solo objeto, «visto» mostraba el número de objetos en vez de la antigüedad, y la tendencia, en vez del porcentaje.
- Los nombres y motivos usan todo el hueco libre: se cortan o pasan de línea menos.
- Textos en plural con una sola unidad («1 objetos», «1 sesiones»).

## [0.15.2] - 2026-11-25

Parche: correcciones y retoques visuales, sin función nueva.

### Cambiado
- Listas: icono mayor y sin borde gris, fondo alterno, selección dorada con banda y brillo suave al pasar el ratón (también en las tarjetas de Ahora).
- Libro: los objetos vendidos buscan su icono por nombre (en el cliente y en el escaneo completo) y lo recuerdan; si no se conoce, sale el de interrogación.
- Ahora: la ficha del correo dice qué hay en el buzón (hasta 6 correos, con su importe).

### Corregido
- Ahora: en la ficha sin importe, la confianza ya no se descoloca.
- Listas: los nombres largos se recortan en vez de pisar el importe, las filas recicladas no heredan colores y la selección sigue al objeto cuando la lista se reordena.
- `docs/COMPROBACIONES.md`: el título ya no indica una versión antigua (0.7.0).

## [0.15.1] - 2026-11-24

### Corregido
- La ruta de recolección no se veía bajo el arte del mapa ni con mapas unidos: ahora se dibuja por encima de las chinchetas y dentro del rectángulo del mapa que la contiene, y se reintenta el dibujo si el lienzo aún no tiene tamaño. `/gpilot route` resume su estado y lo guarda en el diagnóstico.

## [0.15.0] - 2026-11-24

### Añadido
- Seguimiento de la ruta de recolección: la siguiente parada se resalta en el mapa y se marca en TomTom, y las visitas con y sin nodo ajustan el peso de los puntos.

## [0.14.0] - 2026-11-24

### Añadido
- Pestaña Zonas con el oro por hora medido de cada zona, el historial de sesiones y una ruta de recolección de hierbas y minerales dibujada en el mapa del mundo.

## [0.13.1] - 2026-11-24

### Añadido
- Motor de rutas de recolección, lectura de la habilidad, valor por recogida en los nodos y generador de la semilla local (interno).

## [0.13.0] - 2026-11-24

### Añadido
- Panel movible con el oro por hora de la sesión de recolección; resumen al terminar y `/gpilot session`; `/gpilot hud` y ajuste; consejo «Tu mejor zona» en Ahora.

## [0.12.1] - 2026-11-24

### Añadido
- Registro interno de sesiones de recolección y de la posición de los nodos a partir del botín (aún sin interfaz).

## [0.12.0] - 2026-11-24

### Cambiado
- El comando corto pasa a ser `/gpilot` (incompatible: `/gp` deja de existir porque es el del chat de grupo); `/goldpilot` sigue igual.

## [0.11.0] - 2026-11-24

### Añadido
- Pestaña Libro con ventas, compras y devoluciones por objeto, periodo y personaje o cuenta.

### Corregido
- El aviso de lista vacía ya no queda tapado por el fondo de la lista.

## [0.10.0] - 2026-11-24

### Añadido
- Interruptor de ámbito en Ahora, recordado por personaje.

### Corregido
- El título de la tarjeta del banco ya no se parte en dos líneas.

## [0.9.0] - 2026-11-24

### Añadido
- Pestaña Ahora con consejos de venta, correo, objetos en otros personajes y tendencias de precios.

## [0.8.5] - 2026-11-24

### Añadido
- Motor de consejos y foto del buzón pendiente (interno).

## [0.8.4] - 2026-11-24

### Corregido
- Parche: las pestañas inferiores ya no se solapan.

## [0.8.3] - 2026-11-24

### Cambiado
- Parche de presentación: ventana nativa con retrato, pestañas bajo la ventana y métricas en tarjetas.

### Corregido
- Abrir la ventana desde el minimapa refresca la pestaña activa.

## [0.8.2] - 2026-11-24

### Cambiado
- Parche de presentación: la ficha del inventario va en dos columnas y por secciones (mejor opción, precio por unidad, mercado y dónde lo tienes), sin siglas; la ayuda de Reservar y Seguir pasa al cursor.

## [0.8.1] - 2026-11-24

### Corregido
- Parche: el escaneo publica sus precios al terminar la lectura y resuelve después, en segundo plano, los enlaces de equipo pendientes (tardaba unos 100 s).
- Las pestañas de la ventana no se veían y no se podía llegar a Ajustes.
- Las métricas del inventario se salían de la ventana; la ficha y las métricas reutilizan sus textos en lugar de crear otros en cada refresco.

## [0.8.0] - 2026-11-24

### Cambiado
- Los objetos para valorar, seguir y consultar se obtienen del juego (subasta, bolsas, banco y equipo).

### Eliminado
- La lista de objetos generada desde wowdata; wowdata sigue generando las semillas de nodos.

## [0.7.0] - 2026-11-24

### Añadido
- Precio de vendedor obtenido del cliente, con carga diferida cuando faltan datos.
- Inventario por variante de equipo, cantidades ligadas y valoración separada de unidades libres.

### Corregido
- Los objetos ligados no reciben consejo de subasta ni se encolan para consulta.

## [0.6.2] - 2026-11-24

### Corregido
- Parche: el escaneo insiste mientras el cliente siga cargando equipo (en juego se descartaban 20 547 anuncios de 314 675 por falta de enlace).

## [0.6.1] - 2026-11-24

### Corregido
- Versión parche: escaneo, búsquedas y tooltip separan precios de variantes de equipo.

## [0.6.0] - 2026-11-24

### Cambiado
- Versión menor: el cambio de formato del almacén de precios incluye migración automática antes de 1.0.0.
- Las claves distinguen variantes de equipo y el historial se poda según los objetos de interés.

## [0.5.0] - 2026-11-24

### Añadido
- Versión menor: libro de operaciones con ventas y compras confirmadas y devoluciones detectadas en el buzón, consultable con `/gp ledger`.

### Cambiado
- El escaneo completo al abrir la subasta queda activado por defecto (comprobado en juego: 30-40 s sin tirones) y la cola no repite lo leído hace menos de 15 min.

### Corregido
- La cola de subasta carga los datos de cada objeto antes de buscarlo: los de otros personajes agotaban 8 s cada uno.
- El diagnóstico de subasta ya no escribe cada evento en el chat.
- El diagnóstico del buzón avisa una sola vez por apertura.
- El dinero usa los iconos de moneda del juego también cuando la función está en `C_CurrencyInfo`.

## [0.4.0] - 2026-11-24

Menor: funcionalidad nueva y compatible (los datos guardados siguen valiendo; las nuevas opciones tienen valores por defecto).

### Añadido
- Escaneo completo de la subasta con `ReplicateItems`, como Auctionator: al abrir la subasta (opción en Ajustes, desactivada por defecto como en Auctionator) o con `/gp scan`, respetando el límite del servidor de 15 min. Actualiza el precio de todos los objetos conocidos con ofertas y, si falla o no responde, se vuelve a la cola por objetos.
- Cualquier resultado de búsqueda de la subasta (del jugador u otro addon) actualiza el precio y saca el objeto de la cola.
- El escaneo completo guarda el precio de todos los objetos con ofertas, no solo los de la lista interna de GoldPilot (se excluyen las jaulas de mascota, que comparten identificador). El tooltip también los muestra, sin precio de vendedor cuando se desconoce.
- Los objetos equipados (propios y de otros personajes) entran en la cola de subasta.
- Ajustes: casillas para cada línea del tooltip (vendedor, último visto, mediana, mejor opción) y para el escaneo completo.
- Diagnóstico del buzón: guarda cabeceras (remitente, asunto, dinero, devuelto) y adjuntos de hasta 20 correos, por personaje, y se actualiza con `MAIL_INBOX_UPDATE`.
- El diagnóstico del buzón no guarda textos de correos de jugadores.
- Diagnóstico de los últimos 300 botines y muestra de variantes de equipo de la subasta.
- El diagnóstico de subasta avisa una sola vez por tipo de evento y guarda como máximo 40.

### Corregido
- Refrescar la lista del inventario ya no pierde la posición de desplazamiento.

### Cambiado
- Tooltip rediseñado en filas de dos columnas con cabecera «GoldPilot», antigüedad y clase de dato; la mediana y el último visto se muestran por separado.

## [0.3.2] - 2026-11-24

Parche (según la hoja de ruta, mejoras pequeñas); funcionalidad pequeña y compatible.

### Añadido
- `/gp watch <enlace o número>` (también `/gp seguir`) alterna el seguimiento de un objeto; con Mayús+clic en la bolsa se inserta el enlace.
- El tooltip con Mayús muestra las unidades en venta y la variación de la mediana frente al último día anterior observado.
- Progreso de la cola de subasta en el chat («Subasta: 12/40 objetos»), cada 10 objetos.

### Cambiado
- El límite de la cola de subasta sube de 300 a 1000 objetos.

## [0.3.1] - 2026-11-24

Parche: corrige fallos de la 0.3.0 vistos en juego, sin cambios de datos ni de compatibilidad.

### Corregido
- Inventario: lista más ancha, fondos opacos y ficha con texto ajustado; los botones Reservar y Seguir se ven siempre (desactivados hasta elegir un objeto).
- El texto de ayuda del filtro ya no cuenta como búsqueda.
- Los objetos seguidos llevan estrella en la lista, hay filtro «Solo seguidos» y la ficha explica qué hace seguir.
- El botón del minimapa se queda sobre el borde al arrastrarlo y usa el icono nuevo.

## [0.3.0] - 2026-11-24

### Añadido
- Pestaña Inventario con valor por objeto, recomendación, reservar y seguir.

## [0.2.5] - 2026-11-24

### Añadido
- Ventana principal con pestañas y componentes de interfaz.

### Cambiado
- `/gp` abre la ventana y `/gp help` muestra la ayuda.

## [0.2.4] - 2026-11-24

### Añadido
- Captura del tooltip de objeto para la ficha de CurseForge (`docs/img/capturas/tooltip-objeto.png`)

## [0.2.3] - 2026-11-24

### Añadido
- Identificador del proyecto de CurseForge (`X-Curse-Project-ID`) en el TOC

## [0.2.2] - 2026-11-24

### Cambiado
- Logo rediseñado (moneda de oro con rosa de los vientos; `tools/generar_logo.py` ahora usa Pillow, solo para desarrollo)
- `docs/CURSEFORGE.md` pasa a ser la ficha completa del proyecto: categorías, resúmenes y descripciones en inglés y castellano

## [0.2.1] - 2026-11-24

### Añadido
- Logo del proyecto (`docs/img/logo.png`, generado con `tools/generar_logo.py`), pruebas automáticas en GitHub y `tools/comprobar_release.py` para revisar la versión antes de etiquetar

### Corregido
- La ruta de instalación manual del README apuntaba a `_classic_era_`; la de Forever es `_forever_`

## [0.2.0] - 2026-11-24

### Añadido
- Registro del banco, consultas de subasta para bolsas y bancos de otros personajes, consultas prioritarias al pasar el cursor y registro compacto de la última sesión.

### Cambiado
- Las claves de casas y personajes ya no incluyen reino; el esquema migra las claves guardadas.
- El diagnóstico conserva las sondas ya guardadas. GoldPilot obtiene precios solo de sus propias observaciones en la subasta.

### Corregido
- Se conserva el banco anterior hasta abrir el banco, y cada resultado de consulta queda registrado.

## [0.1.1] - 2026-11-24

### Corregido
- El icono del minimapa se carga también desde la copia de desarrollo.

### Cambiado
- La versión de la copia de desarrollo muestra el número real con sufijo `-dev`.

## [0.1.0] - 2026-11-23

### Añadido
- Primera versión usable: tooltips con precio de vendedor y observación de subasta, antigüedad y recomendación; consultas dirigidas al abrir la subasta; valoración de bolsas y comandos de diagnóstico y minimapa.

## [0.0.8] - 2026-11-23

### Añadido
- Asesor de vendedor/subasta, tema, tooltip y valor de bolsas

## [0.0.7] - 2026-11-23

### Añadido
- Colectores de bolsas y subasta con cola dirigida

## [0.0.6] - 2026-11-23

### Añadido
- Almacén de precios observados (resumen p50, historial diario y semanal empaquetado, poda) y elección del precio de referencia con clase de dato

## [0.0.5] - 2026-11-23

### Añadido
- `tools/generar_desde_wowdata.py`: genera `Data/Generated/Items.lua` (objetos comerciables) y `NodeSeeds.lua` (semillas de nodos) desde wowdata

## [0.0.4] - 2026-11-23

### Añadido
- Icono del addon y botón arrastrable del minimapa (`/gp minimap`)

## [0.0.3] - 2026-11-23

### Añadido
- Diagnóstico `/gp diag` y sondas de subasta, correo, botín y profesiones

## [0.0.2] - 2026-11-23

### Añadido
- Esqueleto del addon: núcleo (init, eventos, módulos, compatibilidad, registro y migraciones), localización enUS/esES, pruebas y empaquetado, y `tools/toc_dev.py` para la copia de desarrollo.

## [0.0.1] - 2026-11-23

### Añadido
- Documentación inicial: propuesta del producto, arquitectura, decisiones técnicas e investigación de la API del cliente, la casa de subastas y las fuentes de datos económicos de WoW Forever.
- Licencia WNCL-TP-1.0 (WarCrafted).
