-- 40_cert_via.sql · Certificación según las Pautas de Ejecución Presupuestaria (num. 6.4 a 6.6 y Anexos 04 y 11). Re-ejecutable.
--   · La solicitud del área pasa primero por quien ordena el gasto: OA (OA o UA) para bienes, servicios y activos; OGRH para lo laboral.
--     Estados: POR DERIVAR (en OA u OGRH) -> ENVIADO (en OPP) -> APROBADO / OBSERVADO. Lo que pide la propia OA, UA u OGRH va directo a OPP.
--   · Lo certificado descuenta el saldo de la NMP: aprobado = «Monto certificado»; en trámite = no se puede anular.
alter table poi.cert add column if not exists via text;
alter table poi.cert add column if not exists justificacion text;
alter table poi.cert add column if not exists siaf text;
alter table poi.cert add column if not exists derivado timestamptz;
alter table poi.cert add column if not exists derivado_por text;
alter table poi.cert add column if not exists observado_por text;
alter table poi.cert_item add column if not exists llave text;
create index if not exists cert_item_llave on poi.cert_item (llave);

-- Quién solicita la CCP según el clasificador (misma regla en certVia del portal)
create or replace function poi.cert_via(clas text) returns text language sql immutable as $$
  select case when replace(coalesce(clas, ''), ' ', '') ~ '^2\.(1|2|3\.2\.7\.7|5\.6\.1)(\.|$)' then 'OGRH' else 'OA' end
$$;
create or replace function poi.cert_revisa(cc text, via text) returns boolean language sql immutable as $$
  select coalesce((via = 'OA' and cc in ('OA', 'UA')) or (via = 'OGRH' and cc = 'OGRH'), false)
$$;

create or replace view poi.saldo_m as
 select p.llave, p.periodo, p.orden, p.id_ao, p.cu_efp, p.centro_costo, p.ff, p.rubro, p.clasificador, p.apm_a1,
    coalesce(n.cred, 0::numeric) as credito,
    coalesce(n.anul, 0::numeric) as anulacion,
    p.apm_a1 + coalesce(n.cred, 0::numeric) - coalesce(n.anul, 0::numeric) as programado_vigente,
    coalesce(c.cert, 0::numeric) + coalesce(k.aprob, 0::numeric) as certificado,
    p.apm_a1 + coalesce(n.cred, 0::numeric) - coalesce(n.anul, 0::numeric) - coalesce(c.cert, 0::numeric) - coalesce(k.aprob, 0::numeric) as saldo,
    p.apm_a2 + coalesce(v.p2, 0::numeric) as previsto_a2,
    p.apm_a3 + coalesce(v.p3, 0::numeric) as previsto_a3,
    coalesce(k.pend, 0::numeric) as cert_pend
   from poi.partida p
     left join (select llave, sum(credito) cred, sum(anulacion) anul from poi.nmp where estado = 'APROBADO' group by llave) n on n.llave = p.llave
     left join (select llave, sum(monto) cert from poi.ccp where estado = 'APROBADO' group by llave) c on c.llave = p.llave
     left join (select i.llave, sum(i.monto) filter (where t.estado = 'APROBADO') aprob, sum(i.monto) filter (where t.estado in ('POR DERIVAR', 'ENVIADO')) pend
                  from poi.cert_item i join poi.cert t on t.id = i.cert_id where t.numero is not null group by i.llave) k on k.llave = p.llave
     left join (select llave, sum(prevision_2028) p2, sum(prevision_2029) p3 from poi.prevision where estado = 'APROBADO' group by llave) v on v.llave = p.llave;

