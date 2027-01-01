-- 73 · Bandeja por procesos: el sectorista de UP atiende notas y certificaciones de sus centros de costo y el asistente de UP prepara la revisión.
-- Va después de 71 y 72. Se puede volver a ejecutar. Las cuentas por unidad y la cuenta OPP siguen igual.
-- La revisión previa no cambia el estado de ninguna solicitud y no se envía a la unidad.
begin;
create table if not exists poi.revision_previa_nota (
  id bigint generated always as identity primary key,
  tipo text not null check (tipo in ('NMP', 'CERT')), ref text not null, cc text not null, periodo int not null, marca text not null,
  sugerencia text not null check (sugerencia in ('CONFORME', 'OBSERVAR')), comentario text not null default '', actor text not null, fecha timestamptz not null default clock_timestamp());
create index if not exists revision_previa_nota_ix on poi.revision_previa_nota (tipo, ref, id desc);

create or replace function poi.atencion_accion(rol_poi text, accion text) returns boolean language sql immutable set search_path to 'pg_catalog'
as $f$ select coalesce((rol_poi = 'SEC_UP' and accion in ('resolverNMP', 'resolverCert')) or (rol_poi = 'ASIS_UP' and accion = 'revisionPrevia'), false) $f$;

create or replace function poi.atencion_centros(perfil jsonb) returns text[] language sql immutable set search_path to 'pg_catalog'
as $f$ select coalesce(array_agg(x), '{}') from jsonb_array_elements_text(coalesce(perfil -> 'centros_poi', '[]')) x $f$;

-- Envío pendiente de una solicitud. Si la unidad corrige y reenvía, la marca cambia y la revisión previa anterior deja de mostrarse.
create or replace function poi.atencion_envio(que text, num text) returns table (cc text, per int, marca text) language sql stable set search_path to 'pg_catalog'
as $f$
  select min(n.centro_costo), min(n.periodo), extract(epoch from max(n.registrado))::text from poi.nmp n where que = 'NMP' and n.numero = num
  having count(*) > 0 and min(n.centro_costo) = max(n.centro_costo) and min(n.periodo) = max(n.periodo) and bool_and(coalesce(n.estado like 'EN REVISI%', false))
  union all
  select c.centro_costo, c.periodo, concat_ws('|', extract(epoch from c.registrado), extract(epoch from c.derivado)) from poi.cert c where que = 'CERT' and c.numero = num and c.estado = 'ENVIADO'
$f$;

create or replace function poi.atencion_previas(centros text[], per int, solo text default null) returns jsonb language sql stable set search_path to 'pg_catalog'
as $f$
  select coalesce(jsonb_agg(jsonb_build_object('tipo', q.tipo, 'ref', q.ref, 'sugerencia', q.sugerencia, 'comentario', q.comentario,
      'por', coalesce((select nullif(u.nombre, '') from poi.usuario u where u.usuario = q.actor), q.actor), 'fecha', to_char(q.fecha at time zone 'America/Lima', 'DD/MM/YYYY HH24:MI'))), '[]')
    from (select distinct on (v.tipo, v.ref) v.* from poi.revision_previa_nota v where v.periodo = per and v.cc = any(centros) and (solo is null or v.ref = solo) order by v.tipo, v.ref, v.id desc) q
    join lateral poi.atencion_envio(q.tipo, q.ref) e on e.marca = q.marca
$f$;

