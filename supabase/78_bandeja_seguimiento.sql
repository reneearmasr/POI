-- 78 · Avance físico (SM1) y reprogramación (SM2) en la Bandeja, con la revisión previa del asistente de UPO
-- La Bandeja solo reúne lo enviado: se valida, observa o aplica en la ficha, con las reglas de 76 y 77. La unidad nunca recibe la revisión previa.
-- Requiere 73, 76 y 77. Se puede volver a ejecutar. Si se reejecutan 73, 76 o 77, ejecutar 78 después.
begin;
set local lock_timeout = '4s';
alter table poi.revision_previa_nota drop constraint if exists revision_previa_nota_tipo_check;
alter table poi.revision_previa_nota add constraint revision_previa_nota_tipo_check check (tipo in ('NMP', 'CERT', 'SM1', 'SM2'));

create or replace function poi.atencion_accion(rol_poi text, accion text) returns boolean language sql immutable set search_path to 'pg_catalog' as $f$
  select coalesce((rol_poi = 'SEC_UP' and accion in ('resolverNMP', 'resolverCert')) or (rol_poi in ('ASIS_UP', 'ASIS_UPO') and accion = 'revisionPrevia'), false)
$f$;
create or replace function poi.sm_accion(rol_poi text, accion text) returns boolean language sql immutable set search_path to 'pg_catalog' as $f$
  select coalesce((accion in ('seguimientoFisico', 'reprogramacionFisica') and rol_poi in ('UNIDAD', 'JEFE_UO', 'SEC_UP', 'SEC_UPO', 'ASIS_UP', 'ASIS_UPO', 'JEFE_UP', 'JEFE_UPO', 'JEFE_OPP'))
    or (accion = 'bandejaFisica' and rol_poi in ('UNIDAD', 'JEFE_UO', 'SEC_UPO', 'ASIS_UPO', 'JEFE_UPO', 'JEFE_OPP')), false)
$f$;

-- Centros que ve cada rol. Nulo: todos. Vacío: ninguno (UP no atiende el seguimiento físico)
create or replace function poi.sm_ambito(s jsonb, rol_poi text, perfil jsonb, cc text) returns text[] language sql stable set search_path to 'pg_catalog' as $f$
  select case when r = 'ADMIN' then null when r in ('UNIDAD', 'JEFE_UO') and coalesce(cc, '') <> '' then array[cc] when r in ('SEC_UPO', 'ASIS_UPO', 'JEFE_UPO', 'JEFE_OPP') then poi.atencion_centros(perfil) else '{}' end
    from poi.contribucion_rol(s, rol_poi) r
$f$;

-- Envío que espera revisión. La marca cambia con cada reenvío: así una revisión previa anterior deja de valer
create or replace function poi.sm_envio(que text, num text, per int) returns table (cc text, marca text) language sql stable set search_path to 'pg_catalog' as $f$
  select f.cc, f.version::text from poi.sm_ficha f where que = 'SM1' and f.periodo = per and f.mes::text || '|' || f.cc || '|' || f.aoi = num and f.estado in ('REMITIDO', 'SUBSANADO')
  union all
  select x.cc, x.version::text from poi.sm_repro x where que = 'SM2' and x.periodo = per and x.folio::text = num and x.estado = 'EN_REVISION'
$f$;
create or replace function poi.sm_previas(cs text[], per int, solo text default null) returns jsonb language sql stable set search_path to 'pg_catalog' as $f$
  select coalesce(jsonb_agg(jsonb_build_object('tipo', q.tipo, 'ref', q.ref, 'sugerencia', q.sugerencia, 'comentario', q.comentario,
      'por', coalesce((select nullif(u.nombre, '') from poi.usuario u where u.usuario = q.actor), q.actor), 'fecha', to_char(q.fecha at time zone 'America/Lima', 'DD/MM/YYYY HH24:MI'))), '[]')
    from (select distinct on (v.tipo, v.ref) v.* from poi.revision_previa_nota v where v.tipo in ('SM1', 'SM2') and v.periodo = per and (cs is null or v.cc = any(cs)) and (solo is null or v.ref = solo) order by v.tipo, v.ref, v.id desc) q
    join lateral poi.sm_envio(q.tipo, q.ref, per) e on e.marca = q.marca
$f$;
create or replace function poi.sm_previa(actor text, perfil jsonb, p jsonb) returns jsonb language plpgsql set search_path to 'pg_catalog' as $f$
declare t text := p ->> 'tipo'; num text := poi.t(p ->> 'numero', 80); sug text := p ->> 'sugerencia'; com text := btrim(coalesce(p ->> 'comentario', '')); e record;
  per int := case when coalesce(p ->> 'periodo', '') ~ '^\d{4}$' then (p ->> 'periodo')::int else poi.per_activo() end;
