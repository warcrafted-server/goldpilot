# Registro de cambios

## [0.19.3] - 2026-12-27

Parche: icono.

### Corregido
- Los datos de la subasta salen con el icono de GoldPilot en la lista de addons del juego, en vez de con un interrogante.

## [0.19.2] - 2026-12-27

Parche: solo cambia dónde sale el addon de datos en la lista del juego.

### Cambiado

- En la lista de addons del juego, «GoldPilot Market (datos)» sale dentro de GoldPilot, en el grupo de Campfire Addons.

## [0.19.1] - 2026-12-02

### Corregido

- La prueba del comercio por día suponía la hora de España y fallaba en el CI (UTC); ahora agrupa los días con la misma zona horaria que el código.
- Las pruebas leen la versión del programa en lugar de llevarla escrita.

## [0.19.0] - 2026-12-01

### Añadido

- Informe del negocio con el vendedor en la pestaña Vendedor del panel: lo invertido, lo vendido, la ganancia y las pérdidas por periodo, por semana y por mes, con el rendimiento, el detalle por objeto, gráficas y lo comprado que queda sin vender.

### Cambiado

- La lista de la compra del panel muestra las unidades que faltan.

## [0.18.0] - 2026-11-29

### Añadido

- Gráficas del panel: balance acumulado y margen por objeto en Mi comercio, índice por categoría de los últimos 7 días en Mercado y minigráfico del balance de 30 días en Resumen.
- En Mercado, los objetos cuya clase aún no se conoce se agrupan en «Sin clasificar (faltan datos)», al final de la tabla de categorías y fuera del gráfico de las cinco mayores.

## [0.17.0] - 2026-11-29

### Añadido

- Ficha de Precios del panel: la mejor hora y el mejor día de la semana para comprar y vender, la comparación del mínimo con la otra facción en el gráfico de 30 días y el precio de vendedor como línea de referencia.

## [0.16.0] - 2026-11-29

### Añadido

- Pestaña Mercado del panel: «Oportunidades que duran», gangas que siguieron al menos dos fotos horarias seguidas en las últimas 48 horas con su mínimo, ganancia por unidad y si siguen ahora, y «Cuánto duran las gangas», la duración media y máxima por objeto.

## [0.15.0] - 2026-11-29

### Añadido

- Pestaña Vendedor del panel: subastas por debajo del precio del vendedor con su coste y ganancia, cada cuánto aparecen en las últimas 30 horas y las ventas propias que valían más en la subasta o menos que el vendedor.

## [0.14.0] - 2026-11-29

### Añadido

- Nombres y precio de vendedor del addon para los objetos que la API de Blizzard no conoce.

### Corregido

- La reserva de nombres del addon se leía al revés.

## [0.13.0] - 2026-11-29

### Añadido

- Pestaña Resumen del panel: estado del programa y antigüedad de los datos, balance de los últimos 30 días, los objetos que más te han dado, Mi lista con el precio actual y las mejores reventas.

## [0.12.0] - 2026-11-29

### Añadido

- Pestaña Mi comercio del panel: ventas netas, gastado en compras, comisiones, depósitos, balance, ganancia de reventa por objeto con lotes FIFO, existencias sin vender, movimiento por día y por personaje, devoluciones y sesiones de recolección con oro por hora.

## [0.11.0] - 2026-11-29

### Añadido

- Pestaña Mercado del panel: mayores subidas y bajadas de precio, lo más vendido en 24 horas y las mejores reventas de toda la subasta.

## [0.10.0] - 2026-11-29

### Añadido

- Pestaña Precios del panel: busca un objeto por nombre o id y muestra su ficha con el precio actual, gráficos de 30 días de precio y cantidad, la mediana diaria y la rotación.

## [0.9.0] - 2026-11-28

### Añadido

- Panel web local con `python -m goldpilot_app panel`, con pestañas y la pestaña Programa ya funcionando: estado, casas, últimas fotos, nombres guardados, tamaño de la base y archivo de datos del addon.
- Acceso directo «Panel de GoldPilot».

## [0.8.0] - 2026-11-28

### Añadido

- El programa lee los datos guardados del addon (libro de operaciones, sesiones, Mi lista, personajes y nombres) sin modificarlos, para la futura interfaz.

## [0.7.0] - 2026-11-28

### Añadido

- El nombre y los datos básicos de cada objeto de la subasta se guardan poco a poco, 300 por pasada, y `estado` muestra cuántos hay.

## [0.6.0] - 2026-11-28

### Añadido

- Orden `borrar` para eliminar los datos locales y cita de Blizzard como fuente.

### Cambiado

- Los datos caducan a los 30 días según el reloj real, también al arrancar.

## [0.5.0] - 2026-11-28

### Cambiado

- La mediana de varios días de cada objeto solo se da con al menos 3 días con datos; con menos, vale 0 y GoldPilot no la usa.

## [0.4.1] - 2026-11-28

### Corregido

- `estado` muestra las horas observadas con un decimal.

## [0.4.0] - 2026-11-27

### Cambiado

- El programa se arranca y se para a mano, con accesos directos en el escritorio; mientras está en marcha consulta cada 10 minutos.
- Se guardan 30 días de ventas y 7 de precios diarios (antes, historial diario sin límite).

### Eliminado

- Gestión de tareas programadas.

## [0.3.0] - 2026-11-27

### Añadido

- Tarea programada cada 15 minutos, bloqueo de ejecuciones simultáneas y caché de detección de casas.

## [0.2.0] - 2026-11-27

### Añadido

- Generación del addon GoldPilot_Market con precios y tendencias locales al terminar `once`.

## [0.1.0] - 2026-11-27

### Añadido

- Lógica local para consultar la API de Blizzard, detectar y fijar casas de subastas, guardar snapshots e historial, y mostrar el estado.
- Órdenes `once`, `casa` y `estado`, documentación de uso y pruebas sin conexión.
