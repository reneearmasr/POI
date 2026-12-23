-- 41_nmp_restricciones.sql · NMP según las Pautas de Ejecución Presupuestaria (num. 8.2.2, 8.2.6 e y 8.4). Re-ejecutable.
--   · Gasto de capital (2.6, 2.7) no financia gasto corriente (D. Leg. 1440, art. 48.1.3); se mira por fuente.
--   · Los recursos del programa 0148 no habilitan Acciones Centrales (9001).
--   · Partidas restringidas (poi.clasif_restringido): se marcan para sacarlas en un cuadro aparte y avisar a OPP. No bloquean.
do $do$ declare d text; o text; begin
  d := pg_get_functiondef('poi.enviar_nmp'::regproc);
  if position('gasto corriente' in d) = 0 then
    o := d; d := replace(d, $q$  -- ===== Anexo 02: reprogramación física =====$q$, $q$  for r in select min(p.ff) ff, coalesce(sum(n.net) filter (where p.clasificador ~ '^2\.[67]\.'), 0) cap,
                  coalesce(sum(n.net) filter (where a.programa = '0148'), 0) pp, coalesce(sum(n.net) filter (where a.programa = '9001'), 0) ac
             from _np n join poi.partida p on p.llave = n.llave join poi.ao a on a.id_ao = p.id_ao group by p.rubro order by p.rubro loop
    if r.cap < 0 then
      errores := errores || ('Fuente ' || r.ff || ': S/ ' || poi.fmt(-r.cap) || ' de gasto de capital financian gasto corriente; no está permitido (D. Leg. 1440, art. 48.1).');
    end if;
    if r.pp < 0 and r.ac > 0 then
      errores := errores || ('Fuente ' || r.ff || ': S/ ' || poi.fmt(least(-r.pp, r.ac)) || ' del programa 0148 habilitan Acciones Centrales (9001); no está permitido.');
    end if;
  end loop;

  -- ===== Anexo 02: reprogramación física =====$q$);
    if d = o then raise exception 'enviar_nmp cambió'; end if; execute d;
  end if;
  d := pg_get_functiondef('poi.nmp_anexos'::regproc);
  if position('restringida' in d) = 0 then
    o := d; d := replace(d, $q$'credito', n.credito, 'anulacion', n.anulacion)$q$, $q$'credito', n.credito, 'anulacion', n.anulacion,
                'restringida', exists (select 1 from poi.clasif_restringido c where c.clasificador = n.clasificador))$q$);
    if d = o then raise exception 'nmp_anexos cambió'; end if; execute d;
  end if;
  d := pg_get_functiondef('poi.datos(jsonb,text,integer)'::regprocedure);
  if position('restringida' in d) = 0 then
    o := d; d := replace(d, $q$'cert_pend', s2.cert_pend$q$, $q$'cert_pend', s2.cert_pend,
      'restringida', exists (select 1 from poi.clasif_restringido cr where cr.clasificador = p.clasificador)$q$);
    if d = o then raise exception 'datos (partidas) cambió'; end if;
    o := d; d := replace(d, $q$'solicitante', sol)$q$, $q$'solicitante', sol,
             'restringidas', (select coalesce(jsonb_agg(distinct q.clasificador), '[]') from poi.nmp q join poi.clasif_restringido cr on cr.clasificador = q.clasificador where q.numero = b.numero))$q$);
    if d = o then raise exception 'datos (bandeja) cambió'; end if; execute d;
  end if;
end $do$;
