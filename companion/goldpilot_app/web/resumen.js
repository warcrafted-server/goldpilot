"use strict";

// Pestaña Resumen: portada con el estado del programa, el balance de los últimos 30 días,
// lo que más ha dado, Mi lista con el precio actual y las mejores reventas.
// Todo el texto se pinta con textContent; la CSP no permite estilos ni scripts en línea.

(function () {
  var GoldPilot = window.GoldPilot;
  var formatoOro = window.formatoOro;
  var grafico = window.grafico;
  if (!GoldPilot || !formatoOro || !grafico) {
    return;
  }

  var REFRESCO = 60000;
  var ANTIGUEDAD_MAXIMA = 3 * 3600;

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

  function claseImporte(valor) {
    if (!hayNumero(valor)) {
      return "";
    }
    var numero = Number(valor);
    if (numero < 0) {
      return "negativo";
    }
    return numero > 0 ? "positivo" : "";
  }

  function formatoCantidad(valor) {
    return hayNumero(valor) ? Math.round(Number(valor)).toLocaleString("es-ES") : "—";
  }

  function antiguedad(segundos) {
    if (segundos < 60) {
      return "Datos de hace menos de un minuto";
    }
    var minutos = Math.floor(segundos / 60);
    if (minutos < 60) {
      return "Datos de hace " + minutos + " min";
    }
    return "Datos de hace " + Math.floor(minutos / 60) + " h";
  }

  function texto(contenido, clase) {
    var nodo = document.createElement("span");
    nodo.textContent = contenido;
    if (clase) {
      nodo.className = clase;
    }
    return nodo;
  }

  function fila() {
    var nodo = document.createElement("li");
    nodo.className = "resumen-fila";
    return nodo;
  }

  function pintarEstado(estado, foto) {
    var marcha = elemento("resumen-estado");
    marcha.textContent = estado.en_marcha ? "En marcha" : "Parado";
    marcha.className = "valor " + (estado.en_marcha ? "en-marcha" : "parado");
    var linea = elemento("resumen-foto");
    var aviso = elemento("resumen-aviso-foto");
    if (!hayNumero(foto)) {
      linea.textContent = "Sin datos de la casa de subastas.";
      aviso.hidden = true;
      return;
    }
    var edad = Math.max(0, Math.round(Date.now() / 1000 - Number(foto)));
    linea.textContent = antiguedad(edad);
    aviso.hidden = edad <= ANTIGUEDAD_MAXIMA;
  }

  function pintarBalance(balance) {
    var ventas = elemento("resumen-ventas");
    var gastado = elemento("resumen-gastado");
    var total = elemento("resumen-balance");
    var sinDatos = elemento("resumen-sin-datos");
    if (!balance) {
      ventas.textContent = "—";
      gastado.textContent = "—";
      total.textContent = "—";
      total.className = "valor";
      sinDatos.hidden = false;
      return;
    }
    sinDatos.hidden = true;
    ventas.textContent = textoImporte(balance.net);
    gastado.textContent = textoImporte(balance.spent);
    total.textContent = textoImporte(balance.balance);
    total.className = "valor " + claseImporte(balance.balance);
  }

  // Minigráfico dentro de la tarjeta «Últimos 30 días»; el HTML no trae la caja.
  var cajaMini = null;

  function montarMini() {
    if (cajaMini) {
      return cajaMini;
    }
    var balance = elemento("resumen-balance");
    if (!balance || !balance.parentNode) {
      return null;
    }
    cajaMini = document.createElement("div");
    cajaMini.className = "grafico-caja grafico-mini";
    cajaMini.id = "resumen-grafico-balance";
    balance.parentNode.appendChild(cajaMini);
    return cajaMini;
  }

  // Los gráficos de líneas escalan el eje X con números: el día pasa a mediodía local.
  function marcaDia(dia, indice) {
    var marca = new Date(String(dia || "") + "T12:00:00").getTime();
    return isFinite(marca) ? marca / 1000 : indice;
  }

  function pintarMini(filas) {
    var caja = montarMini();
    if (!caja) {
      return;
    }
    GoldPilot.vaciar(caja);
    if (!filas.length) {
      return;
    }
    var puntos = [];
    filas.forEach(function (fila, indice) {
      puntos.push([marcaDia(fila.dia, indice), Number(fila.acumulado) || 0]);
    });
    var ultimo = puntos[puntos.length - 1][1];
    grafico.lineas(caja, {
      series: [{
        nombre: "Balance acumulado",
        color: ultimo < 0 ? "#ff5040" : "#66e066",
        puntos: puntos
      }],
      formatoY: formatoOro
    });
  }

  function pintarMejores(mejores) {
    var lista = elemento("resumen-mejores");
    var vacio = elemento("resumen-mejores-vacio");
    GoldPilot.vaciar(lista);
    vacio.hidden = mejores.length > 0;
    mejores.forEach(function (mejor) {
      var nodo = fila();
      nodo.appendChild(texto(mejor.nombre || ("Objeto " + mejor.itemID), "resumen-nombre"));
      nodo.appendChild(texto(textoImporte(mejor.balance), "resumen-importe positivo"));
      lista.appendChild(nodo);
    });
  }

  function pintarLista(filas) {
    var lista = elemento("resumen-lista");
    var vacio = elemento("resumen-lista-vacia");
    GoldPilot.vaciar(lista);
    vacio.hidden = filas.length > 0;
    var conFaltan = filas.some(function (compra) {
      return compra.faltan !== null && compra.faltan !== undefined;
    });
    filas.forEach(function (compra) {
      var nodo = fila();
      if (compra.comprar) {
        nodo.classList.add("comprar");
      }
      nodo.appendChild(texto(compra.nombre || ("Objeto " + compra.id), "resumen-nombre"));
      var precios = document.createElement("span");
      precios.className = "resumen-precios";
      precios.appendChild(texto("Tu precio: " + textoImporte(compra.max)));
      precios.appendChild(texto("Ahora: " + (hayNumero(compra.ahora)
        ? formatoOro(compra.ahora) : "sin datos")));
      if (conFaltan && compra.faltan !== null && compra.faltan !== undefined) {
        precios.appendChild(texto("Faltan: " + compra.faltan));
      }
      nodo.appendChild(precios);
      if (compra.comprar) {
        nodo.appendChild(texto("¡A tu precio!", "resumen-compra"));
      }
      lista.appendChild(nodo);
    });
  }

  function pintarReventas(filas) {
    var lista = elemento("resumen-reventas");
    var vacio = elemento("resumen-reventas-vacio");
    GoldPilot.vaciar(lista);
    if (filas === null) {
      vacio.textContent = "Sin casa configurada.";
      vacio.hidden = false;
      return;
    }
    vacio.textContent = "Sin reventas ahora.";
    vacio.hidden = filas.length > 0;
    filas.forEach(function (reventa) {
      var nodo = fila();
      var boton = document.createElement("button");
      boton.type = "button";
      boton.className = "nombre-objeto";
      boton.textContent = reventa.nombre || ("sin nombre (#" + reventa.id + ")");
      boton.addEventListener("click", function () {
        if (typeof GoldPilot.abrirFicha === "function") {
          GoldPilot.abrirFicha(String(reventa.clave));
        }
      });
      nodo.appendChild(boton);
      nodo.appendChild(texto("Gana " + textoImporte(reventa.ganancia) + " · " +
        formatoCantidad(reventa.unidades) + " unidades", "resumen-precios"));
      lista.appendChild(nodo);
    });
  }

  function pintar(datos) {
    pintarEstado(datos.estado || {}, datos.foto);
    pintarBalance(datos.balance_30);
    pintarMini(datos.acumulado_30 || []);
    pintarMejores(datos.mejores || []);
    pintarLista(datos.lista || []);
    pintarReventas(datos.reventas === undefined ? [] : datos.reventas);
  }

  var aviso = elemento("resumen-aviso");
  var ultimaCarga = 0;
  var cargando = false;
  var pendiente = false;
  var generacion = 0;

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
    var actual = ++generacion;
    if (aviso) {
      aviso.textContent = "Cargando…";
    }
    fetch("/api/resumen?casa=" + encodeURIComponent(GoldPilot.casa() || ""), { cache: "no-store" })
      .then(function (respuesta) {
        if (!respuesta.ok) {
          throw new Error("http " + respuesta.status);
        }
        return respuesta.json();
      })
      .then(function (datos) {
        if (actual !== generacion) {
          return;
        }
        if (aviso) {
          aviso.textContent = "";
        }
        pintar(datos);
      })
      .catch(function () {
        if (actual !== generacion) {
          return;
        }
        ultimaCarga = 0;
        if (aviso) {
          aviso.textContent = "No se pudo leer el resumen.";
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

  Array.prototype.forEach.call(document.querySelectorAll(".enlace-pestana"), function (boton) {
    boton.addEventListener("click", function () {
      var destino = document.querySelector('.pestana[data-panel="' + boton.dataset.panel + '"]');
      if (destino) {
        destino.click();
      }
    });
  });

  var pestana = document.querySelector('.pestana[data-panel="resumen"]');
  if (pestana) {
    pestana.addEventListener("click", function () {
      cargar(true);
    });
  }
  GoldPilot.alCambiarCasa(function () {
    cargar(true);
  });

  cargar(true);
  setInterval(function () {
    cargar(true);
  }, REFRESCO);
}());