begin
  if perfil ->> 'rol_poi' is distinct from 'ASIS_UPO' then perform poi.falla('La revisión previa la prepara el asistente de UPO.'); end if;
  if coalesce(sug, '') not in ('CONFORME', 'OBSERVAR') then perform poi.falla('Elige «Conforme» u «Observar».'); end if;
  if length(com) > 600 or (sug = 'OBSERVAR' and length(com) < 10) then perform poi.falla('Escribe qué se debe observar (de 10 a 600 caracteres).'); end if;
  if not exists (select 1 from poi.periodo z where z.anio_ini = per and z.estado = 'ACTIVO') then perform poi.falla('Periodo cerrado: solo consulta.'); end if;
  select * into e from poi.sm_envio(t, num, per);
  if e.cc is null or not e.cc = any(poi.atencion_centros(perfil)) then perform poi.falla('La solicitud ya fue atendida o no pertenece a tus centros de costo.'); end if;
  insert into poi.revision_previa_nota (tipo, ref, cc, periodo, marca, sugerencia, comentario, actor) values (t, num, e.cc, per, e.marca, sug, com, actor);
  return jsonb_build_object('ok', true, 'nota', (select x from jsonb_array_elements(poi.sm_previas(array[e.cc], per, num)) x where x ->> 'tipo' = t));
end $f$;

-- Lo enviado que sigue en trámite. Lo usan la Bandeja y las alertas
create or replace function poi.sm_tramites(cs text[], per int) returns table (tipo text, ref text, cc text, aoi text, nom text, mes int, folio int, estado text, n int, um text, meta numeric, eje numeric, envio text, dias int) language sql stable set search_path to 'pg_catalog' as $f$
  select 'SM1', f.mes || '|' || f.cc || '|' || f.aoi, f.cc, f.aoi, f.nodos -> 0 ->> 'nom', f.mes, null::int, f.estado, null::int, f.nodos -> 0 ->> 'um', (f.nodos -> 0 -> 'm' ->> (f.mes - 1))::numeric, (f.total ->> 'a')::numeric, f.envio,
         greatest(0, (now() at time zone 'America/Lima')::date - (f.actualizado at time zone 'America/Lima')::date)
    from poi.sm_ficha f where f.periodo = per and (cs is null or f.cc = any(cs)) and f.estado in ('REMITIDO', 'SUBSANADO', 'OBSERVADO', 'EN_CORRECCION')
     and exists (select 1 from poi.ao b where b.periodo = per and b.centro_costo = f.cc and coalesce(nullif(b.aoi_codigo, ''), b.id_ao) = f.aoi)
  union all
  select 'SM2', x.folio::text, x.cc, x.aoi, x.nodos -> 0 ->> 'nom', null, x.folio, x.estado, jsonb_array_length(x.cambios), x.nodos -> 0 ->> 'um', null, null, x.envio,
         greatest(0, (now() at time zone 'America/Lima')::date - (x.actualizado at time zone 'America/Lima')::date)
    from poi.sm_repro x where x.periodo = per and (cs is null or x.cc = any(cs)) and x.estado in ('EN_REVISION', 'OBSERVADA', 'CONFORME')
$f$;
create or replace function poi.sm_bandeja(s jsonb, rol_poi text, perfil jsonb, v_cc text, per0 int) returns jsonb language plpgsql stable set search_path to 'pg_catalog' as $f$
declare rol text := poi.contribucion_rol(s, rol_poi); cs text[] := poi.sm_ambito(s, rol_poi, perfil, v_cc); per int := coalesce(per0, poi.per_activo()); uni boolean := rol in ('UNIDAD', 'JEFE_UO'); activo boolean; l jsonb;
begin
  if rol not in ('ADMIN', 'UNIDAD', 'JEFE_UO', 'SEC_UPO', 'ASIS_UPO', 'JEFE_UPO', 'JEFE_OPP') then perform poi.falla('Tu rol no permite esta operación.'); end if;
  if uni and cardinality(cs) = 0 then perform poi.falla('Tu usuario no tiene centro de costo.'); end if;
  select z.estado = 'ACTIVO' into activo from poi.periodo z where z.anio_ini = per;
  activo := coalesce(activo, false);
  -- La unidad ve lo suyo en trámite; UPO y OPP, lo que les toca atender
  select coalesce(jsonb_agg(jsonb_build_object('tipo', q.tipo, 'ref', q.ref, 'cc', q.cc, 'aoi', q.aoi, 'nom', q.nom, 'mes', q.mes, 'folio', q.folio, 'estado', q.estado, 'n', q.n, 'um', q.um, 'meta', q.meta, 'eje', q.eje, 'dias', q.dias,
      'cerrado', q.tipo = 'SM1' and not coalesce((select c.abierto from poi.sm_corte c where c.periodo = per and c.mes = q.mes), false),
      'toca', activo and case when uni then rol = 'UNIDAD' and q.estado in ('OBSERVADO', 'EN_CORRECCION', 'OBSERVADA') when q.estado = 'CONFORME' then rol = 'ADMIN'
                              else rol = 'ASIS_UPO' or (rol in ('ADMIN', 'SEC_UPO') and q.envio is distinct from s ->> 'u') end)
      order by q.dias desc, q.mes, q.cc, q.aoi), '[]') into l
    from poi.sm_tramites(cs, per) q where uni or q.estado in ('REMITIDO', 'SUBSANADO', 'EN_REVISION', 'CONFORME');
  return jsonb_build_object('ok', true, 'lista', l, 'prepara', rol = 'ASIS_UPO' and activo) || case when uni then '{}' else jsonb_build_object('previas', poi.sm_previas(cs, per)) end;
