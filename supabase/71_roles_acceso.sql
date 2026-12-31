-- 71_roles_acceso.sql · Cuentas por persona, roles y «Solicitar acceso» (31/12/2026). Re-ejecutable. Va después de 70. No toca la programación.
-- Se instala APAGADO: hasta ejecutar 72_roles_activar.sql todo sigue igual. Las cuentas por unidad no cambian ni antes ni después.
-- Apagar: update poi.rol_poi_config set habilitado = false;  (las cuentas por persona dejan de ingresar; las de unidad y la de OPP siguen).
begin;
create table if not exists poi.rol_poi_config (unica boolean primary key default true check (unica), habilitado boolean not null default false);
insert into poi.rol_poi_config default values on conflict do nothing;
create table if not exists poi.rol_poi_centro (codigo text primary key check (codigo = btrim(codigo) and codigo not in ('', '*') and codigo not like 'via:%'));
create table if not exists poi.rol_poi_usuario (
  usuario text primary key references poi.usuario (usuario) on delete cascade,
  rol text not null check (rol in ('ADMIN','ADMIN2','UNIDAD','JEFE_UO','SEC_UP','SEC_UPO','ASIS_UP','ASIS_UPO','JEFE_UP','JEFE_UPO','JEFE_OPP')),
  centros text[] not null default '{}', revision timestamptz not null default clock_timestamp(),
  check (array_position(centros, null) is null and case when rol in ('UNIDAD','JEFE_UO') then cardinality(centros) = 1
              when rol in ('SEC_UP','SEC_UPO','ASIS_UP','ASIS_UPO') then cardinality(centros) > 0 else cardinality(centros) = 0 end));
create table if not exists poi.rol_poi_auditoria (id bigint generated always as identity primary key, fecha timestamptz not null default now(), actor text not null, usuario text not null, anterior jsonb, nuevo jsonb not null);
create table if not exists poi.acceso_solicitud (
  id bigint generated always as identity primary key,
  nombres text not null, apellidos text not null, dni text not null, centro_costo text not null, condicion text not null,
  correo text not null, correo_personal text not null, celular text not null, funcion text not null, hash text not null,
  estado text not null default 'PENDIENTE' check (estado in ('PENDIENTE', 'APROBADA', 'NO APROBADA')),
  motivo text, rol text, centros text[], creado timestamptz not null default now(), resuelto timestamptz, resuelto_por text);
create unique index if not exists acceso_pend_dni on poi.acceso_solicitud (dni) where estado = 'PENDIENTE';
create unique index if not exists acceso_pend_correo on poi.acceso_solicitud (correo) where estado = 'PENDIENTE';
-- Catálogo: los centros de costo que ya tienen cuenta o actividades. Volver a ejecutar si se crea un centro nuevo.
insert into poi.rol_poi_centro select distinct btrim(c) from (select centro_costo c from poi.usuario where rol = 'AREA' union select centro_costo from poi.ao) x
 where btrim(coalesce(c, '')) not in ('', '*') and c not like 'via:%' on conflict do nothing;

create or replace function poi.roles_habilitados() returns boolean language sql stable set search_path to 'pg_catalog'
as $f$ select coalesce((select habilitado from poi.rol_poi_config where unica), false) $f$;

create or replace function poi.roles_principal(identidad text) returns boolean language sql stable set search_path to 'pg_catalog'
as $f$ select exists (select 1 from poi.rol_poi_usuario a join poi.usuario u using (usuario) where a.usuario = identidad and a.rol = 'ADMIN' and u.activo) $f$;

create or replace function poi.roles_centros(rol_poi text, asignados text[]) returns text[] language sql stable set search_path to 'pg_catalog'
as $f$ select coalesce(array_agg(codigo order by codigo), '{}'::text[]) from poi.rol_poi_centro where rol_poi in ('ADMIN','JEFE_OPP','JEFE_UPO','JEFE_UP') or codigo = any(asignados) $f$;

