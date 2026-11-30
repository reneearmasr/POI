-- =====================================================================
-- 18 · Formatos PA 1, PA 2 y PA 3 (30/11/2026)
--   Reemplazan a los PM 1, PM 2 y PM 3. El registro del año 1 se agrupa por
--   AOI (Actividad Operativa o Inversión de CEPLAN, p. ej. AOI00171700016),
--   que contiene una o más metas (sec_func = poi.ao):
--     · poi.aoi          ficha PA 1 (una por AOI y periodo)
--     · poi.ao           aoi_codigo + fila de la meta en el PA 2 (pa_*)
--     · poi.pm3_recurso  concepto (columna "Concepto" del PA 3)
--   La meta física del año 1 es la fila de la meta en el PA 2 (pa_m) cuando
--   viene del formato; si no, la suma de las tareas representativas.
--   Antes de este cambio se borró la programación 2027 (respaldo en
--   poi.bk_20261130_pm2 / _pm3 / _ao / _registro).
-- Se ejecuta después de 17_techo_fuente.sql. Re-ejecutable.
-- =====================================================================

create table if not exists poi.aoi (
  periodo            int  not null,
  codigo             text not null,
  centro_costo       text not null,
  nombre             text,
  descripcion        text,
  beneficiarios      text,
  unidad_medida      text,
  indicador          text,
  medio_verificacion text,
  departamento       text,
  provincia          text,
  distrito           text,
  cod_oei            text,
  oei                text,
  cod_aei            text,
  aei                text,
  cod_inversion      text,
  desc_inversion     text,
  cod_componente     text,
  desc_componente    text,
  actualizado        timestamptz default now(),
  actualizado_por    text,
  primary key (periodo, codigo)
);
alter table poi.aoi enable row level security;

alter table poi.ao add column if not exists aoi_codigo text;
alter table poi.ao add column if not exists pa_repr    boolean;
alter table poi.ao add column if not exists pa_acum    boolean;
alter table poi.ao add column if not exists pa_um      text;
alter table poi.ao add column if not exists pa_m       numeric[];
alter table poi.ao add column if not exists pa_propio  boolean not null default false;
alter table poi.pm3_recurso add column if not exists concepto text;

-- ---------- Guardar la ficha PA 1 y la fila de cada meta del PA 2 ----------
create or replace function poi.guardar_aoi(s jsonb, cc text, b jsonb) returns jsonb
language plpgsql as $$
declare
  f jsonb := coalesce(b -> 'aoi', '{}');
  v_cod text := upper(poi.t(f ->> 'codigo', 30));
  v_user text := s ->> 'u';
  metas jsonb := case when jsonb_typeof(b -> 'metas') = 'array' then b -> 'metas' else '[]' end;
  per int; e jsonb; a poi.ao; otro text; n int := 0; m numeric[];
