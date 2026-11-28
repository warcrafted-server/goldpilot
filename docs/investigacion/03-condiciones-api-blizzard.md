# Condiciones de uso de la API de Blizzard

Revisado el 2026-11-28 sobre el texto oficial: [Blizzard Developer API Terms of Use](https://www.blizzard.com/en-us/legal/a2989b50-5f16-43b1-abec-2ae17cc09dd6/blizzard-developer-api-terms-of-use), con fecha «Last updated October 1, 2019». La numeración de apartados es la de la página, que no coincide del todo con las referencias internas del propio texto. No es asesoramiento legal: solo recoge lo que dice el texto.

## Qué dice y cómo afecta a GoldPilot

| Tema | Texto (resumido, con cita literal corta) | GoldPilot hoy | Qué hacer |
|---|---|---|---|
| Cobrar | 2.2: no se permiten versiones «Premium» de pago, ni cobrar por descargar, ni pantallas que pidan donativos antes de una función, ni anuncios obligatorios. La licencia es gratuita «at this time» y Blizzard podría cobrar en el futuro. | Gratis y sin anuncios. | Mantenerlo así. No poner peticiones de donativo que bloqueen funciones; el texto no habla de un enlace de donativo opcional, así que no lo damos por permitido. |
| Vender o ceder los datos | 2.8 y 2.9: prohibido vender, licenciar o transferir los datos, también agregados o derivados, a terceros o a redes de anuncios. | Los datos solo van del programa al addon del mismo usuario. | No publicar ni compartir `Market.lua` ni la base de datos del programa. |
| Repartir datos a usuarios | 2.2(3): se pueden «distribute the Data to end users for their personal use via Your Application»; 2.5: no repartir datos fuera de las aplicaciones autorizadas; 2.10: los datos no se integran en un producto físico. | Cada usuario genera sus datos con su propia credencial y para él. | No incluir datos de la API en la descarga de CurseForge. |
| Citar a Blizzard | 2.13: identificar a Blizzard «clearly and conspicuously» como fuente de los datos; ninguna marca de Blizzard en el título ni en la URL de la aplicación; Blizzard no avala la aplicación. | No se cita la fuente en el addon ni en el programa. «GoldPilot Forever» no lleva marcas de Blizzard; «Forever» es el nombre de la versión del juego, dudoso. | Añadir «Datos de la casa de subastas: API de Blizzard» donde se muestran (marca de la aplicación en el tooltip, Gangas, Ajustes) y en la guía del programa. Decidir con el usuario si «Forever» en el título es un problema. |
| Guardar datos | 2.18: TTL máximo de 30 días para todo lo obtenido de la API («retain data … no longer than 30 days») y refrescarlos al menos cada 30 días. | El programa borra ventas y fotos de más de 30 días y precios diarios de más de 7. El addon guarda `Market.lua`, que se reescribe en cada consulta. | Correcto mientras el programa se use. Si se deja de usar, `GoldPilot_Market/Market.lua` y la base de datos se quedan en el disco: decir en la guía que se borren, o que el programa los borre al pasar de 30 días. |
| Credencial | 2.12: la API Key es confidencial y no se comparte; preámbulo: no se usa para aplicaciones no registradas en Blizzard. | Cada usuario crea su cliente en develop.battle.net y lo guarda en `%USERPROFILE%\.goldpilot\api.env`. | Bien. Nunca incluir una credencial en el repositorio ni en la descarga. El texto **no dice** si una aplicación repartida puede funcionar con la credencial que crea cada usuario: punto abierto. |
| Límite de llamadas | 2.17: 36 000 llamadas por hora (o el límite que fije Blizzard); no usar otros servicios para hacer llamadas por ti. | Una consulta cada 10 minutos por casa. | Muy por debajo. |
| Extraer datos | 2.16: nada de minería de datos, rastreo ni consultas automáticas fuera de la API autorizada. | Solo usa la API. | Nada. |
| Privacidad | 2.15: publicar una política de privacidad coherente con la de Blizzard; informar si se guardan datos personales del jugador; nunca recoger su contraseña de Blizzard. | Ni el programa ni el addon envían nada fuera del equipo. No hay política de privacidad publicada. | Escribir una política de privacidad breve (todo queda en el equipo del usuario, no se envía nada) y enlazarla desde la guía del programa y CurseForge. |
| Menores | 2.6: no diseñar ni promocionar la aplicación para menores de 13 años. | No aplica. | Nada. |
| Fin del acceso | 11.1: Blizzard puede cambiar, suspender o cerrar la API sin aviso; al terminar hay que dejar de usar los datos y borrar todas las copias. | El addon funciona sin el programa. | Mantener el programa como opcional. |

## Puntos abiertos (el texto no los resuelve)

- Si repartir una aplicación (el programa) para que cada usuario la use con **su propia** credencial encaja en «Your Application». El texto habla siempre de la aplicación del titular de la clave.
- Si la API de WoW Forever está cubierta por estos términos o por otros específicos: la documentación de Forever no es oficial (ver [01-api-y-mercado.md](01-api-y-mercado.md) §4).
- Si es aceptable un enlace de donativo opcional que no bloquee funciones.

## Recomendación antes de publicar lo que depende del programa

1. Añadir la cita a Blizzard como fuente y la política de privacidad.
2. Decir en la guía del programa que, al dejar de usarlo, se borren `GoldPilot_Market` y la carpeta de datos, o hacer que el programa caduque los datos a los 30 días.
3. Dejar al usuario la decisión sobre los puntos abiertos (preguntar en el foro de la API de Blizzard si hace falta) antes de publicar las versiones marcadas «requiere el programa local» en `docs/PUBLICACIONES.md`.
