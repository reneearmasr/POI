-- =====================================================================
-- 28 · Mapa sec_func → centro de costo para la importación masiva (15/12/2026)
--   La carpeta de cargas se ordena por órgano (DFS contiene SF y SS; DIR
--   contiene SIGT; UFEC = EC en el portal), así que el centro de costo no
--   se puede deducir del nombre de la carpeta. Cada sec_func pertenece a
--   una sola actividad: en la vista general de OPP, 'datos' trae `sf_cc`
--   y el portal asigna cada meta a su centro de costo por su sec_func.
-- Re-ejecutable.
-- =====================================================================

create or replace function poi.altas_ext(r jsonb, s jsonb, cc text, per int) returns jsonb
language plpgsql stable as $$
begin
  if coalesce((r ->> 'ok')::boolean, false) is false then return r; end if;
  per := coalesce((r -> 'periodo' ->> 'anio_ini')::int, per, poi.per_activo());
  if coalesce(cc, '') = '' then
    if s ->> 'r' = 'OPP' then
      return r || jsonb_build_object('altas', poi.altas_json('*', per),
        'sf_cc', coalesce((select jsonb_agg(jsonb_build_object('sf', x.sf, 'cc', x.centro_costo, 'id', x.id_ao) order by x.sf)
                             from (select coalesce(nullif(a.sec_func_2027, ''), lpad(coalesce(a.sec_func_2026, ''), 4, '0')) sf, a.centro_costo, a.id_ao
                                     from poi.ao a where a.periodo = per) x
                            where x.sf ~ '^\d+$'), '[]'));
    end if;
    return r;
  end if;
  return r || jsonb_build_object('altas', poi.altas_json(cc, per));
end $$;
