// Pestaña Ejecución (clave interna: seg) con la ejecución del SIAF. Solo la carga la copia de prueba; al aprobarse pasa a index.html.
(function () {
  var V = [['uo', 'Por unidad'], ['sf', 'Por actividad'], ['gen', 'Por genérica'], ['py', 'Por producto/proyecto'], ['fu', 'Por fuente'], ['aei', 'Por AEI (PEI)'], ['rv', 'Por recurso']], D = null, clave = null, vista = 'uo', F = {}, RX = {}, q = '', abiertos = {}, anio = '', R = null, pide = null;
  var RB = { 0: 'R.O.', 9: 'R.D.R.', 13: 'D. y T.', 19: 'R.O.O.C.' };
  var st = document.createElement('style');
  st.textContent = '.sg-c{display:grid;grid-template-columns:repeat(12,1fr);gap:4px;height:150px;border-bottom:1px solid var(--line);margin-top:10px}.sg-c>div{display:flex;align-items:flex-end;justify-content:center;gap:2px;height:100%;border-radius:4px 4px 0 0}.sg-c>div:hover,.sg-c>div:focus{background:var(--bg);outline:none}.sg-c i{flex:1;max-width:16px;border-radius:4px 4px 0 0;min-height:0}' +
    '.sg-p{background:#A9B4C2}.sg-d{background:var(--acc)}.sg-x{display:grid;grid-template-columns:repeat(12,1fr);gap:4px;font-size:11px;color:var(--mut);text-align:center;margin-top:4px}.sg-l{display:flex;gap:16px;flex-wrap:wrap;font-size:12px;color:var(--ink2)}.sg-l i{display:inline-block;width:10px;height:10px;border-radius:2px;margin-right:6px}.sg-n{min-height:20px;font-size:13px;margin:8px 0 0}' +
    '#sgR .kpi .v{font-size:20px;white-space:nowrap}#sgR .kpis{margin-top:4px}#sgT tr.sg-r td,#sgT tr.sg-r:hover td{background:var(--card);font-size:12px}#sgT tr.sg-r td:first-child{padding-left:30px}#sgT tr.sg-r{cursor:default}#sgT tr.sg-r .uo,#sgT tr.sg-r .chip{max-width:380px;white-space:normal}#sgT tr.sg-h.sg-k{cursor:pointer}#sgT tr.sg-h td{background:var(--bg);font-size:12px}#sgT tr.sg-h:hover td{background:var(--bg)}#sgT tr.sg-h{cursor:default}#sgT button.sg-b{border:0;background:none;font:inherit;color:inherit;text-align:left;cursor:pointer;padding:0}';
  document.head.appendChild(st);
  function sum(a) { return (a || []).reduce(function (x, y) { return x + Number(y || 0); }, 0); }
  // Mes: solo cambia lo que el SIAF da por mes (devengado y girado) y lo programado. No aplica por tarea ni por recurso.
  function mesOn() { return sel('mes').length > 0 && !porRec() && vista !== 'rv'; }
  function ms() { return MES.map(function (m, i) { return i; }).filter(function (i) { return !mesOn() || sel('mes').indexOf(MES[i]) >= 0; }); }
  function sm(a) { return mesOn() ? sum(ms().map(function (i) { return (a || [])[i]; })) : sum(a); }
  function mesTxt() { var a = ms(); return a.length > 3 ? a.length + ' meses' : a.map(function (i) { return MES[i]; }).join(', '); }
  function tot(l) { var t = { pim: 0, cert: 0, comp: 0, dev: 0, gir: 0, prg: 0, nd: 0, ns: 0, n: 0 }; l.forEach(function (f) { t.nd += f.nd || 0; t.ns += f.ns || 0; t.n += f.nsel || 1; t.pim += +f.pim; t.cert += +f.cert; t.comp += +f.comp; t.dev += sm(f.dev); t.gir += sm(f.gir); t.prg += sm(f.prg); }); return t; }
  function pct(a, b) { return b ? (100 * a / b).toLocaleString('es-PE', { minimumFractionDigits: 1, maximumFractionDigits: 1 }) + ' %' : '—'; }
  function lim(s) { return String(s || '').replace(/^[\d.]+\s*\.?\s*/, ''); }
  function sfn(f) { return ('0000' + f.sf).slice(-4); }
  // Filtros: los mismos de la Programación financiera mensual. Tarea y recurso solo existen en el año del POI.
  function fil() { return [['mes', 'Mes']].concat(PM_FIL).filter(function (x) { return !(S.cc && (x[0] === 'og' || x[0] === 'uo')); }); }
  function sel(k) { return F[k] || []; }
  function porRec() { return !!(R && (sel('ta').length || sel('rv').length)); }
  function prepara() {
    var res = {}; (D.res || []).forEach(function (c) { res[c] = 1; });
    D.filas.forEach(function (f) {
      var g = f.cl.slice(0, 3), r = pmRub(f.rb);
      f.v = { og: [pmOrg((D.orgs || {})[f.uo]) || 'Sin órgano en el POI'], uo: [f.uo || 'Sin unidad'], ge: [g + (GENERICAS[g] ? ' ' + GENERICAS[g] : '')], fu: [r + ' ' + (PM_FTE[r] || '')], pr: [PM_PROG[f.pg] || f.pg || 'Sin programa'], ti: [f.tipo || 'Sin tipo'],
        re: [res[f.cl] ? 'Restringida' : 'Libre'], ao: (f.aois || ['Sin actividad en el POI ' + YS[0]]).map(limp) };
    });
  }
  function limp(t) { return String(t || '').replace(/\s+/g, ' ').trim(); }
  function preparaRec() {
    var nom = {}; RX = {};
    R.forEach(function (x) {
      if (x.t === 'rec') { var k = norm(x.nom || ''); x.rv = nom[k] = nom[k] || limp(x.nom) || 'Sin nombre'; x.tl = limp(sfn(x) + '.' + (x.ta || '') + ' ' + (x.tn || '')); }
      var l = llave(x); (RX[l] = RX[l] || []).push(x);
    });
  }
  function pasa(f, k) { var s = sel(k); return !s.length || f.v[k].some(function (v) { return s.indexOf(v) >= 0; }); }
  function elegidos(f, salvo) { return deRec(f).filter(function (x) { return x.t === 'rec' && ['ta', 'rv'].every(function (k) { return k === salvo || !sel(k).length || sel(k).indexOf(k === 'ta' ? x.tl : x.rv) >= 0; }); }); }
  // Parte de la partida que corresponde a los recursos elegidos. nd: recursos cuya ejecución no se puede identificar.
  function parte(f, l) {
    var ids = {}, cub = {}, todos = deRec(f), full = l.length === todos.filter(function (x) { return x.t === 'rec'; }).length, y = Object.assign({}, f, { pim: sum(l.map(function (x) { return x.prg; })) });
    if (full) { y.rows = todos; return y; }
    l.forEach(function (x) { ids[x.id] = 1; });
    var c = todos.filter(function (x) { return x.t === 'comp' && x.id.split(', ').every(function (i) { return ids[i]; }); }); c.forEach(function (x) { x.id.split(', ').forEach(function (i) { cub[i] = 1; }); });
    var con = l.filter(function (x) { return x.modo; }).concat(c), s = function (k) { return sum(con.map(function (x) { return x[k]; })); };
    y.rows = l.concat(c); y.cert = s('cert'); y.comp = s('comp'); y.dev = [s('dev')]; y.gir = [s('gir')]; y.prg = null; y.nsel = l.length;
    y.nd = l.filter(function (x) { return !x.modo && !cub[x.id]; }).length; return y;
  }
  function filas(salvo) {
    var b = q.trim().toLowerCase(), pr = porRec(), ks = Object.keys(F).filter(function (k) { return k !== salvo && k !== 'mes' && k !== 'ta' && k !== 'rv' && sel(k).length; }), o = [];
    D.filas.forEach(function (f) {
      if (b && [sfn(f), f.uo, f.cl, f.det, f.fin, f.pp, f.gen, f.aei, (f.aos || []).join(' ')].join(' ').toLowerCase().indexOf(b) < 0) return;
      if (!ks.every(function (k) { return pasa(f, k); })) return;
      if (!pr) { o.push(f); return; }
      var l = elegidos(f, salvo); if (l.length) o.push(parte(f, l));
    });
    return o;
  }
  // Vista por recurso: una línea por recurso, CCP compartido o monto sin identificar
  function lineas(l) {
    var o = []; l.forEach(function (f) { (f.rows || deRec(f)).forEach(function (x) { o.push(Object.assign({}, f, { pim: x.prg, cert: x.cert, comp: x.comp, dev: [x.dev], gir: [x.gir], prg: null, rows: null, nsel: 1, nd: x.t === 'rec' && !x.modo ? 1 : 0, ns: x.t === 'rec' ? 0 : 1, x: x })); }); });
    return o;
  }
  function opMes(salvo) {
    var w = $('sgF').querySelector('.ms[data-k="mes"]'), b = w.querySelector('.ms-b'), s = sel('mes'), no = porRec() || vista === 'rv', l;
    $('sgV_mes').textContent = no ? 'No aplica por recurso' : !s.length ? 'Todos' : mesTxt(); b.classList.toggle('act', !no && s.length > 0); b.disabled = no; if (no || salvo === 'mes') return;
    l = filas(); w.querySelector('.ms-o').innerHTML = MES.map(function (m, i) { return '<label class="ms-i" title="' + m + '"><input type="checkbox" value="' + m + '"' + (s.indexOf(m) >= 0 ? ' checked' : '') + '><span class="t">' + m + '</span><span class="n">' + fmt(sum(l.map(function (f) { return (f.dev || [])[i]; }))) + '</span></label>'; }).join('');
    pmBuscar(w);
  }
  function opciones(salvo) {
    var w0 = $('sgF'); if (!w0) return;
    fil().forEach(function (d) {
      if (d[0] === 'mes') return opMes(salvo);
      var k = d[0], s = sel(k), w = w0.querySelector('.ms[data-k="' + k + '"]'), g = {}, rec = k === 'ta' || k === 'rv', b = w.querySelector('.ms-b');
      $('sgV_' + k).textContent = rec && !D.recursos ? 'Solo en ' + YS[0] : rec && !R ? (pide === 'error' ? 'No disponible' : 'Cargando…') : !s.length ? 'Todos' : s.length === 1 ? s[0] : s.length + ' seleccionados';
      b.classList.toggle('act', s.length > 0); b.disabled = rec && !R; if (b.disabled || k === salvo) return;
      filas(k).forEach(function (f) { if (rec) elegidos(f, k).forEach(function (x) { var v = k === 'ta' ? x.tl : x.rv; g[v] = (g[v] || 0) + Number(x.prg || 0); }); else f.v[k].forEach(function (v) { g[v] = (g[v] || 0) + Number(f.pim); }); });
      s.forEach(function (v) { g[v] = g[v] || 0; });
      w.querySelector('.ms-o').innerHTML = Object.keys(g).sort(function (a, b) { return g[b] - g[a] || a.localeCompare(b, 'es'); }).map(function (v) {
        return '<label class="ms-i" title="' + esc(v) + '"><input type="checkbox" value="' + esc(v) + '"' + (s.indexOf(v) >= 0 ? ' checked' : '') + '><span class="t">' + esc(v) + '</span><span class="n">' + fmt(g[v]) + '</span></label>';
      }).join('') || '<div class="hint">Sin opciones</div>';
      pmBuscar(w);
    });
    $('sgM').textContent = fmt(filas().length) + ' de ' + fmt(D.filas.length) + ' partidas'; $('sgL').disabled = !q && !Object.keys(F).some(function (k) { return sel(k).length; });
  }
  function filtrosHtml() {
    return '<div class="pm-f" id="sgF">' + fil().map(function (f) {
      return '<div class="ms" data-k="' + f[0] + '"><span class="ms-l" id="sgL_' + f[0] + '">' + f[1] + '</span><button type="button" class="ms-b" aria-haspopup="true" aria-expanded="false" aria-labelledby="sgL_' + f[0] + ' sgV_' + f[0] + '"><span class="ms-v" id="sgV_' + f[0] + '">Todos</span></button>' +
        '<div class="ms-p" hidden><input type="search" class="ms-q" placeholder="Buscar" aria-label="Buscar en ' + f[1] + '"><button type="button" class="ms-x">Quitar selección</button><div class="ms-o"></div></div></div>';
    }).join('') + '<div class="pm-n"><span id="sgM"></span><button class="btn sec sm" type="button" id="sgL" disabled>Limpiar filtros</button></div></div>';
  }
  function enlazaFiltros() {
    $('sgF').querySelectorAll('.ms').forEach(function (w) {
      var k = w.dataset.k, b = w.querySelector('.ms-b'), p = w.querySelector('.ms-p');
      b.onclick = function () { var abrir = p.hidden; pmCerrar(); if (abrir) { p.hidden = false; b.setAttribute('aria-expanded', 'true'); p.classList.toggle('der', w.getBoundingClientRect().left + p.offsetWidth + 10 > document.documentElement.clientWidth); w.querySelector('.ms-q').focus(); } };
      w.querySelector('.ms-q').oninput = function () { pmBuscar(w); };
      w.querySelector('.ms-x').onclick = function () { F[k] = []; opciones(); resto(); };
      w.querySelector('.ms-o').onchange = function (e) { var v = e.target.value; F[k] = sel(k).filter(function (x) { return x !== v; }); if (e.target.checked) F[k].push(v); opciones(k); resto(); };
    });
    $('sgL').onclick = function () { F = {}; q = ''; $('sgQ').value = ''; opciones(); resto(); };
  }
  function grupo(f) {
    if (vista === 'uo') return [f.uo || 'Sin unidad', ''];
    if (vista === 'gen') return [f.v.ge[0], ''];
    if (vista === 'fu') return [f.v.fu[0], ''];
    if (vista === 'py') return [f.pp || 'Sin producto o proyecto', ''];
    if (vista === 'rv') return f.x.t === 'rec' ? [f.x.rv, ''] : f.x.t === 'comp' ? ['CCP compartido por varios recursos', 'El SIAF da un solo monto por CCP y partida'] : ['Sin identificar', 'CCP que no se registró en el portal'];
    if (vista === 'aei') { var n = (D.aeis || {})[f.aei]; return [f.aei || 'Sin AEI', n || (f.aei ? 'No figura en el PEI' : '')]; }
    var a = f.aos; return [sfn(f) + (a ? ' · ' + a.map(function (x) { return x[1]; }).join(' / ') : ' · ' + capi(lim(f.fin))), f.uo + (a ? '' : ' · sin actividad en el POI ' + YS[0]) + (f.pp && f.tipo === 'Inversiones' ? ' · ' + f.pp.split('.')[0] : '')];
  }
  function capi(s) { s = String(s || '').toLowerCase(); return s.charAt(0).toUpperCase() + s.slice(1); }
  function celdas(t) {
    var c = function (v) { return '<td class="num">' + v + '</td>'; }, no = t.nd && t.nd === t.n, e = function (k) { return c(no ? '—' : fmt(t[k])); }, s = t.nd || t.ns, B = mesOn() ? t.prg : t.pim;
    return c(t.ns && t.ns === t.n ? '—' : fmt(t.pim)) + e('cert') + c(s ? '—' : fmt(t.pim - t.cert)) + e('comp') + e('dev') + e('gir') + c(s ? '—' : fmt(mesOn() ? t.prg : t.pim - t.dev)) +
      (s ? c('—') : '<td><div class="av"><span class="num">' + pct(t.dev, B) + '</span><div class="bar"><i style="width:' + (B ? Math.max(0, Math.min(100, 100 * t.dev / B)) : 0) + '%"></i></div></div></td>');
  }
  function agrupa(l) {
    var ix = {}, g = [];
    l.forEach(function (f) { var k = grupo(f), id = k[0] + '|' + (vista === 'sf' ? f.sf : ''); if (!ix[id]) { ix[id] = { id: id, n: k, f: [] }; g.push(ix[id]); } ix[id].f.push(f); });
    g.forEach(function (x) { x.t = tot(x.f); });
    return g.sort(vista === 'gen' || vista === 'aei' || vista === 'fu' ? function (a, b) { return a.id < b.id ? -1 : 1; } : function (a, b) { return (a.t.ns > 0) - (b.t.ns > 0) || b.t.pim - a.t.pim; });
  }
  function llave(f) { return f.sf + '|' + f.rb + '|' + f.cl; }
  function deRec(f) { return RX[llave(f)] || []; }
  function nomRec(x) { return (x.ta ? x.ta + '. ' : '') + (x.nom || '') + (x.con && x.con !== x.nom ? ' · ' + x.con : ''); }
  function notaRec(x) {
    var c = (x.ccps || []).join(', ');
    if (x.t === 'comp') return 'Cubre ' + x.id + '. El SIAF da un solo monto por CCP y partida: no se reparte.';
    if (x.t === 'sin') return 'CCP que no se registró en una certificación del portal' + (x.dev || x.cert ? '' : ', o ajustes');
    return (x.id || '') + ' · certificado en el portal S/ ' + fmt(x.cp) + (c ? ' · CCP ' + c : '') + (x.modo === 'unico' ? ' · único recurso de la partida' : x.modo === 'ccp' ? ' · identificado por CCP' : (c ? ' · su ejecución está en un CCP compartido o por ubicar' : ' · sin CCP registrado'));
  }
  function recursos(f) {
    if (!D.recursos) return '<tr class="sg-r"><td class="l" colspan="9">El detalle por recurso empieza en ' + YS[0] + ': el portal no tiene los recursos del POI ' + D.anio + '.</td></tr>';
    if (!R) return '<tr class="sg-r"><td class="l" colspan="9">' + esc(pide === 'error' ? 'No se pudo cargar el detalle por recurso. Vuelve a abrir la partida.' : 'Cargando los recursos…') + '</td></tr>';
    var l = f.rows || deRec(f); if (!l.length) return '<tr class="sg-r"><td class="l" colspan="9">Sin recursos ni ejecución en esta partida.</td></tr>';
    var mo = mesOn();
    return (mo ? '<tr class="sg-r"><td class="l" colspan="9">El SIAF no da el devengado ni el girado de cada recurso por mes: quita el filtro de mes para verlos acumulados.</td></tr>' : '') + l.map(function (x) {
      var sd = x.t === 'rec' && !x.modo, n = x.t === 'rec' ? nomRec(x) : x.t === 'comp' ? 'CCP ' + (x.ccps || []).join(', ') + ' · compartido por varios recursos' : 'Sin identificar';
      return '<tr class="sg-r"><td class="l">' + (x.t === 'rec' ? esc(n) : '<b>' + esc(n) + '</b>') + '<div class="uo">' + esc(notaRec(x)) + '</div>' + ((x.no || []).length ? '<span class="chip warn">CCP ' + esc(x.no.join(', ')) + ' no está en el SIAF para esta partida</span>' : '') + '</td>' +
        '<td class="num">' + (x.t === 'rec' ? fmt(x.prg) : '—') + '</td>' + ['cert', '', 'comp', 'dev', 'gir'].map(function (k) { return '<td class="num">' + (sd || (!k && x.t !== 'rec') || (mo && (k === 'dev' || k === 'gir')) ? '—' : fmt(k ? x[k] : x.prg - x.cert)) + '</td>'; }).join('') +
        (x.t === 'rec' && !sd && !mo ? '<td class="num">' + fmt(x.prg - x.dev) + '</td><td class="num">' + pct(x.dev, x.prg) + '</td>' : '<td class="num">—</td><td class="num">—</td>') + '</tr>';
    }).join('');
  }
  function traeRec(cb) {
    if (R || !D.recursos) return cb();
    if (pide === 'si') return; pide = 'si'; var k = clave;
    api('segRecursos').then(function (j) { if (k !== clave) return; if (j.ok) { R = j.filas; pide = null; preparaRec(); } else pide = 'error'; opciones(); cb(); }).catch(function () { if (k === clave) { pide = 'error'; opciones(); cb(); } });
  }
  function tabla(l) {
    if (!l.length) return '<p class="empty">Ninguna partida coincide con los filtros.</p>';
    var T = tot(l), rv = vista === 'rv', pg = rv || porRec(), mm = mesOn() ? '<br>' + mesTxt() : '';
    if (rv) { if (!R) return '<p class="empty">' + (pide === 'error' ? 'No se pudo cargar el detalle por recurso.' : 'Cargando los recursos…') + '</p>'; l = lineas(l); T.pim = tot(l).pim; }
    return '<div class="tw"><table class="pnl"><thead><tr><th class="l">' + { uo: 'Unidad', sf: 'Sec_func y actividad', gen: 'Genérica', aei: 'Acción estratégica', py: 'Producto o proyecto', fu: 'Fuente de financiamiento', rv: 'Recurso' }[vista] + '</th><th>' + (pg ? 'Programado' : 'PIM') + '</th><th>Certificado</th><th>' + (pg ? 'Programado' : 'PIM') + '<br>por certificar</th><th>Compromiso</th><th>Devengado' + mm + '</th><th>Girado' + mm + '</th><th>' + (mm ? 'Programado' + mm : 'Saldo por<br>devengar') + '</th><th>Avance<br>(dev. / ' + (pg || mm ? 'prog.' : 'PIM') + ')</th></tr></thead><tbody>' +
      agrupa(l).map(function (g) {
        var ab = abiertos[vista + g.id];
        return '<tr data-g="' + esc(g.id) + '"><td class="l"><button class="sg-b" type="button" aria-expanded="' + !!ab + '">' + (ab ? '▾ ' : '▸ ') + '<b>' + esc(g.n[0]) + '</b></button><div class="uo">' + esc((g.n[1] ? g.n[1] + ' · ' : '') + g.f.length + (rv ? (g.f.length === 1 ? ' registro' : ' registros') : g.f.length === 1 ? ' partida' : ' partidas')) + '</div></td>' + celdas(g.t) + '</tr>' +
          (ab ? g.f.slice().sort(function (a, b) { return b.pim - a.pim; }).map(function (f) {
            if (rv) return '<tr class="sg-h"><td class="l">' + esc(f.cl) + ' ' + esc(capi(f.det)) + '<div class="uo">Sec_func ' + esc(sfn(f)) + ' · ' + esc(RB[f.rb] || 'Rubro ' + f.rb) + ' · ' + esc(f.uo || '') + ' · ' + esc((f.x.t === 'comp' ? 'CCP ' + (f.x.ccps || []).join(', ') + '. ' : '') + notaRec(f.x)) + '</div></td>' + celdas(tot([f])) + '</tr>';
            var pa = abiertos['p' + llave(f)]; return '<tr class="sg-h sg-k" data-p="' + esc(llave(f)) + '"><td class="l"><button class="sg-b" type="button" aria-expanded="' + !!pa + '">' + (pa ? '▾ ' : '▸ ') + esc(f.cl) + ' ' + esc(capi(f.det)) + '</button><div class="uo">Sec_func ' + esc(sfn(f)) + ' · ' + esc(RB[f.rb] || 'Rubro ' + f.rb) + (vista === 'uo' ? '' : ' · ' + esc(f.uo || '')) + (f.sinSiaf ? ' · programado en el POI, sin PIM en el SIAF' : '') + '</div></td>' + celdas(tot([f])) + '</tr>' + (pa ? recursos(f) : '');
          }).join('') : '');
      }).join('') + '</tbody><tfoot><tr><td class="l">Total</td>' + celdas(T) + '</tr></tfoot></table></div>';
  }
  function meses(l) {
    var p = [], d = [], i;
    for (i = 0; i < 12; i++) { p.push(l.reduce(function (x, f) { return x + Number((f.prg || [])[i] || 0); }, 0)); d.push(l.reduce(function (x, f) { return x + Number((f.dev || [])[i] || 0); }, 0)); }
    var mx = Math.max.apply(null, p.concat(d, [1])), mc = +String(D.corte).slice(5, 7) - 1;
    function txt(k) { return MES[k] + ' ' + D.anio + (k === mc ? ' (hasta el corte)' : '') + ': devengado S/ ' + fmt(d[k]) + ' de S/ ' + fmt(p[k]) + ' programados' + (p[k] > 0 ? ' (' + pct(d[k], p[k]) + ')' : ''); }
    var ac = { p: sum(p.slice(0, mc + 1)), d: sum(d.slice(0, mc + 1)) };
    return { t: txt, ac: ac, mc: mc, h: '<h3>Programado y devengado por mes</h3><div class="sg-l"><span><i class="sg-p"></i>Programado en el POI ' + D.anio + '</span><span><i class="sg-d"></i>Devengado en el SIAF</span></div><div class="sg-c">' +
      p.map(function (x, k) { return '<div' + (mesOn() && ms().indexOf(k) < 0 ? ' style="opacity:.3"' : '') + ' tabindex="0" role="img" data-m="' + k + '" title="' + esc(txt(k)) + '" aria-label="' + esc(txt(k)) + '"><i class="sg-p" style="height:' + Math.max(0, 100 * x / mx) + '%"></i><i class="sg-d" style="height:' + Math.max(0, 100 * d[k] / mx) + '%"></i></div>'; }).join('') +
      '</div><div class="sg-x">' + MES.map(function (m) { return '<span>' + m + '</span>'; }).join('') + '</div><p class="sg-n" id="sgN">' + esc(txt(mc)) + '</p>' };
  }
  function resto() {
    var l = filas(), t = tot(l), pr = porRec(), m = meses(l), P = pr ? 'programado' : 'PIM', nd = t.nd && t.nd === t.n;
    if (pr) m.h = '<p class="sub">Al filtrar por tarea o recurso se compara con lo programado de esos recursos; el SIAF no da el avance mensual por recurso.' + (t.nd ? ' <b>' + t.nd + ' de ' + t.n + (t.n === 1 ? ' recurso' : ' recursos') + ' sin ejecución identificada</b>: falta su N° de CCP o comparten uno, por eso no se calculan saldos ni avance.' : '') + '</p>';
    function k(n, v, s, x, no) { return '<div class="kpi' + (x ? ' k-prio' : '') + '"><div class="l">' + n + '</div><div class="v num">' + (no ? '—' : 'S/ ' + fmt(v)) + '</div><div class="s">' + (no ? 'Sin identificar' : s) + '</div></div>'; }
    function del(a, b, n) { return t.nd ? 'de los recursos identificados' : pct(a, b) + ' del ' + n; }
    $('sgR').innerHTML = '<div class="kpis">' + k(pr ? 'Programado ' + D.anio : 'PIM ' + D.anio, t.pim, l.length + (l.length === 1 ? ' partida' : ' partidas')) + k('Certificado', t.cert, del(t.cert, t.pim, P), 0, nd) + k((pr ? 'Programado' : 'PIM') + ' por certificar', t.pim - t.cert, del(t.pim - t.cert, t.pim, P), 0, t.nd) + k('Compromiso anual', t.comp, del(t.comp, t.pim, P), 0, nd) +
      k('Devengado' + (mesOn() ? ' · ' + mesTxt() : ''), t.dev, mesOn() ? pct(t.dev, t.prg) + ' de lo programado (S/ ' + fmt(t.prg) + ')' : del(t.dev, t.pim, P) + (pr ? '' : ' · ' + pct(m.ac.d, m.ac.p) + ' de lo programado a ' + MES[m.mc]), 1, nd) + k('Girado' + (mesOn() ? ' · ' + mesTxt() : ''), t.gir, pct(t.gir, t.dev) + ' del devengado', 0, nd) + '</div>' + m.h + '<div id="sgT">' + tabla(l) + '</div>';
    $('sgR').querySelectorAll('[data-m]').forEach(function (b) { b.onmouseenter = b.onfocus = function () { $('sgN').textContent = m.t(+b.dataset.m); }; });
    $('sgR').querySelectorAll('tr[data-p]').forEach(function (r) { r.onclick = function () {
      var id = 'p' + r.dataset.p; abiertos[id] = !abiertos[id]; if (pide === 'error') pide = null; resto();
      var x = [].filter.call($('sgR').querySelectorAll('tr[data-p]'), function (y) { return y.dataset.p === r.dataset.p; })[0]; if (x) x.querySelector('button').focus({ preventScroll: true });
      if (abiertos[id]) traeRec(resto);
    }; });
    $('sgR').querySelectorAll('tr[data-g]').forEach(function (r) { r.onclick = function () { var id = vista + r.dataset.g; abiertos[id] = !abiertos[id]; resto(); var x = [].filter.call($('sgR').querySelectorAll('tr[data-g]'), function (y) { return y.dataset.g === r.dataset.g; })[0]; if (x) x.querySelector('button').focus({ preventScroll: true }); }; });
  }
  function excel() {
    traeRec(function () { if (D.recursos && !R) { alert('No se pudo cargar el detalle por recurso. Intenta otra vez.'); return; } cargarXlsx(function () {
      var mm = mesOn() ? ' (' + mesTxt() + ')' : '', A = [['Ejecución del POI con el SIAF ' + D.anio + (D.simulado ? ' (DATOS SIMULADOS)' : '') + ' · corte ' + corte()], [], ['Unidad', 'Sec_func', 'Actividad del POI ' + YS[0], 'Finalidad SIAF', 'Producto o proyecto', 'Tipo', 'AEI', 'Rubro', 'Clasificador', 'Detalle', porRec() ? 'Programado' : 'PIM', 'Certificado', (porRec() ? 'Programado' : 'PIM') + ' por certificar', 'Compromiso anual', 'Devengado' + mm, 'Girado' + mm, mm ? 'Programado' + mm : 'Saldo por devengar'].concat(ms().map(function (i) { return 'Prog. ' + MES[i]; }), ms().map(function (i) { return 'Dev. ' + MES[i]; }))];
      var N = function (a) { return ms().map(function (i) { return Number((a || [])[i] || 0); }); };
      filas().forEach(function (f) { var t = tot([f]); A.push([f.uo, sfn(f), (f.aos || []).map(function (x) { return x[1]; }).join(' / '), f.fin, f.pp, f.tipo, f.aei, f.rb, f.cl, f.det, t.pim].concat(t.nd && t.nd === t.n ? ['', '', '', '', '', ''] : [t.cert, t.nd ? '' : t.pim - t.cert, t.comp, t.dev, t.gir, t.nd ? '' : mm ? t.prg : t.pim - t.dev], porRec() && !f.prg ? [] : N(f.prg).concat(N(f.dev)))); });
      var wb = XLSX.utils.book_new(), ws = XLSX.utils.aoa_to_sheet(A), R1 = XLSX.utils.encode_cell;
      for (var r = 3; r < A.length; r++) for (var c = 10; c < A[2].length; c++) { var cx = ws[R1({ r: r, c: c })]; if (cx && cx.t === 'n') cx.z = '#,##0.00'; }
      ws['!cols'] = A[2].map(function (x, i) { return { wch: i === 2 || i === 3 || i === 4 || i === 9 ? 40 : 14 }; }); ws['!autofilter'] = { ref: 'A3:' + R1({ r: A.length - 1, c: A[2].length - 1 }) };
      XLSX.utils.book_append_sheet(wb, ws, 'Por partida');
      if (R) {
        var B = [['Ejecución por recurso del PA 3 · SIAF ' + D.anio + (D.simulado ? ' (DATOS SIMULADOS)' : '') + ' · corte ' + corte()], ['Certificado, compromiso, devengado y girado son del SIAF. ' + (mm ? 'Son acumulados del año: el filtro de mes no aplica por recurso.' : 'Suman lo mismo que la hoja Por partida.')], ['Unidad', 'Sec_func', 'Rubro', 'Clasificador', 'Fila', 'Código', 'Recurso', 'N° CCP', 'Cómo se identificó', 'Programado', 'Certificado en el portal', 'Certificado', 'Compromiso anual', 'Devengado', 'Girado', 'CCP que no está en el SIAF']];
        filas().forEach(function (f) { (f.rows || deRec(f)).forEach(function (x) { B.push([f.uo, sfn(f), f.rb, f.cl, { rec: 'Recurso', comp: 'CCP compartido', sin: 'Sin identificar' }[x.t], x.id || '', x.t === 'rec' ? nomRec(x) : '', (x.ccps || []).join(', '), { unico: 'Único recurso de la partida', ccp: 'Por N° de CCP' }[x.modo] || '', x.prg, x.cp].concat(x.t === 'rec' && !x.modo ? ['', '', '', ''] : [x.cert, x.comp, x.dev, x.gir], [(x.no || []).join(', ')])); }); });
        var wr = XLSX.utils.aoa_to_sheet(B); for (r = 3; r < B.length; r++) for (c = 9; c < 15; c++) { var ce = wr[R1({ r: r, c: c })]; if (ce && ce.t === 'n') ce.z = '#,##0.00'; }
        wr['!cols'] = B[2].map(function (x, i) { return { wch: i === 6 ? 50 : i === 8 ? 26 : 15 }; }); wr['!autofilter'] = { ref: 'A3:' + R1({ r: B.length - 1, c: 15 }) }; XLSX.utils.book_append_sheet(wb, wr, 'Por recurso');
      }
      XLSX.writeFile(wb, 'Ejecucion_SIAF_' + D.anio + (D.simulado ? '_SIMULADO' : '') + (S.cc ? '_' + S.cc : '') + '.xlsx');
    }); });
  }
  function corte() { return new Date(D.corte).toLocaleString('es-PE', { timeZone: 'America/Lima', day: '2-digit', month: '2-digit', year: 'numeric', hour: '2-digit', minute: '2-digit', hour12: false }); }
  function pinta() {
    var c = $('tSeg').firstElementChild, ini = '<h2>Ejecución del POI' + (S.cc ? ' · ' + esc(S.cc) : '') + '</h2>';
    if (!D) { c.innerHTML = ini + '<p class="empty">Cargando la ejecución del SIAF…</p>'; return; }
    if (D.error) { c.innerHTML = ini + '<p class="msg bad">' + esc(D.error) + '</p>'; return; }
    if (!D.filas.length) { c.innerHTML = ini + '<p class="empty">Todavía no hay ejecución del SIAF para ' + (S.cc ? 'esta unidad' : 'este periodo') + '.</p>'; return; }
    c.innerHTML = ini + '<p class="sub">Ejecución presupuestal del SIAF ' + D.anio + ', corte ' + corte() + '. Se une con el POI por sec_func, rubro y clasificador.' + (D.anio < +YS[0] ? ' Es una prueba con datos ' + D.anio + ': lo programado sale del POI ' + D.anio + ' de la base del SIAF.' : '') + '</p>' +
      (D.simulado ? '<p class="msg bad">Datos simulados: la ejecución ' + D.anio + ' es inventada, solo para probar el detalle por recurso.</p>' : '') +
      ((D.anios || []).length > 1 ? '<div class="pnl-f">' + D.anios.map(function (x) { return '<button type="button" data-sy="' + x[0] + '" class="' + (x[0] === D.anio ? 'on' : '') + '" aria-pressed="' + (x[0] === D.anio) + '">SIAF ' + x[0] + (x[1] ? ' (simulado)' : '') + '</button>'; }).join('') + '</div>' : '') +
      filtrosHtml() + '<div class="pnl-f">' + V.filter(function (v) { return D.recursos || v[0] !== 'rv'; }).map(function (v) { return '<button type="button" data-v="' + v[0] + '">' + v[1] + '</button>'; }).join('') + '</div>' +
      '<div class="pnl-f"><input id="sgQ" type="search" placeholder="Buscar sec_func, partida o proyecto" aria-label="Buscar en la ejecución"><button type="button" id="sgX">Descargar Excel</button></div><div id="sgR"></div>';
    function marca() { c.querySelectorAll('[data-v]').forEach(function (b) { b.classList.toggle('on', b.dataset.v === vista); b.setAttribute('aria-pressed', b.dataset.v === vista); }); }
    c.querySelectorAll('[data-v]').forEach(function (b) { b.onclick = function () { vista = b.dataset.v; opciones(); marca(); resto(); }; });
    c.querySelectorAll('[data-sy]').forEach(function (b) { b.onclick = function () { anio = b.dataset.sy; abre(); }; });
    $('sgQ').value = q; $('sgQ').oninput = function () { q = this.value; opciones(); resto(); }; $('sgX').onclick = excel;
    if ((S.cc && vista === 'uo') || (vista === 'rv' && !D.recursos)) vista = S.cc ? 'sf' : 'uo';
    enlazaFiltros(); opciones(); marca(); resto(); if (D.recursos) traeRec(resto);
  }
  function abre() {
    var k = (S.cc || '') + '|' + (S.per || '') + '|' + S.token + '|' + anio; if (k === clave && D && !D.error) return;
    if (clave && clave.split('|')[0] !== (S.cc || '')) { F = {}; q = ''; }
    clave = k; D = null; R = null; RX = {}; pide = null; abiertos = {}; pinta();
    api('seguimiento', { anio: anio }).then(function (j) { if (k !== clave) return; D = j.ok ? j : { error: j.error || 'No se pudo cargar.' }; if (j.ok) { prepara(); if (!j.recursos) { F.ta = []; F.rv = []; } } pinta(); }).catch(function () { if (k === clave) { D = { error: 'Sin conexión.' }; pinta(); } });
  }
  // Menú: la pestaña con el SIAF pasa a llamarse Ejecución; después van Seguimiento (formatos de la UP) y Reportes
  function pestana(k, id, nombre, html) {
    var ult = document.querySelector('nav button:last-of-type'), b = document.createElement('button'), d = document.createElement('div');
    b.dataset.t = k; b.textContent = nombre; ult.after(b);
    d.id = id; d.className = 'hidden'; d.innerHTML = html; $('tSeg').parentNode.appendChild(d); TABS.push([k, id]);
    b.onclick = function () {
      document.querySelectorAll('nav button').forEach(function (x) { x.classList.toggle('on', x === b); });
      TABS.forEach(function (t) { $(t[1]).classList.toggle('hidden', t[0] !== k); });
      $('tHist').classList.add('hidden'); $('bHist').setAttribute('aria-pressed', 'false');
    };
  }
  var bEje = document.querySelector('nav button[data-t="seg"]');
  bEje.textContent = 'Ejecución'; bEje.addEventListener('click', abre);
  pestana('sgm', 'tSgm', 'Seguimiento', $('tSeg').innerHTML);
  // Reportes: botones de descarga por grupo. Para agregar uno: [título, qué contiene, texto del botón, función, solo OPP]
  function repPoi(armar, btn) {
    // Todo lo programado de la unidad (o de todas), sin los filtros de Programación
    btn.disabled = true; var fin = function (e) { btn.disabled = false; aviso(e ? 'No se pudo generar: ' + (e.message || e) : '', e); };
    aviso('Preparando el Excel…');
    pmCargar().then(function (d) {
      var rs = d.pd.h.filter(function (o) { return o.rec && (!S.cc || o.uo === S.cc); });
      if (!rs.length) throw new Error('no hay recursos programados.');
      cargarExcelJS(function () { Promise.resolve().then(function () { return armar(rs); }).then(function () { fin(); }, fin); });
      setTimeout(function () { if (!window.ExcelJS) fin(new Error('revisa tu conexión.')); }, 20000);
    }).catch(fin);
  }
  function aviso(x, mal) { var m = $('tRep').querySelector('[role="status"]'); m.className = 'msg' + (mal ? ' bad' : ''); m.textContent = x; }
  // Las descargas de la pestaña CMN escriben su avance en #repMsg: se les presta el de esta pestaña
  function presta(f) { return function () { document.querySelectorAll('#repMsg').forEach(function (e) { e.removeAttribute('id'); }); $('tRep').querySelector('[role="status"]').id = 'repMsg'; aviso(''); f(); }; }
  function repEje(btn) {
    btn.disabled = true; aviso('Preparando la ejecución…'); abre(); var n = 0, h = setInterval(function () {
      if (!D && ++n < 150) return;
      clearInterval(h); btn.disabled = false;
      if (!D || D.error) return aviso((D && D.error) || 'Sin conexión.', true);
      if (!D.filas.length) return aviso('Todavía no hay ejecución del SIAF para descargar.', true);
      aviso(''); excel();
    }, 200);
  }
  function repPlan() { if (!(S.data.plan || []).length) return aviso('No hay intervenciones del Plan de gestión vinculadas.', true); aviso(''); cargarXlsx(function () { var x = S.planQ; S.planQ = ''; pintarPlan(); $('bPlanX').click(); S.planQ = x; pintarPlan(); }); }
  var REP = [
    ['Reportes del POI', [
      ['Actividades, tareas y recursos', 'Una fila por recurso del PA 3, con su actividad, tarea, clasificador y programación mensual.', 'Descargar Excel', function (b) { repPoi(xlsActividades, b); }, true],
      ['Programación financiera mensual', 'Una fila por meta, rubro y clasificador, con los doce meses.', 'Descargar Excel', function (b) { repPoi(xlsProgramacion, b); }, true],
      ['Ejecución del POI con el SIAF', 'PIM, certificado, por certificar, compromiso, devengado y girado por partida. Usa el año y los filtros elegidos en la pestaña Ejecución.', 'Descargar Excel', repEje],
      ['Plan de gestión', 'Intervenciones del Plan de gestión con la acción del POI que las ejecuta, su meta y su presupuesto.', 'Descargar Excel', repPlan],
      ['Base completa del POI', 'Todas las tablas del portal, de todas las unidades, en un solo Excel.', 'Descargar Excel', function () { aviso(''); $('bExp').click(); }, true]]],
    ['Formatos CEPLAN y CMN', [
      ['Anexo B-4 · POI Multianual', 'Programación física y de costeo de los tres años, por OEI y AEI.', 'Descargar Excel', presta(descargarB4)],
      ['Contenido mínimo del POI (tabla 10)', 'Presentación y programación por genérica, fuente, rubro y centro de costo.', 'Descargar Excel', presta(descargarT10)],
      ['Matriz del PEI (anexo B-3)', 'OEI y AEI con sus indicadores y las actividades del POI que contribuyen.', 'Descargar Excel', presta(descargarB3)],
      ['CMN del POI', 'Bienes y servicios del PA 3 con código de ítem, para Abastecimiento.', 'Descargar Excel', presta(descargarCmnPoi)]]],
    ['Presentaciones', []],
    ['Otros reportes', []]];
  function pintaRep() {
    var opp = S.sesion && S.sesion.rol === 'OPP';
    $('tRep').innerHTML = '<div class="panel"><h2>Reportes' + (S.cc ? ' · ' + esc(S.cc) : '') + '</h2><p class="sub">Descargas ' + (S.cc ? 'de ' + esc(S.cc) : 'de todas las unidades orgánicas') + ', con lo último guardado en el portal.</p><span class="msg" role="status"></span>' +
      REP.map(function (g, i) {
        return '<h3>' + g[0] + '</h3>' + (g[1].length ? '<div class="rep">' + g[1].map(function (r, k) { return r[4] && !opp ? '' : '<div><b>' + r[0] + '</b><span>' + r[1] + '</span><button class="btn sec sm" type="button" data-r="' + i + '.' + k + '" aria-label="' + r[2] + ': ' + r[0] + '">' + r[2] + '</button></div>'; }).join('') + '</div>' : '<p class="empty">Por definir.</p>');
      }).join('') + '</div>';
    $('tRep').querySelectorAll('[data-r]').forEach(function (b) { var x = b.dataset.r.split('.'); b.onclick = function () { REP[x[0]][1][x[1]][3](b); }; });
  }
  pestana('rep', 'tRep', 'Reportes', '');
  document.querySelector('nav button[data-t="rep"]').addEventListener('click', pintaRep);
  var b0 = pintarBandeja; pintarBandeja = function () { b0.apply(this, arguments); if (!$('tSeg').classList.contains('hidden')) abre(); if (!$('tRep').classList.contains('hidden')) pintaRep(); };
})();