create or replace function poi.resolver_cert(s jsonb, p jsonb) returns jsonb
language plpgsql as $$
declare c poi.cert; est text := upper(poi.t(p ->> 'estado', 20)); obs text := poi.t(p ->> 'observacion', 1000); opp boolean := s ->> 'r' = 'OPP';
begin
  select * into c from poi.cert where numero = poi.t(p ->> 'numero', 30) for update;
  if not opp and not coalesce(poi.cert_revisa(s ->> 'cc', c.via), false) then perform poi.falla('Tu usuario no puede resolver esta solicitud.'); end if;
  if c.id is null then perform poi.falla('No existe la solicitud.'); end if;
  if c.estado not in ('POR DERIVAR', 'ENVIADO') then perform poi.falla('La solicitud ' || c.numero || ' ya está ' || lower(c.estado) || '.'); end if;
  if opp and c.estado = 'POR DERIVAR' then perform poi.falla('La solicitud ' || c.numero || ' está en ' || c.via || ': todavía no la deriva a OPP.'); end if;
  if not opp and c.estado = 'ENVIADO' then perform poi.falla('La solicitud ' || c.numero || ' ya está en OPP.'); end if;
  if est not in ('OBSERVADO', case when opp then 'APROBADO' else 'DERIVADO' end) then perform poi.falla('Estado no válido.'); end if;
  if est = 'OBSERVADO' and coalesce(obs, '') = '' then perform poi.falla('Escribe la observación para el área.'); end if;
  if est = 'DERIVADO' then
    update poi.cert set estado = 'ENVIADO', derivado = now(), derivado_por = s ->> 'u', siaf = nullif(poi.t(p ->> 'siaf', 30), '') where id = c.id;
  else
    update poi.cert set estado = est, observacion = nullif(obs, ''), resuelto = now(), resuelto_por = s ->> 'u',
           observado_por = case when est = 'OBSERVADO' then case when opp then 'OPP' else c.via end end where id = c.id;
  end if;
  perform poi.hist_evento(s ->> 'u', 'resolverCert', c.centro_costo, c.periodo,
    (case est when 'APROBADO' then 'Aprobó' when 'DERIVADO' then 'Derivó a OPP' else 'Observó' end) || ' la certificación ' || c.numero);
  return jsonb_build_object('ok', true, 'numero', c.numero, 'estado', est);
end $$;

-- w: '*' todas, 'via:OA' / 'via:OGRH' las que revisa esa oficina, o un centro de costo
create or replace function poi.cert_json(w text, per int) returns jsonb
language sql stable as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'numero', c.numero, 'cc', c.centro_costo, 'estado', c.estado, 'asunto', coalesce(c.asunto, ''), 'solicitante', coalesce(c.solicitante, ''),
           'via', coalesce(c.via, ''), 'justificacion', coalesce(c.justificacion, ''), 'siaf', coalesce(c.siaf, ''), 'observado_por', coalesce(c.observado_por, ''),
           'derivado', coalesce(to_char(c.derivado at time zone 'America/Lima', 'DD/MM/YYYY HH24:MI'), ''), 'derivado_por', coalesce(c.derivado_por, ''),
           'uo', (select coalesce(max(a.unidad_organica), '') from poi.ao a where a.centro_costo = c.centro_costo and a.periodo = c.periodo),
           'cui', (select coalesce(string_agg(distinct a.cod_producto, ', '), '') from poi.cert_item i join poi.ao a on a.id_ao = i.id_ao where i.cert_id = c.id and a.cod_producto like '2%'),
           'anio', c.periodo::text,
           'fecha', to_char(c.registrado at time zone 'America/Lima', 'DD/MM/YYYY HH24:MI'), 'observacion', coalesce(c.observacion, ''),
           'resuelto', coalesce(to_char(c.resuelto at time zone 'America/Lima', 'DD/MM/YYYY HH24:MI'), ''), 'resuelto_por', coalesce(c.resuelto_por, ''),
           'total', (select coalesce(sum(i.monto), 0) from poi.cert_item i where i.cert_id = c.id),
           'items', (select coalesce(jsonb_agg(to_jsonb(i) - 'cert_id' - 'id' order by i.item), '[]') from poi.cert_item i where i.cert_id = c.id))
         order by c.registrado desc), '[]')
    from poi.cert c
   where c.periodo = per and c.numero is not null and (w = '*' or c.centro_costo = w or 'via:' || c.via = w)
