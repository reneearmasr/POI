-- 82 · Alertas del POI al correo personal. Solo avisa cuántos pendientes hay: sin nombres, montos ni números de expediente.
-- El envío nace apagado: no entrega nada mientras no exista 'correo_clave' en poi.config (ver correo/LEEME.md).
-- Requiere 70, 71, 73 y 78. Se puede volver a ejecutar. Si se reejecuta 71, ejecutar 82 después. Instalar antes de publicar la página.
begin;
set local lock_timeout = '4s';

alter table poi.acceso_solicitud add column if not exists alertas boolean not null default false;
create table if not exists poi.correo_alerta (
  usuario text primary key references poi.usuario (usuario) on update cascade on delete cascade,
  correo text not null, activo boolean not null default true,
  ficha text not null unique default encode(extensions.gen_random_bytes(16), 'hex'), -- enlace «Dejar de recibir»
  aceptado timestamptz not null default now(), baja timestamptz, ultimo date
);
alter table poi.correo_alerta enable row level security;

create or replace function poi.correo_valido(c text) returns boolean language sql immutable set search_path to 'pg_catalog' as $f$
  select coalesce(length(c) <= 100 and c ~ '^[a-z0-9._%+-]+@[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z]{2,}$', false)
$f$;

-- Cada persona ve y cambia solo su propio aviso. Sin aviso propio, propone el correo personal de su solicitud de acceso.
create or replace function poi.correo_mio(quien text, p jsonb) returns jsonb language plpgsql set search_path to 'pg_catalog' as $f$
declare c text := lower(btrim(coalesce(p ->> 'correo', ''))); q poi.correo_alerta;
begin
  if p ->> 'op' = 'guardar' then
    if coalesce((p -> 'activo') = 'true'::jsonb, false) then
      if not poi.correo_valido(c) then perform poi.falla('Escribe un correo válido.'); end if;
      insert into poi.correo_alerta (usuario, correo) values (quien, c)
        on conflict (usuario) do update set correo = excluded.correo, activo = true, baja = null,
          aceptado = case when correo_alerta.activo and correo_alerta.correo = excluded.correo then correo_alerta.aceptado else now() end;
    else update poi.correo_alerta set activo = false, baja = now() where usuario = quien and activo; end if;
  end if;
  select * into q from poi.correo_alerta where usuario = quien;
  return jsonb_build_object('ok', true, 'activo', coalesce(q.activo, false), 'correo', coalesce(q.correo,
    (select a.correo_personal from poi.acceso_solicitud a where a.correo = quien and a.estado = 'APROBADA' order by a.id desc limit 1), ''));
end $f$;

-- Enlace del correo: sin sesión. Responde igual exista o no la ficha.
create or replace function poi.correo_baja(f text) returns jsonb language plpgsql set search_path to 'pg_catalog' as $f$
begin
  if coalesce(f, '') ~ '^[0-9a-f]{32}$' then update poi.correo_alerta set activo = false, baja = now() where ficha = f and activo; end if;
  return jsonb_build_object('ok', true);
end $f$;

-- Lo que le toca atender a cada rol (las mismas alertas de Inicio). Las de programación se avisan solo los lunes.
create or replace function poi.correo_claves(rol text) returns text[] language sql immutable set search_path to 'pg_catalog' as $f$
  select case when rol in ('UNIDAD', 'JEFE_UO') then '{cert_derivar,cert_obs,nmp_obs,sm1_obs,sm2_obs,pa3_dif,cmn_dif,sin_meta,sin_ficha}'::text[]
    when rol in ('SEC_UP', 'JEFE_UP') then '{acceso,cert_revisar,nmp_revisar,sf_conf}' when rol = 'ASIS_UP' then '{cert_revisar,nmp_revisar}'
    when rol in ('SEC_UPO', 'JEFE_UPO') then '{acceso,sm1_revisar,sm2_revisar,sin_aoi}' when rol = 'ASIS_UPO' then '{sm1_revisar,sm2_revisar}'
    when rol = 'JEFE_OPP' then '{cert_revisar,nmp_revisar,sm1_revisar,sm2_revisar}' when rol = 'ADMIN' then '{acceso,cert_revisar,nmp_revisar,sm2_aplicar,sf_conf}' else '{}' end
$f$;