begin
  per := coalesce((select periodo from poi.ao where id_ao = poi.t((metas -> 0) ->> 'id_ao')), poi.per_activo());
  if (select estado from poi.periodo where anio_ini = per) is distinct from 'ACTIVO' then
    perform poi.falla('El periodo ' || per || '–' || (per + 2) || ' está cerrado: solo se puede consultar.');
  end if;
  if s ->> 'r' <> 'OPP' and poi.registro_estado(per, cc) not in ('EN REGISTRO', 'OBSERVADO') then
    perform poi.falla('Tu registro está ' || lower(poi.registro_estado(per, cc)) || ': no se puede modificar.');
  end if;
  if v_cod !~ '^AOI\d{6,}$' then perform poi.falla('El código de la AOI debe tener la forma AOI00171700016.'); end if;
  if poi.t(f ->> 'nombre', 500) = '' then perform poi.falla('Escribe el nombre de la actividad operativa o inversión (PA 1).'); end if;
  select centro_costo into otro from poi.aoi where periodo = per and codigo = v_cod;
  if otro is not null and otro <> cc then perform poi.falla('La AOI ' || v_cod || ' ya está registrada en ' || otro || '.'); end if;

  insert into poi.aoi as q (periodo, codigo, centro_costo, nombre, descripcion, beneficiarios, unidad_medida, indicador, medio_verificacion,
                            departamento, provincia, distrito, cod_oei, oei, cod_aei, aei, cod_inversion, desc_inversion, cod_componente, desc_componente,
                            actualizado, actualizado_por)
  values (per, v_cod, cc, poi.t(f ->> 'nombre', 500), poi.t(f ->> 'descripcion', 4000), poi.t(f ->> 'beneficiarios', 2000), poi.t(f ->> 'unidad_medida', 100),
          poi.t(f ->> 'indicador', 1000), poi.t(f ->> 'medio', 1000), upper(poi.t(f ->> 'departamento', 60)), upper(poi.t(f ->> 'provincia', 60)),
          upper(poi.t(f ->> 'distrito', 60)), poi.t(f ->> 'cod_oei', 20), poi.t(f ->> 'oei', 500), poi.t(f ->> 'cod_aei', 20), poi.t(f ->> 'aei', 500),
          poi.t(f ->> 'cod_inversion', 20), poi.t(f ->> 'desc_inversion', 500), poi.t(f ->> 'cod_componente', 20), poi.t(f ->> 'desc_componente', 500),
          now(), v_user)
  on conflict (periodo, codigo) do update set
    nombre = excluded.nombre, descripcion = excluded.descripcion, beneficiarios = excluded.beneficiarios, unidad_medida = excluded.unidad_medida,
    indicador = excluded.indicador, medio_verificacion = excluded.medio_verificacion, departamento = excluded.departamento,
    provincia = excluded.provincia, distrito = excluded.distrito,
    cod_oei = coalesce(nullif(excluded.cod_oei, ''), q.cod_oei), oei = coalesce(nullif(excluded.oei, ''), q.oei),
    cod_aei = coalesce(nullif(excluded.cod_aei, ''), q.cod_aei), aei = coalesce(nullif(excluded.aei, ''), q.aei),
    cod_inversion = excluded.cod_inversion, desc_inversion = excluded.desc_inversion,
    cod_componente = excluded.cod_componente, desc_componente = excluded.desc_componente,
    actualizado = now(), actualizado_por = v_user;

  for e in select value from jsonb_array_elements(metas) loop
    select * into a from poi.ao where id_ao = poi.t(e ->> 'id_ao');
    if not found or a.centro_costo <> cc or a.periodo <> per then
      perform poi.falla('La meta ' || coalesce(e ->> 'id_ao', '') || ' no pertenece a ' || cc || '.');
    end if;
    m := case when jsonb_typeof(e -> 'm') = 'array' then poi.arr(e -> 'm') end;
    -- La ficha de la AOI se replica en cada meta (la usan el estado de la actividad, el Anexo B-4 y la revisión de calidad)
    update poi.ao set aoi_codigo = v_cod,
           nombre_ao = coalesce(nullif(poi.t(e ->> 'nombre', 500), ''), nombre_ao),
           descripcion = nullif(poi.t(f ->> 'descripcion', 4000), ''), beneficiarios = nullif(poi.t(f ->> 'beneficiarios', 2000), ''),
           indicador = nullif(poi.t(f ->> 'indicador', 1000), ''), medio_verificacion = nullif(poi.t(f ->> 'medio', 1000), ''),
           unidad_medida = coalesce(nullif(poi.t(e ->> 'um', 100), ''), nullif(poi.t(f ->> 'unidad_medida', 100), ''), unidad_medida),
           departamento = coalesce(nullif(upper(poi.t(f ->> 'departamento', 60)), ''), departamento),
           provincia = coalesce(nullif(upper(poi.t(f ->> 'provincia', 60)), ''), provincia),
           distrito = coalesce(nullif(upper(poi.t(f ->> 'distrito', 60)), ''), distrito),
           cod_oei = coalesce(nullif(poi.t(f ->> 'cod_oei', 20), ''), cod_oei), oei = coalesce(nullif(poi.t(f ->> 'oei', 500), ''), oei),
           cod_aei = coalesce(nullif(poi.t(f ->> 'cod_aei', 20), ''), cod_aei), aei = coalesce(nullif(poi.t(f ->> 'aei', 500), ''), aei),
           pa_repr = case when e ? 'repr' then poi.b(e -> 'repr') else pa_repr end,
           pa_acum = case when e ? 'acum' then poi.b(e -> 'acum') else pa_acum end,
           pa_um = case when e ? 'um' then nullif(poi.t(e ->> 'um', 100), '') else pa_um end,
           pa_m = coalesce(m, pa_m), pa_propio = pa_propio or m is not null,
           meta_a1 = case when m is not null then poi.tot(m, case when e ? 'acum' then poi.b(e -> 'acum') else coalesce(pa_acum, true) end) else meta_a1 end,
           actualizado = now(), actualizado_por = v_user
     where id_ao = a.id_ao;
    n := n + 1;
  end loop;
  insert into poi.bitacora (usuario, accion, detalle) values (v_user, 'guardarAOI', v_cod || ' · ' || cc || ' · ' || n || ' meta(s)');
  return jsonb_build_object('ok', true, 'codigo', v_cod, 'metas', n);
end $$;

