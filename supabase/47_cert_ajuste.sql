-- 47. Ampliación y rebaja de certificaciones (23/12/2026)
-- El ajuste es una solicitud nueva (cert.tipo AMPLIACION o REBAJA) vinculada a la certificación inicial aprobada (cert.base).
-- Sus líneas guardan el monto con signo: la rebaja es negativa. Así, lo certificado sigue siendo la suma de lo aprobado.
-- Ampliación: reserva saldo desde que se envía. Rebaja: solo libera saldo cuando OPP la aprueba.
-- Un solo ajuste en trámite por certificación. Se puede volver a ejecutar.
alter table poi.cert add column if not exists tipo text not null default 'INICIAL';
alter table poi.cert add column if not exists base text;
alter table poi.cert add column if not exists previo jsonb;
alter table poi.cert_item add column if not exists item_base integer;
do $m$ begin
  if not exists (select 1 from pg_constraint where conname = 'cert_tipo_ck' and conrelid = 'poi.cert'::regclass) then
    alter table poi.cert add constraint cert_tipo_ck check (tipo in ('INICIAL', 'AMPLIACION', 'REBAJA') and (tipo = 'INICIAL') = (base is null));
  end if;
end $m$;
create index if not exists cert_base_ix on poi.cert (base) where base is not null;

create or replace function poi.cert_ajuste(s jsonb, cc text, p jsonb)
 returns jsonb language plpgsql
as $function$
declare
  per int := poi.per_activo(); b poi.cert; bi poi.cert_item; v_tipo text := upper(coalesce(poi.t(p ->> 'tipo', 20), '')); v_nom text; v_id int; v_num text; v_est text;
  e jsonb; m numeric; vig numeric; tot numeric := 0; n int := 0; errs text[] := '{}'; v_pend text;
