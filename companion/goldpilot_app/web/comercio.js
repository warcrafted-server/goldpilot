"use strict";

// Pestaña Mi comercio: libro de operaciones y sesiones de recolección del addon.
// Todo el texto se pinta con textContent; la CSP no permite estilos ni scripts en línea.

(function () {
  var GoldPilot = window.GoldPilot;
  var formatoOro = window.formatoOro;
  var grafico = window.grafico;
  if (!GoldPilot || !formatoOro || !grafico) {
    return;
  }

  var REFRESCO = 300000;

  function elemento(id) {
    return GoldPilot.elemento(id);
  }

  function hayNumero(valor) {
    return valor !== null && valor !== undefined && valor !== "" && isFinite(Number(valor));
  }

  function formatoCantidad(valor) {
    return hayNumero(valor) ? Number(valor).toLocaleString("es-ES") : "—";
  }

  function textoImporte(valor) {
    if (!hayNumero(valor)) {
      return "—";
    }
    var numero = Number(valor);
    return numero < 0 ? "-" + formatoOro(-numero) : formatoOro(numero);
  }

  function claseImporte(valor) {
    return hayNumero(valor) && Number(valor) < 0 ? "negativo" : "";
  }

  function formatoTiempo(segundos) {
    if (!hayNumero(segundos)) {
      return "—";
    }
    var total = Math.max(0, Math.round(Number(segundos)));
    var horas = Math.floor(total / 3600);
    var minutos = Math.floor((total % 3600) / 60);
    return horas ? horas + " h " + minutos + " min" : minutos + " min";
  }

  function etiquetaDia(dia, indice, total) {
    var texto = String(dia || "");
    if (texto.length !== 10) {
      return texto;
    }
    // Con muchos días se etiquetan pocos para que no se solapen.
    var paso = Math.max(1, Math.ceil(total / 8));
    return indice % paso === 0 ? texto.slice(8, 10) + "/" + texto.slice(5, 7) : "";
  }

  // Los gráficos de líneas escalan el eje X con números: el día pasa a mediodía local.
  function marcaDia(dia, indice) {
    var fecha = new Date(String(dia || "") + "T12:00:00");
    var marca = fecha.getTime();
    return isFinite(marca) ? marca / 1000 : indice;
  }

  function Tabla(id, columnas) {
    this.tabla = elemento(id);
    this.columnas = columnas;
    this.orden = null;
    this.direccion = 1;
    this.filas = [];
    this.cabecera = this.tabla ? this.tabla.querySelector("thead") : null;
    this.cuerpo = this.tabla ? this.tabla.querySelector("tbody") : null;
    this.vacio = elemento(id + "-vacio");
  }

  Tabla.prototype.pintar = function (filas) {
    this.filas = (filas || []).slice();
    this.repintar();
  };

  Tabla.prototype.repintar = function () {
    if (!this.tabla) {
      return;
    }
    if (this.orden !== null) {
      var columna = this.columnas[this.orden];
      var factor = this.direccion;
      this.filas.sort(function (a, b) {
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
    }
    this.pintarCabecera();
    this.pintarFilas();
    this.tabla.hidden = this.filas.length === 0;
    if (this.vacio) {
      this.vacio.hidden = this.filas.length > 0;
    }
  };

  Tabla.prototype.pintarCabecera = function () {
    var tabla = this;
    GoldPilot.vaciar(this.cabecera);
    var fila = document.createElement("tr");
    this.columnas.forEach(function (columna, indice) {
      var th = document.createElement("th");
      if (columna.numerica) {
        th.className = "numero";
      }
      if (tabla.orden === indice) {
        th.setAttribute("aria-sort", tabla.direccion > 0 ? "ascending" : "descending");
      }
      if (columna.ordenable) {
        var boton = document.createElement("button");
        boton.type = "button";
        boton.className = "ordenar";
        boton.textContent = columna.titulo + (tabla.orden === indice
          ? (tabla.direccion > 0 ? " ▲" : " ▼")
          : "");
        boton.addEventListener("click", function () {
          tabla.ordenarPor(indice);
        });
        th.appendChild(boton);
      } else {
        th.textContent = columna.titulo;
      }
      fila.appendChild(th);
    });
    this.cabecera.appendChild(fila);
  };

  Tabla.prototype.pintarFilas = function () {
    var tabla = this;
    GoldPilot.vaciar(this.cuerpo);
    this.filas.forEach(function (fila) {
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
  };

  Tabla.prototype.ordenarPor = function (indice) {
    if (this.orden === indice) {
      this.direccion = -this.direccion;
    } else {
      this.orden = indice;
      this.direccion = 1;
    }
    this.repintar();
  };

  function nombreObjeto(fila) {
    if (!hayNumero(fila.itemID)) {
      var texto = document.createElement("span");
      texto.textContent = fila.name;
      return texto;
    }
    var boton = document.createElement("button");
    boton.type = "button";
    boton.className = "nombre-objeto";
    boton.textContent = fila.name;
    boton.addEventListener("click", function () {
      if (typeof GoldPilot.abrirFicha === "function") {
        GoldPilot.abrirFicha(String(fila.itemID));
      }
    });
    return boton;
  }

  function columnaImporte(titulo, campo, opciones) {
    return {
      titulo: titulo,
      numerica: true,
      ordenable: !opciones || opciones.ordenable !== false,
      orden: function (fila) {
        return hayNumero(fila[campo]) ? Number(fila[campo]) : null;
      },
      clase: function (fila) {
        return claseImporte(fila[campo]);
      },
      pintar: function (fila) {
        return textoImporte(fila[campo]);
      }
    };
  }

  function columnaCantidad(titulo, campo) {
    return {
      titulo: titulo,
      numerica: true,
      ordenable: true,
      orden: function (fila) {
        return hayNumero(fila[campo]) ? Number(fila[campo]) : null;
      },
      pintar: function (fila) {
        return formatoCantidad(fila[campo]);
      }
    };
  }

  function columnaPorcentaje(titulo, campo) {
    return {
      titulo: titulo,
      numerica: true,
      ordenable: true,
      orden: function (fila) {
        return hayNumero(fila[campo]) ? Number(fila[campo]) : null;
      },
      clase: function (fila) {
        if (!hayNumero(fila[campo])) {
          return "";
        }
        return Number(fila[campo]) < 0 ? "negativo" : "positivo";
      },
      pintar: function (fila) {
        if (!hayNumero(fila[campo])) {
          return "—";
        }
        var valor = Number(fila[campo]);
        return (valor > 0 ? "+" : "") + valor.toLocaleString("es-ES") + " %";
      }
    };
  }

  var TABLA_OBJETOS = new Tabla("comercio-objetos", [
    {
      titulo: "Nombre",
      ordenable: true,
      orden: function (fila) {
        return String(fila.name || "").toLowerCase();
      },
      pintar: nombreObjeto
    },
    columnaCantidad("Vendidas", "sold"),
    columnaImporte("Ingreso", "income"),
    columnaCantidad("Compradas", "bought"),
    columnaImporte("Gastado", "spent"),
    columnaCantidad("Revendidas", "resold"),
    columnaImporte("Ganancia de reventa", "resaleProfit"),
    columnaPorcentaje("Margen", "margen"),
    columnaCantidad("Sin vender", "stock")
  ]);

  var TABLA_PERSONAJES = new Tabla("comercio-personajes", [
    {
      titulo: "Personaje",
      pintar: function (fila) {
        return fila.pj || "—";
      }
    },
    columnaImporte("Ventas netas", "ventas_netas", { ordenable: false }),
    columnaImporte("Gastado", "gastado", { ordenable: false }),
    columnaImporte("Balance", "balance", { ordenable: false })
  ]);

  var TABLA_ZONAS = new Tabla("comercio-zonas", [
    {
      titulo: "Zona",
      pintar: function (fila) {
        return fila.mapa || "—";
      }
    },
    {
      titulo: "Tiempo activo",
      numerica: true,
      pintar: function (fila) {
        return formatoTiempo(fila.activa_s);
      }
    },
    columnaImporte("Total", "total", { ordenable: false }),
    columnaImporte("Oro por hora", "oro_hora", { ordenable: false })
  ]);

  var TABLA_SESIONES = new Tabla("comercio-sesiones", [
    {
      titulo: "Personaje",
      pintar: function (fila) {
        return fila.pj || "—";
      }
    },
    {
      titulo: "Inicio",
      pintar: function (fila) {
        return GoldPilot.fechaLocal(fila.inicio);
      }
    },
    {
      titulo: "Tiempo activo",
      numerica: true,
      pintar: function (fila) {
        return formatoTiempo(fila.activa_s);
      }
    },
    columnaImporte("Oro", "oro", { ordenable: false }),
    columnaImporte("Botín", "valor_botin", { ordenable: false }),
    columnaImporte("Total", "total", { ordenable: false }),
    columnaImporte("Oro por hora", "oro_hora", { ordenable: false })
  ]);

  var aviso = elemento("comercio-aviso");
  var sinDatos = elemento("comercio-sin-datos");
  var contenido = elemento("comercio-contenido");
  var cajaGrafico = elemento("comercio-grafico");
  var graficoVacio = elemento("comercio-grafico-vacio");
  var seccionAcumulado = null;
  var cajaAcumulado = null;
  var vacioAcumulado = null;
  var selectorPeriodo = elemento("comercio-periodo");
  var selectorPersonaje = elemento("comercio-personaje");
  var ultimaCarga = 0;
  var cargando = false;
  var pendiente = false;

  // El HTML no tiene este bloque: se crea una vez delante de «Por día».
  function montarAcumulado() {
    if (seccionAcumulado) {
      return;
    }
    if (!contenido || !cajaGrafico) {
      return;
    }
    var ancla = contenido.querySelector("h2.titulo-seccion");
    if (!ancla) {
      return;
    }
    seccionAcumulado = document.createElement("h2");
    seccionAcumulado.className = "titulo-seccion";
    seccionAcumulado.textContent = "Balance acumulado";
    cajaAcumulado = document.createElement("div");
    cajaAcumulado.className = "grafico-caja";
    cajaAcumulado.id = "comercio-grafico-acumulado";
    vacioAcumulado = document.createElement("p");
    vacioAcumulado.className = "detalle";
    vacioAcumulado.id = "comercio-acumulado-vacio";
    vacioAcumulado.textContent = "Sin compras ni ventas en este periodo.";
    vacioAcumulado.hidden = true;
    contenido.insertBefore(seccionAcumulado, ancla);
    contenido.insertBefore(cajaAcumulado, ancla);
    contenido.insertBefore(vacioAcumulado, ancla);
  }

  function pintarPersonajes(personajes) {
    if (!selectorPersonaje) {
      return;
    }
    var actual = selectorPersonaje.value;
    GoldPilot.vaciar(selectorPersonaje);
    var todos = document.createElement("option");
    todos.value = "";
    todos.textContent = "Todos";
    selectorPersonaje.appendChild(todos);
    personajes.forEach(function (nombre) {
      var opcion = document.createElement("option");
      opcion.value = nombre;
      opcion.textContent = nombre;
      selectorPersonaje.appendChild(opcion);
    });
    var existe = Array.prototype.some.call(selectorPersonaje.options, function (opcion) {
      return opcion.value === actual;
    });
    selectorPersonaje.value = existe ? actual : "";
  }

  function pintarImporte(id, valor) {
    var nodo = elemento(id);
    if (!nodo) {
      return;
    }
    nodo.textContent = textoImporte(valor);
    nodo.className = "valor" + (claseImporte(valor) ? " negativo" : "");
  }

  function pintarGrafico(porDia) {
    if (!cajaGrafico) {
      return;
    }
    if (!porDia.length) {
      GoldPilot.vaciar(cajaGrafico);
      graficoVacio.hidden = false;
      return;
    }
    graficoVacio.hidden = true;
    var etiquetas = [];
    var ventas = [];
    var gastado = [];
    porDia.forEach(function (fila, indice) {
      etiquetas.push(etiquetaDia(fila.dia, indice, porDia.length));
      ventas.push(Number(fila.ventas_netas) || 0);
      gastado.push(Number(fila.gastado) || 0);
    });
    grafico.barrasDobles(cajaGrafico, {
      etiquetas: etiquetas,
      series: [
        { nombre: "Ventas netas", color: "#66e066", valores: ventas },
        { nombre: "Gastado", color: "#ff5040", valores: gastado }
      ],
      formatoY: formatoOro
    });
  }

  function pintarAcumulado(filas) {
    montarAcumulado();
    if (!cajaAcumulado || !vacioAcumulado) {
      return;
    }
    if (!filas.length) {
      GoldPilot.vaciar(cajaAcumulado);
      vacioAcumulado.hidden = false;
      return;
    }
    vacioAcumulado.hidden = true;
    var puntos = [];
    filas.forEach(function (fila, indice) {
      puntos.push([marcaDia(fila.dia, indice), Number(fila.acumulado) || 0]);
    });
    var ultimo = puntos[puntos.length - 1][1];
    grafico.lineas(cajaAcumulado, {
      series: [{
        nombre: "Balance acumulado",
        color: ultimo < 0 ? "#ff5040" : "#66e066",
        puntos: puntos
      }],
      formatoY: formatoOro
    });
  }

  function vaciarTodo() {
    TABLA_OBJETOS.pintar([]);
    TABLA_PERSONAJES.pintar([]);
    TABLA_ZONAS.pintar([]);
    TABLA_SESIONES.pintar([]);
    if (cajaGrafico) {
      GoldPilot.vaciar(cajaGrafico);
    }
    if (cajaAcumulado) {
      GoldPilot.vaciar(cajaAcumulado);
    }
  }

  function pintar(datos) {
    if (datos.sin_datos) {
      sinDatos.hidden = false;
      contenido.hidden = true;
      pintarPersonajes([]);
      vaciarTodo();
      return;
    }
    sinDatos.hidden = true;
    contenido.hidden = false;
    pintarPersonajes(datos.personajes || []);

    var resumen = datos.resumen || {};
    pintarImporte("comercio-ventas", resumen.net);
    var devoluciones = elemento("comercio-devoluciones");
    if (devoluciones) {
      devoluciones.textContent = "Devoluciones: " + formatoCantidad(datos.devoluciones) + " unidades";
    }
    pintarImporte("comercio-gastado", resumen.spent);
    pintarImporte("comercio-comisiones", resumen.cut);
    pintarImporte("comercio-depositos", resumen.deposit);
    pintarImporte("comercio-balance", resumen.balance);
    var totales = datos.totales_reventa || {};
    pintarImporte("comercio-reventa", totales.resaleProfit);
    pintarImporte("comercio-existencias", totales.stockCost);

    pintarGrafico(datos.por_dia || []);
    pintarAcumulado(datos.acumulado || []);
    TABLA_OBJETOS.pintar(datos.por_objeto || []);
    TABLA_PERSONAJES.pintar(datos.por_pj || []);
    var recoleccion = datos.recoleccion || {};
    TABLA_ZONAS.pintar(recoleccion.zonas || []);
    TABLA_SESIONES.pintar(recoleccion.sesiones || []);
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
    var consulta = "/api/comercio?periodo=" + encodeURIComponent(selectorPeriodo ? selectorPeriodo.value : "30") +
      "&pj=" + encodeURIComponent(selectorPersonaje ? selectorPersonaje.value : "") +
      "&casa=" + encodeURIComponent(GoldPilot.casa() || "");
    fetch(consulta, { cache: "no-store" })
      .then(function (respuesta) {
        if (respuesta.status === 400) {
          throw new Error("periodo");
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
        if (aviso) {
          aviso.textContent = error.message === "periodo"
            ? "El periodo elegido no es válido."
            : "No se pudo leer Mi comercio.";
        }
        vaciarTodo();
      })
      .then(function () {
        cargando = false;
        if (pendiente) {
          pendiente = false;
          cargar(true);
        }
      });
  }

  if (selectorPeriodo) {
    selectorPeriodo.addEventListener("change", function () {
      cargar(true);
    });
  }
  if (selectorPersonaje) {
    selectorPersonaje.addEventListener("change", function () {
      cargar(true);
    });
  }
  var pestana = document.querySelector('.pestana[data-panel="comercio"]');
  if (pestana) {
    pestana.addEventListener("click", function () {
      cargar(false);
    });
  }
  GoldPilot.alCambiarCasa(function () {
    cargar(true);
  });
}());
