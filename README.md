# GoldPilot Forever

Addon de economía para **World of Warcraft: Forever**. Muestra precios de vendedor y precios de la subasta en los tooltips, y valora el inventario de bolsas y banco por personaje o para toda la cuenta. Los precios de subasta proceden de lo que el jugador observa al abrir la casa de subastas y, solo si lo usa, del [programa opcional](#programa-opcional); no se leen precios de otros addons. La ventana de `/gpilot` tiene seis pestañas: Ahora, Inventario, Libro, Comercio, Zonas y Ajustes.

Comandos disponibles: `/gpilot` abre o cierra la ventana principal, `/gpilot window` hace lo mismo, `/gpilot help` muestra la ayuda y `/gpilot version`, la versión. `/gpilot diag` genera un diagnóstico del cliente y de las ventanas abiertas; con una profesión abierta, `/gpilot diag recetas` guarda las API de recetas y sus resultados (escribe `/reload` para guardarlos en disco); `/gpilot route` resume en el chat el estado del dibujo de la ruta y lo guarda en el diagnóstico; `/gpilot bags` muestra el valor estimado de las bolsas como vendedor, subasta neta y mejor combinación. El botón del minimapa abre la ventana con clic izquierdo y ejecuta el diagnóstico con clic derecho. Usa `/gpilot minimap` para ocultarlo o mostrarlo. `/gpilot watch <enlace>` sigue o deja de seguir un objeto; `/gpilot scan` hace un escaneo completo de la subasta abierta; `/gpilot ledger` resume las operaciones del mes; `/gpilot session` muestra la sesión de recolección en curso, `/gpilot session end` la cierra y `/gpilot hud` muestra u oculta su panel. `/gpilot set` lista los ajustes y `/gpilot set <clave> on|off` los cambia.

## Documentación

- [Propuesta del producto](docs/PROPUESTA.md): visión, funcionalidades viables y descartadas, interfaz, roadmap, riesgos y decisiones pendientes.
- [Arquitectura](docs/ARQUITECTURA.md): módulos, clases de dato, almacenamiento, comunicación con la aplicación opcional y pruebas.
- [Decisiones técnicas](docs/DECISIONES.md).
- [Investigación: API, casa de subastas y fuentes de datos](docs/investigacion/01-api-y-mercado.md).
- [CHANGELOG](CHANGELOG.md) · [TODO](TODO.md)

## Requisitos

- Cliente WoW Forever (Interface 16001, build de referencia 1.60.1.70862).
- Sin dependencias. Opcionales: TomTom, ya usado para marcar la siguiente parada de la ruta, y el [programa opcional](#programa-opcional).

## Programa opcional

[GoldPilot Companion](companion/README.md) consulta la subasta con la API de Blizzard desde el PC del jugador, con sus credenciales, y genera el addon de datos `GoldPilot_Market`. GoldPilot usa los precios de la aplicación opcional, identifica su fuente como la API de Blizzard y deja de usarlos a los 30 días; consulta la [política de privacidad](docs/PRIVACIDAD.md). El botón «Actualizar precios» (Ajustes y Gangas) recarga la interfaz para cargar los datos nuevos. Junto al botón se muestra su antigüedad; [companion/README.md](companion/README.md) explica cómo iniciarlo y pararlo manualmente. `/gpilot diag` indica su estado y el ajuste «Usar precios de la aplicación de escritorio» permite ignorarlos. Todavía no se distribuye empaquetado: se ejecuta con Python desde el código fuente. Sin él, GoldPilot funciona igual.

## Instalación

- Instálalo desde CurseForge cuando esté disponible, o copia la carpeta `GoldPilot` en `World of Warcraft\_forever_\Interface\AddOns` y reinicia el juego.
- Comprueba que el addon esté activado en la pantalla de selección de personaje.

## Uso

- Pasa el cursor por un objeto compatible para ver su precio de vendedor y, si se ha observado, su precio de subasta, antigüedad y recomendación. Mantén **Mayús** para ver más detalle.
- Al abrir la subasta, GoldPilot hace un escaneo completo si la casilla de Ajustes está activa (lo está por defecto): descarga el listado entero en 30-40 s y de ahí salen los precios y las medianas; una barra fina junto a la subasta muestra el progreso. `/gpilot scan` lo lanza a mano con la subasta abierta; el servidor limita a uno cada 15 minutos. Además consulta uno a uno los objetos seguidos, equipados, de las bolsas y de los bancos de los personajes guardados que no haya cubierto un escaneo (todos ellos, si no hay escaneo o no responde), y al pasar el cursor prioriza los objetos sin observación reciente. El banco se registra al abrirlo; al terminar la consulta muestra `Subasta: N objetos leídos`.
- Al poner un objeto para vender en la subasta, el asistente muestra referencias, ofertas de otros vendedores, precio sugerido, neto y depósito, y permite rellenar el precio; tú decides si lo publicas.
- En la pestaña Subastas, Mis subastas marca tus anuncios rebajados, los que van bien y los vendidos, y permite cancelar los rebajados con doble confirmación. Comprueba en vivo el precio actual de otros vendedores, también por variante del equipo, y te dice al momento si te han rebajado y a cuánto volver a ponerla.
- Usa `/gpilot` para abrir la pestaña Ahora. Reúne consejos para vender, recoger correo y revisar objetos guardados en otros personajes. Con la aplicación de escritorio en marcha unos días, avisa de qué tienes en las bolsas que hoy vale bastante más o menos de lo habitual, para venderlo ya o esperar. Selecciona una tarjeta para ver el motivo y los objetos más valiosos; desde las tarjetas de venta puedes abrir Inventario.
- Cambia entre el personaje actual y toda la cuenta con el botón de ámbito de Ahora.
- Inventario muestra el valor neto de lo vendible, el valor si todo se vende al vendedor, los objetos sin precio y las observaciones viejas. Cambia entre el personaje actual y toda la cuenta, filtra por nombre, oculta reservados y selecciona un objeto para ver cantidades por personaje y ubicación, precios y recomendación. Reservar aparta toda la cantidad (Mayús reserva una unidad más); Seguir añade el objeto a las consultas de subasta. Ajustes permite configurar la interfaz.
- Libro muestra ventas, compras y devoluciones agrupadas por objeto. Filtra por personaje o cuenta y por los últimos 7 días, 30 días o todo el historial.
- Comercio resume toda la cuenta y el historial completo: precios medios, ganancia de reventa, ventas al vendedor de lo comprado, existencias sin vender y balance.
- Zonas reúne el oro por hora medido de cada zona y el historial de sesiones; crea una ruta compacta de recolección de hierbas y minerales que busca una zona rentable para una vuelta de 5 a 15 minutos. Se dibuja en el mapa del mundo, sigue tu posición, resalta la siguiente parada, puede marcarla en TomTom y ajusta el valor de los puntos con las visitas con y sin nodo. GoldPilot recuerda por dónde pasas al recolectar o seguir una ruta, prefiere ese terreno y marca en rojo el camino que no has pisado; necesita tiempo para aprenderlo y se puede desactivar en Ajustes > Recordar por dónde paso.
- Cualquier botín de nodos y criaturas (desuello incluido) abre un panel movible con el oro por hora de la sesión; pasa a pausa si dejas de recoger y resume la sesión en el chat al terminar. El panel se muestra u oculta con la casilla de Ajustes. Tras 20 minutos activos, Ahora añade el consejo de tu mejor zona.

## Desarrollo

Gangas separa las oportunidades de reventa y de venta al vendedor, muestra cuánto pagar como máximo y comprueba en la subasta el precio de cada fila visible, igual que Mi lista, cada pocos segundos. Con la aplicación de escritorio, encuentra ofertas aunque no hayas escaneado; salen en azul y se comprueban al abrirlas. Al abrir un objeto, también muestra tus ventas y devoluciones de los últimos 30 días y las unidades observadas en venta. Con datos del programa opcional, añade una estimación de rotación y salidas diarias; es una estimación basada en los datos observados. Con él, cada reventa indica cuántas unidades comprar como mucho según lo que se vende en dos días y lo que ya tienes; si ya tienes bastantes, la ganga no sale. «Mi lista» permite guardar un precio máximo por objeto, marca las ofertas que lo cumplen y avisa en el chat al abrir la subasta. Con la aplicación de escritorio, también muestra y avisa con precios recientes aunque no hayas escaneado; esos precios llevan un asterisco. GoldPilot no compra nada. Por defecto solo señala beneficios de al menos 50 cobres; Ajustes permite incluir ganancias pequeñas. La casilla «Solo lo que puedo pagar», activada de serie, oculta los objetos cuyo precio unitario supera el dinero del personaje.

La copia de pruebas del juego es un junction `AddOns\GoldPilotDev` que apunta a la raíz del repo, con su propio `GoldPilotDev.toc` (generado con `python tools/toc_dev.py`, ignorado por git; vuelve a ejecutarlo si cambia la lista de archivos del TOC). Convive con la copia publicada de CurseForge (`AddOns\GoldPilot`), pero solo una de las dos debe estar activa a la vez porque comparten SavedVariables. Montarla o desmontarla exige el juego cerrado. Pruebas: `python tests/run.py`.

## Créditos y licencia

**GoldPilot Forever** está desarrollado y mantenido por **WarCrafted**.
Copyright (C) 2026 WarCrafted.

Licencia [WNCL-TP-1.0](LICENSE): puedes usarlo, estudiarlo, modificarlo y compartirlo gratis con fines no comerciales. Venderlo o cualquier uso comercial requiere permiso por escrito. Solo cubre el material propio; los componentes de terceros conservan su licencia.

Las copias y los forks deben conservar esta atribución y enlazar a https://github.com/warcrafted-server/goldpilot.

Datos de juego de World of Warcraft (c) Blizzard Entertainment; proyecto no afiliado.

### Material de terceros

| Componente | Autor | Licencia | Enlace |
| --- | --- | --- | --- |

El paquete publicado no contiene material de terceros. Las semillas de nodos generadas desde wowdata (con datos de Questie) solo se usan en local, en `Data/Local/`, y no se publican.
