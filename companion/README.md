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
```

`once` consulta las casas configuradas y guarda las fotos nuevas. `casa` lista las candidatas, fija una casa o vuelve a la detección automática. `estado` indica si está en marcha y muestra las últimas fotos y las horas observadas sin conectarse a la red. `iniciar` y `parar` arrancan y detienen el programa en segundo plano; `vigilar` hace lo mismo en la propia consola (se sale con Ctrl+C). Añade `--aviso` a una orden (salvo `vigilar`) para mostrar su resultado en una ventana.

## Datos y configuración

La carpeta `%USERPROFILE%\.goldpilot` (o la que indique la variable de entorno `GOLDPILOT_HOME`) contiene `api.env`, `config.json`, `goldpilot.sqlite`, la última foto comprimida de objetos y materiales de cada casa y `registro.log`.

`config.json` se crea solo. Guarda la ruta del juego, la región (`eu`) y las casas por facción:

```json
{
  "game": "C:\\Wow\\World of Warcraft\\_forever_",
  "region": "eu",
  "houses": {"Alliance": 111}
}
```

Si una facción no tiene casa, `once` la busca comparando la subasta con los precios que el addon ha guardado. Una facción sin precios o sin una coincidencia clara se queda sin casa: se puede fijar con `casa`.

## Uso diario

Ejecuta `python crear_accesos.py` para instalar en el escritorio los accesos **Iniciar GoldPilot**, **Parar GoldPilot** y **Estado de GoldPilot**. Usa `--quitar` para eliminarlos. Inicia GoldPilot antes de jugar y páralo al terminar. Los datos nuevos aparecen en el juego con `/reload` o con el botón «Actualizar precios». El programa no se instala como servicio ni arranca con Windows.

Se guardan 30 días de ventas y 7 de precios diarios; lo anterior se borra solo. Las horas observadas se cuentan mientras GoldPilot está en marcha; la primera foto de cada sesión no cuenta como tiempo observado. La actividad y los errores quedan en `%USERPROFILE%\.goldpilot\registro.log` (o en la carpeta `GOLDPILOT_HOME`).