-- ADMIN2 (suplente) trabaja como ADMIN; solo el principal nombra o cambia administradores.
create or replace function poi.roles_perfil(identidad text) returns jsonb language sql stable set search_path to 'pg_catalog'
as $f$
  select jsonb_build_object('rol_poi', q.rol, 'centros_poi', poi.roles_centros(q.rol, q.centros))
    from (select case when a.rol = 'ADMIN2' then 'ADMIN' else a.rol end rol, a.centros from poi.rol_poi_usuario a join poi.usuario u using (usuario) where a.usuario = identidad and u.activo) q
$f$;

-- Perfil de la sesión. Nulo = cuenta por unidad de siempre (sin rol asignado): sigue las reglas de siempre.
create or replace function poi.roles_sesion(s jsonb) returns jsonb language plpgsql stable set search_path to 'pg_catalog'
as $f$
declare rev timestamptz;
begin
  select a.revision into rev from poi.rol_poi_usuario a where a.usuario = s ->> 'u';
  if not poi.roles_habilitados() then
    if rev is not null and s ->> 'r' is distinct from 'OPP' then raise exception using errcode = 'PT401', message = 'Las cuentas por persona no están habilitadas.'; end if;
    return null;
  end if;
  if rev is null then
    if s ->> 'r' is distinct from 'AREA' then raise exception using errcode = 'PT401', message = 'Tu cuenta no tiene un rol asignado.'; end if;
    return null;
  end if;
  if coalesce((s ->> 'iat')::numeric, 0) / 1000 < extract(epoch from rev) then raise exception using errcode = 'PT401', message = 'Tus permisos cambiaron. Vuelve a ingresar.'; end if;
  return poi.roles_perfil(s ->> 'u');
end $f$;

create or replace function poi.roles_centro(perfil jsonb, solicitado text) returns text language plpgsql stable set search_path to 'pg_catalog'
as $f$
declare cc text := btrim(coalesce(solicitado, ''));
begin
  if perfil ->> 'rol_poi' = 'ADMIN' then return cc; end if;
  if cc = '' then cc := perfil -> 'centros_poi' ->> 0; end if;
  if cc is null or not coalesce((perfil -> 'centros_poi') ? cc, false) then perform poi.falla('El centro de costo no pertenece a tu ámbito.'); end if;
  return cc;
end $f$;

create or replace function poi.roles_accion(rol_poi text, accion text, op text) returns boolean language sql immutable set search_path to 'pg_catalog'
as $f$
  select coalesce(rol_poi = 'ADMIN' or (rol_poi in ('UNIDAD','JEFE_UO','SEC_UP','SEC_UPO','ASIS_UP','ASIS_UPO','JEFE_UP','JEFE_UPO','JEFE_OPP') and (
    accion in ('datos','nmpAnexos','historial','alertasPoi','cmn','cmnPOI','anexoB4','contenidoMinimo','cambiarClave')
    or (rol_poi = 'UNIDAD' and (accion in ('guardarAO','guardarAOI','crearMeta','crearActividad','codigoAOI','eliminarNueva','enviarAlta','enviarNMP','borradorNMP','enviarCert','borradorCert','resolverCert') or (accion = 'registro' and op = 'enviar')))
    or (rol_poi = 'SEC_UP' and accion = 'confirmarSecFunc'))), false)
$f$;

-- Lo que la página necesita del perfil. Los perfiles de consulta no ven los borradores de la unidad.
create or replace function poi.roles_datos(r jsonb, perfil jsonb, s jsonb) returns jsonb language plpgsql stable set search_path to 'pg_catalog'
as $f$
declare rol text := perfil ->> 'rol_poi';
begin
  if perfil is null or coalesce((r ->> 'ok')::boolean, false) is false then return r; end if;
  r := r || jsonb_build_object('roles', jsonb_build_object('rol', rol, 'centros', perfil -> 'centros_poi', 'consulta', rol not in ('ADMIN','UNIDAD'),
    'revisa', rol in ('ADMIN','JEFE_UP','JEFE_UPO','SEC_UP','SEC_UPO'), 'principal', poi.roles_principal(s ->> 'u')));
  if rol = 'SEC_UP' then r := r || '{"sf_confirma": true}'; end if;
  if rol not in ('ADMIN','UNIDAD') then r := (r - 'cert_visto') || '{"borradores": [], "cert_borradores": []}'; end if;
  return r;
