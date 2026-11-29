"use strict";

// Pestaña Mercado: listas calculadas a partir de las fotos guardadas.
// Todo el texto se pinta con textContent; la CSP no permite estilos ni scripts en línea.

(function () {
  var GoldPilot = window.GoldPilot;
  var formatoOro = window.formatoOro;
  if (!GoldPilot || !formatoOro) {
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
        return textoOro(fila.habitual);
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
    valor: {
      titulo: "Valor",
      numerica: true,
      orden: valorTotal,
      pintar: function (fila) {
        return textoOro(valorTotal(fila));
      }
    }
  };

  var BLOQUES = [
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
          pintarBloque(bloque);
        });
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
