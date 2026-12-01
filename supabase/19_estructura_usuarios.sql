-- 19 · Nueva estructura del portal: lista de usuarios para OPP (acción `usuarios`)
-- No devuelve el hash de la contraseña. Ejecutar después de 18; re-ejecutable.

create or replace function poi.usuarios(s jsonb) returns jsonb
language plpgsql stable as $$
begin
  if s ->> 'r' <> 'OPP' then perform poi.falla('Solo OPP puede ver los usuarios.'); end if;
  return jsonb_build_object('ok', true, 'usuarios', coalesce((
    select jsonb_agg(jsonb_build_object('usuario', u.usuario, 'nombre', coalesce(u.nombre, ''), 'cc', coalesce(u.centro_costo, ''),
                                        'organo', coalesce(u.organo, ''), 'rol', u.rol, 'activo', u.activo,
                                        'creado', to_char(u.creado at time zone 'America/Lima', 'DD/MM/YYYY'))
                     order by u.rol desc, u.centro_costo, u.usuario)
      from poi.usuario u), '[]'));
end $$;

do $do$ declare d text; begin
  d := pg_get_functiondef('public.poi_api'::regproc);
  if position('''usuarios''' in d) = 0 then
    d := replace(d, $q$    when 'exportar'         then return poi.exportar(s, per);$q$,
                    $q$    when 'exportar'         then return poi.exportar(s, per);
    when 'usuarios'         then return poi.usuarios(s);$q$);
    if position('''usuarios''' in d) = 0 then raise exception 'poi_api: no se encontró exportar'; end if;
    execute d;
  end if;
end $do$;