end $f$;

create or replace function poi.roles_listar() returns jsonb language sql stable set search_path to 'pg_catalog'
as $f$
  select jsonb_build_object('ok', true, 'roles', true, 'centros', poi.roles_centros('ADMIN', '{}'), 'usuarios', coalesce(jsonb_agg(jsonb_build_object(
      'usuario', u.usuario, 'nombre', coalesce(u.nombre, ''), 'cc', coalesce(u.centro_costo, ''), 'organo', coalesce(u.organo, ''), 'persona', a.usuario is not null and u.rol = 'AREA' and coalesce(u.centro_costo, '') = '',
      'rol', coalesce(a.rol, case when u.rol = 'AREA' then 'UNIDAD' else 'SIN ASIGNAR' end), 'centros', coalesce(a.centros, array[u.centro_costo]),
      'activo', u.activo, 'creado', to_char(u.creado at time zone 'America/Lima', 'DD/MM/YYYY')) order by u.usuario), '[]'))
    from poi.usuario u left join poi.rol_poi_usuario a using (usuario)
$f$;

create or replace function poi.roles_guardar(actor text, datos jsonb) returns jsonb language plpgsql set search_path to 'pg_catalog'
as $f$
declare cuenta text := btrim(coalesce(datos ->> 'usuario', '')); nrol text := datos ->> 'rol'; cs text[]; act boolean; ant jsonb; arol text; u poi.usuario;
begin
  perform 1 from poi.rol_poi_config where unica for update; -- un cambio a la vez
  if (poi.roles_perfil(actor) ->> 'rol_poi') is distinct from 'ADMIN' then perform poi.falla('Solo el administrador puede cambiar permisos.'); end if;
  if nrol is null or nrol not in ('ADMIN','ADMIN2','UNIDAD','JEFE_UO','SEC_UP','SEC_UPO','ASIS_UP','ASIS_UPO','JEFE_UP','JEFE_UPO','JEFE_OPP') or jsonb_typeof(datos -> 'activo') is distinct from 'boolean' or jsonb_typeof(datos -> 'centros') is distinct from 'array' then
    perform poi.falla('Indica rol, centros de costo y estado válidos.');
  end if;
  select coalesce(array_agg(distinct btrim(x) order by btrim(x)), '{}') into cs from jsonb_array_elements_text(datos -> 'centros') x where x is not null;
  act := (datos ->> 'activo')::boolean;
  if (nrol in ('UNIDAD','JEFE_UO') and cardinality(cs) <> 1) or (nrol in ('SEC_UP','SEC_UPO','ASIS_UP','ASIS_UPO') and cardinality(cs) = 0)
     or (nrol in ('ADMIN','ADMIN2','JEFE_OPP','JEFE_UP','JEFE_UPO') and cardinality(cs) <> 0)
     or exists (select 1 from unnest(cs) x where not exists (select 1 from poi.rol_poi_centro c where c.codigo = x)) then
    perform poi.falla('Los centros de costo marcados no corresponden al rol.');
  end if;
  select * into u from poi.usuario z where z.usuario = cuenta for update;
  if not found then perform poi.falla('No existe la cuenta.'); end if;
  select a.rol, jsonb_build_object('rol', a.rol, 'centros', a.centros, 'activo', u.activo) into arol, ant from poi.rol_poi_usuario a where a.usuario = cuenta;
  if ant is null then ant := jsonb_build_object('rol', case when u.rol = 'AREA' then 'UNIDAD' end, 'centros', array[u.centro_costo], 'activo', u.activo); end if;
  if cuenta = actor and (nrol is distinct from arol or not act) then perform poi.falla('No puedes quitar tu propio acceso de administrador.'); end if;
  if cuenta <> actor and not poi.roles_principal(actor) and (coalesce(arol, '') in ('ADMIN','ADMIN2') or nrol in ('ADMIN','ADMIN2')) then
    perform poi.falla('Solo el administrador principal nombra o cambia administradores.');
  end if;
  insert into poi.rol_poi_usuario (usuario, rol, centros) values (cuenta, nrol, cs)
    on conflict (usuario) do update set rol = excluded.rol, centros = excluded.centros, revision = clock_timestamp();
  update poi.usuario z set activo = act where z.usuario = cuenta;
  insert into poi.rol_poi_auditoria (actor, usuario, anterior, nuevo) values (actor, cuenta, ant, jsonb_build_object('rol', nrol, 'centros', cs, 'activo', act));
  return jsonb_build_object('ok', true);
