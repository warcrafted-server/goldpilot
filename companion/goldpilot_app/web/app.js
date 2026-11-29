"use strict";

// Todo el panel comparte estas dos piezas: el formato de dinero del juego y un pequeño
// módulo de gráficos SVG que usarán las pestañas de los pasos siguientes.

function formatoOro(cobre) {
  var total = Math.round(Number(cobre));
  if (!isFinite(total)) {
    total = 0;
  }
  total = Math.max(0, total);
  var partes = [Math.floor(total / 10000), Math.floor((total % 10000) / 100), total % 100];
  var sufijos = ["o", "p", "c"];
  var inicio = 0;
  // Se omiten las unidades nulas de la izquierda; las de en medio se conservan.
  while (inicio < 2 && partes[inicio] === 0) {
    inicio += 1;
  }
  var texto = [];
  for (var i = inicio; i < partes.length; i += 1) {
    texto.push(partes[i] + sufijos[i]);
  }
  return texto.join(" ");
}

var grafico = (function () {
  var NS = "http://www.w3.org/2000/svg";
  var ANCHO = 600;
  var ALTO = 260;
  var MARGEN = { arriba: 16, derecha: 18, abajo: 36, izquierda: 68 };
  var DIVISIONES = 4;

  function crear(nombre, atributos, contenido) {
    var nodo = document.createElementNS(NS, nombre);
    var claves = Object.keys(atributos || {});
    for (var i = 0; i < claves.length; i += 1) {
      nodo.setAttribute(claves[i], atributos[claves[i]]);
    }
    if (contenido !== undefined) {
      nodo.textContent = contenido;
    }
    return nodo;
  }

  function preparar(contenedor) {
    while (contenedor.firstChild) {
      contenedor.removeChild(contenedor.firstChild);
    }
    var svg = crear("svg", {
      viewBox: "0 0 " + ANCHO + " " + ALTO,
      role: "img",
      "class": "grafico"
    });
    contenedor.appendChild(svg);
    return svg;
  }

  function fechaCorta(valor) {
    if (typeof valor === "number" && valor > 1000000000) {
      return new Date(valor * 1000).toLocaleString("es-ES", {
        day: "2-digit", month: "2-digit", hour: "2-digit", minute: "2-digit"
      });
    }
    return String(valor);
  }

  function rango(valores) {
    var minimo = Infinity;
    var maximo = -Infinity;
    for (var i = 0; i < valores.length; i += 1) {
      var valor = Number(valores[i]);
      if (!isFinite(valor)) {
        continue;
      }
      if (valor < minimo) {
        minimo = valor;
      }
      if (valor > maximo) {
        maximo = valor;
      }
    }
    if (minimo === Infinity) {
      minimo = 0;
      maximo = 1;
    }
    if (minimo === maximo) {
      maximo = minimo + 1;
    }
    return [minimo, maximo];
  }

  function ejes(svg, ancho, alto, yMin, yMax, formatoY, etiquetasX) {
    var izquierda = MARGEN.izquierda;
    var derecha = ANCHO - MARGEN.derecha;
    var arriba = MARGEN.arriba;
    var abajo = ALTO - MARGEN.abajo;
    var i;

    for (i = 0; i <= DIVISIONES; i += 1) {
      var y = abajo - ((abajo - arriba) * i) / DIVISIONES;
      var valor = yMin + ((yMax - yMin) * i) / DIVISIONES;
      svg.appendChild(crear("line", {
        x1: izquierda, y1: y, x2: derecha, y2: y, "class": "rejilla"
      }));
      var etiqueta = formatoY ? formatoY(valor) : String(Math.round(valor));
      svg.appendChild(crear("text", {
        x: izquierda - 8, y: y + 4, "text-anchor": "end", "class": "etiqueta-grafico"
      }, etiqueta));
    }

    svg.appendChild(crear("line", {
      x1: izquierda, y1: arriba, x2: izquierda, y2: abajo, "class": "eje"
    }));
    svg.appendChild(crear("line", {
      x1: izquierda, y1: abajo, x2: derecha, y2: abajo, "class": "eje"
    }));

    for (i = 0; i < etiquetasX.length; i += 1) {
      svg.appendChild(crear("text", {
        x: etiquetasX[i].x, y: abajo + 20, "text-anchor": "middle", "class": "etiqueta-grafico"
      }, etiquetasX[i].texto));
    }
  }

  function lineas(contenedor, opciones) {
    var series = (opciones && opciones.series) || [];
    var formatoY = opciones && opciones.formatoY;
    var svg = preparar(contenedor);
    var izquierda = MARGEN.izquierda;
    var derecha = ANCHO - MARGEN.derecha;
    var arriba = MARGEN.arriba;
    var abajo = ALTO - MARGEN.abajo;

    var valoresY = [];
    var valoresX = [];
    for (var s = 0; s < series.length; s += 1) {
      var puntos = series[s].puntos || [];
      for (var p = 0; p < puntos.length; p += 1) {
        valoresX.push(puntos[p][0]);
        valoresY.push(puntos[p][1]);
      }
    }
    var limitesY = rango(valoresY);
    var limitesX = rango(valoresX);

    function x(valor) {
      return izquierda + ((derecha - izquierda) * (valor - limitesX[0])) / (limitesX[1] - limitesX[0]);
    }

    function y(valor) {
      return abajo - ((abajo - arriba) * (valor - limitesY[0])) / (limitesY[1] - limitesY[0]);
    }

    var etiquetasX = [];
    for (var t = 0; t <= DIVISIONES; t += 1) {
      var valorX = limitesX[0] + ((limitesX[1] - limitesX[0]) * t) / DIVISIONES;
      etiquetasX.push({ x: x(valorX), texto: fechaCorta(valorX) });
    }
    ejes(svg, derecha - izquierda, abajo - arriba, limitesY[0], limitesY[1], formatoY, etiquetasX);

    for (var i = 0; i < series.length; i += 1) {
      var serie = series[i];
      var color = serie.color || "#e6b84a";
      var trazo = [];
      var suyos = serie.puntos || [];
      for (var j = 0; j < suyos.length; j += 1) {
        trazo.push((j === 0 ? "M" : "L") + x(suyos[j][0]).toFixed(1) + " " + y(suyos[j][1]).toFixed(1));
      }
      if (trazo.length > 1) {
        var trazoAtributos = {
          d: trazo.join(" "), fill: "none", stroke: color, "stroke-width": "2"
        };
        if (serie.discontinua) {
          trazoAtributos["stroke-dasharray"] = "6 4";
        }
        svg.appendChild(crear("path", trazoAtributos));
      }
      if (serie.sinPuntos) {
        continue;
      }
      for (var k = 0; k < suyos.length; k += 1) {
        var punto = crear("circle", {
          cx: x(suyos[k][0]).toFixed(1),
          cy: y(suyos[k][1]).toFixed(1),
          r: "2.5",
          fill: color
        });
        punto.appendChild(crear("title", {}, (serie.nombre || "Serie") + ": " +
          fechaCorta(suyos[k][0]) + " · " +
          (formatoY ? formatoY(suyos[k][1]) : suyos[k][1])));
        svg.appendChild(punto);
      }
    }
    return svg;
  }

  function barras(contenedor, opciones) {
    var datos = (opciones && opciones.barras) || [];
    var formatoY = opciones && opciones.formatoY;
    var svg = preparar(contenedor);
    var izquierda = MARGEN.izquierda;
    var derecha = ANCHO - MARGEN.derecha;
    var arriba = MARGEN.arriba;
    var abajo = ALTO - MARGEN.abajo;

    var valores = [];
    for (var i = 0; i < datos.length; i += 1) {
      valores.push(datos[i].valor);
    }
    var limitesY = [0, rango(valores)[1]];
    var ancho = datos.length ? (derecha - izquierda) / datos.length : 0;
    var etiquetasX = [];

    function y(valor) {
      return abajo - ((abajo - arriba) * valor) / (limitesY[1] - limitesY[0]);
    }

    for (var j = 0; j < datos.length; j += 1) {
      var centro = izquierda + ancho * (j + 0.5);
      etiquetasX.push({ x: centro, texto: String(datos[j].etiqueta) });
    }
    ejes(svg, derecha - izquierda, abajo - arriba, limitesY[0], limitesY[1], formatoY, etiquetasX);

    for (var k = 0; k < datos.length; k += 1) {
      var barra = crear("rect", {
        x: (izquierda + ancho * k + ancho * 0.15).toFixed(1),
        y: y(datos[k].valor).toFixed(1),
        width: Math.max(1, ancho * 0.7).toFixed(1),
        height: Math.max(0, abajo - y(datos[k].valor)).toFixed(1),
        fill: datos[k].color || "#e6b84a"
      });
      barra.appendChild(crear("title", {}, datos[k].etiqueta + ": " +
        (formatoY ? formatoY(datos[k].valor) : datos[k].valor)));
      svg.appendChild(barra);
    }
    return svg;
  }

  function barrasDobles(contenedor, opciones) {
    var etiquetas = (opciones && opciones.etiquetas) || [];
    var series = (opciones && opciones.series) || [];
    var formatoY = opciones && opciones.formatoY;
    var svg = preparar(contenedor);
    var izquierda = MARGEN.izquierda;
    var derecha = ANCHO - MARGEN.derecha;
    var arriba = MARGEN.arriba;
    var abajo = ALTO - MARGEN.abajo;

    var maximo = 0;
    for (var s = 0; s < series.length; s += 1) {
      var valores = series[s].valores || [];
      for (var v = 0; v < valores.length; v += 1) {
        var numero = Number(valores[v]);
        if (isFinite(numero) && numero > maximo) {
          maximo = numero;
        }
      }
    }
    if (!(maximo > 0)) {
      maximo = 1;
    }
    var grupo = etiquetas.length ? (derecha - izquierda) / etiquetas.length : 0;
    var anchoBarra = series.length ? (grupo * 0.7) / series.length : 0;
    var etiquetasX = [];

    function y(valor) {
      return abajo - ((abajo - arriba) * valor) / maximo;
    }

    for (var j = 0; j < etiquetas.length; j += 1) {
      etiquetasX.push({ x: izquierda + grupo * (j + 0.5), texto: String(etiquetas[j]) });
    }
    ejes(svg, derecha - izquierda, abajo - arriba, 0, maximo, formatoY, etiquetasX);

    for (var g = 0; g < etiquetas.length; g += 1) {
      var inicio = izquierda + grupo * g + grupo * 0.15;
      for (var k = 0; k < series.length; k += 1) {
        var suyos = series[k].valores || [];
        var valor = Number(suyos[g]);
        if (!isFinite(valor) || valor < 0) {
          valor = 0;
        }
        var barra = crear("rect", {
          x: (inicio + anchoBarra * k).toFixed(1),
          y: y(valor).toFixed(1),
          width: Math.max(1, anchoBarra * 0.9).toFixed(1),
          height: Math.max(0, abajo - y(valor)).toFixed(1),
          fill: series[k].color || "#e6b84a"
        });
        barra.appendChild(crear("title", {}, (series[k].nombre || "Serie") + " · " +
          etiquetas[g] + ": " + (formatoY ? formatoY(valor) : valor)));
        svg.appendChild(barra);
      }
    }
    return svg;
  }

  return { lineas: lineas, barras: barras, barrasDobles: barrasDobles };
}());

