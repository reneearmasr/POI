-- Seguimiento hasta el recurso del PA 3: ejecución por CCP y partida (PCA y Formato H del HOGI). Requiere 51_seguimiento_siaf.sql.
-- Partida con un solo recurso: toda su ejecución es de ese recurso. Con varios: por el N° de CCP de las certificaciones aprobadas del portal.
-- Se puede volver a ejecutar.
create table if not exists poi.siaf_ccp (
  anio int not null, ccp text not null, sec_func text not null, rubro int not null, clasificador text not null,
  cert numeric not null default 0, comp numeric not null default 0, dev numeric not null default 0, gir numeric not null default 0,
  primary key (anio, ccp, sec_func, rubro, clasificador));
alter table poi.siaf_ccp enable row level security;
revoke all on poi.siaf_ccp from public, anon, authenticated;
alter table poi.siaf_corte add column if not exists simulado boolean not null default false;

do $m$ declare d text; a text; begin
  -- la carga acepta "ccp": [[ccp, sec_func, rubro, clasificador, certificado, compromiso, devengado, girado], ...]
  select pg_get_functiondef(oid) into strict d from pg_proc where pronamespace = 'poi'::regnamespace and proname = 'cargar_siaf';
  if position('siaf_ccp' in d) = 0 then a := d;
    d := replace(d, $q$  insert into poi.siaf_corte values (a, c, n, now(), s ->> 'u')$q$, $q$  if jsonb_typeof(p -> 'ccp') = 'array' then
    delete from poi.siaf_ccp where anio = a;
    insert into poi.siaf_ccp
      select a, ltrim(x ->> 0, '0'), ltrim(x ->> 1, '0'), (x ->> 2)::int, x ->> 3, sum((x ->> 4)::numeric), sum((x ->> 5)::numeric), sum((x ->> 6)::numeric), sum((x ->> 7)::numeric)
        from jsonb_array_elements(p -> 'ccp') x group by 2, 3, 4, 5;
  end if;
  insert into poi.siaf_corte values (a, c, n, now(), s ->> 'u', coalesce((p ->> 'simulado')::boolean, false))$q$);
    d := replace(d, 'usuario = excluded.usuario;', 'usuario = excluded.usuario, simulado = excluded.simulado;');
    if a = d or position('excluded.simulado' in d) = 0 then raise exception 'cargar_siaf'; end if; execute d; end if;
  -- años disponibles; primero el real más reciente
  select pg_get_functiondef(oid) into strict d from pg_proc where pronamespace = 'poi'::regnamespace and proname = 'seguimiento';
  if position('simulado' in d) = 0 then a := d;
    d := replace(d, 'order by anio desc limit 1;', 'order by simulado, anio desc limit 1;');
    d := replace(d, $q$'corte', k.corte,$q$, $q$'corte', k.corte, 'simulado', k.simulado, 'recursos', a = per,
    'anios', (select jsonb_agg(jsonb_build_array(anio, simulado) order by anio) from poi.siaf_corte where anio in (per, per - 1)),$q$);
    if a = d or position('''anios''' in d) = 0 or position('by simulado' in d) = 0 then raise exception 'seguimiento'; end if; execute d; end if;
end $m$;

