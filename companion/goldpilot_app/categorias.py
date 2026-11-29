"""Índice por categoría de la subasta: valor en venta, subastas y cambio de mediana."""

import statistics

# Clases de objeto de WoW (item_class.id) que usa el panel.
CLASES = {
    0: "Consumible", 1: "Contenedor", 2: "Arma", 3: "Gema", 4: "Armadura",
    5: "Componente", 6: "Proyectil", 7: "Objeto comerciable", 9: "Receta",
    11: "Carcaj", 12: "Misión", 13: "Llave", 15: "Miscelánea", 16: "Glifo",
}
OTROS = "Otros"
SIN_CLASE = "Sin clasificar (faltan datos)"


def _entero(value):
    number = float(value)
    return int(number) if number.is_integer() else number


def _clave_base(clave):
    base = str(clave).split(":", 1)[0]
    return int(base) if base.isdigit() else None


def _categoria(clave, classes):
    item_id = _clave_base(clave)
    clase = classes.get(item_id) if item_id is not None else None
    if isinstance(clase, int) and not isinstance(clase, bool) and clase in CLASES:
        return clase, CLASES[clase]
    # Sin clase conocida (la API aún no la ha dado o no tiene el objeto): no se mezcla con «Otros».
    if not isinstance(clase, int) or isinstance(clase, bool):
        return None, SIN_CLASE
    return None, OTROS


def categories(rows, classes):
    """Índice por categoría de las filas (t, clave, mínimo, mediana, cantidad) de la casa.

    Devuelve {"categorias": [...]} ordenadas por valor en venta actual. valor_ahora y
    subastas_ahora son los de la última foto de cada clave. cambio es la mediana de los
    cambios de la mediana de cada clave entre la mediana de su primer día y su última
    foto, en %, o None si ninguna clave tiene las dos. serie es el valor en venta de
    cada foto de la categoría.
    """
    rows = list(rows or ())
    classes = classes if isinstance(classes, dict) else {}
    if not rows:
        return {"categorias": []}

    fotos, claves = set(), set()
    for t, clave, _minimo, _mediana, _cantidad in rows:
        fotos.add(t)
        claves.add(clave)
    fotos = sorted(fotos)
    limite = (fotos[0] // 86400 + 1) * 86400

    nombres, claves_por_categoria, clase_de, fotos_de = {}, {}, {}, {}
    for clave in claves:
        clase, nombre = _categoria(clave, classes)
        nombres[clave] = nombre
        clase_de[nombre] = clase
        claves_por_categoria.setdefault(nombre, []).append(clave)
        fotos_de[nombre] = set()

    indices = {t: index for index, t in enumerate(fotos)}
    valores = {nombre: [0] * len(fotos) for nombre in claves_por_categoria}
    # Objetos y materiales se fotografían con un segundo de diferencia: «la última foto»
    # se toma por clave para que un flujo no quede a cero por la foto del otro.
    ultimas, primeros = {}, {}
    for t, clave, _minimo, mediana, cantidad in rows:
        nombre = nombres[clave]
        posicion = indices[t]
        if mediana is not None:
            valores[nombre][posicion] += mediana * (cantidad or 0)
            # Una fila sin mediana es una venta de una clave que ya no se anuncia:
            # pintarla en la serie como cero diría que la categoría valía cero.
            fotos_de[nombre].add(t)
        anterior = ultimas.get(clave)
        if anterior is None or t >= anterior[0]:
            ultimas[clave] = (t, mediana, cantidad)
        if t < limite and mediana is not None:
            primeros.setdefault(clave, []).append(mediana)

    ahora_valor = {nombre: 0.0 for nombre in claves_por_categoria}
    ahora_unidades = {nombre: 0.0 for nombre in claves_por_categoria}
    for clave, (_t, mediana, cantidad) in ultimas.items():
        nombre = nombres[clave]
        if mediana is not None:
            ahora_valor[nombre] += mediana * (cantidad or 0)
        if cantidad:
            ahora_unidades[nombre] += cantidad

    resultado = []
    for nombre, claves_categoria in claves_por_categoria.items():
        cambios = []
        for clave in claves_categoria:
            inicio = primeros.get(clave)
            final = ultimas[clave][1]
            if not inicio or final is None:
                continue
            mediana_inicio = statistics.median(inicio)
            if mediana_inicio > 0:
                cambios.append((final - mediana_inicio) * 100 / mediana_inicio)
        resultado.append({
            "clase": clase_de[nombre],
            "nombre": nombre,
            "valor_ahora": _entero(ahora_valor[nombre]),
            "subastas_ahora": _entero(ahora_unidades[nombre]),
            "cambio": round(statistics.median(cambios)) if cambios else None,
            "serie": [[t, _entero(valores[nombre][indices[t]])]
                      for t in sorted(fotos_de[nombre])],
        })
    resultado.sort(key=lambda fila: (-fila["valor_ahora"], fila["nombre"]))
    return {"categorias": resultado}