end $f$;

create or replace function poi.roles_activar(administrador text) returns void language plpgsql set search_path to 'pg_catalog'
as $f$
begin
  perform 1 from poi.rol_poi_config where unica for update;
  if poi.roles_habilitados() then perform poi.falla('Los roles ya están activos.'); end if;
  if not exists (select 1 from poi.usuario u where u.usuario = administrador and u.activo and u.rol = 'OPP') then perform poi.falla('Indica una cuenta OPP activa.'); end if;
  insert into poi.rol_poi_usuario (usuario, rol) values (administrador, 'ADMIN') on conflict (usuario) do update set rol = 'ADMIN', centros = '{}', revision = clock_timestamp();
  insert into poi.rol_poi_auditoria (actor, usuario, nuevo) values (current_user, administrador, '{"evento": "activar", "rol": "ADMIN"}');
  update poi.rol_poi_config set habilitado = true where unica;
end $f$;

-- Solicitudes de acceso: las mismas funciones ya probadas en el POI de prueba
create or replace function poi.acceso_ambito(rol_poi text, perfil jsonb, cc text, rol text) returns boolean
 language sql immutable set search_path to 'pg_catalog'
as $function$
  select coalesce(rol_poi = 'ADMIN' or (rol in ('UNIDAD', 'JEFE_UO') and (rol_poi in ('JEFE_UP', 'JEFE_UPO') or (rol_poi in ('SEC_UP', 'SEC_UPO') and (perfil -> 'centros_poi') ? cc))), false)
$function$;

create or replace function poi.acceso_solicitar(p jsonb) returns jsonb
 language plpgsql set search_path to 'pg_catalog'
as $function$
declare
  nom text := regexp_replace(btrim(coalesce(p ->> 'nombres', '')), '\s+', ' ', 'g'); ape text := regexp_replace(btrim(coalesce(p ->> 'apellidos', '')), '\s+', ' ', 'g');
  doc text := btrim(coalesce(p ->> 'dni', '')); cen text := btrim(coalesce(p ->> 'centro', '')); con text := coalesce(p ->> 'condicion', '');
  ins text := lower(btrim(coalesce(p ->> 'correo', ''))); per text := lower(btrim(coalesce(p ->> 'correo_personal', '')));
  cel text := regexp_replace(coalesce(p ->> 'celular', ''), '\s', '', 'g'); fun text := coalesce(p ->> 'funcion', ''); cla text := coalesce(p ->> 'clave', ''); usr text; n bigint;
