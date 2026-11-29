"use strict";

// Pestaña Mercado: listas calculadas a partir de las fotos guardadas.
// Todo el texto se pinta con textContent; la CSP no permite estilos ni scripts en línea.

(function () {
  var GoldPilot = window.GoldPilot;
  var formatoOro = window.formatoOro;
  var grafico = window.grafico;
  if (!GoldPilot || !formatoOro || !grafico) {
    return;
  }

  var REFRESCO = 300000;

  function hayNumero(valor) {
    return valor !== null && valor !== undefined && valor !== "" && isFinite(Number(valor));
  }

  function formatoNumero(valor, decimales) {
    return Number(valor).toLocaleString("es-ES", {
      maximumFractionDigits: decimales === undefined ? 0 : decimales
    });
  }

  function textoOro(valor) {
    return hayNumero(valor) ? formatoOro(valor) : "—";
  }

  function nombreVisible(fila) {
    return fila.nombre || ("sin nombre (#" + fila.id + ")");
  }

  function valorTotal(fila) {
    if (hayNumero(fila.valor)) {
      return Number(fila.valor);
    }
    return Number(fila.ganancia) * Number(fila.unidades);
  }

  function botonNombre(fila) {
    var boton = document.createElement("button");
    boton.type = "button";
    boton.className = "nombre-objeto";
    boton.textContent = nombreVisible(fila);
    boton.addEventListener("click", function () {
      if (typeof GoldPilot.abrirFicha === "function") {
        GoldPilot.abrirFicha(fila.clave);
      }
    });
    return boton;
  }

  var COLUMNAS = {
    nombre: {
      titulo: "Nombre",
      orden: function (fila) {
        return nombreVisible(fila).toLowerCase();
      },
      pintar: botonNombre
    },
    horas: {
      titulo: "Horas",
      numerica: true,
      orden: function (fila) {
        return hayNumero(fila.horas) ? Number(fila.horas) : null;
      },
      pintar: function (fila) {
        return hayNumero(fila.horas) ? formatoNumero(fila.horas) + " h" : "—";
      }
    },
    desde: {
      titulo: "Desde",
      orden: function (fila) {
        return hayNumero(fila.desde) ? Number(fila.desde) : null;
      },
      pintar: function (fila) {
        return hayNumero(fila.desde) ? GoldPilot.fechaLocal(Number(fila.desde)) : "—";
      }
    },
    hasta: {
      titulo: "Hasta",
      orden: function (fila) {
        return hayNumero(fila.hasta) ? Number(fila.hasta) : null;
      },
      pintar: function (fila) {
        return hayNumero(fila.hasta) ? GoldPilot.fechaLocal(Number(fila.hasta)) : "—";
      }
    },
    sigue: {
      titulo: "Ahora sigue",
      orden: function (fila) {
        return fila.sigue ? 1 : 0;
      },
      clase: function (fila) {
        return fila.sigue ? "positivo" : "";
      },
      pintar: function (fila) {
        return fila.sigue ? "Sí" : "No";
      }
    },
    rachas: {
      titulo: "Veces",
      numerica: true,
      orden: function (fila) {
        return hayNumero(fila.rachas) ? Number(fila.rachas) : null;
      },
      pintar: function (fila) {
        return hayNumero(fila.rachas) ? formatoNumero(fila.rachas) : "—";
      }
    },
    media: {
      titulo: "Media de horas",
      numerica: true,
      orden: function (fila) {
        return hayNumero(fila.media_horas) ? Number(fila.media_horas) : null;
      },
      pintar: function (fila) {
        return hayNumero(fila.media_horas) ? formatoNumero(fila.media_horas, 1) + " h" : "—";
      }
    },
    maximo: {
      titulo: "Máximo",
      numerica: true,
      orden: function (fila) {
        return hayNumero(fila.max_horas) ? Number(fila.max_horas) : null;
      },
      pintar: function (fila) {
        return hayNumero(fila.max_horas) ? formatoNumero(fila.max_horas, 1) + " h" : "—";
      }
    },
    minimo: {
      titulo: "Precio mínimo",
      numerica: true,
      orden: function (fila) {
        return hayNumero(fila.min) ? Number(fila.min) : null;
      },
      pintar: function (fila) {
        return textoOro(fila.min);
      }
    },
    habitual: {
      titulo: "Habitual",
      numerica: true,
      orden: function (fila) {
        return hayNumero(fila.habitual) ? Number(fila.habitual) : null;
      },
      pintar: function (fila) {
        var texto = textoOro(fila.habitual);
        return fila.reserva ? texto + " (48 h)" : texto;
      }
    },
    cambio: {
      titulo: "Cambio %",
      numerica: true,
      orden: function (fila) {
        return Number(fila.cambio);
      },
      clase: function (fila) {
        return Number(fila.cambio) >= 0 ? "cambio-sube" : "cambio-baja";
      },
      pintar: function (fila) {
        return (fila.cambio > 0 ? "+" : "") + formatoNumero(fila.cambio) + " %";
      }
    },
    ventas: {
      titulo: "Se venden al día",
      numerica: true,
      orden: function (fila) {
        return hayNumero(fila.ventas_dia) ? Number(fila.ventas_dia) : null;
      },
      pintar: function (fila) {
        return hayNumero(fila.ventas_dia) ? formatoNumero(fila.ventas_dia, 1) : "—";
      }
    },
    ganancia: {
      titulo: "Ganancia",
      numerica: true,
      orden: function (fila) {
        return hayNumero(fila.ganancia) ? Number(fila.ganancia) : null;
      },
      pintar: function (fila) {
        return textoOro(fila.ganancia);
      }
    },
    unidades: {
      titulo: "Unidades",
      numerica: true,
      orden: function (fila) {
        return hayNumero(fila.unidades) ? Number(fila.unidades) : null;
      },
      pintar: function (fila) {
        return hayNumero(fila.unidades) ? formatoNumero(Math.round(Number(fila.unidades))) : "—";
      }
    },
    comprar: {
      titulo: "Comprar como mucho",
      numerica: true,
      orden: function (fila) {
        return hayNumero(fila.unidades) ? Number(fila.unidades) : null;
      },
      pintar: function (fila) {
        return hayNumero(fila.unidades) ? formatoNumero(Math.round(Number(fila.unidades))) : "—";
      }
    },
    valor: {
      titulo: "Valor",
      numerica: true,
      orden: valorTotal,
      pintar: function (fila) {
        return textoOro(valorTotal(fila));
      }
    },
    categoria: {
      titulo: "Categoría",
      orden: function (fila) {
        return String(fila.nombre || "").toLowerCase();
      },
      pintar: function (fila) {
        return fila.nombre || "—";
      }
    },
    valorCategoria: {
      titulo: "Valor en venta",
      numerica: true,
      orden: function (fila) {
        return hayNumero(fila.valor_ahora) ? Number(fila.valor_ahora) : null;
      },
      pintar: function (fila) {
        return textoOro(fila.valor_ahora);
      }
    },
    subastas: {
      titulo: "Unidades",
      numerica: true,
      orden: function (fila) {
        return hayNumero(fila.subastas_ahora) ? Number(fila.subastas_ahora) : null;
      },
      pintar: function (fila) {
        return hayNumero(fila.subastas_ahora) ? formatoNumero(fila.subastas_ahora) : "—";
      }
    },
    cambioCategoria: {
      titulo: "Cambio %",
      numerica: true,
      orden: function (fila) {
        return hayNumero(fila.cambio) ? Number(fila.cambio) : null;
      },
      clase: function (fila) {
        if (!hayNumero(fila.cambio)) {
          return "";
        }
        return Number(fila.cambio) >= 0 ? "cambio-sube" : "cambio-baja";
      },
      pintar: function (fila) {
        if (!hayNumero(fila.cambio)) {
          return "—";
        }
        var valor = Number(fila.cambio);
        return (valor > 0 ? "+" : "") + formatoNumero(valor) + " %";
      }
    }
  };

  var panelMercado = document.querySelector("#panel-mercado");
  var primerBloque = panelMercado ? panelMercado.querySelector(".mercado-bloque") : null;

  function montarBloque(titulo, ayuda, id, vacioTexto) {
    if (!panelMercado) {
      return;
    }
    var bloque = document.createElement("div");
    bloque.className = "mercado-bloque";
    var cabecera = document.createElement("h3");
    cabecera.className = "titulo-seccion";
    cabecera.textContent = titulo;
    bloque.appendChild(cabecera);
    if (ayuda) {
      var detalle = document.createElement("p");
      detalle.className = "detalle";
      detalle.textContent = ayuda;
      bloque.appendChild(detalle);
    }
    var caja = document.createElement("div");
    caja.className = "tabla-caja";
    var tabla = document.createElement("table");
    tabla.className = "tabla";
    tabla.id = id;
    tabla.appendChild(document.createElement("thead"));
    tabla.appendChild(document.createElement("tbody"));
    caja.appendChild(tabla);
    bloque.appendChild(caja);
    var vacio = document.createElement("p");
    vacio.id = id + "-vacio";
    vacio.className = "detalle";
    vacio.textContent = vacioTexto;
    vacio.hidden = true;
    bloque.appendChild(vacio);
    panelMercado.insertBefore(bloque, primerBloque);
    return bloque;
  }

  montarBloque("Oportunidades que duran",
    "Gangas que siguieron en la subasta al menos dos fotos horarias seguidas: aquí no compites con los bots en velocidad.",
    "mercado-duran", "Sin gangas que duren dos fotos horarias seguidas.");
  montarBloque("Cuánto duran las gangas", "",
    "mercado-duracion", "Todavía no hay gangas repetidas con las que medir una duración.");

  var bloqueCategorias = montarBloque("Por categoría",
    "Valor en venta y cambio de mediana de los últimos 7 días, por tipo de objeto.",
    "mercado-categorias", "Sin categorías en los últimos 7 días.");
  var graficoCategorias = document.createElement("div");
  graficoCategorias.className = "grafico-caja";
  graficoCategorias.id = "mercado-categorias-grafico";
  graficoCategorias.hidden = true;
  if (bloqueCategorias) {
    bloqueCategorias.appendChild(graficoCategorias);
  }

  var BLOQUES = [
    { id: "mercado-categorias", datos: "categorias",
      columnas: ["categoria", "valorCategoria", "subastas", "cambioCategoria"] },
    { id: "mercado-duran", datos: "duran",
      columnas: ["nombre", "horas", "desde", "hasta", "sigue", "minimo", "habitual",
        "ventas", "comprar", "ganancia"] },
    { id: "mercado-duracion", datos: "duracion",
      columnas: ["nombre", "rachas", "media", "maximo"] },
    { id: "mercado-reventas", datos: "reventas",
      columnas: ["nombre", "minimo", "habitual", "ventas", "ganancia", "unidades", "valor"] },
    { id: "mercado-vendidos", datos: "vendidos",
      columnas: ["nombre", "minimo", "unidades", "valor"] },
    { id: "mercado-subidas", datos: "subidas",
      columnas: ["nombre", "minimo", "habitual", "cambio"] },
    { id: "mercado-bajadas", datos: "bajadas",
      columnas: ["nombre", "minimo", "habitual", "cambio"] }
  ];

  var aviso = GoldPilot.elemento("mercado-aviso");
  var ultimaCarga = 0;
  var cargando = false;
  var pendiente = false;

  BLOQUES.forEach(function (bloque) {
    bloque.tabla = GoldPilot.elemento(bloque.id);
    bloque.cabecera = bloque.tabla ? bloque.tabla.querySelector("thead") : null;
    bloque.cuerpo = bloque.tabla ? bloque.tabla.querySelector("tbody") : null;
    bloque.vacio = GoldPilot.elemento(bloque.id + "-vacio");
    bloque.filas = [];
    bloque.orden = null;
    bloque.direccion = 1;
  });

  function pintarCabecera(bloque) {
    GoldPilot.vaciar(bloque.cabecera);
    var fila = document.createElement("tr");
    bloque.columnas.forEach(function (clave) {
      var columna = COLUMNAS[clave];
      var th = document.createElement("th");
      if (columna.numerica) {
        th.className = "numero";
      }
      if (bloque.orden === clave) {
        th.setAttribute("aria-sort", bloque.direccion > 0 ? "ascending" : "descending");
      }
      var boton = document.createElement("button");
      boton.type = "button";
      boton.className = "ordenar";
      boton.textContent = columna.titulo + (bloque.orden === clave
        ? (bloque.direccion > 0 ? " ▲" : " ▼")
        : "");
      boton.addEventListener("click", function () {
        ordenar(bloque, clave);
      });
      th.appendChild(boton);
      fila.appendChild(th);
    });
    bloque.cabecera.appendChild(fila);
  }

  function pintarFilas(bloque) {
    GoldPilot.vaciar(bloque.cuerpo);
    bloque.filas.forEach(function (fila) {
      var tr = document.createElement("tr");
      bloque.columnas.forEach(function (clave) {
        var columna = COLUMNAS[clave];
        var td = document.createElement("td");
        var contenido = columna.pintar(fila);
        if (typeof contenido === "string") {
          td.textContent = contenido;
        } else {
          td.appendChild(contenido);
        }
        var clases = [];
        if (columna.numerica) {
          clases.push("numero");
        }
        if (columna.clase) {
          var clase = columna.clase(fila);
          if (clase) {
            clases.push(clase);
          }
        }
        if (clases.length) {
          td.className = clases.join(" ");
        }
        tr.appendChild(td);
      });
      bloque.cuerpo.appendChild(tr);
    });
  }

  function pintarBloque(bloque) {
    if (!bloque.tabla) {
      return;
    }
    bloque.tabla.hidden = bloque.filas.length === 0;
    if (bloque.vacio) {
      bloque.vacio.hidden = bloque.filas.length > 0;
    }
    pintarCabecera(bloque);
    pintarFilas(bloque);
  }

  function ordenar(bloque, clave) {
    if (bloque.orden === clave) {
      bloque.direccion = -bloque.direccion;
    } else {
      bloque.orden = clave;
      bloque.direccion = 1;
    }
    var columna = COLUMNAS[clave];
    var factor = bloque.direccion;
    bloque.filas.sort(function (a, b) {
      var va = columna.orden(a);
      var vb = columna.orden(b);
      var resultado;
      if (typeof va === "number" && typeof vb === "number") {
        resultado = va - vb;
      } else if (va === null && vb === null) {
        resultado = 0;
      } else if (va === null) {
        resultado = 1;
      } else if (vb === null) {
        resultado = -1;
      } else {
        resultado = String(va).localeCompare(String(vb), "es");
      }
      return resultado * factor;
    });
    pintarCabecera(bloque);
    pintarFilas(bloque);
  }

  var COLORES_CATEGORIAS = ["#e6b84a", "#66e066", "#5aa9e6", "#c98ae6", "#ffa64d"];
  var SIN_CLASIFICAR = "Sin clasificar (faltan datos)";

  function esSinClasificar(categoria) {
    return (categoria.nombre || "") === SIN_CLASIFICAR;
  }

  // «Sin clasificar» no es una categoría: son objetos cuya clase aún no se conoce.
  // Va al final de la tabla aunque sume más que las demás y no entra en el gráfico.
  function ordenarCategorias(filas) {
    var conocidas = [];
    var sinClase = [];
    filas.forEach(function (fila) {
      (esSinClasificar(fila) ? sinClase : conocidas).push(fila);
    });
    return conocidas.concat(sinClase);
  }

  function pintarGraficoCategorias(categorias) {
    if (!graficoCategorias) {
      return;
    }
    var series = [];
    (categorias || []).filter(function (categoria) {
      return !esSinClasificar(categoria);
    }).slice(0, 5).forEach(function (categoria, indice) {
      var puntos = [];
      (categoria.serie || []).forEach(function (punto) {
        if (punto.length > 1) {
          puntos.push([Number(punto[0]), Number(punto[1]) || 0]);
        }
      });
      if (puntos.length) {
        series.push({
          nombre: categoria.nombre || "Categoría",
          color: COLORES_CATEGORIAS[indice % COLORES_CATEGORIAS.length],
          puntos: puntos,
          sinPuntos: true
        });
      }
    });
    graficoCategorias.hidden = series.length === 0;
    if (!series.length) {
      GoldPilot.vaciar(graficoCategorias);
      return;
    }
    grafico.lineas(graficoCategorias, { series: series, formatoY: formatoOro });
  }

  function cargar(forzar) {
    if (cargando) {
      if (forzar) {
        pendiente = true;
      }
      return;
    }
    var ahora = Date.now();
    if (!forzar && ultimaCarga && ahora - ultimaCarga < REFRESCO) {
      return;
    }
    cargando = true;
    ultimaCarga = ahora;
    if (aviso) {
      aviso.textContent = "Cargando…";
    }
    fetch("/api/mercado?casa=" + encodeURIComponent(GoldPilot.casa() || ""), { cache: "no-store" })
      .then(function (respuesta) {
        if (respuesta.status === 404) {
          throw new Error("casa");
        }
        if (!respuesta.ok) {
          throw new Error("http " + respuesta.status);
        }
        return respuesta.json();
      })
      .then(function (datos) {
        BLOQUES.forEach(function (bloque) {
          bloque.orden = null;
          bloque.direccion = 1;
          bloque.filas = (datos[bloque.datos] || []).slice();
          if (bloque.datos === "categorias") {
            bloque.filas = ordenarCategorias(bloque.filas);
          }
          pintarBloque(bloque);
        });
        pintarGraficoCategorias(datos.categorias || []);
        if (aviso) {
          aviso.textContent = "";
        }
      })
      .catch(function (error) {
        ultimaCarga = 0;
        BLOQUES.forEach(function (bloque) {
          bloque.filas = [];
          pintarBloque(bloque);
        });
        pintarGraficoCategorias([]);
        if (aviso) {
          aviso.textContent = error.message === "casa"
            ? "Esta casa no está configurada."
            : "No se pudo leer el mercado.";
        }
      })
      .then(function () {
        cargando = false;
        if (pendiente) {
          pendiente = false;
          cargar(true);
        }
      });
  }

  var pestana = document.querySelector('.pestana[data-panel="mercado"]');
  if (pestana) {
    pestana.addEventListener("click", function () {
      cargar(false);
    });
  }
  GoldPilot.alCambiarCasa(function () {
    cargar(true);
  });
}());