create or replace function poi.correo_lista(hoy date) returns jsonb language plpgsql stable set search_path to 'pg_catalog' as $f$
declare opp jsonb := '{"r": "OPP"}'; per int := poi.per_activo(); al jsonb; prg text[] := '{pa3_dif,cmn_dif,sin_meta,sin_ficha,sin_aoi,sf_conf}'; res jsonb;
begin
  if extract(isodow from hoy) > 5 or not exists (select 1 from poi.correo_alerta where activo and ultimo is distinct from hoy) then return '[]'; end if;
  al := poi.sm_alertas(poi.alertas_poi(opp, null, per), opp, null, null, null, per) -> 'alertas';
  with q as materialized (
    select c.ficha, c.correo, case when v.pf is null then array[u.centro_costo] when v.pf ->> 'rol_poi' <> 'ADMIN' then array(select jsonb_array_elements_text(v.pf -> 'centros_poi')) end cs,
           coalesce(v.pf ->> 'rol_poi', case u.rol when 'OPP' then 'ADMIN' else 'UNIDAD' end) rol, v.pf
      from poi.correo_alerta c join poi.usuario u on u.usuario = c.usuario and u.activo
      cross join lateral (select case when poi.roles_habilitados() and exists (select 1 from poi.rol_poi_usuario a where a.usuario = u.usuario) then poi.roles_perfil(u.usuario) end pf offset 0) v
     where c.activo and c.ultimo is distinct from hoy
  ), a as materialized (select x ->> 'k' k, x ->> 'cc' cc, x ->> 't' t, x ? 'f' f from jsonb_array_elements(al) x
  ), t as (
    select q.ficha, a.k, a.f from q join a on a.k = any(poi.correo_claves(q.rol))
       and case when q.cs is null then true when a.k = 'cert_derivar' then coalesce(poi.cert_revisa(q.cs[1], substr(a.t, 4)), false) else a.cc = any(q.cs) end
    union all
    select q.ficha, 'acceso', (hoy - (s.creado at time zone 'America/Lima')::date) >= 5 from q join poi.acceso_solicitud s on s.estado = 'PENDIENTE'
     where 'acceso' = any(poi.correo_claves(q.rol)) and poi.acceso_ambito(q.rol, q.pf, s.centro_costo, s.funcion)
  ), g as (select ficha, k, count(*) n, count(*) filter (where f) u from t where not (k = any(prg)) or extract(isodow from hoy) = 1 group by 1, 2)
  select coalesce(jsonb_agg(jsonb_build_object('correo', q.correo, 'ficha', q.ficha, 'grupos', z.l)), '[]') into res
    from q join lateral (select jsonb_agg(jsonb_build_object('k', g.k, 'n', g.n, 'u', g.u) order by g.u > 0 desc, g.k = any(prg), g.k) l from g where g.ficha = q.ficha) z on z.l is not null;
  return res;
end $f$;

-- Entrada del envío automático. Exige la clave; en la base solo se guarda su huella.
create or replace function public.poi_correo(p jsonb) returns jsonb language plpgsql security definer set search_path to 'pg_catalog' as $f$
declare h text := poi.cfg('correo_clave'); k text := coalesce(p ->> 'clave', ''); hoy date := (now() at time zone 'America/Lima')::date;
begin
  if coalesce(h, '') !~ '^[0-9a-f]{64}$' or length(k) < 32 or encode(extensions.digest(k, 'sha256'), 'hex') <> h then return jsonb_build_object('ok', false, 'error', 'Envío no habilitado.'); end if;
  if p ->> 'op' = 'lista' then return jsonb_build_object('ok', true, 'lista', poi.correo_lista(hoy)); end if;
  if p ->> 'op' = 'enviado' then update poi.correo_alerta set ultimo = hoy where ficha = p ->> 'ficha'; return jsonb_build_object('ok', true); end if;
  return jsonb_build_object('ok', false, 'error', 'Operación no reconocida.');
end $f$;

do $p$
declare r text; f text;
begin
  revoke all on table poi.correo_alerta from public;
  foreach f in array array['correo_valido(text)', 'correo_mio(text, jsonb)', 'correo_baja(text)', 'correo_claves(text)', 'correo_lista(date)'] loop
    execute 'revoke all on function poi.' || f || ' from public';
  end loop;
  for r in select rolname from pg_roles where rolname in ('anon', 'authenticated') loop
    execute format('revoke all on table poi.correo_alerta from %I', r);
    foreach f in array array['correo_valido(text)', 'correo_mio(text, jsonb)', 'correo_baja(text)', 'correo_claves(text)', 'correo_lista(date)'] loop execute format('revoke all on function poi.%s from %I', f, r); end loop;
  end loop;
  revoke all on function public.poi_correo(jsonb) from public;
  grant execute on function public.poi_correo(jsonb) to anon;
end $p$;

-- Líneas que lo conectan con lo que ya existe
do $x$
declare f regprocedure; d text; i int;
  fs regprocedure[] := array['poi.acceso_solicitar(jsonb)', 'poi.acceso_revisar(text, text, jsonb, jsonb)', 'public.poi_api(jsonb)']::regprocedure[];
  a text[] := array[
    'correo, correo_personal, celular, funcion, hash)', 'usr, per, cel, fun, poi.hash(usr, cla))',
    '  insert into poi.rol_poi_usuario (usuario, rol, centros) values (a.correo, r, cs);', null,
    '  if accion = ''solicitarAcceso'' then return poi.acceso_solicitar(p); end if;', '  cc := s ->> ''cc'';', '''ger'', true, '];
  b text[] := array[
    'correo, correo_personal, celular, funcion, hash, alertas)', 'usr, per, cel, fun, poi.hash(usr, cla), coalesce((p -> ''alertas'') = ''true''::jsonb, false))',
    a[3] || chr(10) || '  if a.alertas then insert into poi.correo_alerta (usuario, correo, aceptado) values (a.correo, a.correo_personal, a.creado) on conflict (usuario) do nothing; end if;', null,
    a[5] || chr(10) || '  if accion = ''bajaCorreo'' then return poi.correo_baja(p ->> ''ficha''); end if;',
    '  if accion = ''correoAlertas'' then return poi.correo_mio(s ->> ''u'', p); end if;' || chr(10) || a[6], a[7] || '''correo_al'', true, '];
  de int[] := array[1, 1, 2, 2, 3, 3, 3];
begin
  foreach f in array fs loop
    d := pg_get_functiondef(f);
    continue when position('correo_mio' in d) > 0 or position('alertas' in d) > 0 and f <> fs[3];
    for i in 1 .. 7 loop
      continue when fs[de[i]] <> f or a[i] is null;
      if length(d) - length(replace(d, a[i], '')) <> length(a[i]) then raise exception '%: no coincide la línea %', f, i; end if;
      d := replace(d, a[i], b[i]);
    end loop;
    execute d;
  end loop;
end $x$;
commit;