begin
  if v_tipo not in ('AMPLIACION', 'REBAJA') then perform poi.falla('Indica si es ampliación o rebaja.'); end if;
  v_nom := case v_tipo when 'REBAJA' then 'rebaja' else 'ampliación' end;
  if jsonb_typeof(p -> 'items') is distinct from 'array' then perform poi.falla('Escribe el monto en al menos una línea.'); end if;
  if length(coalesce(poi.t(p ->> 'justificacion', 3000), '')) < 20 then perform poi.falla('Escribe la justificación de la ' || v_nom || ' (mínimo 20 caracteres).'); end if;
  perform pg_advisory_xact_lock(2027001);
  select * into b from poi.cert where numero = poi.t(p ->> 'base', 30);
  if b.id is null or b.centro_costo <> cc or b.periodo <> per then perform poi.falla('La certificación no pertenece a ' || cc || '.'); end if;
  if b.tipo <> 'INICIAL' then perform poi.falla('El ajuste se pide sobre la certificación inicial (' || b.base || ').'); end if;
  if b.estado <> 'APROBADO' then perform poi.falla('Solo se amplía o rebaja una certificación aprobada.'); end if;
  select numero into v_pend from poi.cert where base = b.numero and estado in ('POR DERIVAR', 'ENVIADO') limit 1;
  if v_pend is not null then perform poi.falla(b.numero || ' ya tiene un ajuste en trámite (' || v_pend || '). Espera a que se resuelva.'); end if;
  insert into poi.cert (periodo, centro_costo, asunto, justificacion, solicitante, tipo, base, siaf, via, previo)
  values (per, cc, b.asunto, poi.t(p ->> 'justificacion', 3000), s ->> 'u', v_tipo, b.numero, b.siaf, b.via,
    -- Monto vigente de cada partida de la CCP antes de este ajuste (columna «a» del Anexo N° 04)
    (select jsonb_agg(jsonb_build_object('sec_func', x.sec_func, 'fuente', x.fuente, 'clasificador', x.clasificador, 'monto', x.monto))
       from (select i.sec_func, i.fuente, i.clasificador, sum(i.monto) monto from poi.cert_item i join poi.cert c on c.id = i.cert_id
              where c.id = b.id or (c.base = b.numero and c.estado = 'APROBADO') group by 1, 2, 3) x))
  returning id into v_id;
  for e in select value from jsonb_array_elements(p -> 'items') loop
    select * into bi from poi.cert_item where cert_id = b.id and item = case when coalesce(e ->> 'item', '') ~ '^\d{1,5}$' then (e ->> 'item')::int end;
    if not found then errs := errs || ('La línea ' || coalesce(e ->> 'item', '?') || ' no existe en ' || b.numero || '.'); continue; end if;
    if exists (select 1 from poi.cert_item where cert_id = v_id and item_base = bi.item) then errs := errs || ('Línea ' || bi.item || ': está repetida.'); continue; end if;
    m := case when coalesce(e ->> 'monto', '') ~ '^\d+(\.\d+)?$' then round((e ->> 'monto')::numeric, 2) end;
    if m is null or m <= 0 then errs := errs || ('Línea ' || bi.item || ': el monto debe ser mayor que 0.'); continue; end if;
    vig := bi.monto + coalesce((select sum(i.monto) from poi.cert_item i join poi.cert c on c.id = i.cert_id where c.base = b.numero and c.estado = 'APROBADO' and i.item_base = bi.item), 0);
    if v_tipo = 'REBAJA' and m > vig then errs := errs || ('Línea ' || bi.item || ': se rebaja S/ ' || poi.fmt(m) || ' y lo certificado vigente es S/ ' || poi.fmt(vig) || '.'); continue; end if;
    if v_tipo = 'AMPLIACION' and not exists (select 1 from poi.pm3_recurso r where r.id_rec = bi.id_rec and r.estado = 'ACTIVA') then
      errs := errs || ('Línea ' || bi.item || ': el recurso ' || bi.recurso || ' ya no está priorizado en el PA 3.'); continue; end if;
    n := n + 1;
    insert into poi.cert_item (cert_id, item, item_base, id_ao, id_rec, sec_func, tarea, tarea_nombre, recurso, recurso_nombre, fuente, rubro, clasificador,
                               item_siga, item_desc, organo, objeto, armadas, plazo, nombre, ruc, telefono, correo, dni, monto, llave)
    values (v_id, n, bi.item, bi.id_ao, bi.id_rec, bi.sec_func, bi.tarea, bi.tarea_nombre, bi.recurso, bi.recurso_nombre, bi.fuente, bi.rubro, bi.clasificador,
            bi.item_siga, bi.item_desc, bi.organo, bi.objeto, bi.armadas, bi.plazo, bi.nombre, bi.ruc, bi.telefono, bi.correo, bi.dni,
            case v_tipo when 'REBAJA' then -m else m end, bi.llave);
    tot := tot + m;
  end loop;
  if n = 0 and array_length(errs, 1) is null then errs := errs || 'Escribe el monto en al menos una línea.'::text; end if;
  if v_tipo = 'AMPLIACION' then
    -- Mismos topes que una solicitud nueva: saldo del recurso (PA 3) y de la partida
    select errs || coalesce(array_agg('Recurso ' || x.recurso || ' (' || x.recurso_nombre || '): se amplía S/ ' || poi.fmt(x.pide) || ' y el saldo por certificar es S/ ' || poi.fmt(x.saldo) || '.'), '{}')
      into errs
      from (select ci.id_rec, min(ci.recurso) recurso, min(ci.recurso_nombre) recurso_nombre, sum(ci.monto) pide,
                   least(coalesce(max(r.total_a1), 0), (select min(poi.suma(nr.despues)) from poi.nmp_recurso nr where nr.id_rec = ci.id_rec
                     and exists (select 1 from poi.nmp q where q.numero = nr.numero and q.estado like 'EN REVISI%')))
                   - coalesce((select sum(o.monto) from poi.cert_item o join poi.cert c on c.id = o.cert_id
                                where o.id_rec = ci.id_rec and c.id <> v_id and (c.estado = 'APROBADO' or (c.estado in ('POR DERIVAR', 'ENVIADO') and o.monto > 0))), 0) saldo
              from poi.cert_item ci left join poi.pm3_recurso r on r.id_rec = ci.id_rec
             where ci.cert_id = v_id group by ci.id_rec) x
     where x.pide > x.saldo;
    select errs || coalesce(array_agg('Partida ' || x.clasificador || ' (meta ' || x.sec_func || '): se amplía S/ ' || poi.fmt(x.pide) || ' y el saldo de la partida es S/ ' || poi.fmt(x.disp) || '.'), '{}')
      into errs
      from (select min(ci.clasificador) clasificador, min(ci.sec_func) sec_func, sum(ci.monto) pide,
                   max(sd.saldo - sd.cert_pend) - coalesce((select sum(q.anulacion) from poi.nmp q where q.llave = ci.llave and q.estado like 'EN REVISI%'), 0) disp
              from poi.cert_item ci join poi.saldo_m sd on sd.llave = ci.llave where ci.cert_id = v_id group by ci.llave) x
     where x.pide > x.disp;
  end if;
  if array_length(errs, 1) > 0 then
    delete from poi.cert where id = v_id;
    return jsonb_build_object('ok', false, 'error', 'La ' || v_nom || ' tiene observaciones; no se envió.', 'detalle', to_jsonb(errs));
  end if;
  v_est := case when poi.cert_revisa(cc, b.via) then 'ENVIADO' else 'POR DERIVAR' end;
  v_num := 'CERT-' || per || '-' || lpad((select count(*) from poi.cert where periodo = per and numero is not null)::int + 1 || '', 4, '0');
  update poi.cert set numero = v_num, estado = v_est,
         derivado = case when v_est = 'ENVIADO' then now() end, derivado_por = case when v_est = 'ENVIADO' then s ->> 'u' end where id = v_id;
  perform poi.hist_evento(s ->> 'u', 'enviarCert', cc, per, 'Envió la ' || v_nom || ' ' || v_num || ' de ' || b.numero || ' por S/ ' || poi.fmt(tot));
  return jsonb_build_object('ok', true, 'numero', v_num, 'total', tot, 'lineas', n, 'via', b.via, 'estado', v_est, 'tipo', v_tipo, 'base', b.numero);
