// Pestaña Seguimiento con la ejecución del SIAF. Solo la carga la copia de prueba; al aprobarse pasa a index.html.
(function () {
  var V = [['uo', 'Por unidad'], ['sf', 'Por actividad'], ['gen', 'Por genérica'], ['aei', 'Por AEI (PEI)']], D = null, clave = null, vista = 'uo', tipo = '', q = '', abiertos = {};
  var RB = { 0: 'R.O.', 9: 'R.D.R.', 13: 'D. y T.', 19: 'R.O.O.C.' };
  var st = document.createElement('style');
  st.textContent = '.sg-c{display:grid;grid-template-columns:repeat(12,1fr);gap:4px;height:150px;border-bottom:1px solid var(--line);margin-top:10px}.sg-c>div{display:flex;align-items:flex-end;justify-content:center;gap:2px;height:100%;border-radius:4px 4px 0 0}.sg-c>div:hover,.sg-c>div:focus{background:var(--bg);outline:none}.sg-c i{flex:1;max-width:16px;border-radius:4px 4px 0 0;min-height:0}' +
    '.sg-p{background:#A9B4C2}.sg-d{background:var(--acc)}.sg-x{display:grid;grid-template-columns:repeat(12,1fr);gap:4px;font-size:11px;color:var(--mut);text-align:center;margin-top:4px}.sg-l{display:flex;gap:16px;flex-wrap:wrap;font-size:12px;color:var(--ink2)}.sg-l i{display:inline-block;width:10px;height:10px;border-radius:2px;margin-right:6px}.sg-n{min-height:20px;font-size:13px;margin:8px 0 0}' +
    '#sgR .kpi .v{font-size:20px;white-space:nowrap}#sgR .kpis{margin-top:4px}#sgT tr.sg-h td{background:var(--bg);font-size:12px}#sgT tr.sg-h:hover td{background:var(--bg)}#sgT tr.sg-h{cursor:default}#sgT button.sg-b{border:0;background:none;font:inherit;color:inherit;text-align:left;cursor:pointer;padding:0}';
  document.head.appendChild(st);
  function sum(a) { return (a || []).reduce(function (x, y) { return x + Number(y || 0); }, 0); }
  function tot(l) { var t = { pim: 0, cert: 0, comp: 0, dev: 0, gir: 0, prg: 0 }; l.forEach(function (f) { t.pim += +f.pim; t.cert += +f.cert; t.comp += +f.comp; t.dev += sum(f.dev); t.gir += sum(f.gir); t.prg += sum(f.prg); }); return t; }
  function pct(a, b) { return b ? (100 * a / b).toLocaleString('es-PE', { minimumFractionDigits: 1, maximumFractionDigits: 1 }) + ' %' : '—'; }
  function lim(s) { return String(s || '').replace(/^[\d.]+\s*\.?\s*/, ''); }
  function sfn(f) { return ('0000' + f.sf).slice(-4); }
  function filas() {
    var b = q.trim().toLowerCase();
    return D.filas.filter(function (f) { return (!tipo || f.tipo === tipo) && (!b || [sfn(f), f.uo, f.cl, f.det, f.fin, f.pp, f.gen, f.aei, (f.aos || []).join(' ')].join(' ').toLowerCase().indexOf(b) >= 0); });
  }
  function grupo(f) {
    if (vista === 'uo') return [f.uo || 'Sin unidad', ''];
    if (vista === 'gen') { var c = f.cl.split('.')[1], w = D.filas.filter(function (x) { return x.gen && x.gen.split('.')[0] === c; })[0]; return ['2.' + c + (w ? ' ' + capi(lim(w.gen)) : ''), '']; }
    if (vista === 'aei') { var n = (D.aeis || {})[f.aei]; return [f.aei || 'Sin AEI', n || (f.aei ? 'No figura en el PEI' : '')]; }
    var a = f.aos; return [sfn(f) + (a ? ' · ' + a.map(function (x) { return x[1]; }).join(' / ') : ' · ' + capi(lim(f.fin))), f.uo + (a ? '' : ' · sin actividad en el POI ' + YS[0]) + (f.pp && f.tipo === 'Inversiones' ? ' · ' + f.pp.split('.')[0] : '')];
  }
  function capi(s) { s = String(s || '').toLowerCase(); return s.charAt(0).toUpperCase() + s.slice(1); }
  function celdas(t) {
    return ['pim', 'cert', 'comp', 'dev', 'gir'].map(function (k) { return '<td class="num">' + fmt(t[k]) + '</td>'; }).join('') + '<td class="num">' + fmt(t.pim - t.dev) + '</td>' +
      '<td><div class="av"><span class="num">' + pct(t.dev, t.pim) + '</span><div class="bar"><i style="width:' + (t.pim ? Math.max(0, Math.min(100, 100 * t.dev / t.pim)) : 0) + '%"></i></div></div></td>';
  }
  function agrupa(l) {
    var ix = {}, g = [];
    l.forEach(function (f) { var k = grupo(f), id = k[0] + '|' + (vista === 'sf' ? f.sf : ''); if (!ix[id]) { ix[id] = { id: id, n: k, f: [] }; g.push(ix[id]); } ix[id].f.push(f); });
    g.forEach(function (x) { x.t = tot(x.f); });
    return g.sort(vista === 'gen' || vista === 'aei' ? function (a, b) { return a.id < b.id ? -1 : 1; } : function (a, b) { return b.t.pim - a.t.pim; });
  }
  function tabla(l) {
    if (!l.length) return '<p class="empty">Ninguna partida coincide con el filtro.</p>';
    return '<div class="tw"><table class="pnl"><thead><tr><th class="l">' + { uo: 'Unidad', sf: 'Sec_func y actividad', gen: 'Genérica', aei: 'Acción estratégica' }[vista] + '</th><th>PIM</th><th>Certificado</th><th>Compromiso</th><th>Devengado</th><th>Girado</th><th>Saldo por<br>devengar</th><th>Avance<br>(dev. / PIM)</th></tr></thead><tbody>' +
      agrupa(l).map(function (g) {
        var ab = abiertos[vista + g.id];
        return '<tr data-g="' + esc(g.id) + '"><td class="l"><button class="sg-b" type="button" aria-expanded="' + !!ab + '">' + (ab ? '▾ ' : '▸ ') + '<b>' + esc(g.n[0]) + '</b></button><div class="uo">' + esc((g.n[1] ? g.n[1] + ' · ' : '') + g.f.length + (g.f.length === 1 ? ' partida' : ' partidas')) + '</div></td>' + celdas(g.t) + '</tr>' +
          (ab ? g.f.slice().sort(function (a, b) { return b.pim - a.pim; }).map(function (f) {
            return '<tr class="sg-h"><td class="l">' + esc(f.cl) + ' ' + esc(capi(f.det)) + '<div class="uo">Sec_func ' + esc(sfn(f)) + ' · ' + esc(RB[f.rb] || 'Rubro ' + f.rb) + (vista === 'uo' ? '' : ' · ' + esc(f.uo || '')) + (f.sinSiaf ? ' · programado en el POI, sin PIM en el SIAF' : '') + '</div></td>' + celdas(tot([f])) + '</tr>';
          }).join('') : '');
      }).join('') + '</tbody><tfoot><tr><td class="l">Total</td>' + celdas(tot(l)) + '</tr></tfoot></table></div>';
  }
  function meses(l) {
    var p = [], d = [], i;
    for (i = 0; i < 12; i++) { p.push(l.reduce(function (x, f) { return x + Number((f.prg || [])[i] || 0); }, 0)); d.push(l.reduce(function (x, f) { return x + Number((f.dev || [])[i] || 0); }, 0)); }
    var mx = Math.max.apply(null, p.concat(d, [1])), mc = +String(D.corte).slice(5, 7) - 1;
    function txt(k) { return MES[k] + ' ' + D.anio + (k === mc ? ' (hasta el corte)' : '') + ': devengado S/ ' + fmt(d[k]) + ' de S/ ' + fmt(p[k]) + ' programados' + (p[k] > 0 ? ' (' + pct(d[k], p[k]) + ')' : ''); }
    var ac = { p: sum(p.slice(0, mc + 1)), d: sum(d.slice(0, mc + 1)) };
    return { t: txt, ac: ac, mc: mc, h: '<h3>Programado y devengado por mes</h3><div class="sg-l"><span><i class="sg-p"></i>Programado en el POI ' + D.anio + '</span><span><i class="sg-d"></i>Devengado en el SIAF</span></div><div class="sg-c">' +
      p.map(function (x, k) { return '<div tabindex="0" role="img" data-m="' + k + '" title="' + esc(txt(k)) + '" aria-label="' + esc(txt(k)) + '"><i class="sg-p" style="height:' + Math.max(0, 100 * x / mx) + '%"></i><i class="sg-d" style="height:' + Math.max(0, 100 * d[k] / mx) + '%"></i></div>'; }).join('') +
      '</div><div class="sg-x">' + MES.map(function (m) { return '<span>' + m + '</span>'; }).join('') + '</div><p class="sg-n" id="sgN">' + esc(txt(mc)) + '</p>' };
  }
  function resto() {
    var l = filas(), t = tot(l), m = meses(l);
    function k(n, v, s, x) { return '<div class="kpi' + (x ? ' k-prio' : '') + '"><div class="l">' + n + '</div><div class="v num">S/ ' + fmt(v) + '</div><div class="s">' + s + '</div></div>'; }
    $('sgR').innerHTML = '<div class="kpis">' + k('PIM ' + D.anio, t.pim, l.length + ' partidas') + k('Certificado', t.cert, pct(t.cert, t.pim) + ' del PIM') + k('Compromiso anual', t.comp, pct(t.comp, t.pim) + ' del PIM') +
      k('Devengado', t.dev, pct(t.dev, t.pim) + ' del PIM · ' + pct(m.ac.d, m.ac.p) + ' de lo programado a ' + MES[m.mc], 1) + k('Girado', t.gir, pct(t.gir, t.dev) + ' del devengado') + '</div>' + m.h + '<div id="sgT">' + tabla(l) + '</div>';
    $('sgR').querySelectorAll('[data-m]').forEach(function (b) { b.onmouseenter = b.onfocus = function () { $('sgN').textContent = m.t(+b.dataset.m); }; });
    $('sgR').querySelectorAll('tr[data-g]').forEach(function (r) { r.onclick = function () { var id = vista + r.dataset.g; abiertos[id] = !abiertos[id]; resto(); var x = [].filter.call($('sgR').querySelectorAll('tr[data-g]'), function (y) { return y.dataset.g === r.dataset.g; })[0]; if (x) x.querySelector('button').focus({ preventScroll: true }); }; });
  }
  function excel() {
    cargarXlsx(function () {
      var A = [['Seguimiento del POI con el SIAF ' + D.anio + ' · corte ' + corte()], [], ['Unidad', 'Sec_func', 'Actividad del POI ' + YS[0], 'Finalidad SIAF', 'Producto o proyecto', 'Tipo', 'AEI', 'Rubro', 'Clasificador', 'Detalle', 'PIM', 'Certificado', 'Compromiso anual', 'Devengado', 'Girado', 'Saldo por devengar'].concat(MES.map(function (m) { return 'Prog. ' + m; }), MES.map(function (m) { return 'Dev. ' + m; }))];
      var N = function (a) { return MES.map(function (x, i) { return Number((a || [])[i] || 0); }); };
      filas().forEach(function (f) { var t = tot([f]); A.push([f.uo, sfn(f), (f.aos || []).map(function (x) { return x[1]; }).join(' / '), f.fin, f.pp, f.tipo, f.aei, f.rb, f.cl, f.det, t.pim, t.cert, t.comp, t.dev, t.gir, t.pim - t.dev].concat(N(f.prg), N(f.dev))); });
      var wb = XLSX.utils.book_new(), ws = XLSX.utils.aoa_to_sheet(A), R = XLSX.utils.encode_cell;
      for (var r = 3; r < A.length; r++) for (var c = 10; c < A[2].length; c++) ws[R({ r: r, c: c })].z = '#,##0.00';
      ws['!cols'] = A[2].map(function (x, i) { return { wch: i === 2 || i === 3 || i === 4 || i === 9 ? 40 : 14 }; }); ws['!autofilter'] = { ref: 'A3:' + R({ r: A.length - 1, c: A[2].length - 1 }) };
      XLSX.utils.book_append_sheet(wb, ws, 'Seguimiento'); XLSX.writeFile(wb, 'Seguimiento_SIAF_' + D.anio + (S.cc ? '_' + S.cc : '') + '.xlsx');
    });
  }
  function corte() { return new Date(D.corte).toLocaleString('es-PE', { timeZone: 'America/Lima', day: '2-digit', month: '2-digit', year: 'numeric', hour: '2-digit', minute: '2-digit', hour12: false }); }
  function pinta() {
    var c = $('tSeg').firstElementChild, ini = '<h2>Seguimiento del POI' + (S.cc ? ' · ' + esc(S.cc) : '') + '</h2>';
    if (!D) { c.innerHTML = ini + '<p class="empty">Cargando la ejecución del SIAF…</p>'; return; }
    if (D.error) { c.innerHTML = ini + '<p class="msg bad">' + esc(D.error) + '</p>'; return; }
    if (!D.filas.length) { c.innerHTML = ini + '<p class="empty">Todavía no hay ejecución del SIAF para ' + (S.cc ? 'esta unidad' : 'este periodo') + '.</p>'; return; }
    c.innerHTML = ini + '<p class="sub">Ejecución presupuestal del SIAF ' + D.anio + ', corte ' + corte() + '. Se une con el POI por sec_func, rubro y clasificador.' + (D.anio < +YS[0] ? ' Es una prueba con datos ' + D.anio + ': lo programado sale del POI ' + D.anio + ' de la base del SIAF.' : '') + '</p>' +
      '<div class="pnl-f">' + V.map(function (v) { return '<button type="button" data-v="' + v[0] + '">' + v[1] + '</button>'; }).join('') + '</div>' +
      '<div class="pnl-f"><button type="button" data-k="">Todo</button><button type="button" data-k="Actividades">Actividades</button><button type="button" data-k="Inversiones">Inversiones</button><input id="sgQ" type="search" placeholder="Buscar sec_func, partida o proyecto" aria-label="Buscar en el seguimiento"><button type="button" id="sgX">Descargar Excel</button></div><div id="sgR"></div>';
    function marca() { c.querySelectorAll('[data-v]').forEach(function (b) { b.classList.toggle('on', b.dataset.v === vista); b.setAttribute('aria-pressed', b.dataset.v === vista); }); c.querySelectorAll('[data-k]').forEach(function (b) { b.classList.toggle('on', b.dataset.k === tipo); b.setAttribute('aria-pressed', b.dataset.k === tipo); }); }
    c.querySelectorAll('[data-v]').forEach(function (b) { b.onclick = function () { vista = b.dataset.v; marca(); resto(); }; });
    c.querySelectorAll('[data-k]').forEach(function (b) { b.onclick = function () { tipo = b.dataset.k; marca(); resto(); }; });
    $('sgQ').value = q; $('sgQ').oninput = function () { q = this.value; resto(); }; $('sgX').onclick = excel;
    if (S.cc && vista === 'uo') vista = 'sf';
    marca(); resto();
  }
  function abre() {
    var k = (S.cc || '') + '|' + (S.per || '') + '|' + S.token; if (k === clave && D && !D.error) return;
    clave = k; D = null; abiertos = {}; pinta();
    api('seguimiento').then(function (j) { if (k !== clave) return; D = j.ok ? j : { error: j.error || 'No se pudo cargar.' }; pinta(); }).catch(function () { if (k === clave) { D = { error: 'Sin conexión.' }; pinta(); } });
  }
  document.querySelector('nav button[data-t="seg"]').addEventListener('click', abre);
  var b0 = pintarBandeja; pintarBandeja = function () { b0.apply(this, arguments); if (!$('tSeg').classList.contains('hidden')) abre(); };
})();
