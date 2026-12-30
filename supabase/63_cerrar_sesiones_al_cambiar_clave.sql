-- 63_cerrar_sesiones_al_cambiar_clave.sql · Al cambiar o restablecer una contraseña se cierran las sesiones iniciadas antes
-- (aprobado por Renee, 29/12/2026). Re-ejecutable. Va después de 62. No cambia ninguna contraseña ni cierra las sesiones de los demás.
alter table poi.usuario add column if not exists clave_cambiada timestamptz;   -- vacío = no se cambió desde que existe este control

create or replace function poi.usuario_clave_cambiada() returns trigger language plpgsql as $$
begin
  new.clave_cambiada := clock_timestamp();
  return new;
end $$;
revoke all on function poi.usuario_clave_cambiada() from public, anon, authenticated;
drop trigger if exists usuario_clave_cambiada on poi.usuario;
create trigger usuario_clave_cambiada before update on poi.usuario
  for each row when (old.hash is distinct from new.hash) execute function poi.usuario_clave_cambiada();

do $do$
declare d text; v text;
begin
  -- La sesión lleva la hora en que se inició
  d := pg_get_functiondef('poi.token(poi.usuario)'::regprocedure); v := $q$'n', u.nombre,$q$;
  if strpos(d, '''iat''') = 0 then
    if length(d) - length(replace(d, v, '')) <> length(v) then raise exception 'token: no se encontró el punto de cambio'; end if;
    execute replace(d, v, v || $q$ 'iat', extract(epoch from clock_timestamp()) * 1000,$q$);
  end if;
  -- Las sesiones anteriores a este cambio no traen esa hora: se calcula con su vencimiento
  d := pg_get_functiondef('poi.sesion(text)'::regprocedure); v := 'return s;';
  if strpos(d, 'clave_cambiada') = 0 then
    if length(d) - length(replace(d, v, '')) <> length(v) then raise exception 'sesion: no se encontró el punto de cambio'; end if;
    execute replace(d, v, $q$if exists (select 1 from poi.usuario where usuario = s ->> 'u' and extract(epoch from clave_cambiada) * 1000
               > coalesce((s ->> 'iat')::numeric, (s ->> 'exp')::numeric - poi.cfg('sesion_horas')::numeric * 3600000)) then
    raise exception using errcode = 'PT401', message = 'Tu contraseña cambió. Vuelve a ingresar con la nueva.';
  end if;
  return s;$q$);
  end if;
end $do$;
-- Para volver atrás: drop trigger usuario_clave_cambiada on poi.usuario;   (sin el disparador, el control queda sin efecto para cambios nuevos)
