-- 33_importar_flexible.sql · Reglas de importación de los formatos PA (Renee, 18/12/2026)
-- 1) Al importar (origen Importado), la falta de una tarea representativa de primer nivel ya no impide guardar:
--    queda como aviso y la actividad figura incompleta (PA 2 sin meta física) hasta que el área la marque.
-- 2) Un recurso con clasificador que no tiene la Ley puede guardarse sin partida si sus montos están en cero
--    (FF y clasificador se toman del recurso). Con monto sigue exigiendo una partida de la Ley.
-- Re-ejecutable.
do $do$
declare d text := pg_get_functiondef('poi.guardar_ao(jsonb,text,jsonb)'::regprocedure);
begin
  if position('importar_flexible' in d) = 0 then
    d := replace(d, $x$    perform poi.falla('Marca como representativa al menos una tarea de primer nivel (1, 2, …) en la PM2.');$x$,
                    $x$    -- importar_flexible: al importar solo avisa
    if v_origen = 'Importado' then avisos := avisos || 'Falta marcar como representativa al menos una tarea de primer nivel (1, 2, …) en el PA 2.'::text;
    else perform poi.falla('Marca como representativa al menos una tarea de primer nivel (1, 2, …) en la PM2.'); end if;$x$);
    d := replace(d, $x$if not hay_p then perform poi.falla($x$,
                    $x$if not hay_p and (poi.suma(poi.arr(an -> '1')) <> 0 or poi.suma(poi.arr(an -> '2')) <> 0 or poi.suma(poi.arr(an -> '3')) <> 0) then perform poi.falla($x$);
    d := replace(d, $x$      coalesce(nullif(case when hay_p then pr.ff end, ''), ex.ff, ''),
      coalesce(nullif(case when hay_p then pr.rubro::text end, ''), ex.rubro, ''),
      coalesce(nullif(case when hay_p then pr.clasificador end, ''), ex.clasificador, ''),$x$,
                    $x$      coalesce(nullif(case when hay_p then pr.ff end, ''), nullif(poi.t(e ->> 'ff'), ''), ex.ff, ''),
      coalesce(nullif(case when hay_p then pr.rubro::text end, ''), ex.rubro, ''),
      coalesce(nullif(case when hay_p then pr.clasificador end, ''), nullif(poi.t(e ->> 'clasificador'), ''), ex.clasificador, ''),$x$);
    if position('importar_flexible' in d) = 0 or position('nullif(poi.t(e ->> ''clasificador''), ''''), ex.clasificador' in d) = 0
       or position('if not hay_p and (poi.suma' in d) = 0 then
      raise exception 'No se pudo ajustar guardar_ao';
    end if;
    execute d;
  end if;
end $do$;
