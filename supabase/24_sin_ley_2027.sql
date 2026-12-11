-- 24 · Actividades del POI 2027 sin presupuesto en la Ley 2027 aprobada (decisión OPP, 11/12/2026)
-- Se marcan con sec_func_2027 = 'SIN LEY' para que no crucen por sec_func con otras metas
-- (importación de PA, CMN, cuadre, NMP, certificaciones). Montos: no tienen partidas con techo.
--   AO27-015 SEP · AO27-038 SSTR · AO27-041 SSTR (antes 0067, repetido con AO27-039) ·
--   AO27-069 PP (antes 0058, repetido con AO27-070 OGRH)
-- AO27-038 conservaba el CU 0047173-13, que en la ley es de SP (AO27-025): su CU y sus partidas en cero
-- se marcan con el sufijo " (sin ley)" para que una carga de APM/ley no la confunda con SP.

do $$
declare k int; suf constant text := ' (sin ley)';
begin
  update poi.ao set sec_func_2027 = 'SIN LEY'
   where periodo = 2027 and id_ao in ('AO27-015', 'AO27-038', 'AO27-041', 'AO27-069');
  get diagnostics k = row_count;
  if k <> 4 then raise exception 'Se esperaban 4 actividades, se marcaron %.', k; end if;

  update poi.ao set cu_efp = cu_efp || suf where id_ao = 'AO27-038' and cu_efp not like '%' || suf;
  update poi.partida set cu_efp = cu_efp || suf, llave = periodo || '|' || cu_efp || suf || '|' || rubro || '|' || clasificador
   where id_ao = 'AO27-038' and cu_efp not like '%' || suf;

  select count(*) into k from poi.partida p
   where p.id_ao in ('AO27-015', 'AO27-038', 'AO27-041', 'AO27-069') and coalesce(p.apm_a1, 0) <> 0;
  if k > 0 then raise exception '% partidas con techo 2027 en actividades sin ley.', k; end if;
  select count(*) into k from (select cu_efp from poi.ao where periodo = 2027 group by 1 having count(*) > 1) x;
  if k > 0 then raise exception 'Quedan % CU repetidos.', k; end if;
  select count(*) into k from (select sec_func_2027 from poi.ao where periodo = 2027 and sec_func_2027 ~ '^\d+$' group by 1 having count(*) > 1) x;
  if k > 0 then raise exception 'Quedan % sec_func repetidos.', k; end if;

  perform poi.hist_evento('sistema', 'LEY 2027', null, 2027,
    'Actividades sin presupuesto en la Ley 2027 marcadas SIN LEY: AO27-015 SEP, AO27-038 SSTR, AO27-041 SSTR, AO27-069 PP.');
end $$;