begin
  if not poi.roles_habilitados() then perform poi.falla('El registro de personas no está habilitado.'); end if;
  if p ->> 'op' = 'centros' then
    return jsonb_build_object('ok', true, 'centros', (select coalesce(jsonb_agg(c.codigo order by c.codigo), '[]') from poi.rol_poi_centro c where c.codigo not like '%(%'));
  end if;
  if length(nom) not between 2 and 60 or length(ape) not between 2 and 60 or (nom || ape) ~ '[[:cntrl:]<>0-9]' then perform poi.falla('Escribe tus nombres y apellidos.'); end if;
  if doc !~ '^[0-9]{8,9}$' then perform poi.falla('El DNI debe tener 8 dígitos (9 si es carné de extranjería).'); end if;
  if not exists (select 1 from poi.rol_poi_centro c where c.codigo = cen) then perform poi.falla('Elige tu centro de costo.'); end if;
  if con not in ('CAS', 'D. Leg. 728', 'Locación de servicios', 'Practicante o Secigra', 'Otra') then perform poi.falla('Elige tu condición laboral.'); end if;
  if ins <> '' and (length(ins) > 100 or ins !~ '^[a-z0-9][a-z0-9._-]*@atu\.gob\.pe$') then perform poi.falla('El correo institucional debe terminar en @atu.gob.pe. Si no tienes, déjalo vacío.'); end if;
  if length(per) > 100 or per !~ '^[a-z0-9._%+-]+@[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z]{2,}$' or per = ins then perform poi.falla('Escribe un correo personal válido, distinto del institucional.'); end if;
  usr := coalesce(nullif(ins, ''), per); -- El usuario es el correo institucional; si no tiene, el personal.
  if cel !~ '^9[0-9]{8}$' then perform poi.falla('El celular debe tener 9 dígitos y empezar con 9.'); end if;
  if not (fun in ('UNIDAD', 'JEFE_UO') or (cen = 'UP' and fun in ('ASIS_UP', 'SEC_UP', 'JEFE_UP')) or (cen = 'UPO' and fun in ('ASIS_UPO', 'SEC_UPO', 'JEFE_UPO')) or (cen = 'OPP' and fun = 'JEFE_OPP')) then
    perform poi.falla('Elige tu función en el POI.');
  end if;
  if length(cla) not between 10 and 128 or btrim(cla) = '' or strpos(cla, doc) > 0 then perform poi.falla('La contraseña debe tener al menos 10 caracteres y no incluir tu DNI.'); end if;
  if coalesce((p -> 'acepta') = 'true'::jsonb, false) is not true then perform poi.falla('Marca la casilla sobre el uso de tus datos.'); end if;
  perform pg_advisory_xact_lock(hashtext('poi.acceso_solicitar'));
  if (select count(*) from poi.acceso_solicitud where creado > now() - interval '1 hour') >= 60 then perform poi.falla('Se recibieron muchas solicitudes. Inténtalo dentro de una hora.'); end if;
  if exists (select 1 from poi.usuario u where lower(u.usuario) = usr)
     or exists (select 1 from poi.acceso_solicitud a where a.estado = 'PENDIENTE' and (a.dni = doc or a.correo = usr))
     or exists (select 1 from poi.acceso_solicitud a join poi.usuario u on u.usuario = a.correo where a.estado = 'APROBADA' and a.dni = doc and u.activo) then
    perform poi.falla('Ya hay una solicitud o una cuenta con ese correo o DNI. Comunícate con la OPP.');
  end if;
  insert into poi.acceso_solicitud (nombres, apellidos, dni, centro_costo, condicion, correo, correo_personal, celular, funcion, hash)
  values (nom, ape, doc, cen, con, usr, per, cel, fun, poi.hash(usr, cla)) returning id into n;
  return jsonb_build_object('ok', true, 'numero', 'ACC-' || lpad(n::text, 4, '0'));
end $function$;

create or replace function poi.acceso_estado(cuenta text, clave text) returns text
 language sql stable set search_path to 'pg_catalog'
as $function$
  select case when a.hash <> poi.hash(a.correo, coalesce(clave, '')) then null
              when a.estado = 'PENDIENTE' then 'Tu solicitud ACC-' || lpad(a.id::text, 4, '0') || ' está pendiente de aprobación de la OPP.'
              when a.estado = 'NO APROBADA' then 'Tu solicitud ACC-' || lpad(a.id::text, 4, '0') || ' no fue aprobada: ' || a.motivo || ' Puedes enviar una nueva.' end
    from poi.acceso_solicitud a where a.correo = cuenta order by a.id desc limit 1
$function$;

create or replace function poi.acceso_revisar(actor text, rol_poi text, perfil jsonb, p jsonb) returns jsonb
 language plpgsql set search_path to 'pg_catalog'
