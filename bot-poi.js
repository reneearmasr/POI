/* Bot guía del POI: un acompañante con brazos que camina hasta el control y lo señala.
   Solo orienta: no escribe datos y no envía ni aprueba nada. De la base solo lee «Alertas de hoy», con POIAlertas.traer.
   Los textos de los temas salen de GuiaPOI (index.html); aquí están los recorridos «Completar mi programación»
   y «Seguimiento físico», y lo pendiente de cada perfil, que se lee de «Alertas de hoy» y del panel por centro ya cargados en el portal.
   Para quitarlo, basta borrar sus dos líneas de index.html (bot-poi.css y bot-poi.js). */
'use strict';
var BotPOI = (() => {
  const W = 92, H = 120, CLAVE = 'botPoi';
  const MS = window.matchMedia?.('(prefers-reduced-motion: reduce)') || {matches: true}; // sin esa consulta, no se anima
  const el = (t, c, h) => { const x = document.createElement(t); if (c) x.className = c; if (h) x.innerHTML = h; return x; };
  const ve = x => !!x && x.getClientRects().length > 0;
  const uno = (s, r) => [...(r || document).querySelectorAll(s)].find(x => ve(x) && !caja?.contains(x)) || null;
  const anio = x => GuiaPOI.texto(x);
  let caja, yo, globo, brazos, chico, token = '', datos = null;
  let modo = 'menu', guia = '', n = 0, clave = '', meta = null, saltar = {}, visto = {}, elogio = '', bus = '', hechas = -1;
  let pos = {x: document.documentElement.clientWidth - 120, y: innerHeight - 140}, fin = {...pos}, lado = 'i', mano = null, raf = 0, paso = 0, lugar = null;

  // ---------- Recorrido «Completar mi programación»: se vuelve a calcular con lo que hay en pantalla ----------
  const editable = () => typeof regEditable === 'function' && regEditable() && S.periodo?.estado !== 'CERRADO';
  const incompletas = () => { try { return aosVis().filter(a => !estadoAo(a).ok); } catch { return []; } };
  const falta = e => [!e.ficha && 'la ficha (PA 1)', !e.fisica && 'la meta física (PA 2)', !e.cuadra && 'el cuadre con el techo (PA 3)', !e.cmn && 'el cuadre con el CMN'].filter(Boolean);
  const unir = l => l.length < 2 ? l.join('') : l.slice(0, -1).join(', ') + ' y ' + l[l.length - 1];
  const abrir = (d, que) => ({id: 'abre' + que, x: d.querySelector('summary'), t: 'Abre la sección <b>' + que + '</b>.', hacer: ['Ábrela por mí', () => { d.open = true; }]});
  // Metas del PA 2 escritas pero sin guardar: al guardar, el portal trae de nuevo las tareas de la meta con otra llave
  let trab = null;
  const porGuardar = id => tareasDe(id).some(t => !t.id || (trab && trab.id === id && trab.d === S.data && trab.k.has(t.k)));
  const porCompletar = () => aosVis().filter(a => !estadoAo(a).ok || porGuardar(a.id_ao));
  function pasoPa2(a, box, P) {
    const d = box.querySelector('details.pa2d'); if (!d.open) return P(abrir(d, 'PA 2 · Programación física'));
    const b = $('pa2-' + a.id_ao), lote = uno('.lote', b), foco = document.activeElement;
    if (lote?.querySelector('.l-n')) return P({id: 'lote', x: uno('.l-go:not([disabled])', lote) || lote.querySelector('.l-n'), t: 'Escribe el nombre y las metas de cada mes; también puedes pegarlas desde Excel. Al terminar, usa el botón <b>' + esc(lote.querySelector('.l-go')?.textContent || 'Agregar') + '</b>.', v: ['Escribe el nombre y las metas de cada mes; también puedes pegarlas desde Excel. Al terminar, presiona el botón para agregarlas.']});
    const ts = tareasDe(a.id_ao), altas = ts.filter(t => t.codigo.indexOf('.') < 0), fila = t => b.querySelector('.pm2 tr[data-k="' + t.k + '"]');
    if (!ts.length) return P({id: 'tareas', x: uno('.addT', b), t: 'Presiona <b>+ Tarea</b> para registrar una tarea con su meta. Con <b>+ Varias</b> agregas varias a la vez.', v: ['Presiona + Tarea para registrar una tarea con su meta.', 'Con + Varias agregas varias a la vez.']});
    if (!trab || trab.id !== a.id_ao || trab.d !== S.data || !porGuardar(a.id_ao)) trab = {id: a.id_ao, d: S.data, k: new Set()};
    ts.forEach(t => trab.k.add(t.k));
    const nom = ts.map(t => fila(t)?.querySelector('.t-nom')).find(i => i && (!i.value.trim() || i === foco));
    if (nom) return P({id: 'nom', x: nom, t: 'Escribe el <b>nombre de la tarea</b>. Empieza con lo que se hace: «Elaboración de…», «Supervisión de…».'});
    const rep = altas.filter(t => t.repr), y = YS[0];
    if (!rep.length) return P({id: 'rep', x: fila(altas[0])?.querySelector('.t-rep'), t: 'Marca <b>Repr.</b> en la tarea que mide la meta de la actividad. Así su meta suma.', v: ['Marca la casilla Representativa en la tarea que mide la meta de la actividad. Así su meta suma.']});
    if (S.anio[a.id_ao] && S.anio[a.id_ao] !== y) return P({id: 'anio', x: uno('.yrs-aoi button[data-y="' + y + '"]', d), t: 'Primero completa {Y}. Elige ese año aquí.'});
    if (!(reprAnio(a.id_ao, y) > 0) || (foco?.classList.contains('t-m') && b.contains(foco))) {
      const t = rep[0], f = fila(t); // si tiene acciones, sus meses se suman solos
      const m = (foco?.classList.contains('t-m') && b.contains(foco) ? foco : null) || f?.querySelector('.t-m:not([readonly])') || b.querySelector('.t-m:not([readonly])') || f;
      return P({id: 'meses', x: m, t: 'Pon la <b>meta de cada mes</b>. Los meses que dejes en blanco quedan en cero. Al terminar, haz clic fuera del cuadro.', v: ['Pon la meta de cada mes. Los meses que dejes en blanco quedan en cero.', 'Al terminar, haz clic fuera del cuadro.']});
    }
    const g = b.querySelector('.bSave'), mal = b.querySelector('.msg.bad')?.textContent;
    return P({id: 'guarda2' + !!mal, x: g, t: mal ? 'No se guardó. Lee el mensaje junto al botón, corrige y presiona <b>Guardar meta</b> otra vez.' : 'Revisa los datos y presiona <b>Guardar meta</b>.'});
  }
  function recorrido() {
    if ($('tProg').classList.contains('hidden')) {
      const b = uno('nav button[data-t="prog"]');
      return {id: 'ir', x: b || uno('#bMenuModulos'), t: 'Entra a <b>Programación</b>. Está en el menú.', hacer: ['Llévame', () => irTab('prog')]};
    }
    if (!editable()) return {id: 'cerrado', x: uno('#regBox .reg'), t: 'Tu registro no se puede modificar ahora. Aquí ves en qué estado está y qué dijo la OPP.', fin: true};
    const todas = porCompletar(), l = todas.filter(a => !saltar[a.id_ao]), a = l.find(x => porGuardar(x.id_ao)) || l[0];
    if (!a) {
      if (todas.length) return {id: 'pend', x: uno('#regBox .reg'), t: 'Revisamos todo. Quedan <b>' + todas.length + '</b> por completar y aquí figura qué falta. Puedes volver a empezar cuando quieras.', v: ['Revisamos todo. Todavía quedan actividades por completar. Aquí figura qué falta.'], fin: true};
      const reg = S.data.registro?.estado || 'EN REGISTRO';
      if (!unidad()) return {id: 'opp' + reg, x: uno('[data-rg="validar"]') || uno('#regBox .reg'), t: '<b>Las actividades de ' + esc(S.cc) + ' están completas.</b> ' + (reg === 'ENVIADO' ? 'El centro ya las envió. Revísalas y usa <b>Validar</b> u <b>Observar</b>; esa decisión es tuya.' : ['VALIDADO', 'CERRADO'].includes(reg) ? 'Su registro está ' + reg.toLowerCase() + '.' : 'Falta que el centro las envíe a la OPP.'), v: ['Las actividades de este centro están completas.', reg === 'ENVIADO' ? 'El centro ya las envió. Revísalas y usa Validar u Observar; esa decisión es tuya.' : reg === 'CERRADO' ? 'Su registro ya está cerrado.' : reg === 'VALIDADO' ? 'Su registro ya está validado.' : 'Falta que el centro las envíe a la OPP.'], fin: true, feliz: true};
      return {id: 'enviar', x: uno('[data-rg="enviar"]') || uno('#regBox .reg'), t: '<b>¡Todas tus actividades están completas!</b> Revísalas y, si estás conforme, presiona <b>Enviar a OPP para validación</b>. Ese paso lo das tú.', fin: true, feliz: true};
    }
    const e = estadoAo(a), luego = ['Dejar para después', () => { saltar[a.id_ao] = 1; }], fx = (S.data.aoi || []).find(x => x.codigo === a.aoi), box = $(fx ? 'aoi-' + a.aoi : 'ao-' + a.id_ao);
    const P = o => Object.assign({luego, sub: (fx?.nombre || a.nombre_ao || a.finalidad)}, o, {id: a.id_ao + o.id});
    if (!box) return P({id: 'nobox', x: null, t: 'No encuentro esta actividad en la pantalla. Recarga la página y vuelve a intentarlo.'});
    if (!visto[a.id_ao]) return P({id: 'hola', x: box?.querySelector('.aoi-h,.ao-h'), t: (l.length > 1 ? 'Tienes ' + l.length + ' actividades incompletas. Empecemos por esta' : 'Esta es la que falta') + ': necesita <b>' + unir(falta(e)) + '</b>.', v: [l.length > 1 ? 'Empecemos por esta actividad. Le falta:' : 'Solo queda esta actividad. Le falta:', ...falta(e)], hacer: ['Vamos', () => { visto[a.id_ao] = 1; }]});
    if (!fx) return P({id: 'sinaoi', x: box, t: 'Esta meta todavía no tiene ficha PA 1. Consulta con tu sectorista de Planeamiento.'});
    if (porGuardar(a.id_ao)) return pasoPa2(a, box, P);
    if (!e.ficha) {
      const d = box.querySelector('details.pa1d'); if (!d.open) return P(abrir(d, 'PA 1 · Ficha'));
      const c = [['.x-desc', 'Describe <b>qué hace</b> la actividad, en una o dos frases.'], ['.x-ind', 'Escribe el <b>indicador</b>: qué vas a medir. Por ejemplo, «Número de informes emitidos».'], ['.x-med', 'Indica el <b>medio de verificación</b>: el documento que prueba el avance. Por ejemplo, «Informe mensual».']]
        .find(([s]) => { const i = box.querySelector(s); return !i.value.trim() || i === document.activeElement; });
      if (c) return P({id: c[0], x: box.querySelector(c[0]), t: c[1] + ' Cuando termines, haz clic fuera del cuadro.'});
      return P({id: 'guarda1', x: box.querySelector('.bAoi'), t: 'La ficha está llena. Presiona <b>Guardar ficha PA 1</b>.'});
    }
    if (!e.fisica) return pasoPa2(a, box, P);
    if (!e.cuadra) {
      const d = box.querySelector('details.pa3d'); if (!d.open) return P(abrir(d, 'PA 3 · Programación financiera'));
      const dif = r2(partidasDe(a.id_ao).reduce((s, p) => s + Math.abs(progPartida(a.id_ao, p.llave, YS[0]) - apmP(p, YS[0])), 0));
      return P({id: 'cuadre', x: uno('#pa3-' + a.id_ao + ' table.cq') || d, t: 'Lo programado no coincide con el techo: hay <b>S/ ' + fmtS(dif) + '</b> de diferencia. Los montos de {Y} no se cambian aquí; se ajustan con una <b>nota de modificación</b>.', v: ['Lo programado no coincide con el techo. Aquí ves la diferencia.', 'Los montos de {Y} no se cambian aquí; se ajustan con una nota de modificación.'], hacer: ['Ver cómo', () => guiar('nota')]});
    }
    return P({id: 'cmn', x: uno('nav button[data-t="cmn"]'), t: 'Lo programado no coincide con el <b>CMN</b> del SIGA. En esta pestaña ves la diferencia; coordínala con Abastecimiento.', hacer: ['Llévame', () => irTab('cmn')]});
  }

  // ---------- Recorrido «Seguimiento físico» (SM1 y SM4): la unidad registra y envía; UPO revisa ----------
  const veSeg = () => !!S.data.sm && typeof POISeg !== 'undefined' && !!POISeg.estado && !!document.querySelector('nav button[data-t="sgm"]:not(.hidden)');
  const puedeSeg = () => veSeg() && (unidad() || ['ADMIN', 'SEC_UPO'].includes(rol()));
  const porHacer = l => unidad() ? l.filter(f => f.editar).sort((a, b) => devuelta(b) - devuelta(a)) : l.filter(f => f.validar);
  const devuelta = f => f.estado === 'OBSERVADO' || f.estado === 'EN_CORRECCION';
  function seguimiento() {
    const box = $('tSgm'), q = s => uno(s, box), vis = k => !!visto['sm' + k], ya = k => () => { visto['sm' + k] = 1; };
    if (box.classList.contains('hidden')) return {id: 'sm-ir', x: uno('nav button[data-t="sgm"]') || uno('#bMenuModulos'), t: 'Entra a <b>Seguimiento físico</b>. Está en el menú.', hacer: ['Llévame', () => irTab('sgm')]};
    if (typeof POISm2 !== 'undefined' && POISm2.activa()) return {id: 'sm-sm2', x: q('[data-sm-v=""]') || q('#s2Vol'), t: 'Estás en <b>Reprogramación</b>. Para registrar el avance, vuelve a la lista y presiona <b>Avance del mes</b>.'};
    const {mes, err, j, ficha: f} = POISeg.estado();
    if (err) return {id: 'sm-err', x: q('#smRe'), t: 'No se pudieron traer las fichas. Presiona <b>Reintentar</b>.'};
    if (!j || trayendo()) return {id: 'sm-esp', t: 'Estoy trayendo las fichas…'};
    const nom = m => esc(box.querySelector('#smMes option[value="' + m + '"]')?.textContent.toLowerCase() || 'ese mes');
    if (!f && !j.abierto) {
      if (j.mes_abierto && j.mes_abierto !== mes) return {id: 'sm-mes', x: q('#smMes'), t: 'El mes abierto es <b>' + nom(j.mes_abierto) + '</b>. Elígelo aquí.', v: ['El mes abierto es otro. Elígelo aquí.'], hacer: ['Elígelo por mí', () => { const s = $('smMes'); s.value = j.mes_abierto; s.onchange(); }]};
      if (admin()) return {id: 'sm-abre', x: q('#smAbre') || q('#smAviso'), t: 'El registro de <b>' + nom(mes) + '</b> está cerrado. Con este botón lo abres para <b>todas las unidades</b>. Esa decisión es tuya.', v: ['El registro de este mes está cerrado. Con este botón lo abres para todas las unidades. Esa decisión es tuya.'], fin: true};
      return {id: 'sm-cerrado', x: q('#smAviso'), t: 'La OPP todavía no abre el registro de ningún mes. Por ahora solo puedes consultar las fichas.', fin: true};
    }
    if (j.resumen) {
      const r = j.resumen.filter(x => x.rev > 0);
      if (!r.length) return {id: 'sm-nada', x: q('.sm-r'), t: 'Ningún centro tiene fichas por revisar en ' + nom(mes) + '. En este cuadro ves cuánto falta registrar.', v: ['Ningún centro tiene fichas por revisar este mes. En este cuadro ves cuánto falta registrar.'], fin: true};
      return {id: 'sm-cc' + r[0].cc + r.length, x: [...box.querySelectorAll('[data-sm-cc]')].find(b => b.dataset.smCc === r[0].cc), t: (r.length === 1 ? 'Un centro tiene' : r.length + ' centros tienen') + ' fichas por revisar. Empieza por <b>' + esc(r[0].cc) + '</b>: presiona <b>Ver fichas</b>.', v: ['Hay centros con fichas por revisar. Empieza por el que te señalo: presiona Ver fichas.']};
    }
    const todas = porHacer(j.fichas), l = todas.filter(x => !saltar['sm' + x.aoi]), cuenta = e => j.fichas.filter(x => e.includes(x.estado)).length;
    if (!f) {
      if (!j.fichas.length) return {id: 'sm-vacio', t: 'Este centro no tiene actividades.', fin: true};
      if (!l.length && todas.length) return {id: 'sm-pend' + todas.length, x: q('.sm-l'), t: 'Revisamos todo. Dejaste <b>' + todas.length + '</b> para después. Puedes volver a empezar cuando quieras.', v: ['Revisamos todo. Dejaste algunas fichas para después. Puedes volver a empezar cuando quieras.'], fin: true};
      if (!l.length) {
        const rev = cuenta(['REMITIDO', 'SUBSANADO']), sin = j.fichas.length - rev - cuenta(['VALIDADO']);
        if (unidad()) return {id: 'sm-listo' + rev, x: q('.sm-l'), t: '<b>¡Ya enviaste todas las fichas!</b> ' + (rev ? 'UPO tiene <b>' + rev + '</b> por revisar. Si observa alguna, volverá a aparecer aquí.' : 'UPO ya las validó todas.'), v: ['¡Ya enviaste todas las fichas!', rev ? 'La UPO tiene fichas por revisar. Si observa alguna, volverá a aparecer aquí.' : 'La UPO ya las validó todas.'], fin: true, feliz: true};
        return {id: 'sm-rev0' + rev + '|' + sin, x: q('.sm-l'), t: (rev ? 'Las fichas por revisar las enviaste tú: debe revisarlas otra persona.' : 'No hay fichas por revisar en ' + esc(S.cc) + '.') + (sin ? ' Falta que el centro envíe <b>' + sin + '</b>.' : ''), v: [rev ? 'Las fichas por revisar las enviaste tú: debe revisarlas otra cuenta.' : 'No hay fichas por revisar en este centro.', sin && 'Falta que el centro envíe algunas.'].filter(Boolean), fin: true};
      }
      const a = l[0], b = [...box.querySelectorAll('[data-sm-f]')].find(x => x.dataset.smF === a.aoi), sub = a.nodos[0].nom, luego = ['Dejar para después', () => { saltar['sm' + a.aoi] = 1; }];
      if (!b) return {id: 'sm-filtro', x: q('#smG'), t: 'El filtro oculta las fichas que faltan. Quítalo para verlas.', hacer: ['Quitar el filtro', () => { $('smG').value = ''; $('smG').onchange(); $('smQ').value = ''; $('smQ').oninput(); }]};
      return {id: 'sm-f' + a.aoi + a.estado, sub, luego, x: b, t: unidad() ? (devuelta(a) ? 'UPO <b>observó</b> esta ficha. Presiona <b>Registrar</b> para corregirla.' : (l.length > 1 ? 'Tienes <b>' + l.length + '</b> fichas de ' + nom(mes) + ' por enviar. Empecemos por esta' : 'Falta enviar esta ficha de ' + nom(mes)) + ': presiona <b>Registrar</b>.')
        : 'Hay <b>' + l.length + '</b> por revisar. Presiona <b>Revisar</b> para abrir esta.', v: [!unidad() ? 'Hay fichas por revisar. Presiona Revisar para abrir esta.' : devuelta(a) ? 'La UPO observó esta ficha. Presiona Registrar para corregirla.' : l.length > 1 ? 'Tienes fichas por enviar. Empecemos por esta: presiona Registrar.' : 'Falta enviar esta ficha: presiona Registrar.'], hacer: ['Ábrela por mí', () => b.click()]};
    }
    const a0 = f.nodos[0], P = o => ({sub: a0.nom, ...o, id: 'sm' + f.aoi + o.id}), volver = () => $('smVol').click(), mal = q('#smMsg.bad'), leelo = mal && 'Lee el mensaje que aparece en pantalla.';
    const otra = l.some(x => x.aoi !== f.aoi), sigue = o => P({...o, x: otra ? q('#smVol') : o.x, hacer: otra && ['Ir a la siguiente', volver], fin: !otra});
    if (f.editar) {
      const foco = document.activeElement, v = POISeg.lee(f), m = f.nodos[0].m[mes - 1], dif = !v.vacio && !v.mal && POISeg.total(f.nodos, v.val).a !== m, k = 'v' + f.version + f.aoi;
      const falta = id => { const e = box.querySelector(id); return !!e && (e === foco || !e.value.trim()); };
      const luego = ['Dejar para después', () => { volver(); if (!POISeg.estado().ficha) saltar['sm' + f.aoi] = 1; }], E = o => P({luego, ...o});
      if (devuelta(f) && f.observacion && !vis(k)) return E({id: 'obs', x: q('.sm-o'), t: 'Esto es lo que UPO pide corregir. Léelo antes de cambiar los datos.', v: ['Esto es lo que la UPO pide corregir. Léelo antes de cambiar los datos.'], hacer: ['Ya lo leí', ya(k)]});
      const e = foco?.matches?.('[data-sm-k]') && box.contains(foco) ? foco : v.mal || v.vacio;
      if (e) return E({id: 'k' + e.dataset.smK + (e === v.mal), x: e, t: e === v.mal ? 'Aquí va un número: cero o positivo, con hasta dos decimales.' : 'Escribe <b>cuánto se ejecutó en el mes</b>. Si no hubo ejecución, pon <b>0</b>. Los niveles sin casilla se suman solos.'});
      if (dif && falta('#smSus')) return E({id: 'sus', x: q('#smSus'), t: 'Lo ejecutado no es igual a la meta. Explica <b>por qué hubo esa diferencia</b>.'});
      if (dif && falta('#smMed')) return E({id: 'med', x: q('#smMed'), t: 'Ahora indica qué <b>medidas</b> tomarán para lograr la meta.'});
      const evi = box.querySelector('#smEvi'), pdf = box.querySelector('#smPdf');
      if (foco === evi || (!f.pdf && !pdf?.files.length && evi.value.trim().length < 10)) return E({id: 'evi', x: evi, t: 'Falta la <b>evidencia</b>. Escribe dónde está, por ejemplo el número de expediente, o adjunta debajo un PDF de hasta 2 MB.', v: ['Falta la evidencia. Escribe dónde está, por ejemplo el número de expediente, o adjunta debajo un PDF de hasta dos megas.']});
      if (falta('#smRes')) return E({id: 'res', x: q('#smRes'), t: 'Corrige lo observado y aquí cuéntale a UPO <b>qué cambiaste</b>. Sin esta respuesta no se puede volver a enviar.', v: ['Corrige lo observado y aquí cuéntale a la UPO qué cambiaste. Sin esta respuesta no se puede volver a enviar.']});
      return E({id: 'env' + !!mal, x: q('[data-sm-op="remitir"]'), t: mal ? 'No se envió. Lee el mensaje que está debajo de los botones y corrige.' : 'La ficha está completa. Revísala y presiona <b>Enviar a UPO</b>; después ya no podrás cambiarla, salvo que la observen. Si aún no estás conforme, usa <b>Guardar borrador</b>.', v: mal ? ['No se envió. Lee el mensaje que aparece en pantalla.'] : null});
    }
    if (f.validar) {
      const k = 'r' + f.version + f.aoi, obs = q('#smObs')?.value.trim(), luego = ['Dejar para después', () => { volver(); if (!POISeg.estado().ficha) saltar['sm' + f.aoi] = 1; }], R = o => P({luego, ...o});
      if (!vis(k + 1)) return R({id: 'r1', x: q('.sm-n'), t: 'Compara la <b>ejecución</b> de cada nivel con su <b>meta del mes</b>.', v: ['Compara lo reportado en cada nivel con su meta.'], hacer: ['Siguiente', ya(k + 1)]});
      if (!vis(k + 2)) return R({id: 'r2', x: q('#smBaja') || q('.ctr-f'), t: 'Revisa el <b>sustento</b>, las medidas y la evidencia' + (f.pdf ? '. Aquí descargas el <b>PDF</b>' : '') + '.', v: ['Revisa el sustento, las medidas y la evidencia.'], hacer: ['Siguiente', ya(k + 2)]});
      if (obs) return R({id: 'r4' + !!mal, x: q('[data-sm-op="observar"]'), t: 'Escribiste una observación. Con <b>Observar y devolver</b> la unidad podrá corregir la ficha.' + (mal ? ' Lee el mensaje que está debajo de los botones.' : ''), v: ['Escribiste una observación. Con Observar y devolver, la unidad podrá corregir la ficha.', leelo].filter(Boolean)});
      return R({id: 'r3' + !!mal, x: q('[data-sm-op="validar"]'), t: 'La decisión es tuya: si está conforme, presiona <b>Validar</b>. Si no, escribe la observación y usa <b>Observar y devolver</b>.' + (mal ? ' Lee el mensaje que está debajo de los botones.' : ''), v: ['La decisión es tuya: si está conforme, presiona Validar. Si no, escribe la observación y usa Observar y devolver.', leelo].filter(Boolean)});
    }
    const est = {REMITIDO: 'está en revisión de UPO', SUBSANADO: 'está en revisión de UPO', VALIDADO: 'ya está validada', OBSERVADO: 'fue devuelta a la unidad', EN_CORRECCION: 'está en corrección de la unidad'}[f.estado] || 'todavía no se envía';
    return sigue({id: 'fin' + f.estado + otra, x: q('.sm-f .chip'), t: 'Esta ficha ' + est + '.' + (!j.abierto ? ' El registro del mes está cerrado.' : '') + (otra ? ' Vuelve a la lista para seguir con la siguiente.' : ' No queda otra por atender.'), v: ['Esta ficha ' + est.replace('de UPO', 'de la UPO') + '.', !j.abierto && 'El mes está en solo consulta.', otra ? 'Vuelve a la lista para seguir con la siguiente.' : 'No queda otra por atender.'].filter(Boolean)});
  }

  // ---------- Perfiles: qué se le ofrece a cada uno. Solo ordena lo que el portal ya cargó; los permisos los pone el portal ----------
  const UP = ['nmp_revisar', 'cert_revisar', 'sf_conf', 'acceso'], UPO = ['acceso', 'sm1_revisar', 'sm2_revisar', 'sin_aoi', 'sin_meta', 'sin_ficha'], UNI = ['nmp_obs', 'cert_obs', 'sin_ficha', 'sin_meta', 'pa3_dif', 'cmn_dif'];
  const PERFILES = { // v: pendientes · t: temas de la guía · m: módulos
    ADMIN: {v: ['reg_enviado', 'acceso', 'nmp_revisar', 'cert_revisar', 'cert_derivar', 'sm2_aplicar', 'sm1_revisar', 'sm2_revisar', 'sf_conf', 'sin_aoi'], t: ['rprog', 'rnota', 'rcert', 'racceso']},
    SEC_UP: {v: UP, t: ['rnota', 'rcert', 'rsf', 'racceso']}, ASIS_UP: {v: UP.slice(0, 3), t: ['rprevia', 'historial']}, JEFE_UP: {v: UP, t: ['racceso', 'historial'], m: ['rep']},
    SEC_UPO: {v: UPO, t: ['rfis', 'racceso', 'incompleta', 'historial'], m: ['plan']}, ASIS_UPO: {v: UPO.slice(1), t: ['rprevia', 'rfis', 'incompleta', 'historial'], m: ['plan']}, JEFE_UPO: {v: UPO, t: ['racceso', 'historial'], m: ['plan', 'rep']},
    JEFE_OPP: {v: ['nmp_revisar', 'cert_revisar', 'sin_aoi', 'sf_conf', 'pa3_dif', 'cmn_dif'], t: ['historial'], m: ['rep']},
    JEFE_UO: {v: UNI, t: ['incompleta', 'historial'], m: ['plan']}
  };
  const CORTO = {rprog: 'Validar u observar un registro', rnota: 'Atender una nota', rcert: 'Atender una certificación', racceso: 'Dar acceso a una persona', rsf: 'Confirmar un sec_func', rprevia: 'Revisión previa', rfis: 'Revisar avance y reprogramación', historial: 'Ver quién cambió un dato', incompleta: 'Por qué figura incompleta'};
  const MODULO = {plan: 'Ir a Plan de Gestión', rep: 'Ir a Reportes y descargas'};
  const unidad = () => esUnidad(), admin = () => S.sesion?.rol === 'OPP', rol = () => admin() ? 'ADMIN' : rolPoi().rol || ''; // ADMIN2 llega como administrador
  const perfil = () => PERFILES[rol()] || PERFILES.JEFE_UO;
  const trayendo = () => !!S.data.sesion && (S.data.sesion.cc || '') !== (S.cc || ''); // se eligió otro centro y sus datos aún no llegan
  const donde = () => S.cc ? 'en ' + esc(S.cc) : 'en todas las unidades';
  const elegir = () => !$('selCc').classList.contains('hidden');
  const regla = k => k === 'reg_enviado' ? ['prg', 'Programaciones por validar', 'El centro ya la envió a la OPP.', 'OPP', '', 'prog'] : typeof POIAlertas !== 'undefined' && POIAlertas.reglas[k];
  const panel = () => admin() && !S.cc && Array.isArray(S.data.panel) ? S.data.panel : null;
  // Las mismas «Alertas de hoy» de Inicio, solo las que tocan a este perfil. null = todavía no llegan
  function pendientes() {
    const j = S.data.alertasPoi; if (trayendo()) return null; if (!j) { if ($('tInicio').classList.contains('hidden')) POIAlertas.traer(); return null; }
    const l = (j.alertas || []).concat((panel() || []).filter(x => x.registro === 'ENVIADO').map(x => ({k: 'reg_enviado', cc: x.cc})));
    return perfil().v.map(k => ({k, r: regla(k), l: l.filter(x => x.k === k)})).filter(x => x.r && x.l.length).map(x => ({...x, f: x.l.filter(y => y.f).length})).sort((a, b) => (b.f > 0) - (a.f > 0));
  }
  const suma = l => l.reduce((s, x) => s + x.l.length, 0);
  const porCentro = l => { const m = {}; l.forEach(x => { if (x.cc) m[x.cc] = (m[x.cc] || 0) + 1; }); return Object.entries(m).sort((a, b) => b[1] - a[1] || (a[0] < b[0] ? -1 : 1)); };
  // Centros con presupuesto que aún no envían su programación a la OPP; primero los que tienen más por completar
  function atrasados() {
    return (panel() || []).filter(x => +x.metas_ley > 0 && !['ENVIADO', 'VALIDADO', 'CERRADO'].includes(x.registro)).map(x => {
      const n = Math.max(0, x.metas_ley - x.completas), q = [['ficha', 'ficha'], ['fisica', 'meta física'], ['cuadre', 'cuadre con el techo'], ['cmn', 'cuadre con el CMN']].filter(c => +x['falta_' + c[0]] > 0).map(c => c[1] + ' (' + +x['falta_' + c[0]] + ')');
      return {cc: x.cc, n: +x.cargadas > 0 ? n : 1e6 + n, t: (x.registro === 'OBSERVADO' ? 'Observada. ' : '') + (!(+x.cargadas > 0) ? 'Sin información cargada.' : n ? n + ' de ' + +x.metas_ley + (n === 1 ? ' meta por completar' : ' metas por completar') + (q.length ? ': ' + q.join(', ') : '') + '.' : 'Está completa; solo falta enviarla.')};
    }).sort((a, b) => b.n - a.n || (a.cc < b.cc ? -1 : 1));
  }

  // ---------- Sonidos: notas cortas hechas por el navegador, sin archivos ----------
  const NOTAS = {hola: [[523, 0], [659, .1], [784, .2]], paso: [[659, 0], [880, .09]], bien: [[659, 0], [784, .1], [1047, .2]], fin: [[523, 0], [659, .12], [784, .24], [1047, .36], [1319, .5]]};
  let audio = null, mudo = false; try { mudo = localStorage.getItem('botPoiMudo') === '1'; } catch {}
  function sonar(k) {
    if (mudo || !NOTAS[k] || document.hidden || navigator.userActivation?.hasBeenActive === false) return; // el navegador exige un clic previo
    try {
      audio = audio || new (window.AudioContext || window.webkitAudioContext)(); if (audio.state === 'suspended') audio.resume();
      for (const [f, d] of NOTAS[k]) {
        const o = audio.createOscillator(), v = audio.createGain(), t = audio.currentTime + .02 + d;
        o.type = 'sine'; o.frequency.value = f; v.gain.setValueAtTime(0, t); v.gain.linearRampToValueAtTime(.07, t + .015); v.gain.exponentialRampToValueAtTime(.0001, t + .24);
        o.connect(v).connect(audio.destination); o.start(t); o.stop(t + .26);
      }
    } catch {}
  }
  const icono = () => '<svg viewBox="0 0 20 20" width="17" height="17" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M3 8v4h3l4 3.5v-11L6 8z" fill="currentColor"/>' + (mudo ? '<path d="M13 8l4 4M17 8l-4 4"/>' : '<path d="M13 7.5q2 2.5 0 5M15.3 5.5q3.4 4.5 0 9"/>') + '</svg>';
  // ---------- Voz (opcional): frases grabadas en bot-voz.js, que se baja recién al activar «Voz» (lo indica <meta name="bot-voz">); sin ese archivo el botón no aparece. Si falta alguna frase, usa una voz instalada en la PC (localService); nada sale a internet ----------
  let voz = false, dicho = null, suena = [], frase = [],  espera = 0; try { voz = localStorage.getItem('botPoiVoz') === '1'; } catch {}
  const hayVoz = () => typeof BOT_VOZ !== 'undefined' || !!document.querySelector('meta[name="bot-voz"]') && bajada !== 'no';
  let bajada = '';
  function bajar() {
    if (bajada) return; bajada = 'va'; const s = document.createElement('script'); s.src = document.querySelector('meta[name="bot-voz"]').content;
    s.onload = () => { bajada = 'si'; if (caja) { botones(); decir(); } }; s.onerror = () => { bajada = 'no'; if (caja) botones(); }; document.head.append(s);
  }
  const locutor = () => {
    const l = (window.speechSynthesis?.getVoices() || []).filter(v => v.localService && /^es\b/i.test(v.lang));
    return ['es-PE', 'es-MX', 'es-US', 'es-419'].map(c => l.find(v => v.lang.replace('_', '-') === c)).find(Boolean) || l[0] || null;
  };
  // La boca sigue el volumen de la grabación; con la voz de la PC, que no deja medirlo, solo acompaña. Es un gesto pequeño que pide quien activa «Voz»: se mueve también con las animaciones reducidas
  const BOCA = 'M40 42q6 4 12 0'; let habla = 0, oido = null, abre = 0;
  const boca = a => { abre = a; const b = yo?.querySelector('.bp-bo'); if (!b) return; b.setAttribute('d', a < .08 ? BOCA : 'M40 ' + (42 - a * 2) + 'q6 ' + (-a * 3).toFixed(1) + ' 12 0q-1 ' + (a * 10).toFixed(1) + ' -6 ' + (a * 10).toFixed(1) + 't-6 ' + (-a * 10).toFixed(1) + 'z'); b.setAttribute('fill', a < .08 ? 'none' : '#7fe3ff'); };
  function mover(sigue, nivel) {
    clearInterval(habla); habla = setInterval(() => { if (caja && sigue()) return boca(abre + (nivel() - abre) * .6); clearInterval(habla); boca(0); }, 50);
  }
  const callar = () => { clearTimeout(espera); window.speechSynthesis?.cancel(); dicho = null; suena.forEach(f => { try { f.stop(); } catch {} }); suena = []; clearInterval(habla); boca(0); };
  const hablado = t => t.replace(/S\/\s*([\d,]+)(?:\.(\d\d))?/g, (_, e, c) => e.replace(/,/g, '') + ' soles' + (+c ? ' con ' + +c + ' céntimos' : '')).replace(/\+ (?=\p{L})/gu, 'más ').replace(/\bOPP\b/g, 'O P P').replace(/\bPOI\b/g, 'poi').replace(/\bUPO\b/g, 'upo').replace(/\b(CMN|SGD|PDF)\b/g, x => [...x].join(' ')).replace(/\bPA ?(\d)/g, 'P A $1').replace(/sec_func/g, 'secuencia funcional').replace(/\bSM(\d)/g, 'S M $1').replace(/\bTdR\b/g, 'términos de referencia').replace(/\bMiB\b/g, 'megas').replace(/\bAOI\b/g, 'A O I').replace(/[«»·]/g, ' ').replace(/\s+/g, ' ').trim();
  const limpio = h => { const d = document.createElement('div'); d.innerHTML = h; return hablado(d.textContent); };
  const grabado = t => typeof BOT_VOZ !== 'undefined' && BOT_VOZ[t] || '';
  const PASO = [7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767], SUBE = [-1, -1, -1, -1, 2, 4, 6, 8];
  function abrirClip(b64) { // IMA ADPCM de 4 bits, mono, 16 kHz
    const b = atob(b64), buf = audio.createBuffer(1, b.length * 2, 16000), o = buf.getChannelData(0); let v = 0, i = 0;
    for (let n = 0; n < o.length; n++) {
      const c = b.charCodeAt(n >> 1), q = n & 1 ? c & 15 : c >> 4, p = PASO[i];
      let d = p >> 3; if (q & 4) d += p; if (q & 2) d += p >> 1; if (q & 1) d += p >> 2;
      v = Math.max(-32768, Math.min(32767, q & 8 ? v - d : v + d)); i = Math.max(0, Math.min(88, i + SUBE[q & 7])); o[n] = v / 32768;
    }
    return buf;
  }
  function decir(l) {
    callar(); if (l) frase = l; if (!voz || mudo || !hayVoz() || document.hidden || navigator.userActivation?.hasBeenActive === false || !frase.length) return;
    if (typeof BOT_VOZ === 'undefined') return bajar();
    if (frase.every(grabado)) try {
      audio = audio || new (window.AudioContext || window.webkitAudioContext)(); if (audio.state === 'suspended') audio.resume();
      let t = audio.currentTime + .4; // después de las notas
      if (!oido) { oido = audio.createAnalyser(); oido.fftSize = 512; oido.connect(audio.destination); }
      for (const x of frase) { const f = audio.createBufferSource(); f.buffer = abrirClip(grabado(x)); f.connect(oido); f.start(t); t += f.buffer.duration + .12; suena.push(f); }
      const m = new Float32Array(oido.fftSize); mover(() => audio.currentTime < t, () => { oido.getFloatTimeDomainData(m); let e = 0; for (const x of m) e += x * x; return Math.min(1, Math.sqrt(e / m.length) * 5); });
      return;
    } catch { callar(); }
    const v = locutor(); if (!v) return;
    espera = setTimeout(() => { dicho = new SpeechSynthesisUtterance(frase.join(' ')); dicho.voice = v; dicho.lang = v.lang; const d = dicho; d.onstart = () => mover(() => dicho === d, () => .35 + .35 * Math.sin(performance.now() / 55)); d.onend = d.onerror = () => { if (dicho === d) dicho = null; }; speechSynthesis.speak(d); }, 380);
  }
  const botones = () => {
    const b = globo.querySelector('[data-bp="son"]'), z = globo.querySelector('[data-bp="voz"]'); if (!b) return;
    b.innerHTML = icono(); b.title = rotulo(); b.setAttribute('aria-label', rotulo());
    z.hidden = !hayVoz(); // sin frases grabadas no se ofrece la voz
    z.setAttribute('aria-pressed', String(voz && !mudo)); z.title = voz && !mudo ? 'Dejar de leer en voz alta' : 'Leer en voz alta';
  };
  try { speechSynthesis.addEventListener('voiceschanged', () => { if (caja) botones(); }); } catch {}
  const rotulo = () => mudo ? 'Activar los sonidos' : 'Silenciar los sonidos';

  // ---------- Globo ----------
  const bt = (k, t, sec) => '<button type="button" class="btn sm' + (sec ? ' sec' : '') + '" data-bp="' + k + '">' + t + '</button>';
  const cab = t => '<div class="bp-h"><b>' + t + '</b><button type="button" data-bp="voz" hidden>Voz</button><button type="button" data-bp="son" aria-label="' + rotulo() + '" title="' + rotulo() + '">' + icono() + '</button><button type="button" data-bp="chico" aria-label="Minimizar el guía" title="Minimizar">–</button></div>';
  function poner(k, html, son, l) { if (clave === k) return; const habla = !(clave.startsWith('menu') && k.startsWith('menu')); sonar(son || (k.startsWith('menu') ? (clave ? '' : 'hola') : 'paso')); clave = k; globo.innerHTML = html; botones(); if (habla) decir(l.filter(Boolean).map(limpio)); globo.classList.remove('bp-nuevo'); void globo.offsetWidth; globo.classList.add('bp-nuevo'); lugar = null; }
  const fila = (k, t, d, num, f) => '<button type="button" class="bp-li' + (f ? ' f' : '') + '" data-bp="' + esc(k) + '">' + (num ? '<b>' + num + '</b>' : '') + '<span>' + t + (d ? '<small>' + d + '</small>' : '') + '</span></button>';
  const espere = t => poner('espera' + t, cab(t) + '<p>Estoy trayendo los datos…</p><div class="bp-a">' + bt('menu', 'Volver', 1) + '</div>', '', []);
  const buscador = rap => '<label class="bp-l" for="bpQ">O dime qué necesitas</label><input id="bpQ" class="inp" type="search" maxlength="120" autocomplete="off" placeholder="Por ejemplo: pedir certificación"><div class="bp-r" id="bpR">' + rap + '</div>';
  function menuPerfil() {
    const p = perfil(), l = pendientes(), n = l && suma(l), u = l ? l.reduce((s, x) => s + x.f, 0) : 0, inc = S.cc && admin() && editable() && !trayendo() ? incompletas().length : 0;
    const mods = (p.m || []).filter(t => document.querySelector('nav button[data-t="' + t + '"]:not(.hidden)')), tem = p.t.filter(id => GuiaPOI.lista().includes(id));
    poner('menu|' + [rol(), S.cc, n, u, inc, trayendo(), puedeSeg(), mods], cab('Hola, soy tu guía del POI') +
      '<p>' + (trayendo() ? 'Estoy trayendo los datos de ' + (S.cc ? esc(S.cc) : 'todas las unidades') + '…' : !l ? 'Estoy revisando lo pendiente ' + donde() + '. Si demora, míralo en <b>Inicio</b>.' : n ? 'Hay <b>' + n + (n === 1 ? ' pendiente' : ' pendientes') + '</b> ' + donde() + (u ? ', ' + u + ' por atender primero' : '') + '.' : 'No veo pendientes para tu perfil ' + donde() + '.') + '</p>' +
      '<div class="bp-a">' + (n ? bt('pend', '¿Qué hay pendiente hoy?') : '') + (admin() ? bt('atras', 'Centros atrasados', 1) : '') + (admin() && !S.cc ? bt('centro', 'Elegir un centro', 1) : '') + (inc ? bt('completar', 'Completar ' + esc(S.cc) + ' (' + inc + ')', 1) : '') + '</div>' +
      (!admin() && elegir() ? '<p class="hint bp-c">Para ver otro centro, cámbialo arriba.</p>' : '') +
      buscador((puedeSeg() ? ['<button type="button" data-bp="seg">Revisar el seguimiento físico</button>'] : []).concat(mods.map(t => '<button type="button" data-bp="mod:' + t + '">' + MODULO[t] + '</button>').concat(tem.map(id => '<button type="button" data-bp="tema:' + id + '">' + CORTO[id] + '</button>'))).join('')), '', ['Hola, soy tu guía del POI.']);
    enlazaBusca();
  }
  function verPendientes() {
    meta = null; const l = pendientes(); if (!l) return espere('Pendientes de hoy');
    poner('pend|' + S.cc + JSON.stringify(l.map(x => [x.k, x.l.length, x.f])), cab('Pendientes de hoy') + '<p>' + (l.length ? 'Esto es lo pendiente ' + donde() + '. Elige uno y te llevo.' : 'No queda nada pendiente ' + donde() + '.') + '</p>' +
      l.map(x => fila('p:' + x.k, esc(x.r[1]), 'Atiende: ' + esc(x.r[3]) + (x.f ? ' · ' + x.f + ' por atender primero' : ''), x.l.length, x.f)).join('') +
      '<p class="hint bp-c">Salen de «Alertas de hoy», en Inicio.</p><div class="bp-a">' + bt('menu', 'Volver', 1) + '</div>', l.length ? '' : 'bien', []);
  }
  const DIAS = d => d + (d === 1 ? ' día' : ' días');
  function verPendiente() {
    const l = pendientes(), r = regla(cual); if (!l) return espere(esc(r[1]));
    const x = l.find(y => y.k === cual), volver = '<div class="bp-a">' + bt('pend', 'Ver los demás', 1) + bt('menu', 'Volver', 1) + '</div>';
    if (!x) { meta = null; return poner('p0|' + cual + S.cc, cab(esc(r[1])) + '<p>Ya no queda ninguno ' + donde() + '. ¡Muy bien!</p>' + volver, 'bien', []); }
    const ban = r[5][0] === 's' && r[5] !== 'seg', cs = porCentro(x.l), d = Math.max(0, ...x.l.map(y => +y.d || 0)), abre = !ban && r[5] === 'prog' && !S.cc && elegir() ? cs.filter(c => (S.data.centros || []).includes(c[0])) : [];
    if (ban) meta = uno('[data-s="' + r[5] + '"]');
    else if (r[5] === 'prog' && S.cc) { const a = (S.data.aos || []).find(q => x.l.some(y => y.id === q.id_ao || y.id === q.sec_func)), b = a && ($('aoi-' + a.aoi) || $('ao-' + a.id_ao)); meta = cual === 'sf_conf' && uno('.sf-p') || (ve(b) ? b.querySelector('.aoi-h,.ao-h') || b : null); }
    else meta = null;
    poner('p|' + [cual, S.cc, x.l.length, d, !!meta], cab(esc(r[1])) + '<p>' + esc(r[2]) + ' <b>Atiende: ' + esc(r[3]) + '.</b></p>' + (d ? '<p>El más antiguo espera hace <b>' + DIAS(d) + '</b>.</p>' : '') +
      (abre.length ? '<p class="hint">Elige el centro que quieres abrir:</p><div class="bp-r bp-c">' + abre.map(c => '<button type="button" data-bp="cc:' + esc(c[0]) + '">' + esc(c[0]) + ' (' + c[1] + ')</button>').join('') + '</div>' : cs.length && !S.cc ? '<p class="hint">' + cs.slice(0, 8).map(c => esc(c[0]) + ' (' + c[1] + ')').join(', ') + (cs.length > 8 ? ' y ' + (cs.length - 8) + ' más' : '') + '</p>' : '') +
      (meta || abre.length ? '' : '<div class="bp-a bp-c">' + bt('irp', 'Llévame') + '</div>') + volver, '', []);
  }
  function verAtrasados() {
    meta = null; if (trayendo()) return espere('Centros atrasados');
    if (S.cc) return poner('a1', cab('Centros atrasados') + '<p>Para compararlos necesito ver todas las unidades. Ahora estás en <b>' + esc(S.cc) + '</b>.</p><div class="bp-a">' + bt('todas', 'Ver todas las unidades') + bt('menu', 'Volver', 1) + '</div>', '', []);
    const l = atrasados(), v = mas ? l : l.slice(0, 6);
    poner('a|' + mas + JSON.stringify(l), cab('Centros atrasados') + '<p>' + (l.length ? '<b>' + l.length + (l.length === 1 ? ' centro no ha' : ' centros no han') + ' enviado</b> su programación a la OPP. Elige uno para abrirlo.' : 'Todos los centros con presupuesto ya enviaron su programación.') + '</p>' +
      v.map(x => fila('cc:' + x.cc, '<b>' + esc(x.cc) + '</b>', esc(x.t))).join('') + '<div class="bp-a bp-c">' + (l.length > 6 ? bt('mas', mas ? 'Ver menos' : 'Ver los ' + l.length) : '') + bt('menu', 'Volver', 1) + '</div>', l.length ? '' : 'bien', []);
  }
  function verCentro() {
    if (S.cc) { modo = 'menu'; return menu(); }
    meta = uno('#selCc'); poner('centro', cab('Elegir un centro') + '<p>Aquí arriba eliges el <b>centro de costo</b>. Al elegirlo verás sus actividades y te diré qué le falta.</p><div class="bp-a">' + bt('menu', 'Volver', 1) + '</div>', '', []);
  }
  function abrirCentro(cc) { // igual que elegirlo en la cabecera
    if (typeof certSucia === 'function' && certSucia() && !confirm('Tienes una solicitud de certificación con cambios sin guardar. Si cambias de centro, se perderán. ¿Continuar?')) return false;
    const s = $('selCc'); s.value = cc; if (s.value !== cc) return false; s.onchange(); return true;
  }
  function menu() {
    meta = null; if (!unidad()) return menuPerfil();
    const inc = incompletas().length, ed = editable();
    const der = (S.data.cert_visto || []).filter(x => x.estado === 'POR DERIVAR' && x.cc !== S.cc).length; // OA, UA y OGRH
    const avisos = GuiaPOI.paraTi().filter(x => x[1] !== 'incompleta');
    const fre = ['actividad', 'recurso', 'nota', 'certificar'].filter(id => GuiaPOI.lista().includes(id) && (ed || id !== 'actividad'));
    const corto = {actividad: 'Crear una actividad', recurso: 'Agregar un recurso', nota: 'Hacer una nota de modificación', certificar: 'Pedir una certificación'};
    poner('menu|' + inc + ed + avisos.length + S.cc + der + puedeSeg(), cab('Hola, soy tu guía del POI') +
      '<p>' + (inc ? 'Tienes <b>' + inc + (inc === 1 ? ' actividad incompleta' : ' actividades incompletas') + '</b>. ' + (ed ? 'Te llevo a lo que falta.' : '') : 'No veo actividades incompletas. ¿Qué necesitas hacer?') + '</p>' +
      (inc && ed ? '<div class="bp-a">' + bt('completar', 'Completar mi programación') + '</div>' : '') +
      (der ? '<button type="button" class="bp-av" data-bp="derivar">' + (der === 1 ? 'Hay 1 certificación por derivar' : 'Hay ' + der + ' certificaciones por derivar') + '</button>' : '') +
      avisos.map(x => '<button type="button" class="bp-av" data-bp="tema:' + x[1] + '">' + esc(x[0]) + '</button>').join('') +
      buscador((puedeSeg() ? '<button type="button" data-bp="seg">Registrar mi avance físico del mes</button>' : '') + fre.map(id => '<button type="button" data-bp="tema:' + id + '">' + corto[id] + '</button>').join('')), '', ['Hola, soy tu guía del POI.', inc ? 'Tienes actividades incompletas.' : 'No veo actividades incompletas. ¿Qué necesitas hacer?', inc && ed && 'Te llevo a lo que falta.']);
    enlazaBusca();
  }
  function enlazaBusca() {
    const q = globo.querySelector('#bpQ'), r = globo.querySelector('#bpR'), base = r.innerHTML;
    if (q && !q.oninput) q.oninput = () => {
      const l = q.value.trim() ? GuiaPOI.buscar(q.value).slice(0, 4) : null;
      r.innerHTML = !l ? base : l.length ? l.map(id => '<button type="button" data-bp="tema:' + id + '">' + esc(anio(GuiaPOI.ITEMS[id].q)) + '</button>').join('') : '<p class="hint">No encontré eso. Prueba con otras palabras' + (unidad() ? ' o consulta con tu sectorista' : '') + '.</p>';
      lugar = null; correr();
    };
  }
  function tema() { // respuestas sin pasos
    const it = GuiaPOI.ITEMS[guia], l = it.f ? it.f() : it.l || []; meta = null;
    poner('t|' + guia, cab(esc(anio(it.q))) + '<p>' + esc(anio(it.r)) + '</p>' + (l.length ? '<ul>' + l.map(x => '<li>' + esc(anio(x)) + '</li>').join('') + '</ul>' : '') + '<div class="bp-a">' + bt('menu', 'Volver', 1) + '</div>', '', [it.r, ...l].map(x => esc(anio(x))));
  }
  function pasosTema() {
    const it = GuiaPOI.ITEMS[guia], p = it.p[n], T = it.p.length, c = p[1] ? [...document.querySelectorAll(p[1])].filter(x => ve(x) && !caja.contains(x)) : [];
    meta = (meta && c.includes(meta)) ? meta : cerca(c);
    poner('g|' + guia + n, cab(esc(anio(it.q))) + '<div class="bp-pr" role="img" aria-label="Paso ' + (n + 1) + ' de ' + T + '">' + it.p.map((_, i) => '<i' + (i <= n ? ' class="on"' : '') + '></i>').join('') + '</div><p>' + esc(anio(p[0])) + '</p>' +
      (n === T - 1 && it.n ? '<p class="hint">' + esc(anio(it.n)) + '</p>' : '') + '<div class="bp-a">' + (n ? bt('ant', 'Anterior', 1) : bt('menu', 'Salir', 1)) + bt('sig', n === T - 1 ? 'Terminar' : 'Siguiente') + '</div>', '', [p[0], n === T - 1 && it.n].filter(Boolean).map(x => esc(anio(x))));
  }
  let ult = null;
  const cerca = l => { for (let p = ult; p && l.length > 1; p = p.parentElement) { const x = l.find(b => p.contains(b)); if (x) return x; } return l[0] || null; };
  let actual = null, cual = '', mas = false;
  let tramo = '';
  function pintarRecorrido() {
    const sm = modo === 'seg', e = sm && !$('tSgm').classList.contains('hidden') ? POISeg.estado() : null, q = !sm ? porCompletar().length : e?.j?.fichas && e.j.abierto ? porHacer(e.j.fichas).length : -1;
    const tr = sm ? [S.cc, e?.mes].join('|') : ''; if (tr !== tramo) { tramo = tr; hechas = -1; }
    if (hechas > q && q >= 0) elogio = '¡Muy bien, una menos! '; if (q >= 0 || !sm || e?.j) hechas = q; // con el mes cerrado no se cuenta
    const r = actual = sm ? seguimiento() : recorrido(); meta = ve(r.x) ? r.x : null;
    poner('r|' + r.id, cab(sm ? 'Seguimiento físico' : unidad() ? 'Completar mi programación' : 'Completar la programación de ' + esc(S.cc)) + (r.sub ? '<p class="bp-s">' + esc(r.sub) + '</p>' : '') + '<p>' + (r.feliz ? '' : elogio) + anio(r.t) + '</p><div class="bp-a">' +
      (r.fin ? bt('menu', 'Listo') : (r.hacer ? bt('hacer', r.hacer[0]) : '') + (r.luego ? bt('luego', r.luego[0], 1) : '') + bt('menu', 'Salir', 1)) + '</div>', r.feliz ? 'fin' : elogio ? 'bien' : '', [elogio && !r.feliz && '¡Muy bien, una menos!', ...(r.v || [r.t]).map(anio)]);
    yo.classList.toggle('bp-feliz', !!r.feliz);
    elogio = '';
  }
  let antes = null;
  function latir() {
    if (!caja) return; if (!puede()) return desmontar(); // por ejemplo, al salir
    yo.classList.remove('bp-feliz');
    if (modo === 'recorrido' && !S.cc) modo = 'menu';
    const ver = {menu, pend: verPendientes, pend1: verPendiente, atras: verAtrasados, centro: verCentro}[modo]; if (ver) ver(); else if (modo === 'tema') tema(); else if (modo === 'pasos') pasosTema(); else pintarRecorrido();
    if (meta !== antes) {
      antes?.classList.remove('bp-luz'); antes = meta; lugar = null;
      if (meta) { meta.classList.add('bp-luz'); const r = meta.getBoundingClientRect(); if (r.top < 70 || r.bottom > innerHeight - 40) meta.scrollIntoView({block: r.height > innerHeight * .6 ? 'start' : 'center', behavior: MS.matches ? 'auto' : 'smooth'}); }
    }
    correr();
  }
  function guiar(id) {
    if (id === 'segfis' && puedeSeg()) { modo = 'seg'; saltar = {}; visto = {}; hechas = -1; if ($('tSgm').classList.contains('hidden')) irTab('sgm'); return grande(); }
    guia = id; n = 0; meta = null; const it = GuiaPOI.ITEMS[id]; if (it.p) { GuiaPOI.ir(it.ir); modo = 'pasos'; } else modo = 'tema'; grande();
  }

  // ---------- Movimiento: dónde se para sin tapar lo que señala, y brazos que alcanzan el control ----------
  const cruce = (a, b) => Math.max(0, Math.min(a.x + a.w, b.x + b.w) - Math.max(a.x, b.x)) * Math.max(0, Math.min(a.y + a.h, b.y + b.h) - Math.max(a.y, b.y));
  function objetivo() {
    if (!ve(meta)) return null;
    const r = meta.getBoundingClientRect(), x = Math.max(0, r.left), y = Math.max(0, r.top);
    return {x, y, w: Math.max(4, Math.min(document.documentElement.clientWidth, r.right) - x), h: Math.max(4, Math.min(innerHeight, r.bottom) - y), fuera: r.bottom < 0 || r.top > innerHeight};
  }
  const punta = (o, s) => { const m = Math.min(16, o.w / 3), k = Math.min(14, o.h / 2); return {x: Math.min(Math.max(s.x, o.x + m), o.x + Math.min(o.w - m, 560)), y: Math.min(Math.max(s.y, o.y + k), o.y + Math.min(o.h - k, 60))}; };
  function borde(o, s) { // punto del borde más cercano al hombro
    const c = punta(o, s), d = [[o.x - 5, c.y], [o.x + o.w + 5, c.y], [c.x, o.y - 5], [c.x, o.y + o.h + 5]].filter(p => p[0] > 4 && p[1] > 4 && p[0] < document.documentElement.clientWidth - 4 && p[1] < innerHeight - 4);
    return d.map(p => ({x: p[0], y: p[1]})).sort((a, b) => Math.hypot(a.x - s.x, a.y - s.y) - Math.hypot(b.x - s.x, b.y - s.y))[0] || c;
  }
  function ubicar() {
    const o = objetivo(), gw = globo.offsetWidth, gh = globo.offsetHeight, m = 10, V = {w: document.documentElement.clientWidth, h: innerHeight};
    const esq = {x: V.w - W - 18, y: V.h - H - 12}, lugares = [esq, {x: 18, y: esq.y}];
    if (o) for (const g of [58, 110]) lugares.push({x: o.x + o.w + g, y: o.y + o.h / 2 - 50}, {x: o.x - g - W, y: o.y + o.h / 2 - 50}, {x: o.x + 20, y: o.y + o.h + g}, {x: o.x + o.w / 2, y: o.y + o.h + g}, {x: o.x + 20, y: o.y - g - H}, {x: o.x + Math.min(o.w, 560) + 40, y: o.y + 30}, {x: o.x + o.w - W, y: o.y + o.h + g});
    let mejor = null;
    for (const p0 of lugares) {
      const p = {x: Math.min(Math.max(p0.x, m), V.w - W - m), y: Math.min(Math.max(p0.y, m), V.h - H - 6)};
      for (const l of ['i', 'd', 'a']) {
        const g = l === 'a' ? {x: p.x + W / 2 - gw / 2, y: p.y - gh - 10} : {x: l === 'i' ? p.x - gw - 8 : p.x + W + 8, y: p.y + H - gh - 6};
        const gx = Math.min(Math.max(g.x, m), V.w - gw - m), gy = Math.min(Math.max(g.y, m), Math.max(m, V.h - gh - m));
        const B = {x: p.x, y: p.y, w: W, h: H}, G = {x: gx, y: gy, w: gw, h: gh};
        let c = cruce(B, G) * 3 + (l === 'a' ? 15 : 0);
        if (o) { const z = {x: o.x - 8, y: o.y - 8, w: o.w + 16, h: o.h + 16}, s = {x: p.x + W / 2, y: p.y + 66}, b = borde(o, s), d = Math.hypot(b.x - s.x, b.y - s.y); c += (cruce(B, z) + cruce(G, z)) * 4 + Math.abs(d - 95); const r = {x: Math.min(b.x, s.x), y: Math.min(b.y, s.y), w: Math.abs(b.x - s.x), h: Math.abs(b.y - s.y)}; c += Math.min(cruce(G, r), 4000) * .2; }
        else c += Math.hypot(p.x - esq.x, p.y - esq.y) * 2;
        if (!mejor || c < mejor.c) mejor = {c, p, g: {x: gx, y: gy}, l};
      }
    }
    lugar = {o, ...mejor};
  }
  const igual = (a, b) => (!a && !b) || (a && b && Math.abs(a.x - b.x) < 3 && Math.abs(a.y - b.y) < 3 && Math.abs(a.w - b.w) < 3 && Math.abs(a.h - b.h) < 3);
  function dibujar(camina) {
    yo.style.transform = 'translate(' + pos.x + 'px,' + pos.y + 'px)';
    globo.style.transform = 'translate(' + lugar.g.x + 'px,' + lugar.g.y + 'px)'; globo.dataset.l = lugar.l;
    yo.classList.toggle('bp-anda', camina);
    const o = objetivo(), y = pos.y + 70, I = {x: pos.x + 21, y}, D = {x: pos.x + W - 21, y}, t = performance.now() / 1000, q = MS.matches ? 0 : 1;
    const quieto = {i: {x: I.x - 13, y: y + 27 + Math.sin(t * 2) * 1.5 * q}, d: {x: D.x + 13, y: y + 27 + Math.sin(t * 2 + 1) * 1.5 * q}};
    let pi = quieto.i, pd = quieto.d, sen = '';
    if (o && !o.fuera) {
      const c = borde(o, {x: pos.x + W / 2, y}); sen = c.x < pos.x + W / 2 ? 'i' : 'd';
      if (!mano) mano = {...(sen === 'i' ? pi : pd)};
      const late = Math.sin(t * 5) * 3 * q, k = MS.matches ? 1 : .22, h = sen === 'i' ? I : D, a = Math.atan2(c.y - h.y, c.x - h.x);
      mano.x += (c.x - Math.cos(a) * (6 + late) - mano.x) * k; mano.y += (c.y - Math.sin(a) * (6 + late) - mano.y) * k;
      if (sen === 'i') pi = mano; else pd = mano;
      yo.style.setProperty('--ox', Math.max(-3, Math.min(3, (c.x - pos.x - W / 2) / 40)) + 'px'); yo.style.setProperty('--oy', Math.max(-2, Math.min(3, (c.y - pos.y - 30) / 40)) + 'px');
    } else { mano = null; yo.style.setProperty('--ox', '0px'); yo.style.setProperty('--oy', '0px'); if (modo === 'menu' || yo.classList.contains('bp-feliz')) pd = {x: D.x + 15 + Math.sin(t * 7) * 6 * q, y: y - 30}; }
    const br = (h, p, s, apunta) => {
      const d = Math.hypot(p.x - h.x, p.y - h.y), cx = (h.x + p.x) / 2, cy = (h.y + p.y) / 2 + Math.min(18, d * .16), a = Math.atan2(p.y - cy, p.x - cx) * 180 / Math.PI, c = 'M' + h.x + ' ' + h.y + 'Q' + cx + ' ' + cy + ' ' + (apunta ? p.x - Math.cos(a * Math.PI / 180) * 20 : p.x) + ' ' + (apunta ? p.y - Math.sin(a * Math.PI / 180) * 20 : p.y);
      return '<path d="' + c + '" class="bp-b0"/><path d="' + c + '" class="bp-b1"/>' + (apunta
        ? '<g transform="translate(' + p.x + ' ' + p.y + ') rotate(' + a + ')' + (Math.abs(a) > 90 ? ' scale(1 -1)' : '') + '"><path class="bp-m" d="M0 0a4 4 0 0 1-4 4h-8q1 9-8 9-10 0-10-11 0-10 9-10h17a4 4 0 0 1 4 4z"/><path class="bp-dd" d="M-12 4h-6M-12 8h-5"/></g>'
        : '<circle class="bp-m" cx="' + p.x + '" cy="' + p.y + '" r="8"/>');
    };
    brazos.innerHTML = br(I, pi, 'i', sen === 'i') + br(D, pd, 'd', sen === 'd');
  }
  function cuadro() {
    raf = 0; if (!caja || caja.classList.contains('bp-mini')) return;
    const o = objetivo(); if (!lugar || !igual(lugar.o, o)) ubicar();
    fin = lugar.p; const dx = fin.x - pos.x, dy = fin.y - pos.y, d = Math.hypot(dx, dy);
    if (MS.matches || d < 1) pos = {...fin}; else { const v = Math.min(d, Math.max(1.2, Math.min(15, d * .12))); pos = {x: pos.x + dx / d * v, y: pos.y + dy / d * v}; }
    dibujar(d > 4); if (!MS.matches || d >= 1) raf = requestAnimationFrame(cuadro);
  }
  const correr = () => { if (!raf) raf = requestAnimationFrame(cuadro); };

  // ---------- Montaje ----------
  const FIG = '<svg viewBox="0 0 92 120" width="92" height="120" aria-hidden="true"><ellipse cx="46" cy="115" rx="26" ry="4" fill="#0c2748" opacity=".18"/>' +
    '<g class="bp-pie bp-p1"><path d="M37 92v14" stroke="#103568" stroke-width="8" stroke-linecap="round"/><path d="M28 112q0-8 9-8t9 8z" fill="#00a3e0"/></g><g class="bp-pie bp-p2"><path d="M55 92v14" stroke="#103568" stroke-width="8" stroke-linecap="round"/><path d="M46 112q0-8 9-8t9 8z" fill="#00a3e0"/></g>' +
    '<g class="bp-cu"><rect x="23" y="58" width="46" height="38" rx="13" fill="#103568"/><rect x="31" y="67" width="30" height="18" rx="5" fill="#e8f3ff"/><text x="46" y="80" text-anchor="middle" font-size="11" font-weight="700" fill="#103568">POI</text>' +
    '<path d="M46 14V6" stroke="#103568" stroke-width="3"/><circle class="bp-an" cx="46" cy="5" r="4.5" fill="#f59e0b"/><rect x="11" y="28" width="7" height="14" rx="3.5" fill="#00a3e0"/><rect x="74" y="28" width="7" height="14" rx="3.5" fill="#00a3e0"/>' +
    '<rect x="15" y="13" width="62" height="45" rx="18" fill="#fff" stroke="#103568" stroke-width="3"/><rect x="22" y="21" width="48" height="28" rx="12" fill="#0b2a52"/><g class="bp-oj" fill="#7fe3ff"><ellipse cx="36" cy="33" rx="4" ry="5"/><ellipse cx="56" cy="33" rx="4" ry="5"/></g><path class="bp-bo" d="M40 42q6 4 12 0" fill="none" stroke="#7fe3ff" stroke-width="2.4" stroke-linecap="round"/></g></svg>';
  function mini(si) { caja.classList.toggle('bp-mini', si); try { localStorage.setItem(CLAVE, si ? 'mini' : ''); } catch {} antes?.classList.remove('bp-luz'); antes = null; if (si) { meta = null; callar(); } }
  function grande() { clave = ''; lugar = null; mini(false); latir(); }
  function montar() {
    caja = el('aside', 'bp-guia'); caja.setAttribute('aria-label', 'Guía del POI');
    brazos = document.createElementNS('http://www.w3.org/2000/svg', 'svg'); brazos.setAttribute('class', 'bp-br'); brazos.setAttribute('aria-hidden', 'true');
    yo = el('div', 'bp-yo', FIG); globo = el('div', 'bp-g'); globo.setAttribute('role', 'status'); globo.setAttribute('aria-live', 'polite');
    chico = el('button', 'bp-ch', FIG.replace('viewBox="0 0 92 120" width="92" height="120"', 'viewBox="6 0 80 62" width="54" height="42"') + '<span>¿Te ayudo?</span>'); chico.type = 'button'; chico.dataset.bp = 'menu'; chico.setAttribute('aria-label', 'Abrir el guía del POI');
    caja.append(yo, globo, brazos, chico); document.body.append(caja);
    caja.addEventListener('click', ev => {
      const k = ev.target.closest('[data-bp]')?.dataset.bp; if (!k) return;
      if (k === 'son') {
        mudo = !mudo; try { localStorage.setItem('botPoiMudo', mudo ? '1' : ''); } catch {}
botones(); sonar('paso'); decir(); return;
      }
      if (k === 'voz') {
        voz = mudo || !voz; if (voz) mudo = false; try { localStorage.setItem('botPoiVoz', voz ? '1' : ''); localStorage.setItem('botPoiMudo', mudo ? '1' : ''); } catch {}
        botones(); decir(); return;
      }
      if (k === 'chico') { mini(true); chico.focus({preventScroll: true}); return; }
      if (k === 'menu') { modo = 'menu'; hechas = -1; } else if (k === 'completar') { modo = 'recorrido'; saltar = {}; visto = {}; hechas = -1; }
      else if (k === 'seg') return guiar('segfis');
      else if (k.startsWith('tema:')) return guiar(k.slice(5));
      else if (k === 'pend' || k === 'atras' || k === 'centro') { modo = k; mas = false; }
      else if (k === 'mas') mas = !mas;
      else if (k === 'todas') { if (!abrirCentro('')) return; }
      else if (k.startsWith('cc:')) { if (!abrirCentro(k.slice(3))) return; irTab('prog'); modo = modo === 'pend1' && cual !== 'reg_enviado' ? 'pend1' : 'menu'; }
      else if (k === 'derivar') { GuiaPOI.ir(['nmp', 'sCert']); return; }
      else if (k.startsWith('mod:')) { irTab(k.slice(4)); return; }
      else if (k.startsWith('p:') || k === 'irp') { if (k !== 'irp') cual = k.slice(2); modo = 'pend1'; const d = regla(cual)[5]; if (k === 'irp' || d !== 'prog' || S.cc || !elegir()) GuiaPOI.ir(d[0] === 's' && d !== 'seg' ? ['nmp', d] : [d]); }
      else if (k === 'ant') n--; else if (k === 'sig') { if (++n >= GuiaPOI.ITEMS[guia].p.length) { n = 0; modo = 'menu'; } }
      else if (k === 'hacer') { actual.hacer[1](); if (modo !== 'recorrido' && modo !== 'seg') return; } else if (k === 'luego') actual.luego[1]();
      if (k === 'menu') clave = '';
      if (caja.classList.contains('bp-mini')) grande(); else latir();
    });
    let m = ''; try { m = localStorage.getItem(CLAVE); } catch {}
    modo = 'menu'; pos = {x: document.documentElement.clientWidth + 20, y: innerHeight - H - 12}; if (m === 'mini') mini(true); else grande();
  }
  function desmontar() { if (caja) callar(); antes?.classList.remove('bp-luz'); caja?.remove(); caja = null; antes = meta = null; clave = ''; }
  const puede = () => !!(S.token && S.data && S.sesion && (S.cc || admin()) && !$('app').classList.contains('hidden') && typeof GuiaPOI !== 'undefined');
  document.addEventListener('click', ev => { if (caja && !caja.contains(ev.target)) { ult = ev.target; setTimeout(latir, 60); } }, true);
  document.addEventListener('scroll', () => { if (caja) correr(); }, true);
  addEventListener('resize', () => { lugar = null; if (caja) correr(); });
  setInterval(() => {
    if (!puede()) { if (caja) desmontar(); return; }
    if (token !== S.token) { desmontar(); token = S.token; saltar = {}; visto = {}; trab = null; }
    if (!caja) montar();
    // Con una ventana de diálogo abierta se hace a un lado
    const dlg = [...document.querySelectorAll('.dlg')].some(ve); if (dlg && !caja.classList.contains('bp-oculto')) callar();
    caja.classList.toggle('bp-oculto', dlg);
    if (!caja.classList.contains('bp-mini')) latir();
  }, 400);
  return {guiar, activo: () => !!caja, recorrido, limpio};
})();
