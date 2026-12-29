# GoldPilot Forever
[English](README.en.md) · Español

Addon de economía para **World of Warcraft: Forever**. Muestra precios de vendedor y precios de la subasta en los tooltips, valora el inventario de bolsas y banco por personaje o para toda la cuenta y compra en la subasta lo que está por debajo del precio de vendedor para venderlo al mercader. Los precios de subasta proceden de lo que el jugador observa al abrir la casa de subastas y, solo si lo usa, del [programa opcional](#programa-opcional); no se leen precios de otros addons. Todas las consultas pasan por un único acceso a la subasta y dejan paso a los escaneos de otros addons.

La ventana se abre con un clic en el botón del minimapa y tiene cinco pestañas laterales, a la derecha como en la ficha del personaje: Ahora, Inventario, Negocio, Fabricar y Zonas. Los ajustes están en los del juego (Esc → Opciones → AddOns → GoldPilot) o con clic derecho en el botón del minimapa. En la subasta añade las pestañas GoldPilot, GP Compras y GP Ganancias.

Todo se maneja con botones; los comandos quedan como atajo: `/gpilot` abre o cierra la ventana, `/gpilot help` muestra la ayuda y `/gpilot version`, la versión. `/gpilot scan` lanza el escaneo completo, `/gpilot lista` abre la lista de la compra y `/gpilot ganancias`, el informe del negocio. La lista completa de órdenes está en [docs/USO.md](docs/USO.md).

## Documentación

- [Uso](docs/USO.md): tooltips, subasta, compra, lista de la compra, ganancias, ventana y ajustes.
- [Propuesta del producto](docs/PROPUESTA.md): visión, funcionalidades viables y descartadas, interfaz, roadmap, riesgos y decisiones pendientes.
- [Arquitectura](docs/ARQUITECTURA.md): módulos, clases de dato, almacenamiento, comunicación con la aplicación opcional y pruebas.
- [Decisiones técnicas](docs/DECISIONES.md).
- [Investigación: API, casa de subastas y fuentes de datos](docs/investigacion/01-api-y-mercado.md).
- [CHANGELOG](CHANGELOG.md) · [TODO](TODO.md)

## Requisitos

- Cliente WoW Forever (Interface 16001, build de referencia 1.60.1.70862).
- Sin dependencias. Opcional: el [programa](#programa-opcional).

## Programa opcional

[GoldPilot Companion](companion/README.md) consulta la subasta con la API de Blizzard desde el PC del jugador, con sus credenciales, y genera el addon de datos `GoldPilot_Market`. GoldPilot usa los precios de la aplicación opcional, identifica su fuente como la API de Blizzard y deja de usarlos a los 30 días; consulta la [política de privacidad](docs/PRIVACIDAD.md). El botón «Actualizar precios» de Ajustes recarga la interfaz para cargar los datos nuevos. Junto al botón se muestra su antigüedad; [companion/README.md](companion/README.md) explica cómo iniciarlo y pararlo manualmente. `/gpilot diag` indica su estado y el ajuste «Usar precios de la aplicación de escritorio» permite ignorarlos. Todavía no se distribuye empaquetado: se ejecuta con Python desde el código fuente. Sin él, GoldPilot funciona igual.

## Instalación

- Instálalo desde CurseForge cuando esté disponible, o copia la carpeta `GoldPilot` en `World of Warcraft\_forever_\Interface\AddOns` y reinicia el juego.
- Comprueba que el addon esté activado en la pantalla de selección de personaje.

## Uso

- Pasa el cursor por un objeto compatible para ver su precio de vendedor y, si se ha observado, su precio de subasta, antigüedad y recomendación. Mantén **Mayús** para ver más detalle.
- Al abrir la subasta hace un escaneo completo (30-40 s; el servidor permite uno cada 15 minutos) y, con una pestaña de GoldPilot a la vista, vigila la subasta entre escaneos. Una barra fina muestra el progreso y el siguiente escaneo disponible.
- La pestaña **GoldPilot** lista las gangas bajo el precio de vendedor y compra a un clic con seguro de precio: si el servidor pide más, la compra se cancela sola. En equipo compra el anuncio más barato entero; con **Mayús**, una sola unidad.
- **GP Compras** es la lista de la compra: precio máximo por unidad y unidades que faltan, con aviso cuando algo baja de tu máximo.
- **GP Ganancias** y el botón **Ganancias** de la página Negocio resumen lo invertido, lo vendido al vendedor, la ganancia, el rendimiento y las pérdidas por día, semana y mes.
- La ventana tiene Ahora, Inventario, Negocio, Fabricar y Zonas. Cada detalle, en [docs/USO.md](docs/USO.md).

## Si venías de AHBot

GoldPilot absorbe AHBot: ya no hacen falta los dos addons. Deja **AHBot activo** en el primer inicio de sesión para que el juego cargue sus datos; GoldPilot importa una vez su lista de la compra, su registro de ganancias y su lista negra, y lo dice en el chat. Después desactívalo: si los dos están activos a la vez, los dos consultan la subasta y se pisan.

## Desarrollo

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
