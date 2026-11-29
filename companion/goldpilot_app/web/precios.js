"use strict";

// Pestaña Precios: buscador de objetos y ficha con precios, cantidad y rotación.
// Todo el texto se pinta con textContent; la CSP no permite estilos ni scripts en línea.

(function () {
  var GoldPilot = window.GoldPilot;
  var formatoOro = window.formatoOro;
  var grafico = window.grafico;
  if (!GoldPilot || !formatoOro || !grafico) {
    return;
  }

  var ESPERA = 300;
  var NOMBRES_DIAS = ["lun", "mar", "mié", "jue", "vie", "sáb", "dom"];
  var NOMBRES_CASA = { Alliance: "Alianza", Horde: "Horda" };
  var COLORES_CASA = { Alliance: "#4a90e2", Horde: "#d04040" };
  var CLAVES_CALIDAD = {
    POOR: "poor",
    COMMON: "common",
    UNCOMMON: "uncommon",
    RARE: "rare",
    EPIC: "epic"
  };
  var clave = null;
  var temporizador = null;
  var peticiones = 0;
  var cuando = null;
  var cajaHoras = null;
  var tituloDias = null;
  var cajaDias = null;
  var tarjetaOtra = null;
  var valorOtra = null;
  var detalleOtra = null;

  function elemento(id) {
    return GoldPilot.elemento(id);
  }

  function vaciar(nodo) {
    GoldPilot.vaciar(nodo);
  }

  function hayNumero(valor) {
    return valor !== null && valor !== undefined && valor !== "" && isFinite(Number(valor));
  }

  function claseCalidad(calidad) {
    var clase = CLAVES_CALIDAD[String(calidad || "").toUpperCase()];
    return clase ? "calidad-" + clase : "";
  }

  function anadirClases(nodo, clases) {
    var texto = clases.filter(function (clase) {
      return !!clase;
    }).join(" ");
    if (texto) {
      nodo.className = texto;
    }
  }

  function formatoNumero(valor) {
    return Number(valor).toLocaleString("es-ES");
  }

  function formatoHoras(valor) {
    return Number(valor).toLocaleString("es-ES", { maximumFractionDigits: 1 }) + " h";
  }

  function formatoCantidad(valor) {
    return Math.round(Number(valor)).toLocaleString("es-ES");
  }

  function dosDigitos(valor) {
    return ("0" + Math.floor(Number(valor))).slice(-2);
  }

  function pedirJson(url) {
    return fetch(url, { cache: "no-store" }).then(function (respuesta) {
      if (!respuesta.ok) {
        throw new Error("http " + respuesta.status);
      }
      return respuesta.json();
    });
  }

  function textoVacio(contenedor, texto) {
    vaciar(contenedor);
    var aviso = document.createElement("p");
    aviso.className = "detalle";
    aviso.textContent = texto;
    contenedor.appendChild(aviso);
  }

  function pintarResultados(resultados) {
    var lista = elemento("precios-resultados");
    vaciar(lista);
    if (!resultados || !resultados.length) {
      var vacia = document.createElement("li");
      vacia.className = "vacia";
      vacia.textContent = "Sin resultados.";
      lista.appendChild(vacia);
      return;
    }
    resultados.slice(0, 30).forEach(function (resultado) {
      var entrada = document.createElement("li");
      var boton = document.createElement("button");
      boton.type = "button";
      anadirClases(boton, ["resultado", claseCalidad(resultado.calidad)]);
      var nombre = document.createElement("span");
      nombre.className = "resultado-nombre";
      nombre.textContent = resultado.nombre || ("Objeto " + resultado.id);
      var ident = document.createElement("span");
      ident.className = "resultado-id";
      ident.textContent = "id " + resultado.id;
      boton.appendChild(nombre);
      boton.appendChild(ident);
      boton.addEventListener("click", function () {
        abrir(String(resultado.id));
      });
      entrada.appendChild(boton);
      lista.appendChild(entrada);
    });
  }

  function buscar() {
    temporizador = null;
    var texto = elemento("precios-busqueda").value.trim();
    if (!texto) {
      vaciar(elemento("precios-resultados"));
      return;
    }
    pedirJson("/api/buscar?q=" + encodeURIComponent(texto)).then(function (datos) {
      pintarResultados(datos.resultados);
    }).catch(function () {
      var lista = elemento("precios-resultados");
      vaciar(lista);
      var fallo = document.createElement("li");
      fallo.className = "vacia";
      fallo.textContent = "No se pudo buscar.";
      lista.appendChild(fallo);
    });
  }

  function programarBusqueda() {
    if (temporizador) {
      clearTimeout(temporizador);
    }
    temporizador = setTimeout(buscar, ESPERA);
  }

  function abrir(nuevaClave) {
    clave = nuevaClave;
    var generacion = ++peticiones;
    elemento("precios-ficha").hidden = false;
    elemento("precios-vacio").hidden = true;
    elemento("precios-aviso").textContent = "Cargando…";
    var consulta = "/api/objeto?clave=" + encodeURIComponent(clave) +
      "&casa=" + encodeURIComponent(GoldPilot.casa() || "");
    pedirJson(consulta).then(function (datos) {
      if (generacion !== peticiones) {
        return;
      }
      elemento("precios-aviso").textContent = "";
      pintarFicha(datos);
    }).catch(function () {
      if (generacion !== peticiones) {
        return;
      }
      elemento("precios-aviso").textContent = "No se pudo leer la ficha.";
    });
  }

  function abrirFicha(nuevaClave) {
    var boton = document.querySelector('.pestana[data-panel="precios"]');
    if (boton) {
      boton.click();
    }
    abrir(String(nuevaClave));
  }

  GoldPilot.abrirFicha = abrirFicha;

  function crearTitulo(texto) {
    var titulo = document.createElement("h2");
    titulo.className = "titulo-seccion";
    titulo.textContent = texto;
    return titulo;
  }

  // La ficha de index.html no trae estos bloques: se montan una vez al cargar la pestaña.
  function montarSecciones() {
    var ficha = elemento("precios-ficha");
    var variantes = elemento("precios-variantes");
    if (!ficha || !variantes) {
      return;
    }
    var bloque = document.createDocumentFragment();
    bloque.appendChild(crearTitulo("Cuándo comprar y vender"));
    cuando = document.createElement("p");
    cuando.className = "detalle";
    bloque.appendChild(cuando);
    bloque.appendChild(crearTitulo("Precio mínimo por hora"));
    cajaHoras = document.createElement("div");
    cajaHoras.className = "grafico-caja";
    bloque.appendChild(cajaHoras);
    tituloDias = crearTitulo("Precio mínimo por día de la semana");
    bloque.appendChild(tituloDias);
    cajaDias = document.createElement("div");
    cajaDias.className = "grafico-caja";
    bloque.appendChild(cajaDias);
    ficha.insertBefore(bloque, variantes);

    var tarjetas = ficha.querySelector(".tarjetas");
    if (!tarjetas) {
      return;
    }
    tarjetaOtra = document.createElement("article");
    tarjetaOtra.className = "tarjeta";
    var titulo = document.createElement("h2");
    titulo.textContent = "En la otra facción";
    valorOtra = document.createElement("p");
    valorOtra.className = "valor";
    valorOtra.textContent = "—";
    detalleOtra = document.createElement("p");
    detalleOtra.className = "detalle";
    tarjetaOtra.appendChild(titulo);
    tarjetaOtra.appendChild(valorOtra);
    tarjetaOtra.appendChild(detalleOtra);
    tarjetaOtra.hidden = true;
    tarjetas.appendChild(tarjetaOtra);
  }

  function pintarFicha(datos) {
    var nombre = elemento("precios-nombre");
    nombre.textContent = datos.nombre || ("Objeto " + datos.id);
    anadirClases(nombre, ["ficha-nombre", claseCalidad(datos.calidad)]);
    elemento("precios-id").textContent = "id " + datos.id;
    elemento("precios-vendedor").textContent = hayNumero(datos.vendedor)
      ? "Se vende al vendedor por " + formatoOro(datos.vendedor) + "."
      : "Sin precio de venta al vendedor.";
    elemento("precios-actualizado").textContent = datos.actual && datos.actual.t
      ? "Último dato: " + GoldPilot.fechaLocal(datos.actual.t)
      : "";

    var actual = datos.actual || {};
    elemento("precios-min").textContent = hayNumero(actual.min) ? formatoOro(actual.min) : "—";
    elemento("precios-mediana").textContent = hayNumero(actual.mediana) ? formatoOro(actual.mediana) : "—";
    elemento("precios-cantidad").textContent = hayNumero(actual.cantidad)
      ? formatoNumero(actual.cantidad) : "—";

    var rotacion = datos.rotacion;
    var ventas = elemento("precios-rotacion");
    var horas = elemento("precios-horas");
    if (rotacion && hayNumero(rotacion.ventas_dia)) {
      ventas.textContent = formatoNumero(Math.round(Number(rotacion.ventas_dia))) + " al día";
      var observadas = hayNumero(rotacion.horas_observadas) ? Number(rotacion.horas_observadas) : 0;
      horas.textContent = observadas < 4
        ? "sin datos suficientes (" + formatoHoras(observadas) + " observadas)"
        : formatoHoras(observadas) + " observadas";
    } else {
      ventas.textContent = "—";
      horas.textContent = "sin datos suficientes";
    }

    var minimos = [];
    var medianas = [];
    var tiempos = [];
    (datos.horas || []).forEach(function (punto) {
      if (hayNumero(punto.min)) {
        minimos.push([punto.t, Number(punto.min)]);
        tiempos.push(punto.t);
      }
      if (hayNumero(punto.mediana)) {
        medianas.push([punto.t, Number(punto.mediana)]);
        tiempos.push(punto.t);
      }
    });
    var series = [
      { nombre: "Mínimo", color: "#e6b84a", puntos: minimos },
      { nombre: "Mediana", color: "#ffffff", puntos: medianas }
    ];
    var otra = datos.otra_casa;
    if (otra && otra.casa) {
      var puntosOtra = [];
      (otra.horas || []).forEach(function (punto) {
        if (hayNumero(punto.min)) {
          puntosOtra.push([punto.t, Number(punto.min)]);
          tiempos.push(punto.t);
        }
      });
      if (puntosOtra.length) {
        series.push({
          nombre: NOMBRES_CASA[otra.casa] || otra.casa,
          color: COLORES_CASA[otra.casa] || "#4a90e2",
          puntos: puntosOtra
        });
      }
    }
    if (hayNumero(datos.vendedor) && tiempos.length) {
      series.push({
        nombre: "Vendedor",
        color: "#8a8a8a",
        puntos: [[Math.min.apply(null, tiempos), Number(datos.vendedor)],
                 [Math.max.apply(null, tiempos), Number(datos.vendedor)]],
        discontinua: true,
        sinPuntos: true
      });
    }
    var cajaPrecios = elemento("precios-grafico-precios");
    if (minimos.length || medianas.length) {
      grafico.lineas(cajaPrecios, { series: series, formatoY: formatoOro });
    } else {
      textoVacio(cajaPrecios, "Sin precios guardados.");
    }

    var barras = [];
    (datos.dias || []).forEach(function (dia) {
      var fecha = String(dia.dia || "");
      var etiqueta = fecha.length === 10 ? fecha.slice(8, 10) + "/" + fecha.slice(5, 7) : fecha;
      barras.push({
        etiqueta: etiqueta,
        valor: hayNumero(dia.cantidad) ? Number(dia.cantidad) : 0
      });
    });
    var cajaCantidad = elemento("precios-grafico-cantidad");
    if (barras.length) {
      grafico.barras(cajaCantidad, { barras: barras, formatoY: formatoCantidad });
    } else {
      textoVacio(cajaCantidad, "Sin datos diarios.");
    }

    var patrones = datos.patrones || {};
    if (cuando && cajaHoras) {
      if (hayNumero(patrones.mejor_compra) && hayNumero(patrones.mejor_venta) &&
          hayNumero(patrones.diferencia)) {
        cuando.textContent = "Suele estar más barato hacia las " +
          dosDigitos(patrones.mejor_compra) + ":00 y más caro hacia las " +
          dosDigitos(patrones.mejor_venta) + ":00 (diferencia " +
          formatoNumero(patrones.diferencia) + " %).";
      } else {
        cuando.textContent = "Aún no hay datos suficientes (hacen falta varias horas distintas).";
      }
      var barrasHoras = [];
      (patrones.por_hora || []).forEach(function (fila) {
        if (hayNumero(fila.min)) {
          barrasHoras.push({ etiqueta: dosDigitos(fila.hora), valor: Number(fila.min) });
        }
      });
      if (barrasHoras.length) {
        grafico.barras(cajaHoras, { barras: barrasHoras, formatoY: formatoOro });
      } else {
        textoVacio(cajaHoras, "Sin datos por hora.");
      }
    }

    var barrasDias = [];
    (patrones.por_dia || []).forEach(function (fila) {
      if (hayNumero(fila.min)) {
        barrasDias.push({
          etiqueta: NOMBRES_DIAS[Number(fila.dia)] || String(fila.dia),
          valor: Number(fila.min)
        });
      }
    });
    if (tituloDias && cajaDias) {
      tituloDias.hidden = barrasDias.length === 0;
      cajaDias.hidden = barrasDias.length === 0;
      if (barrasDias.length) {
        grafico.barras(cajaDias, { barras: barrasDias, formatoY: formatoOro });
      } else {
        textoVacio(cajaDias, "Sin datos diarios.");
      }
    }

    if (tarjetaOtra && valorOtra && detalleOtra) {
      if (otra) {
        var nombreOtra = NOMBRES_CASA[otra.casa] || otra.casa;
        var minimoOtra = otra.actual && hayNumero(otra.actual.min)
          ? Number(otra.actual.min) : null;
        tarjetaOtra.hidden = false;
        valorOtra.textContent = minimoOtra === null ? "—" : formatoOro(minimoOtra);
        if (minimoOtra === null) {
          detalleOtra.textContent = "Sin precio ahora en " + nombreOtra + ".";
        } else if (hayNumero(actual.min) && Number(actual.min) > 0) {
          var diferencia = Math.round((minimoOtra - Number(actual.min)) * 100 /
            Number(actual.min));
          var texto = "Mínimo ahora en " + nombreOtra + ": ";
          if (diferencia < 0) {
            texto += formatoNumero(Math.abs(diferencia)) + " % más barato que aquí.";
          } else if (diferencia > 0) {
            texto += formatoNumero(diferencia) + " % más caro que aquí.";
          } else {
            texto += "igual que aquí.";
          }
          detalleOtra.textContent = texto;
        } else {
          detalleOtra.textContent = "Mínimo ahora en " + nombreOtra + ".";
        }
      } else {
        tarjetaOtra.hidden = true;
      }
    }

    var variantes = datos.variantes || [];
    var cajaVariantes = elemento("precios-variantes");
    var listaVariantes = elemento("precios-lista-variantes");
    vaciar(listaVariantes);
    cajaVariantes.hidden = variantes.length === 0;
    variantes.forEach(function (variante) {
      var entrada = document.createElement("li");
      var boton = document.createElement("button");
      boton.type = "button";
      anadirClases(boton, ["boton-variante", variante === clave ? "activa" : ""]);
      boton.textContent = variante;
      boton.addEventListener("click", function () {
        abrir(String(variante));
      });
      entrada.appendChild(boton);
      listaVariantes.appendChild(entrada);
    });
  }

  var entrada = elemento("precios-busqueda");
  if (!entrada) {
    return;
  }
  entrada.addEventListener("input", programarBusqueda);
  montarSecciones();
  GoldPilot.alCambiarCasa(function () {
    if (clave) {
      abrir(clave);
    }
  });
}());