$$;

do $do$ declare d text; o text; begin
  -- datos: monto en trámite de certificación por partida
  d := pg_get_functiondef('poi.datos(jsonb,text,integer)'::regprocedure);
  if position('cert_pend' in d) = 0 then
    o := d; d := replace(d, $q$'anulacion_en_revision', coalesce(r.pend, 0)$q$, $q$'anulacion_en_revision', coalesce(r.pend, 0), 'cert_pend', s2.cert_pend$q$);
    if d = o then raise exception 'datos cambió: revisar el parche'; end if; execute d;
  end if;
  -- cert_ext: solicitudes que revisa OA/UA u OGRH
  d := pg_get_functiondef('poi.cert_ext(jsonb,jsonb,text,integer)'::regprocedure);
  if position('cert_visto' in d) = 0 then
    o := d; d := replace(d, $q$return r || jsonb_build_object('cert', poi.cert_json(cc, per));$q$, $q$return r || jsonb_build_object('cert', poi.cert_json(cc, per))
    || case when cc in ('OA', 'UA') then jsonb_build_object('cert_visto', poi.cert_json('via:OA', per))
            when cc = 'OGRH' then jsonb_build_object('cert_visto', poi.cert_json('via:OGRH', per)) else '{}'::jsonb end;$q$);
    if d = o then raise exception 'cert_ext cambió: revisar el parche'; end if; execute d;
  end if;
  -- enviar_nmp: respeta lo certificado y lo que está en trámite
  d := pg_get_functiondef('poi.enviar_nmp'::regproc);
  if position('cert_pend' in d) = 0 then
    o := d; d := replace(d, $q$q.estado like 'EN REVISI%'), 0) pend$q$, $q$q.estado like 'EN REVISI%'), 0) + sd.cert_pend pend$q$);
    if d = o then raise exception 'enviar_nmp (saldo) cambió'; end if;
    o := d; d := replace(d, $q$    select * into pr from poi.partida where llave = x.llave;
    insert into _nr$q$, $q$    disp := (select sum(ci.monto) from poi.cert_item ci join poi.cert c on c.id = ci.cert_id where ci.id_rec = x.id_rec and c.estado in ('POR DERIVAR', 'ENVIADO', 'APROBADO'));
    if disp > poi.suma(m) then errores := errores || ('Recurso "' || x.recurso || '": tiene S/ ' || poi.fmt(disp) || ' certificado o en trámite; no puede quedar en S/ ' || poi.fmt(poi.suma(m)) || '.'); end if;
    select * into pr from poi.partida where llave = x.llave;
    insert into _nr$q$);
    if d = o then raise exception 'enviar_nmp (recurso) cambió'; end if;
    o := d; d := replace(d, $q$  -- ===== Anexo 03: recursos =====$q$, $q$  perform pg_advisory_xact_lock(2027001);
  -- ===== Anexo 03: recursos =====$q$);
    if d = o then raise exception 'enviar_nmp (bloqueo) cambió'; end if; execute d;
  end if;
  -- enviar_cert: vía, justificación y saldo de la partida
  d := pg_get_functiondef('poi.enviar_cert'::regproc);
  if position('cert_via' in d) = 0 then
    o := d; d := replace(d, $q$dni text; ruc text; errs$q$, $q$dni text; ruc text; v_via text; v_est text; errs$q$);
    if d = o then raise exception 'enviar_cert (1)'; end if;
    o := d; d := replace(d, $q$  insert into poi.cert (periodo, centro_costo, asunto, solicitante) values (per, cc, poi.t(p ->> 'asunto', 300), s ->> 'u') returning id into v_id;$q$,
$q$  if length(coalesce(poi.t(p ->> 'justificacion', 3000), '')) < 20 then perform poi.falla('Escribe la justificación de la certificación (mínimo 20 caracteres).'); end if;
  perform pg_advisory_xact_lock(2027001);
  insert into poi.cert (periodo, centro_costo, asunto, justificacion, solicitante) values (per, cc, poi.t(p ->> 'asunto', 300), poi.t(p ->> 'justificacion', 3000), s ->> 'u') returning id into v_id;$q$);
    if d = o then raise exception 'enviar_cert (2)'; end if;
    o := d; d := replace(d, $q$telefono, correo, dni, monto)$q$, $q$telefono, correo, dni, monto, llave)$q$);
    if d = o then raise exception 'enviar_cert (3)'; end if;
    o := d; d := replace(d, $q$nullif(dni, ''), m);$q$, $q$nullif(dni, ''), m, rec.llave);$q$);
    if d = o then raise exception 'enviar_cert (4)'; end if;
    o := d; d := replace(d, $q$coalesce(max(r.total_a1), 0) - coalesce($q$, $q$least(coalesce(max(r.total_a1), 0), (select min(poi.suma(nr.despues)) from poi.nmp_recurso nr where nr.id_rec = ci.id_rec
                   and exists (select 1 from poi.nmp q where q.numero = nr.numero and q.estado like 'EN REVISI%'))) - coalesce($q$);
    if d = o then raise exception 'enviar_cert (5)'; end if;
    o := d; d := replace(d, $q$c.estado in ('ENVIADO', 'APROBADO')$q$, $q$c.estado in ('POR DERIVAR', 'ENVIADO', 'APROBADO')$q$);
    if d = o then raise exception 'enviar_cert (6)'; end if;
    o := d; d := replace(d, $q$  if array_length(errs, 1) > 0 then$q$, $q$  -- Saldo de la partida (PIM menos certificado, en trámite y anulaciones de NMP en revisión)
  select errs || coalesce(array_agg('Partida ' || x.clasificador || ' (meta ' || x.sec_func || '): se pide S/ ' || poi.fmt(x.pide) || ' y el saldo de la partida es S/ ' || poi.fmt(x.disp) || '.'), '{}')
    into errs
    from (select min(ci.clasificador) clasificador, min(ci.sec_func) sec_func, sum(ci.monto) pide,
                 max(sd.saldo - sd.cert_pend) - coalesce((select sum(q.anulacion) from poi.nmp q where q.llave = ci.llave and q.estado like 'EN REVISI%'), 0) disp
            from poi.cert_item ci join poi.saldo_m sd on sd.llave = ci.llave where ci.cert_id = v_id group by ci.llave) x
   where x.pide > x.disp;
  -- Quién la solicita a la UP: una sola vía por solicitud
  select min(poi.cert_via(clasificador)) into v_via from poi.cert_item where cert_id = v_id;
  if exists (select 1 from poi.cert_item where cert_id = v_id and poi.cert_via(clasificador) <> v_via) then
    errs := errs || 'Separa la solicitud en dos: una con los gastos de personal (van por OGRH) y otra con los bienes, servicios y activos (van por OA).'::text;
  end if;
  v_est := case when poi.cert_revisa(cc, v_via) then 'ENVIADO' else 'POR DERIVAR' end;
  if array_length(errs, 1) > 0 then$q$);
    if d = o then raise exception 'enviar_cert (7)'; end if;
    o := d; d := replace(d, $q$update poi.cert set numero = v_num where id = v_id;$q$, $q$update poi.cert set numero = v_num, via = v_via, estado = v_est,
         derivado = case when v_est = 'ENVIADO' then now() end, derivado_por = case when v_est = 'ENVIADO' then s ->> 'u' end where id = v_id;$q$);
    if d = o then raise exception 'enviar_cert (8)'; end if;
    o := d; d := replace(d, $q$'total', tot, 'lineas', i)$q$, $q$'total', tot, 'lineas', i, 'via', v_via, 'estado', v_est)$q$);
    if d = o then raise exception 'enviar_cert (9)'; end if; execute d;
  end if;
end $do$;