end $function$;
revoke all on function poi.cert_ajuste(jsonb, text, jsonb) from public, anon, authenticated;

do $m$
declare d text; a text; o text;
begin
  -- Lo aprobado cuenta con su signo; lo que está en trámite solo cuenta si reserva saldo
  d := pg_get_functiondef('poi.enviar_cert(jsonb,text,jsonb)'::regprocedure);
  if position('cert_ajuste' in d) = 0 then
    a := d;
    d := replace(d, $q$  if jsonb_typeof(p -> 'items') <> 'array'$q$, $q$  if coalesce(p ->> 'base', '') <> '' then return poi.cert_ajuste(s, cc, p); end if;
  if jsonb_typeof(p -> 'items') <> 'array'$q$);
    if d = a then raise exception 'enviar_cert: punto 1'; end if;
    a := d;
    d := replace(d, $q$c.id <> v_id and c.estado in ('POR DERIVAR', 'ENVIADO', 'APROBADO'))$q$, $q$c.id <> v_id and (c.estado = 'APROBADO' or (c.estado in ('POR DERIVAR', 'ENVIADO') and o.monto > 0)))$q$);
    if d = a then raise exception 'enviar_cert: punto 2'; end if;
    execute d;
  end if;
  d := pg_get_functiondef('poi.enviar_nmp(jsonb,text,jsonb)'::regprocedure);
  if position('ci.monto > 0' in d) = 0 then
    a := d;
    d := replace(d, $q$and c.estado in ('POR DERIVAR', 'ENVIADO', 'APROBADO'))$q$, $q$and (c.estado = 'APROBADO' or (c.estado in ('POR DERIVAR', 'ENVIADO') and ci.monto > 0)))$q$);
    if d = a then raise exception 'enviar_nmp: punto 1'; end if;
    execute d;
  end if;
  d := pg_get_viewdef('poi.saldo_m'::regclass);
  if position('i.monto > ' in d) = 0 then
    a := d;
    d := replace(d, $q$FILTER (WHERE (t.estado = ANY (ARRAY['POR DERIVAR'::text, 'ENVIADO'::text])))$q$, $q$FILTER (WHERE (t.estado = ANY (ARRAY['POR DERIVAR'::text, 'ENVIADO'::text])) AND i.monto > 0)$q$);
    if d = a then raise exception 'saldo_m: punto 1'; end if;
    select coalesce(' with (' || array_to_string(reloptions, ', ') || ')', '') into o from pg_class where oid = 'poi.saldo_m'::regclass;
    execute 'create or replace view poi.saldo_m' || o || ' as ' || d;
  end if;
  -- El ajuste hereda el N° de CCP del SIAF; al derivar se puede cambiar
  d := pg_get_functiondef('poi.resolver_cert(jsonb,jsonb)'::regprocedure);
  if position('c.siaf' in d) = 0 then
    a := d;
    d := replace(d, $q$siaf = nullif(poi.t(p ->> 'siaf', 30), '')$q$, $q$siaf = coalesce(nullif(poi.t(p ->> 'siaf', 30), ''), c.siaf)$q$);
    if d = a then raise exception 'resolver_cert: punto 1'; end if;
    a := d;
    d := replace(d, $q$' la certificación ' || c.numero)$q$, $q$case c.tipo when 'REBAJA' then ' la rebaja ' when 'AMPLIACION' then ' la ampliación ' else ' la certificación ' end || c.numero || coalesce(' de ' || c.base, ''))$q$);
    if d = a then raise exception 'resolver_cert: punto 2'; end if;
    execute d;
  end if;
  d := pg_get_functiondef('poi.cert_json(text,integer)'::regprocedure);
  if position('previo' in d) = 0 then
    a := d;
    d := replace(d, $q$'numero', c.numero, 'cc'$q$, $q$'numero', c.numero, 'tipo', c.tipo, 'base', coalesce(c.base, ''), 'previo', c.previo,
           'ajustes', (select coalesce(jsonb_agg(jsonb_build_object('numero', x.numero, 'tipo', x.tipo, 'estado', x.estado, 'total', (select sum(i.monto) from poi.cert_item i where i.cert_id = x.id)) order by x.id), '[]') from poi.cert x where x.base = c.numero and x.numero is not null), 'cc'$q$);
    if d = a then raise exception 'cert_json: punto 1'; end if;
    a := d;
    d := replace(d, $q$to_jsonb(i) - 'cert_id' - 'id' order by$q$, $q$(to_jsonb(i) - 'cert_id' - 'id') || case when c.tipo = 'INICIAL' then jsonb_build_object('vigente', i.monto + coalesce((select sum(j.monto) from poi.cert_item j join poi.cert x on x.id = j.cert_id where x.base = c.numero and x.estado = 'APROBADO' and j.item_base = i.item), 0)) else '{}'::jsonb end order by$q$);
    if d = a then raise exception 'cert_json: punto 2'; end if;
    execute d;
  end if;
end $m$;