as $function$
declare a poi.acceso_solicitud; op text := coalesce(p ->> 'op', 'listar'); r text := p ->> 'rol'; c text := btrim(coalesce(p ->> 'centro', '')); cs text[]; mot text;
begin
  if coalesce(rol_poi, '') not in ('ADMIN', 'JEFE_UP', 'JEFE_UPO', 'SEC_UP', 'SEC_UPO') then perform poi.falla('Las solicitudes de acceso las atiende la OPP.'); end if;
  if op = 'listar' then
    return jsonb_build_object('ok', true, 'principal', poi.roles_principal(actor), 'solicitudes', coalesce((select jsonb_agg(jsonb_build_object('numero', 'ACC-' || lpad(q.id::text, 4, '0'), 'nombres', q.nombres, 'apellidos', q.apellidos,
        'dni', q.dni, 'cc', q.centro_costo, 'condicion', q.condicion, 'correo', q.correo, 'correo_personal', q.correo_personal, 'celular', q.celular, 'funcion', q.funcion, 'estado', q.estado,
        'motivo', q.motivo, 'rol', q.rol, 'centros', q.centros, 'fecha', to_char(q.creado at time zone 'America/Lima', 'DD/MM/YYYY HH24:MI'),
        'resuelto', to_char(q.resuelto at time zone 'America/Lima', 'DD/MM/YYYY HH24:MI'), 'por', q.resuelto_por) order by q.estado = 'PENDIENTE' desc, case when q.estado = 'PENDIENTE' then q.id end, q.resuelto desc)
      from (select * from poi.acceso_solicitud z where poi.acceso_ambito(rol_poi, perfil, z.centro_costo, coalesce(z.rol, z.funcion))
             order by z.estado = 'PENDIENTE' desc, z.id desc limit 200) q), '[]'));
  end if;
  if op not in ('aprobar', 'noAprobar') then perform poi.falla('Operación no reconocida.'); end if;
  if coalesce(p ->> 'numero', '') !~ '^ACC-[0-9]{4,12}$' then perform poi.falla('No se encontró la solicitud.'); end if;
  perform 1 from poi.rol_poi_config where unica for update;
  select * into a from poi.acceso_solicitud z where z.id = substr(p ->> 'numero', 5)::bigint for update;
  if a.id is null or not poi.acceso_ambito(rol_poi, perfil, a.centro_costo, a.funcion) then perform poi.falla('No se encontró la solicitud.'); end if;
  if a.estado <> 'PENDIENTE' then perform poi.falla('La solicitud ya fue atendida.'); end if;
  if op = 'noAprobar' then
    mot := btrim(coalesce(p ->> 'motivo', ''));
    if length(mot) not between 10 and 300 then perform poi.falla('Escribe el motivo para la persona (de 10 a 300 caracteres).'); end if;
    if mot !~ '[.!?]$' then mot := mot || '.'; end if;
    update poi.acceso_solicitud z set estado = 'NO APROBADA', motivo = mot, resuelto = clock_timestamp(), resuelto_por = actor where z.id = a.id;
    return jsonb_build_object('ok', true, 'estado', 'NO APROBADA');
  end if;
  if r is null or r not in ('ADMIN2', 'ASIS_UPO', 'ASIS_UP', 'UNIDAD', 'JEFE_UO', 'SEC_UPO', 'SEC_UP', 'JEFE_OPP', 'JEFE_UPO', 'JEFE_UP') or not poi.acceso_ambito(rol_poi, perfil, c, r) then
    perform poi.falla('No puedes otorgar ese rol o ese centro de costo.');
  end if;
  if r = 'ADMIN2' and not poi.roles_principal(actor) then perform poi.falla('Solo el administrador principal nombra o cambia administradores.'); end if;
  if r in ('UNIDAD', 'JEFE_UO') then cs := array[c];
  elsif r in ('ASIS_UPO', 'ASIS_UP', 'SEC_UPO', 'SEC_UP') then
    if jsonb_typeof(p -> 'centros') is distinct from 'array' then perform poi.falla('Marca los centros de costo del sectorista.'); end if;
    select coalesce(array_agg(distinct v order by v), '{}') into cs from jsonb_array_elements_text(p -> 'centros') v;
    if cardinality(cs) = 0 then perform poi.falla('Marca los centros de costo del sectorista.'); end if;
  else cs := '{}'; end if;
  if exists (select 1 from unnest(cs) v where not exists (select 1 from poi.rol_poi_centro k where k.codigo = v)) then perform poi.falla('El centro de costo no está en el catálogo.'); end if;
  if exists (select 1 from poi.usuario u where lower(u.usuario) = a.correo) then perform poi.falla('Ya existe una cuenta con ese correo.'); end if;
  insert into poi.usuario (usuario, nombre, centro_costo, organo, rol, hash, activo) values (a.correo, a.nombres || ' ' || a.apellidos, '', '', 'AREA', a.hash, true);
  insert into poi.rol_poi_usuario (usuario, rol, centros) values (a.correo, r, cs);
  insert into poi.rol_poi_auditoria (actor, usuario, nuevo)
  values (actor, a.correo, jsonb_build_object('evento', 'crear_usuario', 'solicitud', p ->> 'numero', 'rol', r, 'centros', cs, 'activo', true));
  update poi.acceso_solicitud z set estado = 'APROBADA', rol = r, centros = cs, resuelto = clock_timestamp(), resuelto_por = actor where z.id = a.id;
  return jsonb_build_object('ok', true, 'estado', 'APROBADA', 'usuario', a.correo);
