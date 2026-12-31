-- 65_sec_func_automatico.sql · Sec_func automático en las metas nuevas y su confirmación por Presupuesto (Renee, 30/12/2026). Re-ejecutable.
begin;
-- Metas nuevas cuyo sec_func se numeró solo y falta confirmar. Al confirmarlo sale de la lista; queda en el historial.
create table if not exists poi.sec_func_pend (
  id_ao text primary key references poi.ao(id_ao) on delete cascade,
  creado timestamptz not null default now()
);
alter table poi.sec_func_pend enable row level security;
revoke all on poi.sec_func_pend from public, anon, authenticated;

-- El siguiente al último sec_func del año, según las metas de la Ley cargadas en el POI. Cuando el POI real tenga la data SIAF, sumarla aquí como en POI-prueba.
create or replace function poi.sec_func_sig(per int) returns text language sql stable as $$
  select lpad((coalesce(max(a.sec_func_2027::int), 0) + 1)::text, 4, '0') from poi.ao a where a.periodo = per and a.sec_func_2027 ~ '^\d{1,4}$'
$$;
create or replace function poi.sf_pend(id text) returns boolean language sql stable as $$
  select exists (select 1 from poi.sec_func_pend p where p.id_ao = id)
$$;
-- Cambia el número de una meta y el de sus solicitudes
create or replace function poi.sec_func_cambia(v_id text, nuevo text, u text) returns void language plpgsql as $$
declare ant text;
begin
  select sec_func_2027 into ant from poi.ao where id_ao = v_id;
  if ant = nuevo then return; end if;
  update poi.ao set sec_func_2027 = nuevo, actualizado = now(), actualizado_por = u where id_ao = v_id;
  update poi.nmp n set sec_func = nuevo where n.id_ao = v_id and n.sec_func = ant;
  update poi.cert_item i set sec_func = nuevo,
         tarea = case when left(i.tarea, length(ant) + 1) = ant || '.' then nuevo || substr(i.tarea, length(ant) + 1) else i.tarea end,
         recurso = case when left(i.recurso, length(ant) + 1) = ant || '.' then nuevo || substr(i.recurso, length(ant) + 1) else i.recurso end
   where i.id_ao = v_id and i.sec_func = ant;
end $$;
-- Presupuesto, con el usuario OPP, confirma el número o escribe el que asignó el SIAF
create or replace function poi.confirmar_sec_func(s jsonb, cc text, b jsonb) returns jsonb language plpgsql as $$
declare
  per int := poi.per_activo(); a poi.ao; o poi.ao; v_sf text := poi.t(b ->> 'sec_func', 10); v_otro text;
begin
  if s ->> 'r' is distinct from 'OPP' then perform poi.falla('El sec_func lo confirma Presupuesto (OPP).'); end if;
  if (select estado from poi.periodo where anio_ini = per) is distinct from 'ACTIVO' then perform poi.falla('El periodo está cerrado: solo se puede consultar.'); end if;
  if v_sf !~ '^\d{1,4}$' or v_sf::int = 0 then perform poi.falla('Escribe el sec_func con números, por ejemplo 0202.'); end if;
  v_sf := lpad(v_sf, 4, '0');
  perform pg_advisory_xact_lock(hashtext('poi.crear_meta'));
  select * into a from poi.ao where id_ao = poi.t(b ->> 'id_ao') and periodo = per and (coalesce(cc, '') = '' or centro_costo = cc) for update;
  if not found then perform poi.falla('La meta no pertenece al centro de costo seleccionado.'); end if;
  if not poi.sf_pend(a.id_ao) then perform poi.falla('El sec_func ' || a.sec_func_2027 || ' ya está confirmado.'); end if;
  select * into o from poi.ao where periodo = per and id_ao <> a.id_ao and sec_func_2027 ~ '^\d{1,4}$' and sec_func_2027::int = v_sf::int limit 1;
  if found and not poi.sf_pend(o.id_ao) then
    perform poi.falla('El sec_func ' || v_sf || ' ya es de otra meta (' || o.centro_costo || ' · ' || coalesce(nullif(o.nombre_ao, ''), o.finalidad, o.id_ao) || ').');
  elsif found then
    -- Otra meta por confirmar tenía ese número: toma el siguiente libre
    v_otro := poi.sec_func_sig(per);
    perform poi.sec_func_cambia(o.id_ao, v_otro, s ->> 'u');
    perform poi.hist_evento(s ->> 'u', 'confirmarSecFunc', o.centro_costo, per, 'El sec_func por confirmar ' || v_sf || ' de la meta ' || o.id_ao || ' pasó a ' || v_otro);
  end if;
  perform poi.sec_func_cambia(a.id_ao, v_sf, s ->> 'u');
  delete from poi.sec_func_pend where id_ao = a.id_ao;
  insert into poi.bitacora (usuario, accion, detalle) values (s ->> 'u', 'confirmarSecFunc', a.id_ao || ' · ' || a.sec_func_2027 || ' → ' || v_sf);
  perform poi.hist_evento(s ->> 'u', 'confirmarSecFunc', a.centro_costo, per, 'Confirmó el sec_func ' || v_sf || ' de la meta «' || coalesce(nullif(a.nombre_ao, ''), a.id_ao) || '»' || case when a.sec_func_2027 <> v_sf then ' (era ' || a.sec_func_2027 || ')' else '' end);
  return jsonb_build_object('ok', true, 'sec_func', v_sf);
