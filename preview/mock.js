// Vista previa con datos de ejemplo (no se conecta a la base). Solo para revisar el diseño.
(function () {
  try { sessionStorage.setItem('poiTok', 'demo'); } catch (e) {}
  var Y = ['2027', '2028', '2029'];
  function mes(tot, patron) { var p = patron || [1,1,1,1,1,1,1,1,1,1,1,1], s = p.reduce(function (a, b) { return a + b; }, 0); return p.map(function (v) { return Math.round(tot * v / s); }); }
  var aoiDef = [
    { codigo: 'AOI00170000001', nombre: 'GESTIÓN DEL MANTENIMIENTO DE ESTACIONES DEL CORREDOR NORTE', um: 'INFORME', cuotas: [1,0,0,1,0,0,1,0,0,1,0,0], fin: 157391969, ci: '2115072', di: 'Concesiones ferroviarias', cc: '6000021', dc: 'Mantenimiento de estaciones' },
    { codigo: 'AOI00170000002', nombre: 'SUPERVISIÓN DE LA OPERACIÓN DEL SERVICIO DE TRANSPORTE MASIVO', um: 'ACCIÓN', cuotas: [1,1,1,1,1,1,1,1,1,1,1,1], fin: 48250000, ci: '', di: '', cc: '', dc: '' },
    { codigo: 'AOI00170000003', nombre: 'SEGUIMIENTO A LAS OBLIGACIONES CONTRACTUALES DE LAS CONCESIONES', um: 'DOCUMENTO', cuotas: [0,0,1,0,0,1,0,0,1,0,0,1], fin: 12600000, ci: '', di: '', cc: '', dc: '' }
  ];
  var aos = [], aoi = [], partidas = [], tareas = [], recursos = [], n = 0;
  aoiDef.forEach(function (d, i) {
    aoi.push({ codigo: d.codigo, nombre: d.nombre, cod_oei: 'OEI.01', cod_aei: 'AEI.01.0' + (i + 1), unidad_medida: d.um,
      descripcion: 'Verificación periódica del avance y cálculo de los montos que corresponden al periodo, para su aprobación y pago según el contrato.',
      beneficiarios: 'Usuarios diarios del servicio de transporte masivo de Lima y Callao', indicador: 'Número de informes aprobados', medio_verificacion: 'Informe técnico',
      departamento: 'LIMA', provincia: 'LIMA', distrito: 'MIRAFLORES', cod_inversion: d.ci, desc_inversion: d.di, cod_componente: d.cc, desc_componente: d.dc });
    var id = 'AO27-0' + (20 + i), sf = '00' + (28 + i);
    var llaves = ['2027|' + sf + '|00|2.3.2 7.11 99', '2027|' + sf + '|00|2.3.2 2.1 1'];
    var parts = [0.8, 0.2];
    var a = { id_ao: id, aoi: d.codigo, sec_func: sf, nombre_ao: d.nombre, unidad_medida: d.um, prioridad: i === 2 ? '' : 'ALTA',
      descripcion: 'x', indicador: 'x', medio: 'x', pa_repr: true, pa_acum: true, pa_propio: true, pa_m: d.cuotas, programa: '9002', finalidad: d.nombre };
    Y.forEach(function (y, k) { a['apm_' + y] = d.fin * (1 + k * 0.05); a['meta_' + y] = 4; });
    aos.push(a);
    tareas.push({ id: 't' + (++n), id_ao: id, codigo: '1', nombre: 'Elaboración de informes de verificación', um: d.um, repr: true, acum: true, propio: true,
      y: { 2027: d.cuotas.slice(), 2028: d.cuotas.slice(), 2029: d.cuotas.slice() } });
    llaves.forEach(function (ll, j) {
      var cl = ll.split('|')[3];
      var p = { id_ao: id, llave: ll, ff: '1-RECURSOS ORDINARIOS', rubro: '00', clasificador: cl, concepto: j ? 'Servicio de agua y desagüe' : 'Servicios diversos' };
      Y.forEach(function (y, k) { p['apm_' + y] = Math.round(d.fin * parts[j] * (1 + k * 0.05)); });
      partidas.push(p);
      var yy = {}; Y.forEach(function (y, k) { yy[y] = k ? mes(p['apm_' + y]) : mes(p['apm_' + y], j ? null : d.cuotas); });
      recursos.push({ id: 'r' + (++n), id_ao: id, tarea: '1', nombre: p.concepto, um: 'SERVICIO', llave: ll, ff: p.ff, clasificador: cl, concepto: p.concepto, cant: 1, y: yy });
    });
  });
  var datos = { ok: true, sesion: { rol: 'AREA', cc: 'SSTF', nombre: 'Subdirección (ejemplo)', usuario: 'demo' }, anios: Y,
    periodo: { anio_ini: 2027, estado: 'ACTIVO' }, periodos: [{ anio_ini: 2027, estado: 'ACTIVO' }], centros: ['SSTF'],
    aos: aos, aoi: aoi, partidas: partidas, tareas: tareas, recursos: recursos, panel: [], registro: null, pei: [], cmn: null, cert: [], cert_bandeja: [], altas: [], versiones: [], nmp: [], bandeja: [], prelacion: [], calidad: null, prog_mensual: [] };
  if (/[?&]opp\b/.test(location.search)) {
    datos.sesion = { rol: 'OPP', cc: '', nombre: 'OPP (ejemplo)', usuario: 'demo' };
    var cs = [['GG', 'Gerencia General'], ['OPP', 'Oficina de Planeamiento y Presupuesto'], ['SSTF', 'Subdirección de Supervisión de Transporte Ferroviario'], ['SDT', 'Subdirección de Tránsito'], ['SFT', 'Subdirección de Fiscalización del Transporte'], ['OA', 'Oficina de Administración'], ['OTI', 'Oficina de Tecnologías de la Información'], ['OAJ', 'Oficina de Asesoría Jurídica']];
    datos.centros = cs.map(function (c) { return c[0]; });
    datos.panel = cs.map(function (c, i) { var apm = 9000000 * (i + 1) + 1234567, pr = i % 3 === 2 ? 0 : Math.round(apm * (0.3 + i * 0.08)); return { cc: c[0], uo: c[1], aos: 4 + i, cargadas: pr ? 2 + i % 3 : 0, completas: i % 4 === 0 && pr ? 1 : 0, apm_a1: apm, prog_a1: pr, demanda_a1: 0, nmp_pendientes: i === 1 ? 2 : 0, actualizado: pr ? '14/12/2026 10:15' : '', registro: pr ? 'EN REGISTRO' : 'EN REGISTRO', cmn: i % 2 ? 'ok' : '', sin_prioridad: i % 3 }; });
    datos.prog_mensual = datos.panel.filter(function (r) { return r.prog_a1; }).map(function (r) { return { cc: r.cc, gen: '2.3', m: mes(r.prog_a1, [3,1,1,2,1,1,2,1,1,2,1,1]), total: r.prog_a1 }; });
    datos.aos = []; datos.aoi = [];
  }
  var real = window.fetch;
  window.fetch = function (url, o) {
    if (String(url).indexOf('/rpc/poi_api') < 0) return real ? real.apply(this, arguments) : Promise.reject(new Error('sin red'));
    var b = {}; try { b = JSON.parse(o.body).p; } catch (e) {}
    var r = b.accion === 'datos' ? datos : { ok: true, filas: [], items: [] };
    return Promise.resolve({ ok: true, status: 200, json: function () { return Promise.resolve(JSON.parse(JSON.stringify(r))); } });
  };
})();