create or replace function poi.atencion_datos(r jsonb, perfil jsonb) returns jsonb language plpgsql stable set search_path to 'pg_catalog'
as $f$
declare rol text := perfil ->> 'rol_poi'; cs text[]; per int; abierto boolean;
begin
  if perfil is null or coalesce((r ->> 'ok')::boolean, false) is false or coalesce(rol, '') not in ('ADMIN', 'SEC_UP', 'ASIS_UP', 'JEFE_UP', 'JEFE_OPP') then return r; end if;
  cs := poi.atencion_centros(perfil); per := (r #>> '{periodo,anio_ini}')::int; abierto := coalesce(r #>> '{periodo,estado}', '') <> 'CERRADO';
  r := r || jsonb_build_object('atencion', jsonb_build_object('puede', rol = 'ADMIN' or (rol = 'SEC_UP' and abierto), 'prepara', rol = 'ASIS_UP' and abierto, 'previas', poi.atencion_previas(cs, per)));
  if rol = 'ADMIN' then return r; end if;
  return r || jsonb_build_object(
    'bandeja', (select coalesce(jsonb_agg(jsonb_build_object('numero', b.numero, 'cc', b.cc, 'fecha', to_char(b.fecha, 'DD/MM/YYYY'), 'credito', b.cred, 'anulacion', b.anul, 'estado', b.est, 'solicitante', b.sol,
        'restringidas', (select coalesce(jsonb_agg(distinct q.clasificador), '[]') from poi.nmp q where q.numero = b.numero and poi.restringida(q.clasificador, per)), 'avisos', poi.nmp_avisos(b.numero)) order by b.numero), '[]')
      from (select n.numero, min(n.centro_costo) cc, min(n.fecha) fecha, sum(n.credito) cred, sum(n.anulacion) anul, min(n.estado) est, min(n.solicitante) sol from poi.nmp n
             where n.periodo = per and n.numero is not null group by n.numero having bool_and(coalesce(n.centro_costo = any(cs) and n.estado like 'EN REVISI%', false))) b),
    'cert_bandeja', (select coalesce(jsonb_agg(x), '[]') from jsonb_array_elements(poi.cert_json('*', per)) x where x ->> 'estado' = 'ENVIADO' and x ->> 'cc' = any(cs)));
end $f$;

-- Solo para el sectorista de UP: comprueba que la solicitud esté por atender en sus centros y le da, para ese trámite, la atención de la OPP. La auditoría guarda su usuario.
create or replace function poi.atencion_sesion(s jsonb, perfil jsonb, accion text, p jsonb) returns jsonb language plpgsql set search_path to 'pg_catalog'
as $f$
declare num text := poi.t(p ->> 'numero'); e record;
begin
  if perfil ->> 'rol_poi' is distinct from 'SEC_UP' then return s; end if;
  if accion = 'resolverNMP' then
    perform pg_advisory_xact_lock(2027001); -- el mismo turno que usa resolver_nmp
    perform 1 from poi.nmp n where n.numero = num for update;
    select * into e from poi.atencion_envio('NMP', num);
  else
    num := poi.t(p ->> 'numero', 30);
    perform 1 from poi.cert c where c.numero = num for update;
    select * into e from poi.atencion_envio('CERT', num);
  end if;
  if e.cc is null or not e.cc = any(poi.atencion_centros(perfil)) then perform poi.falla('La solicitud ' || coalesce(num, '') || ' no está por atender en tus centros de costo.'); end if;
  perform 1 from poi.periodo z where z.anio_ini = e.per and z.estado <> 'CERRADO' for share;
  if not found then perform poi.falla('Periodo cerrado: solo consulta.'); end if;
  return s || '{"r": "OPP"}';
end $f$;

-- Anexos de una nota de cualquiera de los centros asignados, aunque el centro elegido arriba sea otro
create or replace function poi.atencion_anexos(s jsonb, perfil jsonb, p jsonb) returns jsonb language sql stable set search_path to 'pg_catalog'
as $f$
  select case when perfil is null or perfil ->> 'rol_poi' = 'ADMIN' then s else
    s || coalesce((select jsonb_build_object('cc', min(n.centro_costo)) from poi.nmp n where n.numero = poi.t(p ->> 'numero') having min(n.centro_costo) = max(n.centro_costo) and min(n.centro_costo) = any(poi.atencion_centros(perfil))), '{}') end
$f$;

create or replace function poi.atencion_previa(actor text, perfil jsonb, p jsonb) returns jsonb language plpgsql set search_path to 'pg_catalog'
as $f$
declare t text := p ->> 'tipo'; num text := poi.t(p ->> 'numero', 30); sug text := p ->> 'sugerencia'; com text := btrim(coalesce(p ->> 'comentario', '')); e record;
begin
  if perfil ->> 'rol_poi' is distinct from 'ASIS_UP' then perform poi.falla('La revisión previa la prepara el asistente de UP.'); end if;
  if coalesce(t, '') not in ('NMP', 'CERT') then perform poi.falla('Solicitud no válida.'); end if;
  if coalesce(sug, '') not in ('CONFORME', 'OBSERVAR') then perform poi.falla('Elige «Conforme» u «Observar».'); end if;
  if length(com) > 600 or (sug = 'OBSERVAR' and length(com) < 10) then perform poi.falla('Escribe qué se debe observar (de 10 a 600 caracteres).'); end if;
  select * into e from poi.atencion_envio(t, num);
  if e.cc is null or not e.cc = any(poi.atencion_centros(perfil)) then perform poi.falla('La solicitud ya fue atendida o no pertenece a tus centros de costo.'); end if;
  if not exists (select 1 from poi.periodo z where z.anio_ini = e.per and z.estado <> 'CERRADO') then perform poi.falla('Periodo cerrado: solo consulta.'); end if;
  insert into poi.revision_previa_nota (tipo, ref, cc, periodo, marca, sugerencia, comentario, actor) values (t, num, e.cc, e.per, e.marca, sug, com, actor);
  return jsonb_build_object('ok', true, 'nota', (select x from jsonb_array_elements(poi.atencion_previas(array[e.cc], e.per, num)) x where x ->> 'tipo' = t));
end $f$;

-- Las alertas de notas y certificaciones por atender cubren todos los centros asignados, igual que la Bandeja
create or replace function poi.atencion_alertas(j jsonb, perfil jsonb, per0 int) returns jsonb language plpgsql stable set search_path to 'pg_catalog'
as $f$
declare cs text[] := poi.atencion_centros(perfil); per int := coalesce(per0, poi.per_activo()); hoy date := (now() at time zone 'America/Lima')::date; l jsonb;
begin
  if coalesce(perfil ->> 'rol_poi', '') not in ('SEC_UP', 'ASIS_UP', 'JEFE_UP', 'JEFE_OPP') then return j; end if;
  with u as (
    select 'cert_revisar' k, c.centro_costo cc, c.numero id, (select sum(i.monto) from poi.cert_item i where i.cert_id = c.id) m, greatest(0, hoy - (coalesce(c.derivado, c.registrado) at time zone 'America/Lima')::date) d
      from poi.cert c where c.periodo = per and c.numero is not null and c.estado = 'ENVIADO' and c.centro_costo = any(cs)
    union all
    select 'nmp_revisar', min(n.centro_costo), n.numero, sum(n.credito), greatest(0, hoy - (max(n.registrado) at time zone 'America/Lima')::date)
      from poi.nmp n where n.periodo = per and n.numero is not null group by n.numero having bool_and(coalesce(n.centro_costo = any(cs) and n.estado like 'EN REVISI%', false)))
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('k', k, 'cc', cc, 'id', id, 'm', m, 'd', d, 'f', case when d >= 5 then 1 end)) order by d desc, id), '[]') into l from u;
  return j || jsonb_build_object('alertas', l || coalesce((select jsonb_agg(x order by o) from jsonb_array_elements(j -> 'alertas') with ordinality z(x, o) where x ->> 'k' not in ('cert_revisar', 'nmp_revisar')), '[]'));