end $$;
revoke all on function poi.sec_func_sig(int), poi.sf_pend(text), poi.sec_func_cambia(text, text, text), poi.confirmar_sec_func(jsonb, text, jsonb) from public, anon, authenticated;

do $do$
declare r record; d text; n int;
begin
  for r in select * from (values
    ('poi.crear_meta(jsonb,text,jsonb)', $x$select coalesce(max(substring(sec_func_2027 from '^N(\d+)$')::int), 0) + 1 into k from poi.ao where periodo = per;$x$,
      $x$v_sf := poi.sec_func_sig(per);$x$),
    ('poi.crear_meta(jsonb,text,jsonb)', $x$  v_sf := 'N' || lpad(k::text, greatest(3, length(k::text)), '0');
$x$,
      $x$$x$),
    ('poi.crear_meta(jsonb,text,jsonb)', $x$  insert into poi.bitacora (usuario, accion, detalle) values (s ->> 'u', 'crearMeta'$x$,
      $x$  insert into poi.sec_func_pend (id_ao) values (v_id);
  insert into poi.bitacora (usuario, accion, detalle) values (s ->> 'u', 'crearMeta'$x$),
    ('poi.crear_actividad(jsonb,text,jsonb)', $x$select coalesce(max(substring(sec_func_2027 from '^N(\d+)$')::int), 0) + 1 into k from poi.ao where periodo = per;$x$,
      $x$v_sf := poi.sec_func_sig(per);$x$),
    ('poi.crear_actividad(jsonb,text,jsonb)', $x$  v_sf := 'N' || lpad(k::text, greatest(3, length(k::text)), '0');
$x$,
      $x$$x$),
    ('poi.crear_actividad(jsonb,text,jsonb)', $x$  insert into poi.bitacora (usuario, accion, detalle) values (s ->> 'u', 'crearActividad'$x$,
      $x$  insert into poi.sec_func_pend (id_ao) values (v_id);
  insert into poi.bitacora (usuario, accion, detalle) values (s ->> 'u', 'crearActividad'$x$),
    ('public.poi_api(jsonb)', $x$    when 'codigoAOI'        then return poi.codigo_aoi(s, cc, p);$x$,
      $x$    when 'codigoAOI'        then return poi.codigo_aoi(s, cc, p);
    when 'confirmarSecFunc' then return poi.confirmar_sec_func(s, cc, p);$x$),
    ('public.poi_api(jsonb)', $x$jsonb_build_object('leido', now(), 'borradores',$x$,
      $x$jsonb_build_object('sf_confirma', s ->> 'r' = 'OPP', 'sf_pend', coalesce((select jsonb_agg(q.id_ao) from poi.sec_func_pend q join poi.ao a on a.id_ao = q.id_ao where coalesce(cc, '') = '' or a.centro_costo = cc), '[]'::jsonb), 'leido', now(), 'borradores',$x$)
  ) v(fn, de, a) loop
    d := pg_get_functiondef(r.fn::regprocedure);
    continue when r.a <> '' and position(r.a in d) > 0;
    n := (length(d) - length(replace(d, r.de, ''))) / length(r.de);
    continue when r.a = '' and n = 0;
    if n <> 1 then raise exception 'No se pudo ajustar % (%)', r.fn, n; end if;
    execute replace(d, r.de, r.a);
  end loop;
end $do$;
commit;
