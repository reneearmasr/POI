-- 57_nombres_repetidos.sql · Actividades con el mismo nombre (28/12/2026). Re-ejecutable: solo cambia los nombres anteriores.
--   SAPLI: las metas 0107 y 0108 se llamaban «Convenio UNMSM». OPP, UP y UPO: el PA 2 traía el texto de la plantilla
--   («Denominacion del Sec_func»); se toma el nombre de la AOI (PA 1). No cambia montos ni metas.
do $$
begin
  perform set_config('poi.usuario', 'Carga directa', true), set_config('poi.accion', 'directo', true);
  update poi.ao a set nombre_ao = v.nue, actualizado = now()
    from (values ('AO27-012','0107','Convenio UNMSM','Convenio UNMSM – Residencia universitaria y guardería'),
                 ('AO27-013','0108','Convenio UNMSM','Convenio UNMSM – Edificios multidisciplinarios')) v(id, sf, ant, nue)
   where a.id_ao = v.id and a.sec_func_2027 = v.sf and a.nombre_ao = v.ant;
  update poi.ao a set nombre_ao = regexp_replace(trim(x.nombre), '\.$', ''), actualizado = now()
    from poi.aoi x where x.codigo = a.aoi_codigo and a.periodo = 2027 and a.nombre_ao = 'Denominacion del Sec_func' and trim(x.nombre) <> '';
end $$;