end $function$;

create or replace function poi.acceso_alertas(j jsonb, rol_poi text, perfil jsonb, cc text) returns jsonb
 language sql stable set search_path to 'pg_catalog'
as $function$
  select case when coalesce(rol_poi, '') not in ('ADMIN', 'JEFE_UP', 'JEFE_UPO', 'SEC_UP', 'SEC_UPO') then j else j || jsonb_build_object('alertas', (j -> 'alertas') || coalesce((
    select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('k', 'acceso', 'cc', a.centro_costo, 'id', 'ACC-' || lpad(a.id::text, 4, '0'), 'd', x.d, 'f', case when x.d >= 5 then 1 end)) order by a.id)
      from poi.acceso_solicitud a cross join lateral (select (now() at time zone 'America/Lima')::date - (a.creado at time zone 'America/Lima')::date d) x
     where a.estado = 'PENDIENTE' and poi.acceso_ambito(rol_poi, perfil, a.centro_costo, a.funcion)
       and (rol_poi <> 'ADMIN' or coalesce(cc, '') = '' or a.centro_costo = cc)), '[]'::jsonb)) end
$function$;

-- Nadie entra directo a estas tablas ni funciones: solo por public.poi_api
do $p$
declare t text; r text; f regprocedure;
begin
  foreach t in array array['rol_poi_config','rol_poi_centro','rol_poi_usuario','rol_poi_auditoria','acceso_solicitud'] loop
    execute format('alter table poi.%I enable row level security', t); execute format('revoke all on poi.%I from public', t);
    for r in select rolname from pg_roles where rolname in ('anon','authenticated') loop execute format('revoke all on poi.%I from %I', t, r); end loop;
  end loop;
  for f in select oid::regprocedure from pg_proc where pronamespace = 'poi'::regnamespace and (proname like 'roles\_%' or proname like 'acceso\_%') loop
    execute format('revoke all on function %s from public', f);
    for r in select rolname from pg_roles where rolname in ('anon','authenticated') loop execute format('revoke all on function %s from %I', f, r); end loop;
  end loop;
end $p$;

