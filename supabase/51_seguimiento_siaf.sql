-- Seguimiento: ejecución del SIAF por sec_func + rubro + clasificador (PIM, certificado, compromiso, devengado y girado).
-- La carga la hace la OPP con la acción cargarSiaf: reemplaza todo el año. La pestaña la lee con la acción seguimiento.
-- Se puede volver a ejecutar.
create table if not exists poi.siaf (
  anio int not null, sec_func text not null, rubro int not null, clasificador text not null,
  uo text, aei text, programa text, producto text, finalidad text, generica text, detalle text, tipo text,
  pia numeric not null default 0, pim numeric not null default 0, cert numeric not null default 0, comp numeric not null default 0,
  dev numeric[] not null, gir numeric[] not null, prg numeric[],
  primary key (anio, sec_func, rubro, clasificador));
create table if not exists poi.siaf_corte (anio int primary key, corte timestamptz not null, filas int not null, cargado timestamptz not null default now(), usuario text);
alter table poi.siaf enable row level security;
alter table poi.siaf_corte enable row level security;
revoke all on poi.siaf, poi.siaf_corte from public, anon, authenticated;

create or replace function poi.cargar_siaf(s jsonb, p jsonb) returns jsonb language plpgsql as $f$
declare a int; c timestamptz; n int; m int; k int; prev poi.siaf_corte;
begin
  if s ->> 'r' <> 'OPP' then perform poi.falla('Solo la OPP puede cargar el SIAF.'); end if;
  if coalesce(p ->> 'anio', '') !~ '^20\d{2}$' or coalesce(p ->> 'corte', '') !~ '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}' or jsonb_typeof(p -> 'filas') is distinct from 'array' then
    perform poi.falla('La carga del SIAF no tiene año, corte o filas.'); end if;
  a := (p ->> 'anio')::int; c := left(p ->> 'corte', 16)::timestamp at time zone 'America/Lima'; n := jsonb_array_length(p -> 'filas');
  perform pg_advisory_xact_lock(2027051);
  select * into prev from poi.siaf_corte where anio = a;
  if prev.corte > c then perform poi.falla('Ya hay un corte más reciente del SIAF ' || a || '.'); end if;
  if n = 0 or n < coalesce(prev.filas, 0) * 0.5 then perform poi.falla('El archivo trae ' || n || ' filas y el corte anterior tenía ' || coalesce(prev.filas, 0) || ': no se reemplazó.'); end if;
  create temp table _sf on commit drop as
    select ltrim(f ->> 'sf', '0') sf, (f ->> 'rb')::int rb, f ->> 'cl' cl, f,
           array(select x::numeric from jsonb_array_elements_text(f -> 'dev') x) dev, array(select x::numeric from jsonb_array_elements_text(f -> 'gir') x) gir,
           case when jsonb_typeof(f -> 'prg') = 'array' then array(select x::numeric from jsonb_array_elements_text(f -> 'prg') x) end prg
      from jsonb_array_elements(p -> 'filas') f;
  select count(distinct (sf, rb, cl)), count(*) filter (where cardinality(dev) <> 12 or cardinality(gir) <> 12 or cardinality(prg) <> 12 or coalesce(sf, '') = '' or cl !~ '^\d(\.\d+){5}$')
    into m, k from _sf;
  if m <> n then perform poi.falla('Hay partidas repetidas en el archivo del SIAF.'); end if;
  if k > 0 then perform poi.falla(k || ' filas del SIAF tienen un formato inesperado.'); end if;
  delete from poi.siaf where anio = a;
  insert into poi.siaf
    select a, sf, rb, cl, poi.t(f ->> 'uo', 40), poi.t(f ->> 'aei', 20), poi.t(f ->> 'pg', 200), poi.t(f ->> 'pp', 300), poi.t(f ->> 'fin', 300), poi.t(f ->> 'gen', 120), poi.t(f ->> 'det', 200), poi.t(f ->> 'tipo', 20),
           (f ->> 'pia')::numeric, (f ->> 'pim')::numeric, (f ->> 'cert')::numeric, (f ->> 'comp')::numeric, dev, gir, prg from _sf;
  insert into poi.siaf_corte values (a, c, n, now(), s ->> 'u')
    on conflict (anio) do update set corte = excluded.corte, filas = excluded.filas, cargado = now(), usuario = excluded.usuario;
  drop table _sf;
  return jsonb_build_object('ok', true, 'filas', n);
end $f$;

