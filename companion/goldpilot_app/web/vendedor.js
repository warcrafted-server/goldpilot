"use strict";

// Pestaña Vendedor: lo que queda en la subasta por debajo del precio del vendedor,
// cada cuánto aparece y las ventas propias que dejaron oro sobre la mesa.
// Todo el texto se pinta con textContent; la CSP no permite estilos ni scripts en línea.

(function () {
  var GoldPilot = window.GoldPilot;
  var formatoOro = window.formatoOro;
  if (!GoldPilot || !formatoOro) {
    return;
  }

  var REFRESCO = 300000;

  function elemento(id) {
    return GoldPilot.elemento(id);
  }

  function hayNumero(valor) {
    return valor !== null && valor !== undefined && valor !== "" && isFinite(Number(valor));
  }

  function textoImporte(valor) {
    if (!hayNumero(valor)) {
      return "—";
    }
    var numero = Number(valor);
    return numero < 0 ? "-" + formatoOro(-numero) : formatoOro(numero);
  }

  function textoCantidad(valor) {
    return hayNumero(valor) ? Number(valor).toLocaleString("es-ES", {
      maximumFractionDigits: 0
    }) : "—";
  }

  function nombreVisible(fila) {
    return fila.nombre || ("sin nombre (#" + fila.id + ")");
  }

  function nodoNombre(fila) {
    var texto = nombreVisible(fila);
    if (!fila.clave && !hayNumero(fila.id)) {
      var span = document.createElement("span");
      span.textContent = texto;
      return span;
    }
    var boton = document.createElement("button");
    boton.type = "button";
    boton.className = "nombre-objeto";
    boton.textContent = texto;
    boton.addEventListener("click", function () {
      if (typeof GoldPilot.abrirFicha === "function") {
        GoldPilot.abrirFicha(String(fila.clave || fila.id));
      }
    });
    return boton;
  }

  function columnaTexto(titulo, valor) {
    return {
      titulo: titulo,
      pintar: valor
    };
  }

  function columnaNumero(titulo, valor) {
    return {
      titulo: titulo,
      numerica: true,
      pintar: valor
    };
  }

  function columnaImporte(titulo, campo, negativo) {
    return {
      titulo: titulo,
      numerica: true,
      clase: negativo ? function () {
        return "negativo";
      } : null,
      pintar: function (fila) {
        return textoImporte(fila[campo]);
      }
    };
  }

  function columnaCantidad(titulo, campo) {
    return {
      titulo: titulo,
      numerica: true,
      pintar: function (fila) {
        return textoCantidad(fila[campo]);
      }
    };
  }

  function Tabla(id, columnas) {
    this.tabla = elemento(id);
    this.columnas = columnas;
    this.cabecera = this.tabla ? this.tabla.querySelector("thead") : null;
    this.cuerpo = this.tabla ? this.tabla.querySelector("tbody") : null;
    this.vacio = elemento(id + "-vacio");
  }

  Tabla.prototype.pintar = function (filas) {
    if (!this.tabla) {
      return;
    }
    var tabla = this;
    GoldPilot.vaciar(this.cabecera);
    GoldPilot.vaciar(this.cuerpo);
    var filaCabecera = document.createElement("tr");
    this.columnas.forEach(function (columna) {
      var th = document.createElement("th");
      if (columna.numerica) {
        th.className = "numero";
      }
      th.textContent = columna.titulo;
      filaCabecera.appendChild(th);
    });
    this.cabecera.appendChild(filaCabecera);
    filas.forEach(function (fila) {
      var tr = document.createElement("tr");
      tabla.columnas.forEach(function (columna) {
        var td = document.createElement("td");
        var contenido = columna.pintar(fila);
        if (typeof contenido === "string") {
          td.textContent = contenido;
        } else if (contenido) {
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
      tabla.cuerpo.appendChild(tr);
    });
    this.tabla.hidden = filas.length === 0;
    if (this.vacio) {
      this.vacio.hidden = filas.length > 0;
    }
  };

  var TABLA_AHORA = new Tabla("vendedor-ahora", [
    columnaTexto("Nombre", nodoNombre),
    columnaCantidad("Unidades", "unidades"),
    columnaNumero("Subastas", function (fila) {
      return textoCantidad(fila.subastas);
    }),
    columnaImporte("Mínimo", "minimo"),
    columnaImporte("Vendedor", "vendedor"),
    columnaImporte("Coste", "coste"),
    columnaImporte("Ganancia", "ganancia")
  ]);

  var TABLA_FRECUENCIA = new Tabla("vendedor-frecuencia", [
    columnaTexto("Nombre", nodoNombre),
    columnaNumero("Horas", function (fila) {
      return hayNumero(fila.horas) ? textoCantidad(fila.horas) + " h" : "—";
    }),
    columnaImporte("Mejor ganancia por unidad", "mejor"),
    columnaTexto("Última vez", function (fila) {
      return hayNumero(fila.ultima) ? GoldPilot.fechaLocal(Number(fila.ultima)) : "—";
    })
  ]);

  var TABLA_AL_VENDEDOR = new Tabla("vendedor-al-vendedor", [
    columnaTexto("Nombre", nodoNombre),
    columnaCantidad("Unidades", "unidades"),
    columnaImporte("Cobrado", "cobrado"),
    columnaImporte("Mediana ahora", "mediana"),
    columnaCantidad("En venta", "en_venta"),
    columnaImporte("Perdido", "perdido", true)
  ]);

  var TABLA_EN_SUBASTA = new Tabla("vendedor-en-subasta", [
    columnaTexto("Nombre", nodoNombre),
    columnaCantidad("Unidades", "unidades"),
    columnaImporte("Neto por unidad", "neto_unitario"),
    columnaImporte("Vendedor", "vendedor"),
    columnaImporte("Perdido", "perdido", true)
  ]);

  var aviso = elemento("vendedor-aviso");
  var ultimaCarga = 0;
  var cargando = false;
  var pendiente = false;

  function pintarImporte(id, valor) {
    var nodo = elemento(id);
    if (nodo) {
      nodo.textContent = textoImporte(valor);
    }
  }

  function pintarTotal(id, filas) {
    var nodo = elemento(id);
    if (!nodo) {
      return;
    }
    if (!filas || !filas.length) {
      nodo.textContent = "";
      nodo.className = "detalle";
      return;
    }
    var total = 0;
    filas.forEach(function (fila) {
      total += Number(fila.perdido) || 0;
    });
    nodo.textContent = "Perdido en total: " + textoImporte(total) + ".";
    nodo.className = "detalle negativo";
  }

  function pintarMias(mias) {
    var vacio = elemento("vendedor-mias-vacio");
    if (!mias) {
      if (vacio) {
        vacio.hidden = false;
      }
      TABLA_AL_VENDEDOR.pintar([]);
      TABLA_EN_SUBASTA.pintar([]);
      elemento("vendedor-al-vendedor-vacio").hidden = true;
      elemento("vendedor-en-subasta-vacio").hidden = true;
      pintarTotal("vendedor-al-vendedor-total", null);
      pintarTotal("vendedor-en-subasta-total", null);
      return;
    }
    if (vacio) {
      vacio.hidden = true;
    }
    var alVendedor = mias.al_vendedor || [];
    var enSubasta = mias.en_subasta || [];
    TABLA_AL_VENDEDOR.pintar(alVendedor);
    TABLA_EN_SUBASTA.pintar(enSubasta);
    pintarTotal("vendedor-al-vendedor-total", alVendedor);
    pintarTotal("vendedor-en-subasta-total", enSubasta);
  }

  function pintar(datos) {
    var total = datos.total || {};
    pintarImporte("vendedor-ganancia", total.ganancia);
    pintarImporte("vendedor-coste", total.coste);
    var objetos = elemento("vendedor-objetos");
    if (objetos) {
      objetos.textContent = textoCantidad(total.claves);
    }
    var sinVendedor = elemento("vendedor-sin-vendedor");
    if (sinVendedor) {
      sinVendedor.textContent = textoCantidad(datos.sin_vendedor);
    }
    var foto = elemento("vendedor-foto");
    if (foto) {
      foto.textContent = hayNumero(datos.foto)
        ? "Foto de " + GoldPilot.fechaLocal(Number(datos.foto))
        : "Sin foto de la casa de subastas.";
    }
    TABLA_AHORA.pintar(datos.ahora || []);
    TABLA_FRECUENCIA.pintar(datos.frecuencia || []);
    pintarMias(datos.mias);
  }

  function vaciarTodo() {
    TABLA_AHORA.pintar([]);
    TABLA_FRECUENCIA.pintar([]);
    TABLA_AL_VENDEDOR.pintar([]);
    TABLA_EN_SUBASTA.pintar([]);
    ["vendedor-ahora-vacio", "vendedor-frecuencia-vacio",
      "vendedor-al-vendedor-vacio", "vendedor-en-subasta-vacio"].forEach(function (id) {
      var nodo = elemento(id);
      if (nodo) {
        nodo.hidden = true;
      }
    });
    ["vendedor-ganancia", "vendedor-coste", "vendedor-objetos",
      "vendedor-sin-vendedor"].forEach(function (id) {
      var nodo = elemento(id);
      if (nodo) {
        nodo.textContent = "—";
      }
    });
    ["vendedor-foto", "vendedor-al-vendedor-total",
      "vendedor-en-subasta-total"].forEach(function (id) {
      var nodo = elemento(id);
      if (nodo) {
        nodo.textContent = "";
      }
    });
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
    fetch("/api/vendedor?casa=" + encodeURIComponent(GoldPilot.casa() || ""), { cache: "no-store" })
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
        if (aviso) {
          aviso.textContent = "";
        }
        pintar(datos);
      })
      .catch(function (error) {
        ultimaCarga = 0;
        vaciarTodo();
        if (aviso) {
          aviso.textContent = error.message === "casa"
            ? "Esta casa no está configurada."
            : "No se pudo leer el vendedor.";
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

  var pestana = document.querySelector('.pestana[data-panel="vendedor"]');
  if (pestana) {
    pestana.addEventListener("click", function () {
      cargar(false);
    });
  }
  GoldPilot.alCambiarCasa(function () {
    cargar(true);
  });
}());
