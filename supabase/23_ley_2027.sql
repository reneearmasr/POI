-- 23 · Ley de Presupuesto 2027 aprobada (BD_PPTO2027.xlsx, hoja BD_PPTO2027)
-- La ley aprobada mantiene los montos de la carga LEY del 25/11/2026 (497 llaves, S/ 1,252,301,758),
-- pero renumera el correlativo de meta al final del CU_EFP. La llave estable es
-- sec_func (SF_TEMP) + rubro (FTE.FTO) + clasificador; se usa para fijar el CU de ley y el sec_func 2027.
-- Actualiza: ao.cu_efp / ao.sec_func_2027, partida.llave / cu_efp, techo_fuente.cu (etapa LEY).
-- Respaldos: poi.bk_20261211_ao, _partida, _techo.

create table if not exists poi.bk_20261211_ao as select * from poi.ao;
create table if not exists poi.bk_20261211_partida as select * from poi.partida;
create table if not exists poi.bk_20261211_techo as select * from poi.techo_fuente;

do $$
declare
  md5_ok constant text := 'abb5f02c3f7d11c6d3ac5775979f2c6b';  -- huella del archivo (cu|rb|cl|monto ordenado)
  v text; k int; tot0 numeric; tot1 numeric;
begin
  create temp table m (viejo text, nuevo text) on commit drop;
  insert into m
  select x.p || x.o, x.p || x.n from (values
    ('0148-2233850-6000016-15-036-0076-0028068-', '4', '1'),
    ('0148-2233850-6000043-15-036-0076-0113412-', '14', '1'),
    ('0148-2233850-6000043-15-036-0076-0129904-', '25', '5'), ('0148-2233850-6000043-15-036-0076-0129904-', '26', '6'),
    ('0148-2233850-6000043-15-036-0076-0129904-', '27', '4'), ('0148-2233850-6000043-15-036-0076-0129904-', '28', '3'),
    ('0148-2233850-6000043-15-036-0076-0129904-', '29', '2'),
    ('0148-3000001-5000276-15-036-0074-0047173-', '14', '12'), ('0148-3000001-5000276-15-036-0074-0047173-', '15', '13'),
    ('0148-3000001-5000276-15-036-0074-0047173-', '16', '14'), ('0148-3000001-5000276-15-036-0074-0047173-', '17', '16'),
    ('0148-3000001-5000276-15-036-0074-0047173-', '18', '17'), ('0148-3000001-5000276-15-036-0074-0047173-', '19', '18'),
    ('0148-3000001-5000276-15-036-0074-0047173-', '20', '19'), ('0148-3000001-5000276-15-036-0074-0047173-', '21', '20'),
    ('0148-3000001-5000276-15-036-0074-0047173-', '22', '21'), ('0148-3000001-5000276-15-036-0074-0047173-', '23', '22'),
    ('0148-3000001-5000276-15-036-0074-0047173-', '24', '23'), ('0148-3000001-5000276-15-036-0074-0047173-', '25', '24'),
    ('0148-3000001-5000276-15-036-0074-0047173-', '26', '25'), ('0148-3000001-5000276-15-036-0074-0047173-', '30', '15'),
    ('0148-3000842-5005735-15-036-0076-0215197-', '3', '4'), ('0148-3000842-5005735-15-036-0076-0215197-', '4', '6'),
    ('0148-3000842-5005735-15-036-0076-0215197-', '6', '3'),
    ('0148-3000842-5006420-15-036-0076-0215198-', '2', '3'), ('0148-3000842-5006420-15-036-0076-0215198-', '4', '1'),
    ('0148-3000842-5006420-15-036-0076-0215198-', '6', '2'),
    ('9001-3999999-5000001-15-004-0005-0144168-', '1', '2'), ('9001-3999999-5000001-15-004-0005-0144168-', '2', '3'),
    ('9001-3999999-5000001-15-004-0005-0144168-', '3', '4'), ('9001-3999999-5000001-15-004-0005-0144168-', '4', '1'),
    ('9001-3999999-5000003-15-006-0008-0001156-', '11', '7')
  ) x(p, o, n);

  -- sec_func (SF_TEMP) de cada CU de la ley aprobada
  create temp table sf (cu text, sf int) on commit drop;
  insert into sf select key, value::text::int from jsonb_each('{"0148-2115072-6000020-15-036-0076-0190519-1":1,"0148-2115072-6000021-15-036-0076-0334677-1":2,"0148-2233850-6000016-15-036-0076-0028068-1":70,"0148-2233850-6000016-15-036-0076-0028068-2":4,"0148-2233850-6000043-15-036-0076-0113412-1":89,"0148-2233850-6000043-15-036-0076-0129904-2":108,"0148-2233850-6000043-15-036-0076-0129904-3":107,"0148-2233850-6000043-15-036-0076-0129904-4":78,"0148-2233850-6000043-15-036-0076-0129904-5":114,"0148-2233850-6000043-15-036-0076-0129904-6":115,"0148-2257430-6000016-15-036-0076-0205488-1":68,"0148-3000001-5000276-15-036-0074-0047173-1":8,"0148-3000001-5000276-15-036-0074-0047173-2":9,"0148-3000001-5000276-15-036-0074-0047173-3":10,"0148-3000001-5000276-15-036-0074-0047173-4":11,"0148-3000001-5000276-15-036-0074-0047173-5":12,"0148-3000001-5000276-15-036-0074-0047173-6":13,"0148-3000001-5000276-15-036-0074-0047173-7":14,"0148-3000001-5000276-15-036-0074-0047173-8":15,"0148-3000001-5000276-15-036-0074-0047173-9":16,"0148-3000001-5000276-15-036-0074-0047173-10":17,"0148-3000001-5000276-15-036-0074-0047173-11":18,"0148-3000001-5000276-15-036-0074-0047173-12":21,"0148-3000001-5000276-15-036-0074-0047173-13":22,"0148-3000001-5000276-15-036-0074-0047173-14":23,"0148-3000001-5000276-15-036-0074-0047173-15":104,"0148-3000001-5000276-15-036-0074-0047173-16":24,"0148-3000001-5000276-15-036-0074-0047173-17":25,"0148-3000001-5000276-15-036-0074-0047173-18":26,"0148-3000001-5000276-15-036-0074-0047173-19":27,"0148-3000001-5000276-15-036-0074-0047173-20":28,"0148-3000001-5000276-15-036-0074-0047173-21":29,"0148-3000001-5000276-15-036-0074-0047173-22":30,"0148-3000001-5000276-15-036-0074-0047173-23":31,"0148-3000001-5000276-15-036-0074-0047173-24":32,"0148-3000001-5000276-15-036-0074-0047173-25":33,"0148-3000842-5005735-15-036-0076-0215197-1":34,"0148-3000842-5005735-15-036-0076-0215197-2":35,"0148-3000842-5005735-15-036-0076-0215197-3":64,"0148-3000842-5005735-15-036-0076-0215197-4":36,"0148-3000842-5005735-15-036-0076-0215197-5":63,"0148-3000842-5005735-15-036-0076-0215197-6":37,"0148-3000842-5006420-15-036-0076-0215198-1":66,"0148-3000842-5006420-15-036-0076-0215198-2":20,"0148-3000842-5006420-15-036-0076-0215198-3":67,"9001-3999999-5000001-15-004-0005-0144168-1":39,"9001-3999999-5000001-15-004-0005-0144168-2":38,"9001-3999999-5000001-15-004-0005-0144168-3":200,"9001-3999999-5000001-15-004-0005-0144168-4":201,"9001-3999999-5000002-15-006-0007-0000661-1":40,"9001-3999999-5000002-15-006-0007-0004154-2":41,"9001-3999999-5000002-15-006-0007-0013135-3":42,"9001-3999999-5000002-15-006-0007-0272553-4":43,"9001-3999999-5000003-15-006-0008-0000870-1":44,"9001-3999999-5000003-15-006-0008-0000888-2":45,"9001-3999999-5000003-15-006-0008-0000888-3":46,"9001-3999999-5000003-15-006-0008-0000888-4":47,"9001-3999999-5000003-15-006-0008-0000888-5":48,"9001-3999999-5000003-15-006-0008-0000888-6":49,"9001-3999999-5000003-15-006-0008-0001156-7":58,"9001-3999999-5000003-15-006-0008-0044078-8":51,"9001-3999999-5000003-15-006-0008-0044078-9":52,"9001-3999999-5000003-15-006-0008-0045030-10":53,"9001-3999999-5000004-15-006-0008-0000202-1":54,"9001-3999999-5000005-15-006-0011-0000884-1":55,"9001-3999999-5000005-15-006-0011-0436670-2":56,"9001-3999999-5000006-15-006-0012-0000537-1":57}'::jsonb);

  select sum(apm_a1) into tot0 from poi.partida where periodo = 2027;

  -- 1) AO: CU de ley (en un solo UPDATE, sin choque porque ao.cu_efp no es única)
  update poi.ao a set cu_efp = m.nuevo from m where a.periodo = 2027 and a.cu_efp = m.viejo;
  -- 2) Partidas: llave y CU, en dos pasos para no chocar con la PK en las permutaciones
  update poi.partida p set cu_efp = m.nuevo, llave = '#' || p.periodo || '|' || m.nuevo || '|' || p.rubro || '|' || p.clasificador
    from m where p.periodo = 2027 and p.cu_efp = m.viejo;
  update poi.partida set llave = substr(llave, 2) where llave like '#%';
  -- 3) Techo LEY
  update poi.techo_fuente t set cu = '#' || m.nuevo from m where t.etapa = 'LEY' and t.periodo = 2027 and t.cu = m.viejo;
  update poi.techo_fuente set cu = substr(cu, 2) where cu like '#%';
  -- 4) sec_func 2027 = SF_TEMP de la ley
  update poi.ao a set sec_func_2027 = lpad(sf.sf::text, 4, '0') from sf where a.periodo = 2027 and a.cu_efp = sf.cu;

  -- Verificaciones
  select md5(string_agg(l, E'\n' order by (l collate "C"))) into v
    from (select cu || '|' || rb || '|' || cl || '|' || round(monto)::bigint l from poi.techo_fuente where etapa = 'LEY' and periodo = 2027) x;
  if v <> md5_ok then raise exception 'El techo LEY no coincide con el archivo (%).', v; end if;
  select sum(apm_a1) into tot1 from poi.partida where periodo = 2027;
  if tot1 <> tot0 then raise exception 'Cambió el total de partidas (% → %).', tot0, tot1; end if;
  select count(*) into k from poi.partida where periodo = 2027 and llave <> periodo || '|' || cu_efp || '|' || rubro || '|' || clasificador;
  if k > 0 then raise exception '% partidas con llave inconsistente.', k; end if;
  select count(*) into k from poi.partida p join poi.ao a using (id_ao) where p.periodo = 2027 and p.cu_efp <> a.cu_efp;
  if k > 0 then raise exception '% partidas con CU distinto al de su AO.', k; end if;
  select count(*) into k from sf where not exists (select 1 from poi.ao a where a.periodo = 2027 and a.cu_efp = sf.cu);
  if k > 0 then raise exception '% CU de la ley sin actividad en el POI.', k; end if;

  perform poi.hist_evento('sistema', 'LEY 2027', null, 2027,
    'Ley de presupuesto 2027 aprobada: CU_EFP renumerados (32 metas) y sec_func 2027 fijado desde la ley; montos sin cambio.');
end $$;

-- AO27-038 (SSTR) conservaba el CU antiguo 0047173-13, que en la ley pasa a ser de SP (AO27-025);
-- no tiene presupuesto en la ley, así que no recibe el sec_func de SP.
update poi.ao a set sec_func_2027 = b.sec_func_2027 from poi.bk_20261211_ao b where a.id_ao = b.id_ao and a.id_ao = 'AO27-038';

-- Pendiente de decisión OPP (metas del POI sin presupuesto en la ley 2027):
--   AO27-015 SEP (sf 2026: 202) · AO27-038 SSTR (CU 0047173-13 compartido con SP) ·
--   AO27-041 SSTR (sec_func 0067 repetido con AO27-039) · AO27-069 PP (sec_func 0058 repetido con AO27-070 OGRH;
--   el CMN de la meta 58 es de PP).
