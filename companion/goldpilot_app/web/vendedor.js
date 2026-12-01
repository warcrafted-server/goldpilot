"use strict";

// Pestaña Vendedor: lo que queda en la subasta por debajo del precio del vendedor,
// cada cuánto aparece y las ventas propias que dejaron oro sobre la mesa.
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

  // Informe del negocio con el vendedor: se construye aquí porque la pestaña no tiene
  // hueco propio en index.html y todo el texto debe pintarse con textContent.
  var negocioDatos = null;
  var negocioPeriodo = "d30";
  var negocioGranularidad = "semanas";

  function crear(nombre, clase, texto) {
    var nodo = document.createElement(nombre);
    if (clase) {
      nodo.className = clase;
    }
    if (texto !== undefined && texto !== null) {
      nodo.textContent = texto;
    }
    return nodo;
  }

  function crearTarjeta(id, titulo) {
    var tarjeta = crear("article", "tarjeta");
    tarjeta.appendChild(crear("h2", null, titulo));
    var valor = crear("p", "valor", "—");
    valor.id = id;
    tarjeta.appendChild(valor);
    return tarjeta;
  }

  function crearCajaTabla(id) {
    var caja = crear("div", "tabla-caja");
    var tabla = crear("table", "tabla");
    tabla.id = id;
    tabla.appendChild(crear("thead"));
    tabla.appendChild(crear("tbody"));
    caja.appendChild(tabla);
    return caja;
  }

  function crearSelector(id, opciones, valor) {
    var selector = crear("select");
    selector.id = id;
    opciones.forEach(function (opcion) {
      var nodo = crear("option", null, opcion[1]);
      nodo.value = opcion[0];
      selector.appendChild(nodo);
    });
    selector.value = valor;
    return selector;
  }

  function montarNegocio() {
    var panel = elemento("panel-vendedor");
    if (!panel) {
      return;
    }
    var bloque = crear("div", "negocio");
    bloque.appendChild(crear("h3", "titulo-seccion",
      "Tu negocio con el vendedor"));
    bloque.appendChild(crear("p", "detalle",
      "Comprar en la subasta y vender al vendedor: lo invertido, lo cobrado y la ganancia de cada periodo."));
    var vacio = crear("p", "detalle", "Aún no hay compras registradas por GoldPilot.");
    vacio.id = "negocio-vacio";
    vacio.hidden = true;
    bloque.appendChild(vacio);

    var contenido = crear("div");
    contenido.id = "negocio-contenido";

    var filtros = crear("div", "filtros");
    var campo = crear("label", "campo-filtro");
    campo.appendChild(crear("span", null, "Periodo"));
    var selector = crearSelector("negocio-periodo", [
      ["hoy", "Hoy"], ["semana", "Esta semana"], ["mes", "Este mes"],
      ["d7", "7 días"], ["d30", "30 días"]
    ], negocioPeriodo);
    campo.appendChild(selector);
    filtros.appendChild(campo);
    contenido.appendChild(filtros);

    var tarjetas = crear("div", "tarjetas");
    tarjetas.appendChild(crearTarjeta("negocio-invertido", "Invertido"));
    tarjetas.appendChild(crearTarjeta("negocio-vendido", "Vendido"));
    tarjetas.appendChild(crearTarjeta("negocio-ganancia", "Ganancia"));
    tarjetas.appendChild(crearTarjeta("negocio-rendimiento", "Rendimiento"));
    tarjetas.appendChild(crearTarjeta("negocio-perdidas", "Pérdidas"));
    contenido.appendChild(tarjetas);

    var bloqueGraficos = crear("div", "mercado-bloque");
    bloqueGraficos.appendChild(crear("h4", "titulo-seccion", "Cada semana o cada mes"));
    var filtrosGrafico = crear("div", "filtros");
    var campoGrafico = crear("label", "campo-filtro");
    campoGrafico.appendChild(crear("span", null, "Agrupar por"));
    var granularidad = crearSelector("negocio-granularidad", [
      ["semanas", "Por semanas"], ["meses", "Por meses"]
    ], negocioGranularidad);
    campoGrafico.appendChild(granularidad);
    filtrosGrafico.appendChild(campoGrafico);
    bloqueGraficos.appendChild(filtrosGrafico);
    var cajaBarras = crear("div", "grafico-caja");
    cajaBarras.id = "negocio-grafico-barras";
    bloqueGraficos.appendChild(cajaBarras);
    var cajaGanancia = crear("div", "grafico-caja");
    cajaGanancia.id = "negocio-grafico-ganancia";
    bloqueGraficos.appendChild(cajaGanancia);
    contenido.appendChild(bloqueGraficos);

    var bloqueObjetos = crear("div", "mercado-bloque");
    bloqueObjetos.appendChild(crear("h4", "titulo-seccion", "Por objeto (30 días)"));
    bloqueObjetos.appendChild(crearCajaTabla("negocio-objetos"));
    var vacioObjetos = crear("p", "detalle", "Sin movimientos de objetos en los últimos 30 días.");
    vacioObjetos.id = "negocio-objetos-vacio";
    vacioObjetos.hidden = true;
    bloqueObjetos.appendChild(vacioObjetos);
    contenido.appendChild(bloqueObjetos);

    var bloqueSinVender = crear("div", "mercado-bloque");
    bloqueSinVender.appendChild(crear("h4", "titulo-seccion", "Comprado sin vender"));
    var totalSinVender = crear("p", "detalle");
    totalSinVender.id = "negocio-sin-vender-total";
    bloqueSinVender.appendChild(totalSinVender);
    bloqueSinVender.appendChild(crearCajaTabla("negocio-sin-vender"));
    var vacioSinVender = crear("p", "detalle", "No queda nada comprado por vender.");
    vacioSinVender.id = "negocio-sin-vender-vacio";
    vacioSinVender.hidden = true;
    bloqueSinVender.appendChild(vacioSinVender);
    contenido.appendChild(bloqueSinVender);

    bloque.appendChild(contenido);
    var aviso = elemento("vendedor-aviso");
    if (aviso && aviso.parentNode === panel) {
      panel.insertBefore(bloque, aviso);
    } else {
      panel.insertBefore(bloque, panel.firstChild);
    }

    selector.addEventListener("change", function () {
      negocioPeriodo = selector.value;
      pintarNegocio(negocioDatos);
    });
    granularidad.addEventListener("change", function () {
      negocioGranularidad = granularidad.value;
      pintarNegocio(negocioDatos);
    });
  }

  montarNegocio();

  var TABLA_NEGOCIO = new Tabla("negocio-objetos", [
    columnaTexto("Nombre", nodoNombre),
    columnaCantidad("Compradas", "compradas"),
    columnaCantidad("Vendidas", "vendidas"),
    columnaImporte("Invertido", "invertido"),
    columnaImporte("Vendido", "vendido"),
    {
      titulo: "Ganancia",
      numerica: true,
      clase: function (fila) {
        return claseImporte(fila.ganancia);
      },
      pintar: function (fila) {
        return textoImporte(fila.ganancia);
      }
    },
    {
      titulo: "Rendimiento",
      numerica: true,
      pintar: function (fila) {
        return hayNumero(fila.rendimiento)
          ? Number(fila.rendimiento).toLocaleString("es-ES") + " %" : "—";
      }
    },
    columnaImporte("Pérdidas", "perdidas", true)
  ]);

  var TABLA_SIN_VENDER = new Tabla("negocio-sin-vender", [
    columnaTexto("Nombre", nodoNombre),
    columnaCantidad("Unidades", "unidades"),
    columnaImporte("Coste", "coste"),
    columnaImporte("Valor al vendedor", "valor")
  ]);

  function claseImporte(valor) {
    if (!hayNumero(valor) || Number(valor) === 0) {
      return "";
    }
    return Number(valor) < 0 ? "negativo" : "positivo";
  }

  function etiquetaCorta(valor) {
    var texto = String(valor || "");
    if (texto.length === 10) {
      return texto.slice(8, 10) + "/" + texto.slice(5, 7);
    }
    if (texto.length === 7) {
      return texto.slice(5, 7) + "/" + texto.slice(2, 4);
    }
    return texto;
  }

  function marcaFecha(valor) {
    var texto = String(valor || "");
    var completa = texto.length === 7 ? texto + "-01" : texto;
    var marca = new Date(completa + "T12:00:00").getTime();
    return isFinite(marca) ? marca / 1000 : null;
  }

  function pintarValor(id, texto, clase) {
    var nodo = elemento(id);
    if (!nodo) {
      return;
    }
    nodo.textContent = texto;
    nodo.className = "valor" + (clase ? " " + clase : "");
  }

  function pintarPeriodo(periodo) {
    periodo = periodo || {};
    pintarValor("negocio-invertido", textoImporte(periodo.invertido));
    pintarValor("negocio-vendido", textoImporte(periodo.vendido));
    pintarValor("negocio-ganancia", textoImporte(periodo.ganancia),
      claseImporte(periodo.ganancia));
    pintarValor("negocio-rendimiento", hayNumero(periodo.rendimiento)
      ? Number(periodo.rendimiento).toLocaleString("es-ES") + " %" : "—");
    pintarValor("negocio-perdidas", textoImporte(periodo.perdidas),
      hayNumero(periodo.perdidas) && Number(periodo.perdidas) > 0 ? "negativo" : "");
  }

  function pintarGraficosNegocio(datos) {
    var cajaBarras = elemento("negocio-grafico-barras");
    var cajaGanancia = elemento("negocio-grafico-ganancia");
    if (!cajaBarras || !cajaGanancia) {
      return;
    }
    // Con medio año de semanas se rotulan una de cada dos para que no se solapen.
    var filas = negocioGranularidad === "semanas"
      ? (datos.semanas || []).slice(0, 26) : (datos.meses || []);
    filas = filas.slice().reverse();
    var etiquetas = [];
    var invertido = [];
    var vendido = [];
    var puntos = [];
    filas.forEach(function (fila, indice) {
      etiquetas.push(negocioGranularidad === "semanas" && indice % 2
        ? "" : etiquetaCorta(fila.etiqueta));
      invertido.push(Number(fila.invertido) || 0);
      vendido.push(Number(fila.vendido) || 0);
      var marca = marcaFecha(fila.etiqueta);
      if (marca !== null) {
        puntos.push([marca, Number(fila.ganancia) || 0]);
      }
    });
    grafico.barrasDobles(cajaBarras, {
      etiquetas: etiquetas,
      series: [
        { nombre: "Invertido", color: "#ff5040", valores: invertido },
        { nombre: "Vendido", color: "#66e066", valores: vendido }
      ],
      formatoY: formatoOro
    });
    grafico.lineas(cajaGanancia, {
      series: [{ nombre: "Ganancia", color: "#e6b84a", puntos: puntos }],
      formatoY: formatoOro
    });
  }

  var CAMPOS_NEGOCIO = ["invertido", "vendido", "ganancia", "coste_vendido", "perdidas",
    "perdidas_uds", "fallidas", "compradas", "vendidas"];

  // Un día con solo pérdidas o compras fallidas también es registro; y el mes más
  // antiguo del gráfico puede caer fuera de las 56 semanas.
  function hayRegistroNegocio(datos) {
    var filas = (datos.semanas || []).concat(datos.meses || []);
    for (var i = 0; i < filas.length; i += 1) {
      var fila = filas[i] || {};
      for (var c = 0; c < CAMPOS_NEGOCIO.length; c += 1) {
        if ((Number(fila[CAMPOS_NEGOCIO[c]]) || 0) !== 0) {
          return true;
        }
      }
    }
    var sinVender = datos.sin_vender || {};
    return (Number(sinVender.unidades) || 0) > 0;
  }

  function pintarNegocio(datos) {
    negocioDatos = datos || null;
    var contenido = elemento("negocio-contenido");
    var vacio = elemento("negocio-vacio");
    if (!contenido || !vacio) {
      return;
    }
    if (!datos || !hayRegistroNegocio(datos)) {
      contenido.hidden = true;
      // Sin datos del addon no se afirma que no haya compras: solo se vacía el informe.
      vacio.hidden = !datos;
      pintarPeriodo({});
      TABLA_NEGOCIO.pintar([]);
      TABLA_SIN_VENDER.pintar([]);
      var cajaBarras = elemento("negocio-grafico-barras");
      var cajaGanancia = elemento("negocio-grafico-ganancia");
      if (cajaBarras) {
        GoldPilot.vaciar(cajaBarras);
      }
      if (cajaGanancia) {
        GoldPilot.vaciar(cajaGanancia);
      }
      return;
    }
    contenido.hidden = false;
    vacio.hidden = true;
    pintarPeriodo((datos.periodos || {})[negocioPeriodo] || {});
    pintarGraficosNegocio(datos);
    TABLA_NEGOCIO.pintar(datos.por_objeto || []);
    var sinVender = datos.sin_vender || {};
    TABLA_SIN_VENDER.pintar(sinVender.objetos || []);
    var total = elemento("negocio-sin-vender-total");
    if (total) {
      var objetos = sinVender.objetos || [];
      total.textContent = objetos.length
        ? textoCantidad(sinVender.unidades) + " unidades · coste " + textoImporte(sinVender.coste)
          + " · a precio de vendedor " + textoImporte(sinVender.valor_vendedor) + "."
        : "";
    }
    var vacioSinVender = elemento("negocio-sin-vender-vacio");
    if (vacioSinVender) {
      vacioSinVender.hidden = (sinVender.objetos || []).length > 0;
    }
  }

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
    pintarNegocio(datos.negocio);
  }

  function vaciarTodo() {
    TABLA_AHORA.pintar([]);
    TABLA_FRECUENCIA.pintar([]);
    TABLA_AL_VENDEDOR.pintar([]);
    TABLA_EN_SUBASTA.pintar([]);
    pintarNegocio(null);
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
