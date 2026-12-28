-- 58_cert_borrador.sql · Guardar el avance de una solicitud de certificación y retomarlo después (28/12/2026). Re-ejecutable.
--   El borrador es del área: no llega a OA, OGRH ni OPP y no descuenta saldo. Al enviar la solicitud, se borra.
create table if not exists poi.cert_borrador (
  id bigint generated always as identity primary key, periodo int not null, centro_costo text not null, usuario text not null,
  datos jsonb not null, creado timestamptz not null default now(), actualizado timestamptz not null default now());
create index if not exists cert_borrador_cc on poi.cert_borrador (centro_costo, periodo);
alter table poi.cert_borrador enable row level security;

-- El área ve los suyos; OPP solo los que ella misma guardó
create or replace function poi.cert_borradores(s jsonb, cc text, per int) returns jsonb language sql stable as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'marca', b.actualizado::text, 'fecha', to_char(b.actualizado at time zone 'America/Lima', 'DD/MM/YYYY HH24:MI'),
           'asunto', b.datos ->> 'asunto', 'lineas', jsonb_array_length(b.datos -> 'lineas'), 'total', b.datos -> 'total') order by b.actualizado desc), '[]')
    from poi.cert_borrador b
   where b.centro_costo = cc and b.periodo = coalesce(per, poi.per_activo()) and (s ->> 'r' <> 'OPP' or b.usuario = s ->> 'u')
$$;

create or replace function poi.cert_borrador_op(s jsonb, cc text, b jsonb) returns jsonb language plpgsql as $$
declare per int := poi.per_activo(); op text := coalesce(b ->> 'op', ''); v_id bigint; x poi.cert_borrador; d jsonb := b -> 'datos';
begin
  if coalesce(b ->> 'id', '') ~ '^\d{1,15}$' then v_id := (b ->> 'id')::bigint; end if;
  select * into x from poi.cert_borrador n where n.id = v_id and n.centro_costo = cc and n.periodo = per and (s ->> 'r' <> 'OPP' or n.usuario = s ->> 'u') for update;
  if op = 'leer' then
    if x.id is null then perform poi.falla('Ese borrador ya no existe.'); end if;
    return jsonb_build_object('ok', true, 'id', x.id, 'marca', x.actualizado::text, 'fecha', to_char(x.actualizado at time zone 'America/Lima', 'DD/MM/YYYY HH24:MI'), 'datos', x.datos);
  elsif op = 'borrar' then
    delete from poi.cert_borrador where id = x.id;
  elsif op = 'guardar' then
    if (select estado from poi.periodo where anio_ini = per) <> 'ACTIVO' then perform poi.falla('El periodo está cerrado.'); end if;
    if coalesce(jsonb_typeof(d), '') <> 'object' or coalesce(jsonb_typeof(d -> 'lineas'), '') <> 'array' then perform poi.falla('El borrador no es válido.'); end if;
    if length(d::text) > 1000000 then perform poi.falla('El borrador es demasiado grande.'); end if;
    if x.id is not null and x.actualizado::text is distinct from (b ->> 'marca') then
      return jsonb_build_object('ok', false, 'conflicto', true, 'error', 'Este borrador se guardó desde otra ventana el ' || to_char(x.actualizado at time zone 'America/Lima', 'DD/MM/YYYY HH24:MI') || '.');
    end if;
    if x.id is not null then
      update poi.cert_borrador set datos = d, usuario = s ->> 'u', actualizado = clock_timestamp() where id = x.id returning * into x;
    else
      perform pg_advisory_xact_lock(hashtext('cert_borrador' || cc));
      if (select count(*) from poi.cert_borrador where centro_costo = cc and periodo = per) >= 20 then perform poi.falla('Tu área ya tiene 20 borradores. Elimina los que no uses.'); end if;
      insert into poi.cert_borrador (periodo, centro_costo, usuario, datos) values (per, cc, s ->> 'u', d) returning * into x;
    end if;
  else perform poi.falla('Operación no reconocida.');
  end if;
  return jsonb_build_object('ok', true, 'id', x.id, 'marca', x.actualizado::text, 'borradores', poi.cert_borradores(s, cc, per));
end $$;

revoke all on table poi.cert_borrador from public, anon, authenticated;
revoke all on function poi.cert_borradores(jsonb, text, int), poi.cert_borrador_op(jsonb, text, jsonb) from public, anon, authenticated;

do $do$ declare d text := pg_get_functiondef('public.poi_api(jsonb)'::regprocedure); o text; begin
  if position('cert_borrador' in d) > 0 then return; end if;
  o := d; d := replace(d, $q$'borradorNMP') and$q$, $q$'borradorNMP', 'borradorCert') and$q$); if d = o then raise exception 'poi_api (1)'; end if;
  o := d; d := replace(d, $q$'borradores', poi.nmp_borradores(s, cc, per));$q$, $q$'borradores', poi.nmp_borradores(s, cc, per), 'cert_borradores', poi.cert_borradores(s, cc, per));$q$); if d = o then raise exception 'poi_api (2)'; end if;
  o := d; d := replace(d, $q$then return poi.enviar_cert(s, cc, p);$q$, $q$then
      r := poi.enviar_cert(s, cc, p);
      if coalesce((r ->> 'ok')::boolean, false) and coalesce(p ->> 'borrador', '') <> '' then perform poi.cert_borrador_op(s, cc, jsonb_build_object('op', 'borrar', 'id', p ->> 'borrador')); end if;
      return r;
    when 'borradorCert'     then return poi.cert_borrador_op(s, cc, p);$q$); if d = o then raise exception 'poi_api (3)'; end if;
  execute d;
end $do$;