end $f$;

create or replace function poi.sm_alertas(j jsonb, s jsonb, rol_poi text, perfil jsonb, v_cc text, per0 int) returns jsonb language plpgsql stable set search_path to 'pg_catalog' as $f$
declare cs text[] := poi.sm_ambito(s, rol_poi, perfil, v_cc); per int := coalesce(per0, poi.per_activo()); l jsonb; nmes text[] := '{Enero,Febrero,Marzo,Abril,Mayo,Junio,Julio,Agosto,Setiembre,Octubre,Noviembre,Diciembre}';
begin
  if cs is null and coalesce(v_cc, '') <> '' then cs := array[v_cc]; end if;
  select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('k', case when q.tipo = 'SM1' then case when q.estado in ('REMITIDO', 'SUBSANADO') then 'sm1_revisar' else 'sm1_obs' end
        else case q.estado when 'EN_REVISION' then 'sm2_revisar' when 'CONFORME' then 'sm2_aplicar' else 'sm2_obs' end end,
      'cc', q.cc, 'id', case when q.tipo = 'SM1' then q.aoi else 'SM2-' || per || '-' || lpad(q.ref, 4, '0') end, 't', case when q.tipo = 'SM1' then nmes[q.mes] || ' · ' else '' end || q.nom, 'd', q.dias, 'f', case when q.dias >= 5 then 1 end)) order by q.dias desc, q.cc, q.ref)
    into l from poi.sm_tramites(cs, per) q;
  return case when l is null then j else j || jsonb_build_object('alertas', coalesce(j -> 'alertas', '[]') || l) end;
end $f$;

do $p$
declare r text; f text;
begin
  foreach f in array array['atencion_accion(text, text)', 'sm_accion(text, text)', 'sm_ambito(jsonb, text, jsonb, text)', 'sm_envio(text, text, int)', 'sm_previas(text[], int, text)', 'sm_previa(text, jsonb, jsonb)', 'sm_tramites(text[], int)', 'sm_bandeja(jsonb, text, jsonb, text, int)', 'sm_alertas(jsonb, jsonb, text, jsonb, text, int)'] loop
    execute 'revoke all on function poi.' || f || ' from public';
    for r in select rolname from pg_roles where rolname in ('anon', 'authenticated') loop execute format('revoke all on function poi.%s from %I', f, r); end loop;
  end loop;
end $p$;

do $x$
declare d text := pg_get_functiondef('public.poi_api(jsonb)'::regprocedure); k int;
  a text[] := array['''sm2'', true,', '    if accion = ''revisionPrevia'' then return poi.atencion_previa(s ->> ''u'', perfil, p); end if;',
    '    when ''reprogramacionFisica'' then return poi.sm_repro_api(s, rol_poi, cc, per, p);',
    'return poi.atencion_alertas(poi.acceso_alertas(poi.alertas_poi(s, cc, per), rol_poi, perfil, cc), perfil, per);'];
  b text[] := array['''sm2'', true, ''sm_bandeja'', poi.contribucion_rol(s, rol_poi) not in ('''', ''SEC_UP'', ''ASIS_UP'', ''JEFE_UP''),',
    '    if accion = ''revisionPrevia'' and p ->> ''tipo'' in (''SM1'', ''SM2'') then return poi.sm_previa(s ->> ''u'', perfil, p); end if;' || chr(10) || a[2],
    a[3] || chr(10) || '    when ''bandejaFisica'' then return poi.sm_bandeja(s, rol_poi, perfil, cc, per);',
    'return poi.sm_alertas(poi.atencion_alertas(poi.acceso_alertas(poi.alertas_poi(s, cc, per), rol_poi, perfil, cc), perfil, per), s, rol_poi, perfil, cc, per);'];
begin
  if position('poi.sm_bandeja(' in d) > 0 then return; end if;
  for k in 1 .. 4 loop
    if length(d) - length(replace(d, a[k], '')) <> length(a[k]) then raise exception 'poi_api: no coincide la línea %', k; end if;
    d := replace(d, a[k], b[k]);
  end loop;
  execute d;
end $x$;
commit;