-- Ingreso y puerta de entrada: se agregan estas líneas a las funciones vigentes, sin copiarlas enteras
do $x$
declare d text; c text[]; cambios text[];
begin
  d := pg_get_functiondef('poi.login(jsonb)'::regprocedure);
  if position('acceso_estado' in d) = 0 then
    cambios := array[
      ['    insert into poi.bitacora (usuario, accion, detalle) values (nombre_u, ''login_fallido'', null);',
       '    if u.usuario is null and poi.acceso_estado(nombre_u, p ->> ''clave'') is not null then return jsonb_build_object(''ok'', false, ''error'', poi.acceso_estado(nombre_u, p ->> ''clave'')); end if;' || chr(10) ||
       '    insert into poi.bitacora (usuario, accion, detalle) values (nombre_u, ''login_fallido'', null);'],
      ['  insert into poi.bitacora (usuario, accion) values (u.usuario, ''login'');',
       '  if u.rol <> ''OPP'' and not poi.roles_habilitados() and exists (select 1 from poi.rol_poi_usuario a where a.usuario = u.usuario) then' || chr(10) ||
       '    return jsonb_build_object(''ok'', false, ''error'', ''Las cuentas por persona no están habilitadas.'');' || chr(10) || '  end if;' || chr(10) ||
       '  insert into poi.bitacora (usuario, accion) values (u.usuario, ''login'');']];
    foreach c slice 1 in array cambios loop
      if (length(d) - length(replace(d, c[1], ''))) <> length(c[1]) then raise exception 'login: no coincide «%»', left(c[1], 60); end if;
      d := replace(d, c[1], c[2]);
    end loop;
    execute d;
  end if;

  d := pg_get_functiondef('public.poi_api(jsonb)'::regprocedure);
  if position('roles_sesion' in d) = 0 then
    cambios := array[
      ['nue int; est text;', 'nue int; est text; perfil jsonb; rol_poi text;'],
      ['  s := poi.sesion(p ->> ''token'');',
       '  if accion = ''solicitarAcceso'' then return poi.acceso_solicitar(p); end if;' || chr(10) || '  s := poi.sesion(p ->> ''token'');' || chr(10) || '  perfil := poi.roles_sesion(s); -- nulo: cuenta por unidad de siempre'],
      ['  if s ->> ''r'' = ''OPP'' then cc := poi.t(p ->> ''cc''); end if;',
       '  if s ->> ''r'' = ''OPP'' then cc := poi.t(p ->> ''cc''); end if;' || chr(10) ||
       '  if perfil is not null then' || chr(10) ||
       '    rol_poi := perfil ->> ''rol_poi'';' || chr(10) ||
       '    if accion = ''accesoSolicitudes'' then return poi.acceso_revisar(s ->> ''u'', rol_poi, perfil, p); end if;' || chr(10) ||
       '    if not poi.roles_accion(rol_poi, accion, p ->> ''op'') then perform poi.falla(''Tu rol no permite esta operación.''); end if;' || chr(10) ||
       '    cc := poi.roles_centro(perfil, p ->> ''cc'');' || chr(10) ||
       '    -- Las funciones de siempre reciben OPP o AREA; el rol nunca viene de la página' || chr(10) ||
       '    s := s || case when rol_poi = ''ADMIN'' then ''{"r": "OPP"}''::jsonb else jsonb_build_object(''r'', ''AREA'', ''cc'', cc) end;' || chr(10) ||
       '    if accion = ''usuarios'' then return poi.roles_listar(); end if;' || chr(10) ||
       '    if accion = ''guardarRol'' then return poi.roles_guardar(s ->> ''u'', p); end if;' || chr(10) ||
       '    if accion = ''restablecerClave'' and lower(poi.t(p ->> ''usuario'')) <> lower(s ->> ''u'') and not poi.roles_principal(s ->> ''u'')' || chr(10) ||
       '       and exists (select 1 from poi.rol_poi_usuario a where lower(a.usuario) = lower(poi.t(p ->> ''usuario'')) and a.rol in (''ADMIN'', ''ADMIN2'')) then' || chr(10) ||
       '      perform poi.falla(''Solo el administrador principal cambia la contraseña de otro administrador.'');' || chr(10) ||
       '    end if;' || chr(10) || '  end if;'],
      ['      return poi.altas_ext(poi.cert_ext(', '      return poi.roles_datos(poi.altas_ext(poi.cert_ext('],
      ['''cert_borradores'', poi.cert_borradores(s, cc, per));', '''cert_borradores'', poi.cert_borradores(s, cc, per)), perfil, s);'],
      ['poi.confirmar_sec_func(s, cc, p)', 'poi.confirmar_sec_func(case when rol_poi = ''SEC_UP'' then s || ''{"r": "OPP"}'' else s end, cc, p)'],
      ['poi.alertas_poi(s, cc, per);', 'poi.acceso_alertas(poi.alertas_poi(s, cc, per), rol_poi, perfil, cc);']];
    foreach c slice 1 in array cambios loop
      if (length(d) - length(replace(d, c[1], ''))) <> length(c[1]) then raise exception 'poi_api: no coincide «%»', left(c[1], 60); end if;
      d := replace(d, c[1], c[2]);
    end loop;
    execute d;
  end if;
end $x$;
commit;
