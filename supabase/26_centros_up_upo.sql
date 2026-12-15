-- =====================================================================
-- 26 · Centros de costo UP y UPO según la base final de la Ley 2027 (15/12/2026)
--   BD_PPTO2027 (UO)_final.xlsx asigna cuatro metas de OPP a sus unidades:
--     AO27-066 (sf 0012) OPP (Otros) → UP   UNIDAD DE PRESUPUESTO
--     AO27-067 (sf 0038) OPP (Otros) → UP
--     AO27-063 (sf 0200) OPP         → UP
--     AO27-064 (sf 0201) OPP         → UPO  UNIDAD DE PLANEAMIENTO Y ORGANIZACIÓN
--   AO27-065 (sf 0039) sigue en OPP. Los centros de costo salen de poi.ao,
--   así que basta con mover la actividad y sus filas dependientes.
--   Respaldo: poi.bk_20261215_ao_up. Aplicado el 15/12/2026 (no re-ejecutar).
-- =====================================================================

create table if not exists poi.bk_20261215_ao_up as
  select * from poi.ao where id_ao in ('AO27-063', 'AO27-064', 'AO27-066', 'AO27-067');
alter table poi.bk_20261215_ao_up enable row level security;

do $$
declare m record; k int;
begin
  for m in select * from (values
      ('AO27-063', 'UP',  'UNIDAD DE PRESUPUESTO'),
      ('AO27-064', 'UPO', 'UNIDAD DE PLANEAMIENTO Y ORGANIZACIÓN'),
      ('AO27-066', 'UP',  'UNIDAD DE PRESUPUESTO'),
      ('AO27-067', 'UP',  'UNIDAD DE PRESUPUESTO')) x(id, cc, uo)
  loop
    update poi.ao set centro_costo = m.cc, unidad_organica = m.uo where id_ao = m.id;
    get diagnostics k = row_count;
    if k <> 1 then raise exception 'No existe %', m.id; end if;
    update poi.partida     set centro_costo = m.cc where id_ao = m.id;
    update poi.pm2_tarea   set centro_costo = m.cc where id_ao = m.id;
    update poi.pm3_recurso set centro_costo = m.cc where id_ao = m.id;
    update poi.alta        set centro_costo = m.cc where id_ao = m.id;
  end loop;
  if exists (select 1 from poi.partida p join poi.ao a on a.id_ao = p.id_ao where p.centro_costo <> a.centro_costo) then
    raise exception 'Partidas con centro de costo distinto a su actividad';
  end if;
  perform poi.hist_evento('Carga directa', 'centrosUP', 'OPP', 2027,
    'Base final Ley 2027: AO27-063, AO27-066 y AO27-067 pasan a UP; AO27-064 pasa a UPO');
end $$;
