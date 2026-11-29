# Política de privacidad / Privacy policy

Última actualización / Last updated: 2026-11-28

## Español

Esta política cubre el addon GoldPilot Forever y su programa de escritorio opcional, GoldPilot Companion.

**Qué datos se usan.**
- El addon guarda en tu equipo, en los archivos de variables guardadas del juego (`GoldPilotDB`), lo que observa mientras juegas: precios de la casa de subastas, tus ventas y compras, tu inventario, tu correo pendiente y por dónde pasas al recolectar.
- El programa descarga de la API de Blizzard los datos de la casa de subastas de las casas que configures. Los guarda en tu equipo (`%USERPROFILE%\.goldpilot`) y en el addon de datos `GoldPilot_Market`.
- El programa también lee los precios guardados por el addon para reconocer tu casa de subastas.
- El panel del programa (`python -m goldpilot_app panel`) lee, sin modificarlos, los datos guardados del addon (libro de operaciones, sesiones, Mi lista) para mostrar tus estadísticas. Solo escucha en tu propio equipo (`127.0.0.1`) y no se puede abrir desde otras máquinas.

**Qué no se hace.**
- Ni el addon ni el programa envían tus datos a ningún servidor propio ni a terceros.
- No hay anuncios, telemetría ni cuentas de usuario.
- El programa solo se conecta a la API de Blizzard, con la credencial que creas tú en el portal de desarrolladores de Battle.net.
- Nunca se pide ni se guarda tu contraseña de Blizzard.

**Tu credencial.** El archivo `api.env` guarda tu identificador y secreto de cliente solo en tu equipo. No lo compartas.

**Cuánto se guarda.**
- El programa borra los datos de la API de más de 30 días, como exigen las condiciones de Blizzard. También lo hace al arrancar, aunque haya estado parado.
- El addon deja de usar los datos de la API de más de 30 días.
- Para borrarlo todo, ejecuta `python -m goldpilot_app borrar --si` y elimina la carpeta `%USERPROFILE%\.goldpilot`.
- Los datos del addon se borran al eliminar sus variables guardadas en la carpeta `WTF` del juego.

**Origen de los datos.** Los datos de la casa de subastas que usa el programa provienen de la API de Blizzard Entertainment. Blizzard no avala GoldPilot. Son solo para tu uso personal: no compartas ni publiques `Market.lua` ni la base de datos del programa.

**Contacto.** Abre una incidencia en la página del proyecto en CurseForge.

## English

This policy covers the GoldPilot Forever addon and its optional desktop app, GoldPilot Companion.

**What data is used.**
- The addon stores what it observes while you play on your computer, in the game's saved variables (`GoldPilotDB`): auction house prices, your sales and purchases, your inventory, your pending mail and where you walk while gathering.
- The app downloads auction house data for the houses you configure from the Blizzard API. It stores that data on your computer (`%USERPROFILE%\.goldpilot`) and in the `GoldPilot_Market` data addon.
- The app also reads the prices saved by the addon to recognise your auction house.
- The app's panel (`python -m goldpilot_app panel`) reads the addon's saved data without changing it (ledger, sessions, My list) to show your statistics. It only listens on your own computer (`127.0.0.1`) and cannot be opened from other machines.

**What is not done.**
- Neither the addon nor the app sends your data to any server of ours or to third parties.
- There are no ads, no telemetry and no user accounts.
- The app only connects to the Blizzard API, using the client credential you create on the Battle.net developer portal.
- Your Blizzard password is never requested or stored.

**Your credential.** The `api.env` file keeps your client ID and secret on your computer only. Do not share it.

**How long data is kept.**
- The app deletes Blizzard API data older than 30 days, as Blizzard's terms require. It also does this on start-up, even after being stopped for a while.
- The addon stops using API data older than 30 days.
- To delete everything, run `python -m goldpilot_app borrar --si` and remove the `%USERPROFILE%\.goldpilot` folder.
- The addon's data is deleted by removing its saved variables from the game's `WTF` folder.

**Data source.** The auction house data used by the app comes from the Blizzard Entertainment API. Blizzard does not endorse GoldPilot. It is for your personal use only: do not share or publish `Market.lua` or the app's database.

**Contact.** Open an issue on the project's CurseForge page.