-- Por partida: un registro por recurso ('rec'), uno por CCP que cubre varios recursos ('comp') y lo no identificado ('sin'). Siempre suma la partida.
create or replace function poi.seg_recursos(s jsonb, cc text, per0 int, p jsonb) returns jsonb language plpgsql stable as $f$
declare per int := coalesce(per0, poi.per_activo()); r jsonb;
begin
  r := poi.seguimiento(s, cc, per, jsonb_build_object('anio', per::text));
  if jsonb_array_length(r -> 'filas') = 0 then return jsonb_build_object('ok', true, 'filas', '[]'::jsonb); end if;
  with f as materialized (
    select x ->> 'sf' sf, (x ->> 'rb')::int rb, x ->> 'cl' cl, (x ->> 'cert')::numeric cert, (x ->> 'comp')::numeric comp,
           case when jsonb_typeof(x -> 'dev') = 'array' then (select sum(v::numeric) from jsonb_array_elements_text(x -> 'dev') v) else 0 end dev,
           case when jsonb_typeof(x -> 'gir') = 'array' then (select sum(v::numeric) from jsonb_array_elements_text(x -> 'gir') v) else 0 end gir
      from jsonb_array_elements(r -> 'filas') x
  ), it as materialized (  -- certificado neto del portal por recurso y CCP
    select ltrim(i.sec_func, '0') sf, coalesce(nullif(i.rubro, ''), '0')::int rb, i.clasificador cl, i.id_rec, case when c.siaf ~ '^\d{1,10}$' then ltrim(c.siaf, '0') end ccp, sum(i.monto) m
      from poi.cert c join poi.cert_item i on i.cert_id = c.id
     where c.periodo = per and c.estado = 'APROBADO' group by 1, 2, 3, 4, 5
  ), q as materialized (
    select ltrim(o.sec_func_2027, '0') sf, coalesce(nullif(q.rubro, ''), '0')::int rb, q.clasificador cl, q.id_rec, q.codigo_tarea ta, q.num, q.recurso nom, q.concepto, case when q.estado = 'ACTIVA' then q.total_a1 else 0 end prg,
           (select min(t.nombre) from poi.pm2_tarea t where t.id_ao = q.id_ao and t.codigo = q.codigo_tarea and t.estado = 'ACTIVA') tn
      from poi.pm3_recurso q join poi.ao o using (id_ao)
     where o.periodo = per and o.sec_func_2027 ~ '^\d+$' and ((q.estado = 'ACTIVA' and q.total_a1 > 0) or exists (select 1 from it where it.id_rec = q.id_rec and it.m > 0))
  ), n as (select sf, rb, cl, count(*) n from q group by 1, 2, 3
  ), lk as (select sf, rb, cl, ccp, array_agg(distinct id_rec order by id_rec) ids from it where ccp is not null and m > 0 group by 1, 2, 3, 4
  ), x as materialized (
    select c.sec_func sf, c.rubro rb, c.clasificador cl, c.ccp, c.cert, c.comp, c.dev, c.gir, lk.ids
      from poi.siaf_ccp c join lk on lk.sf = c.sec_func and lk.rb = c.rubro and lk.cl = c.clasificador and lk.ccp = c.ccp where c.anio = per
  ), rc as (
    select q.*, f.cert fc, f.comp fo, f.dev fd, f.gir fg, n.n, e.*, (select sum(m) from it where it.id_rec = q.id_rec and (it.sf, it.rb, it.cl) = (q.sf, q.rb, q.cl)) cp,
           (select jsonb_agg(distinct it.ccp) from it where it.id_rec = q.id_rec and it.m > 0 and it.ccp is not null) ccps,
           (select jsonb_agg(distinct it.ccp) from it where it.id_rec = q.id_rec and (it.sf, it.rb, it.cl) = (q.sf, q.rb, q.cl) and it.m > 0 and it.ccp is not null
               and not exists (select 1 from poi.siaf_ccp z where z.anio = per and z.ccp = it.ccp and z.sec_func = it.sf and z.rubro = it.rb and z.clasificador = it.cl)) nohay
      from q join f using (sf, rb, cl) join n using (sf, rb, cl)
      left join lateral (select sum(x.cert) c, sum(x.comp) o, sum(x.dev) d, sum(x.gir) g from x where (x.sf, x.rb, x.cl) = (q.sf, q.rb, q.cl) and x.ids = array[q.id_rec]) e on true
  ), u as (
    select sf, rb, cl, 1 o, 'rec' t, id_rec id, ta, tn, num, nom, concepto, prg, coalesce(cp, 0) cp, ccps, nohay, case when n = 1 then 'unico' when c is not null then 'ccp' end modo,
           case when n = 1 then fc else coalesce(c, 0) end cert, case when n = 1 then fo else coalesce(rc.o, 0) end comp, case when n = 1 then fd else coalesce(d, 0) end dev, case when n = 1 then fg else coalesce(g, 0) end gir from rc
    union all
    select sf, rb, cl, 2, 'comp', array_to_string(ids, ', '), null, null, null, null, null, 0, 0, jsonb_build_array(x.ccp), null, null, x.cert, x.comp, x.dev, x.gir from x join f using (sf, rb, cl) join n using (sf, rb, cl) where cardinality(ids) > 1 and n.n > 1
  ), v as (
    select * from u union all
    select f.sf, f.rb, f.cl, 3, 'sin', null, null, null, null, null, null, 0, 0, null, null, null, f.cert - coalesce(z.c, 0), f.comp - coalesce(z.o, 0), f.dev - coalesce(z.d, 0), f.gir - coalesce(z.g, 0)
      from f left join (select sf, rb, cl, sum(cert) c, sum(comp) o, sum(dev) d, sum(gir) g from u group by 1, 2, 3) z using (sf, rb, cl)
     where (f.cert, f.comp, f.dev, f.gir) is distinct from (coalesce(z.c, 0), coalesce(z.o, 0), coalesce(z.d, 0), coalesce(z.g, 0))
  )
  select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('sf', sf, 'rb', rb, 'cl', cl, 't', t, 'id', id, 'ta', ta, 'tn', tn, 'num', num, 'nom', nom, 'con', concepto, 'prg', prg, 'cp', cp, 'ccps', ccps, 'no', nohay, 'modo', modo,
           'cert', cert, 'comp', comp, 'dev', dev, 'gir', gir)) order by lpad(sf, 4, '0'), rb, cl, o, id) into r from v;
  return jsonb_build_object('ok', true, 'filas', coalesce(r, '[]'::jsonb));
end $f$;
revoke all on function poi.seg_recursos(jsonb, text, int, jsonb) from public, anon, authenticated;

do $m$ declare d text; a text; begin
  d := pg_get_functiondef('public.poi_api(jsonb)'::regprocedure);
  if position('''segRecursos''' in d) = 0 then a := d;
    d := replace(d, $q$    when 'cargarSiaf' $q$, $q$    when 'segRecursos'      then return poi.seg_recursos(s, cc, per, p);
    when 'cargarSiaf' $q$);
    if a = d then raise exception 'poi_api'; end if; execute d; end if;
end $m$;