end $f$;

do $p$
declare r text; f regprocedure;
begin
  alter table poi.revision_previa_nota enable row level security; revoke all on poi.revision_previa_nota from public;
  for r in select rolname from pg_roles where rolname in ('anon', 'authenticated') loop execute format('revoke all on poi.revision_previa_nota from %I', r); end loop;
  for f in select oid::regprocedure from pg_proc where pronamespace = 'poi'::regnamespace and proname like 'atencion\_%' loop
    execute format('revoke all on function %s from public', f);
    for r in select rolname from pg_roles where rolname in ('anon', 'authenticated') loop execute format('revoke all on function %s from %I', f, r); end loop;
  end loop;
end $p$;

do $x$
declare d text := pg_get_functiondef('public.poi_api(jsonb)'::regprocedure); c text[]; cambios text[] := array[
  ['    if not poi.roles_accion(rol_poi, accion, p ->> ''op'') then', '    if not (poi.roles_accion(rol_poi, accion, p ->> ''op'') or poi.atencion_accion(rol_poi, accion)) then'],
  ['    if accion = ''usuarios'' then return poi.roles_listar(); end if;', '    if accion = ''usuarios'' then return poi.roles_listar(); end if;' || chr(10) || '    if accion = ''revisionPrevia'' then return poi.atencion_previa(s ->> ''u'', perfil, p); end if;'],
  ['return poi.roles_datos(', 'return poi.atencion_datos(poi.roles_datos('],
  [', perfil, s);', ', perfil, s), perfil);'],
  ['poi.resolver_nmp(s, p)', 'poi.resolver_nmp(poi.atencion_sesion(s, perfil, accion, p), p)'],
  ['poi.resolver_cert(s, p)', 'poi.resolver_cert(poi.atencion_sesion(s, perfil, accion, p), p)'],
  ['poi.nmp_anexos(s, p)', 'poi.nmp_anexos(poi.atencion_anexos(s, perfil, p), p)'],
  ['return poi.acceso_alertas(poi.alertas_poi(s, cc, per), rol_poi, perfil, cc);', 'return poi.atencion_alertas(poi.acceso_alertas(poi.alertas_poi(s, cc, per), rol_poi, perfil, cc), perfil, per);']];
begin
  if position('atencion_accion' in d) > 0 then return; end if;
  foreach c slice 1 in array cambios loop
    if (length(d) - length(replace(d, c[1], ''))) <> length(c[1]) then raise exception 'poi_api: no coincide «%»', left(c[1], 60); end if;
    d := replace(d, c[1], c[2]);
  end loop;
  execute d;
end $x$;
commit;
