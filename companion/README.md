# GoldPilot Companion

GoldPilot Companion es el programa local que consulta la API de Blizzard y guarda snapshots de la casa de subastas para calcular tendencias. Al terminar `once`, escribe los datos en `Interface/AddOns/GoldPilot_Market` dentro de la carpeta del juego. La primera vez reinicia el juego para que aparezca el addon; después basta con `/reload`. GoldPilot usa esos precios desde la versión 0.26.0.

## Requisitos

- Python 3.12 o posterior y Windows.
- El addon GoldPilot, con precios de la subasta escaneados.
- Una credencial de API de Blizzard: entra en <https://develop.battle.net>, abre **API Access** y selecciona **Create Client**.

Guarda las credenciales en `%USERPROFILE%\.goldpilot\api.env`:

```text
BLIZZARD_CLIENT_ID=tu_id
BLIZZARD_CLIENT_SECRET=tu_secreto
```

## Uso

Abre una consola en la carpeta `companion/` y ejecuta:

```text
python -m goldpilot_app once
python -m goldpilot_app casa
python -m goldpilot_app casa Alliance 111
python -m goldpilot_app casa Horde auto
python -m goldpilot_app estado
python -m goldpilot_app iniciar
python -m goldpilot_app parar
python -m goldpilot_app vigilar
python -m goldpilot_app panel
python -m goldpilot_app borrar
python -m goldpilot_app borrar --si
```

`once` consulta las casas configuradas y guarda las fotos nuevas. `casa` lista las candidatas, fija una casa o vuelve a la detección automática. `estado` indica si está en marcha y muestra las últimas fotos y las horas observadas sin conectarse a la red. `iniciar` y `parar` arrancan y detienen el programa en segundo plano; `vigilar` hace lo mismo en la propia consola (se sale con Ctrl+C). `borrar` muestra qué datos eliminaría; añade `--si` para borrarlos (no elimina `api.env` ni `config.json`). Añade `--aviso` a una orden (salvo `vigilar` y `panel`) para mostrar su resultado en una ventana.

`panel` abre en el navegador un panel de GoldPilot con seis pestañas. Solo se puede ver desde tu propio PC: el programa escucha únicamente en `127.0.0.1` y no acepta peticiones de otras máquinas.

- **Resumen**: estado del programa y antigüedad de los datos, balance de los últimos 30 días, los objetos que más te han dado, Mi lista con el precio actual y las mejores reventas.
- **Precios**: busca un objeto por nombre o id y muestra su ficha con el precio actual, gráficos de 30 días de precio y cantidad, la mediana diaria, la rotación, la mejor hora y el mejor día de la semana para comprar y vender, la comparación con la otra facción y el precio de vendedor.
- **Mercado**: mayores subidas y bajadas de precio, lo más vendido en 24 horas, las mejores reventas de toda la subasta y las oportunidades que siguen ahí varias horas, con lo que suele durar una ganga de cada objeto.
- **Vendedor**: lo que queda en la subasta por debajo del precio de vendedor, cada cuánto aparece en las últimas 30 horas, tus ventas que valían más en la subasta o menos que el vendedor y el informe del negocio de comprar en la subasta y vender al vendedor, por periodo, por semana y por mes, con el detalle por objeto y lo que queda sin vender.
- **Mi comercio**: tus ventas, compras, beneficio por objeto, movimiento por día y por personaje y las sesiones de recolección con oro por hora.
- **Programa**: estado, últimas fotos, nombres guardados, tamaño de la base y archivo de datos del addon, con un botón para lanzar una actualización.

Se cierra con Ctrl+C en la consola. Usa `--puerto` para elegir el puerto (por defecto 8765; si está ocupado prueba los diez siguientes) y `--sin-navegador` para no abrir el navegador.

El panel dibuja además gráficas que el juego no muestra: balance acumulado y margen por objeto en Mi comercio, índice por categoría en Mercado y el balance de los últimos 30 días en Resumen.

## Datos y configuración

La carpeta `%USERPROFILE%\.goldpilot` (o la que indique la variable de entorno `GOLDPILOT_HOME`) contiene `api.env`, `config.json`, `goldpilot.sqlite`, la última foto comprimida de objetos y materiales de cada casa y `registro.log`.

`config.json` se crea solo. Guarda la ruta del juego, la región (`eu`), el idioma de los nombres de objetos (`locale`, `es_ES`) y las casas por facción:

```json
{
  "game": "C:\\Wow\\World of Warcraft\\_forever_",
  "region": "eu",
  "locale": "es_ES",
  "houses": {"Alliance": 111}
}
```

El programa guarda poco a poco el nombre y los datos básicos de los objetos que aparecen en la subasta, 300 por pasada; en cada pasada continúa por los más recientes que aún no tenga.

Si una facción no tiene casa, `once` la busca comparando la subasta con los precios que el addon ha guardado. Una facción sin precios o sin una coincidencia clara se queda sin casa: se puede fijar con `casa`.

El programa lee, sin modificarlos, los datos guardados del addon (libro de operaciones, sesiones, Mi lista, personajes y nombres) desde las SavedVariables del juego.

## Uso diario

Ejecuta `python crear_accesos.py` para instalar en el escritorio los accesos **Iniciar GoldPilot**, **Parar GoldPilot**, **Estado de GoldPilot** y **Panel de GoldPilot**. Usa `--quitar` para eliminarlos. Inicia GoldPilot antes de jugar y páralo al terminar. Los datos nuevos aparecen en el juego con `/reload` o con el botón «Actualizar precios». El programa no se instala como servicio ni arranca con Windows.

Los datos obtenidos de la API se borran a los 30 días aunque el programa haya estado parado; se guardan 7 días de precios diarios. Las horas observadas se cuentan mientras GoldPilot está en marcha; la primera foto de cada sesión no cuenta como tiempo observado. La actividad y los errores quedan en `%USERPROFILE%\.goldpilot\registro.log` (o en la carpeta `GOLDPILOT_HOME`).

## Condiciones de la API de Blizzard

Al crear el cliente aceptas las [condiciones de la API de Blizzard](https://www.blizzard.com/en-us/legal/a2989b50-5f16-43b1-abec-2ae17cc09dd6/blizzard-developer-api-terms-of-use). La credencial es tuya y no se comparte. Los datos son para tu uso personal: no compartas `Market.lua` ni la base de datos. El programa es gratuito y no envía nada fuera de tu equipo. Consulta la [política de privacidad](../docs/PRIVACIDAD.md).
