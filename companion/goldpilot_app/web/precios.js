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
    (datos.horas || []).forEach(function (punto) {
      if (hayNumero(punto.min)) {
        minimos.push([punto.t, Number(punto.min)]);
      }
      if (hayNumero(punto.mediana)) {
        medianas.push([punto.t, Number(punto.mediana)]);
      }
    });
    var cajaPrecios = elemento("precios-grafico-precios");
    if (minimos.length || medianas.length) {
      grafico.lineas(cajaPrecios, {
        series: [
          { nombre: "Mínimo", color: "#e6b84a", puntos: minimos },
          { nombre: "Mediana", color: "#ffffff", puntos: medianas }
        ],
        formatoY: formatoOro
      });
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
  GoldPilot.alCambiarCasa(function () {
    if (clave) {
      abrir(clave);
    }
  });
}());