;(function () {
  var CASAS = { Alliance: "Alianza", Horde: "Horda" };
  var FLUJOS = { objects: "Objetos", commodities: "Materiales" };
  var CLAVE_CASA = "goldpilot.casa";

  function textoCasa(faccion) {
    return CASAS[faccion] || faccion;
  }

  function fechaLocal(segundos) {
    if (typeof segundos !== "number" || !isFinite(segundos)) {
      return "—";
    }
    return new Date(segundos * 1000).toLocaleString("es-ES");
  }

  function leerCasa() {
    try {
      return localStorage.getItem(CLAVE_CASA);
    } catch (error) {
      return null;
    }
  }

  function guardarCasa(valor) {
    try {
      localStorage.setItem(CLAVE_CASA, valor);
    } catch (error) {
      // Sin almacenamiento disponible el selector sigue funcionando en esta visita.
    }
  }

  var oyentesCasa = [];

  function casa() {
    var selector = elemento("selector-casa");
    return selector ? selector.value : null;
  }

  function alCambiarCasa(funcion) {
    oyentesCasa.push(funcion);
  }

  function elemento(id) {
    return document.getElementById(id);
  }

  function vaciar(nodo) {
    while (nodo.firstChild) {
      nodo.removeChild(nodo.firstChild);
    }
  }

  function montarPestanas() {
    var botones = document.querySelectorAll(".pestana");
    Array.prototype.forEach.call(botones, function (boton) {
      boton.addEventListener("click", function () {
        Array.prototype.forEach.call(botones, function (otro) {
          otro.classList.toggle("activa", otro === boton);
        });
        var paneles = document.querySelectorAll(".panel");
        Array.prototype.forEach.call(paneles, function (panel) {
          panel.classList.toggle("activo", panel.id === "panel-" + boton.dataset.panel);
        });
      });
    });
  }

  function montarCasa() {
    var selector = elemento("selector-casa");
    var guardada = leerCasa();
    if (guardada && Object.prototype.hasOwnProperty.call(CASAS, guardada)) {
      selector.value = guardada;
    }
    selector.addEventListener("change", function () {
      guardarCasa(selector.value);
      for (var i = 0; i < oyentesCasa.length; i += 1) {
        oyentesCasa[i](selector.value);
      }
    });
  }

  function pintarCasas(casas) {
    var lista = elemento("lista-casas");
    vaciar(lista);
    if (!casas.length) {
      var vacia = document.createElement("li");
      vacia.className = "vacia";
      vacia.textContent = "Sin casas configuradas.";
      lista.appendChild(vacia);
      return;
    }
    casas.forEach(function (casa) {
      var entrada = document.createElement("li");
      entrada.textContent = textoCasa(casa.faccion) + " · casa " + casa.id;
      lista.appendChild(entrada);
    });
  }

  function pintarFotos(fotos, casas) {
    var cuerpo = elemento("tabla-fotos");
    vaciar(cuerpo);
    var porId = {};
    casas.forEach(function (casa) {
      porId[casa.id] = casa.faccion;
    });
    fotos.forEach(function (foto) {
      var fila = document.createElement("tr");
      var celdas = [
        (porId[foto.casa] ? textoCasa(porId[foto.casa]) : "Casa") + " " + foto.casa,
        FLUJOS[foto.flujo] || foto.flujo,
        fechaLocal(foto.t),
        foto.horas.toLocaleString("es-ES") + " h"
      ];
      celdas.forEach(function (texto) {
        var celda = document.createElement("td");
        celda.textContent = texto;
        fila.appendChild(celda);
      });
      cuerpo.appendChild(fila);
    });
    elemento("sin-fotos").hidden = fotos.length > 0;
  }

  function pintarEstado(estado) {
    var marcha = elemento("estado-programa");
    marcha.textContent = estado.en_marcha ? "En marcha" : "Parado";
    marcha.className = "valor " + (estado.en_marcha ? "en-marcha" : "parado");
    elemento("tamano-base").textContent = Number(estado.base_mb).toLocaleString("es-ES", {
      minimumFractionDigits: 2, maximumFractionDigits: 2
    }) + " megabytes";
    elemento("nombres-guardados").textContent = Number(estado.nombres).toLocaleString("es-ES") + " objetos";
    elemento("archivo-addon").textContent = estado.cuenta ? estado.cuenta.archivo : "Sin datos del addon";
    elemento("fecha-addon").textContent = estado.cuenta
      ? "Actualizado el " + fechaLocal(estado.cuenta.actualizado) : "";
    elemento("version").textContent = estado.version;
    pintarCasas(estado.casas || []);
    pintarFotos(estado.fotos || [], estado.casas || []);
  }

  function pedirEstado() {
    return fetch("/api/estado", { cache: "no-store" }).then(function (respuesta) {
      if (!respuesta.ok) {
        throw new Error("estado");
      }
      return respuesta.json();
    }).then(pintarEstado).catch(function () {
      elemento("estado-programa").textContent = "No se pudo leer el estado";
      elemento("estado-programa").className = "valor parado";
    });
  }

  function montarActualizar() {
    var boton = elemento("boton-actualizar");
    var aviso = elemento("aviso-actualizar");
    boton.addEventListener("click", function () {
      boton.disabled = true;
      aviso.textContent = "Actualizando…";
      fetch("/api/actualizar", { method: "POST", headers: { "X-GoldPilot": "1" } })
        .then(function (respuesta) {
          if (respuesta.status === 409) {
            aviso.textContent = "Ya hay una actualización en curso.";
            boton.disabled = false;
            return;
          }
          if (!respuesta.ok) {
            throw new Error("actualizar");
          }
          setTimeout(pedirEstado, 5000);
          setTimeout(function () {
            pedirEstado();
            aviso.textContent = "Actualizado.";
            boton.disabled = false;
          }, 30000);
        })
        .catch(function () {
          aviso.textContent = "No se pudo lanzar la actualización.";
          boton.disabled = false;
        });
    });
  }

  window.GoldPilot = {
    casa: casa,
    alCambiarCasa: alCambiarCasa,
    elemento: elemento,
    vaciar: vaciar,
    fechaLocal: fechaLocal
  };

  montarPestanas();
  montarCasa();
  montarActualizar();
  pedirEstado();
  setInterval(pedirEstado, 60000);
}());
