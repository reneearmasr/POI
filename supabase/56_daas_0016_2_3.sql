-- 56_daas_0016_2_3.sql · Acción 0016.2.3 de la DAAS que el importador saltó (28/12/2026). Re-ejecutable.
--   En el Excel del área el código está escrito «0016. 2.3» (con un espacio). Los totales de la tarea 2 (20) y de la meta (47)
--   ya la incluían, porque salen de sus propias filas del Excel: aquí no se tocan. El importador ya acepta esos espacios.
do $$
begin
  perform set_config('poi.usuario', 'Carga directa', true), set_config('poi.accion', 'directo', true);
  if exists (select 1 from poi.pm2_tarea where id_ao = 'AO27-004' and codigo = '2.3' and periodo = 2027) then return; end if;
  if not exists (select 1 from poi.ao where id_ao = 'AO27-004' and lpad(sec_func::text, 4, '0') = '0016') then raise exception 'AO27-004 no es la meta 0016'; end if;
  insert into poi.pm2_tarea (id_tarea, id_ao, centro_costo, codigo, nombre, repr, acum, um, m_a1, m_a2, m_a3, total_a1, total_a2, total_a3, estado, origen, actualizado, actualizado_por, propio, periodo)
  select 'AO27-004-T13', id_ao, centro_costo, '2.3', 'Monitoreo de emisiones de gases y/u opacidad de los sistema de transporte', repr, acum, um,
         m_a1, m_a2, m_a3, total_a1, total_a2, total_a3, estado, origen, now(), 'admin.opp', propio, periodo
    from poi.pm2_tarea where id_tarea = 'AO27-004-T11' and codigo = '2.1' and total_a1 = 4; -- misma unidad y mismos meses (Mar, Jun, Set y Dic)
  if not found then raise exception 'No encontré la acción 2.1 de referencia'; end if;
end $$;