-- Filas del seguimiento. Si el año del SIAF es el primero del periodo se une por sec_func_2027; si es el anterior, por sec_func_2026.
-- La unidad es la de la actividad del POI; si la sec_func no está en el POI, la que indica la base del SIAF.
create or replace function poi.seguimiento(s jsonb, cc text, per0 int, p jsonb) returns jsonb language plpgsql stable as $f$
declare per int := coalesce(per0, poi.per_activo()); a int; r jsonb; k poi.siaf_corte;
begin
  if s ->> 'r' <> 'OPP' and coalesce(cc, '') = '' then perform poi.falla('Tu usuario no tiene centro de costo.'); end if;
  select * into k from poi.siaf_corte where anio in (per, per - 1) and (coalesce(p ->> 'anio', '') = '' or anio::text = p ->> 'anio') order by anio desc limit 1;
  if k.anio is null then return jsonb_build_object('ok', true, 'filas', '[]'::jsonb); end if;
  a := k.anio;
  with m as (
    select ltrim(case when a = per then o.sec_func_2027 else o.sec_func_2026 end, '0') sf, min(o.centro_costo) uo,
           jsonb_agg(jsonb_build_array(o.id_ao, coalesce(nullif(o.nombre_ao, ''), o.finalidad)) order by o.id_ao) aos,
           min('AEI.' || regexp_replace(o.cod_aei, '^AEI[. ]*', '')) aei
      from poi.ao o where o.periodo = per and case when a = per then o.sec_func_2027 else o.sec_func_2026 end ~ '^\d+$' group by 1
  ), g as (  -- programado del portal, solo cuando el año del SIAF es el del POI
    select ltrim(o.sec_func_2027, '0') sf, coalesce(nullif(q.rubro, ''), '0')::int rb, q.clasificador cl, i, sum(coalesce(q.m_a1[i], 0)) v
      from poi.pm3_recurso q join poi.ao o using (id_ao) cross join generate_series(1, 12) i
     where a = per and o.periodo = per and q.estado = 'ACTIVA' and o.sec_func_2027 ~ '^\d+$' group by 1, 2, 3, 4
  ), h as (select sf, rb, cl, array_agg(v order by i) prg from g group by 1, 2, 3 having sum(v) <> 0
  ), z as (
    select coalesce(x.sec_func, h.sf) sf, coalesce(x.rubro, h.rb) rb, coalesce(x.clasificador, h.cl) cl, x.uo uo0, x.aei aei0, x.producto pp, x.finalidad fin, x.generica gen, x.detalle det, x.tipo tipo,
           coalesce(x.pim, 0) pim, coalesce(x.cert, 0) cert, coalesce(x.comp, 0) comp, x.dev, x.gir, case when a = per then h.prg else x.prg end prg, x.sec_func is null nuevo
      from (select * from poi.siaf where anio = a) x full join h on h.sf = x.sec_func and h.rb = x.rubro and h.cl = x.clasificador
  ), y as (
    select z.*, coalesce(m.uo, case z.uo0 when 'SSTE' then 'SSTEC' when 'SSTR-UFSC' then 'UFSC' when 'UT - UFEC' then 'EC' when 'OPP (Otros)' then 'UP' else z.uo0 end) uo, m.aos, coalesce(m.aei, z.aei0) aei
      from z left join m on m.sf = z.sf
  )
  select jsonb_agg(jsonb_build_object('sf', sf, 'rb', rb, 'cl', cl, 'uo', uo, 'aei', aei, 'aos', aos, 'pp', pp, 'fin', fin, 'gen', gen, 'det', det, 'tipo', tipo,
           'pim', pim, 'cert', cert, 'comp', comp, 'dev', dev, 'gir', gir, 'prg', prg, 'sinSiaf', nuevo) order by lpad(sf, 4, '0'), rb, cl)
    into r from y where coalesce(cc, '') = '' or uo = cc;
  return jsonb_build_object('ok', true, 'anio', a, 'corte', k.corte, 'filas', coalesce(r, '[]'::jsonb),
    'aeis', (select jsonb_object_agg(codigo, descripcion) from poi.pei_elemento where tipo <> 'OEI'));
end $f$;
revoke all on function poi.cargar_siaf(jsonb, jsonb), poi.seguimiento(jsonb, text, int, jsonb) from public, anon, authenticated;

do $m$ declare d text; a text; begin
  d := pg_get_functiondef('public.poi_api(jsonb)'::regprocedure);
  if position('''seguimiento''' in d) = 0 then a := d;
    d := replace(d, $q$    when 'cmn'              then$q$, $q$    when 'seguimiento'      then return poi.seguimiento(s, cc, per, p);
    when 'cargarSiaf'       then return poi.cargar_siaf(s, p);
    when 'cmn'              then$q$);
    if a = d then raise exception 'poi_api'; end if; execute d; end if;
end $m$;