-- ---------- Parches sobre funciones vigentes ----------
do $do$
declare d text;
begin
  -- guardar_ao: concepto del PA 3 y meta física del año 1 tomada del PA 2
  d := pg_get_functiondef('poi.guardar_ao(jsonb,text,jsonb)'::regprocedure);
  if position('pa_propio' in d) = 0 then
    if position($q$item text) on commit drop$q$ in d) = 0 then raise exception 'guardar_ao: no se encontró la tabla _r'; end if;
    d := replace(d, $q$item text) on commit drop$q$, $q$item text, concepto text) on commit drop$q$);
    d := replace(d, $q$else coalesce(ex.item_codigo, '') end);$q$,
                    $q$else coalesce(ex.item_codigo, '') end, case when e ? 'concepto' then poi.t(e ->> 'concepto', 120) else coalesce(ex.concepto, '') end);$q$);
    d := replace(d, $q$n_prevision, item_codigo,$q$, $q$n_prevision, item_codigo, concepto,$q$);
    d := replace(d, $q$prev, nullif(item, ''),$q$, $q$prev, nullif(item, ''), nullif(concepto, ''),$q$);
    d := replace(d, $q$item_codigo = excluded.item_codigo,$q$, $q$item_codigo = excluded.item_codigo, concepto = excluded.concepto,$q$);
    d := replace(d, $q$if k = 1 then a.meta_a1 := tot;$q$,
                    $q$if k = 1 then a.meta_a1 := case when a.pa_propio and a.pa_m is not null then poi.tot(a.pa_m, coalesce(a.pa_acum, true)) else tot end;$q$);
    execute d;
  end if;

  -- datos_ext: AOI, fila de la meta del PA 2 y concepto de los recursos
  d := pg_get_functiondef('poi.datos_ext(jsonb,text,integer)'::regprocedure);
  if position('pa_propio' in d) = 0 then
    d := replace(d, $q$'programa', coalesce(a.programa, ''),$q$,
                    $q$'programa', coalesce(a.programa, ''), 'aoi', coalesce(a.aoi_codigo, ''), 'pa_repr', a.pa_repr, 'pa_acum', a.pa_acum, 'pa_um', coalesce(a.pa_um, ''), 'pa_m', to_jsonb(a.pa_m), 'pa_propio', a.pa_propio,$q$);
    d := replace(d, $q$jsonb_build_object('item', coalesce(x.item_codigo, ''))$q$, $q$jsonb_build_object('item', coalesce(x.item_codigo, ''), 'concepto', coalesce(x.concepto, ''))$q$);
    d := replace(d, $q$'cmn', cm, 'registro', rg);$q$,
                    $q$'cmn', cm, 'registro', rg, 'aoi', coalesce((select jsonb_agg(to_jsonb(x) order by x.codigo) from poi.aoi x where x.periodo = per and x.centro_costo = cc), '[]'));$q$);
    if position('pa_propio' in d) = 0 or position($q$'aoi', coalesce((select$q$ in d) = 0 then raise exception 'datos_ext: no se aplicaron los cambios'; end if;
    execute d;
  end if;

  -- poi_api: acción guardarAOI
  d := pg_get_functiondef('public.poi_api(jsonb)'::regprocedure);
  if position('guardarAOI' in d) = 0 then
    d := replace(d, $q$if accion in ('guardarAO', 'enviarNMP')$q$, $q$if accion in ('guardarAO', 'guardarAOI', 'enviarNMP')$q$);
    d := replace(d, $q$when 'guardarAO'        then return poi.guardar_ao(s, cc, p);$q$,
                    $q$when 'guardarAO'        then return poi.guardar_ao(s, cc, p);
    when 'guardarAOI'       then return poi.guardar_aoi(s, cc, p);$q$);
    if position('guardar_aoi' in d) = 0 then raise exception 'poi_api: no se encontró guardarAO'; end if;
    execute d;
  end if;
end $do$;

-- datos_ext: estructura funcional programática de cada meta (para el PA 1 descargable)
do $do$ declare d text; begin
  d := pg_get_functiondef('poi.datos_ext'::regproc);
  if position('''efp''' in d) = 0 then
    d := replace(d, $a$'prioridad', coalesce(a.prioridad, ''), $a$, $a$'efp', jsonb_build_object('programa', coalesce(a.programa, ''), 'producto', concat_ws('. ', nullif(a.cod_producto, ''), nullif(a.producto, '')), 'actividad', coalesce(a.actividad_efp, ''), 'funcion', coalesce(a.funcion, ''), 'div_fun', coalesce(a.div_fun, ''), 'grp_fun', coalesce(a.grp_fun, ''), 'finalidad', coalesce(a.finalidad, ''), 'unidad_organica', coalesce(a.unidad_organica, '')), 'prioridad', coalesce(a.prioridad, ''), $a$);
    if position('''efp''' in d) = 0 then raise exception 'datos_ext: no se encontró el bloque de aos'; end if;
    execute d;
  end if;
end $do$;
