-- 75 · Contribución al Plan de Gestión y al PEI: cada acción vinculada con una intervención del Plan de Gestión o con un indicador del PEI
-- tiene una ficha de cinco campos. La unidad describe mecanismo, producto, medio de verificación y componente; UPO define el tipo y la variable,
-- y valida lo que escribió otra persona. No cambia metas ni montos. Se lee el vínculo de 44_plan_gestion.sql. Se puede volver a ejecutar.
begin;
-- Nombres «plan_…»: eliminar_nueva ya impide eliminar una actividad mencionada en estas tablas
create table if not exists poi.plan_contribucion_pei (
  periodo int not null, id_ao text not null, codigo text not null, nombre text not null, codigo_pei text not null, orden int not null,
  creado_por text not null, creado timestamptz not null default now(), primary key (periodo, id_ao, codigo, codigo_pei, orden));
create table if not exists poi.plan_contribucion (
  periodo int not null, grupo text not null check (grupo in ('PG', 'PEI')), id_ao text not null, codigo text not null, referencia text not null, campo text not null,
  valor text not null check (length(btrim(valor)) between 1 and 2000), revision int not null default 1, formulador text not null, formulado timestamptz not null default now(),
  validado_por text, validado timestamptz, primary key (periodo, grupo, id_ao, codigo, referencia, campo));
alter table poi.plan_contribucion_pei enable row level security;
alter table poi.plan_contribucion enable row level security;

-- Quién llena (formula) y quién valida cada campo
create or replace function poi.contribucion_campos() returns table (grupo text, campo text, etiqueta text, formula text, valida text, orden int) language sql immutable set search_path to 'pg_catalog' as $$
  values ('PG', 'tipo', 'Tipo de contribución', 'UPO', 'JEFE_UPO', 1), ('PG', 'mecanismo', 'Mecanismo de contribución', 'UNIDAD', 'SEC_UPO', 2), ('PG', 'producto', 'Producto o resultado esperado', 'UNIDAD', 'SEC_UPO', 3),
         ('PG', 'componente', 'Componente de la intervención', 'UNIDAD', 'SEC_UPO', 4), ('PG', 'medio', 'Medio de verificación', 'UNIDAD', 'SEC_UPO', 5),
         ('PEI', 'tipo', 'Tipo de contribución', 'UPO', 'JEFE_UPO', 1), ('PEI', 'mecanismo', 'Mecanismo de contribución', 'UNIDAD', 'SEC_UPO', 2), ('PEI', 'producto', 'Producto o resultado esperado', 'UNIDAD', 'SEC_UPO', 3),
         ('PEI', 'variable', 'Variable del indicador', 'UPO', 'JEFE_UPO', 4), ('PEI', 'medio', 'Medio de verificación', 'UNIDAD', 'SEC_UPO', 5)
$$;

-- Rol con el que se trabaja la ficha. Las cuentas por unidad de siempre (sin rol) llenan como UNIDAD y la de OPP, como ADMIN
create or replace function poi.contribucion_rol(s jsonb, rol_poi text) returns text language sql immutable set search_path to 'pg_catalog' as $$
  select case when rol_poi is not null then rol_poi when s ->> 'r' = 'OPP' then 'ADMIN' when s ->> 'r' = 'AREA' then 'UNIDAD' else '' end
$$;
create or replace function poi.contribucion_accion(rol_poi text, accion text) returns boolean language sql immutable set search_path to 'pg_catalog' as $$
  select coalesce(accion = 'contribucion' and rol_poi in ('UNIDAD', 'SEC_UPO', 'JEFE_UPO'), false)
$$;

-- Acciones vinculadas, con su ficha y lo que puede hacer quien consulta
create or replace function poi.contribucion_json(s jsonb, rol_poi text, cc text, per int) returns jsonb language sql stable as $$
  with q as (select poi.contribucion_rol(s, rol_poi) rol, coalesce((select estado = 'ACTIVO' from poi.periodo where anio_ini = per), false) activo),
  o as (select 'PG' grupo, v.id_ao, v.codigo clave, v.nombre, v.numero ref, g.descripcion titulo from poi.plan_gestion_vinculo v join poi.plan_gestion g using (periodo, numero) where v.periodo = per
        union all
        select 'PEI', v.id_ao, v.codigo, v.nombre, v.codigo_pei || ':' || v.orden, i.nombre from poi.plan_contribucion_pei v join poi.pei_indicador i on i.codigo = v.codigo_pei and i.orden = v.orden where v.periodo = per)
  select jsonb_build_object('vincula', q.activo and q.rol in ('ADMIN', 'SEC_UPO'),
    'indicadores', (select coalesce(jsonb_agg(jsonb_build_object('codigo', i.codigo, 'orden', i.orden, 'nombre', i.nombre) order by i.codigo, i.orden), '[]') from poi.pei_indicador i where q.activo and q.rol in ('ADMIN', 'SEC_UPO')), 'fichas', coalesce((
    select jsonb_agg(jsonb_build_object('grupo', o.grupo, 'id_ao', o.id_ao, 'clave', o.clave, 'ref', o.ref, 'titulo', o.titulo, 'cc', a.centro_costo, 'sec_func', coalesce(a.sec_func_2027, ''),
             'codigo', coalesce(t.codigo, o.clave), 'accion', coalesce(t.nombre, o.nombre), 'campos', c.x) order by o.grupo desc, o.id_ao, string_to_array(o.clave, '.')::int[], o.ref)
      from o join poi.ao a on a.id_ao = o.id_ao
      left join lateral (select z.codigo, z.nombre from poi.pm2_tarea z where z.id_ao = o.id_ao and z.estado <> 'ELIMINADA' and (poi.nnorm(z.nombre) = poi.nnorm(o.nombre) or z.codigo = o.clave)
                          order by (poi.nnorm(z.nombre) = poi.nnorm(o.nombre)) desc, (z.codigo = o.clave) desc limit 1) t on true
      cross join lateral (select jsonb_agg(jsonb_build_object('campo', d.campo, 'etiqueta', d.etiqueta, 'formula', d.formula, 'valida', d.valida, 'valor', coalesce(f.valor, ''), 'revision', coalesce(f.revision, 0),
               'estado', case when f.valor is null then 'FALTA' when f.validado_por is null then 'POR VALIDAR' else 'VALIDADO' end, 'por', coalesce(f.formulador, ''), 'validado_por', coalesce(f.validado_por, ''),
               'editar', q.activo and (q.rol = 'ADMIN' or (d.formula = 'UNIDAD' and q.rol = 'UNIDAD') or (d.formula = 'UPO' and q.rol = 'SEC_UPO')),
               'validar', q.activo and f.valor is not null and f.validado_por is null and f.formulador is distinct from s ->> 'u' and (q.rol = 'ADMIN' or q.rol = d.valida)) order by d.orden) x
               from poi.contribucion_campos() d left join poi.plan_contribucion f on f.periodo = per and f.grupo = o.grupo and f.id_ao = o.id_ao and f.codigo = o.clave and f.referencia = o.ref and f.campo = d.campo
              where d.grupo = o.grupo) c
     where coalesce(cc, '') = '' or a.centro_costo = cc), '[]'::jsonb)) from q
$$;

create or replace function poi.contribucion_api(s jsonb, rol_poi text, cc text, per int, p jsonb) returns jsonb language plpgsql as $f$
declare op text := p ->> 'op'; u text := s ->> 'u'; v_ao text := poi.t(p ->> 'id_ao', 20); v_cod text := poi.t(p ->> 'codigo', 40); v_gr text := p ->> 'grupo'; v_ref text := poi.t(p ->> 'ref', 120);
  a poi.ao; todo jsonb; fi jsonb; c jsonb; x jsonb; v text; n int := 0; nom text; v_pei text; v_ord int; campos text[] := '{}';
begin
  per := coalesce(per, poi.per_activo());
  perform pg_advisory_xact_lock(hashtext('poi.contribucion'));
  select * into a from poi.ao where id_ao = v_ao and periodo = per;
  if not found or (poi.contribucion_rol(s, rol_poi) <> 'ADMIN' and a.centro_costo is distinct from cc) then perform poi.falla('La actividad no pertenece a tu centro de costo.'); end if;
  todo := poi.contribucion_json(s, rol_poi, a.centro_costo, per);

  if op in ('vincular', 'quitar') then
    if not (todo ->> 'vincula')::boolean then perform poi.falla('El vínculo con un indicador del PEI lo registra UPO en un periodo abierto.'); end if;
    v_pei := poi.t(p ->> 'codigo_pei', 20); v_ord := case when coalesce(p ->> 'orden', '') ~ '^\d{1,3}$' then (p ->> 'orden')::int end;
    if op = 'vincular' then
      select t.nombre into nom from poi.pm2_tarea t where t.id_ao = v_ao and t.codigo = v_cod and t.estado = 'ACTIVA';
      if nom is null then perform poi.falla('La acción ya no está en el PA 2. Recarga la página.'); end if;
      if not exists (select 1 from poi.pei_indicador i join poi.pei_elemento e on e.codigo = i.codigo where i.codigo = v_pei and i.orden = v_ord
           and btrim(regexp_replace(v_pei, '[^0-9.]', '', 'g'), '.') = btrim(regexp_replace(case when e.tipo = 'AEI' then a.cod_aei else a.cod_oei end, '[^0-9.]', '', 'g'), '.')) then
        perform poi.falla('Elige un indicador de la AEI o del OEI de la actividad.');
      end if;
      if exists (select 1 from jsonb_array_elements(todo -> 'fichas') z where z ->> 'grupo' = 'PEI' and z ->> 'id_ao' = v_ao and z ->> 'codigo' = v_cod and z ->> 'ref' = v_pei || ':' || v_ord) then perform poi.falla('La acción ya está vinculada con ese indicador.'); end if;
      insert into poi.plan_contribucion_pei (periodo, id_ao, codigo, nombre, codigo_pei, orden, creado_por) values (per, v_ao, v_cod, nom, v_pei, v_ord, u) on conflict do nothing;
      if not found then perform poi.falla('Ese código ya tiene un vínculo anterior con el indicador. Quítalo primero.'); end if;
    else
      if exists (select 1 from poi.plan_contribucion f where f.periodo = per and f.grupo = 'PEI' and f.id_ao = v_ao and f.codigo = v_cod and f.referencia = v_pei || ':' || v_ord) then perform poi.falla('La ficha ya tiene información registrada: no se puede quitar el vínculo.'); end if;
      delete from poi.plan_contribucion_pei k where k.periodo = per and k.id_ao = v_ao and k.codigo = v_cod and k.codigo_pei = v_pei and k.orden = v_ord;
      if not found then perform poi.falla('El vínculo ya no existe. Recarga la página.'); end if;
    end if;
    perform poi.hist_evento(u, 'contribucion', a.centro_costo, per, case op when 'vincular' then 'Vinculó' else 'Quitó el vínculo de' end || ' la acción ' || coalesce(a.sec_func_2027, v_ao) || '.' || v_cod || ' con el indicador ' || v_ord || ' de ' || v_pei || ' del PEI');
  elsif op in ('guardar', 'validar') then
    select z into fi from jsonb_array_elements(todo -> 'fichas') z where z ->> 'grupo' = v_gr and z ->> 'id_ao' = v_ao and z ->> 'clave' = v_cod and z ->> 'ref' = v_ref;
    if fi is null then perform poi.falla('La acción ya no tiene ese vínculo. Recarga la página.'); end if;
    if jsonb_typeof(p -> 'campos') is distinct from 'array' or jsonb_array_length(p -> 'campos') not between 1 and 5 then perform poi.falla('No hay cambios para registrar.'); end if;
    for c in select z from jsonb_array_elements(p -> 'campos') z loop
      select z into x from jsonb_array_elements(fi -> 'campos') z where z ->> 'campo' = c ->> 'campo';
      if x is null or x ->> 'campo' = any(campos) then perform poi.falla('Campo no válido.'); end if;
      if c ->> 'revision' is distinct from x ->> 'revision' then perform poi.falla('Otra persona cambió «' || (x ->> 'etiqueta') || '». Cierra la ficha y vuelve a abrirla.'); end if;
      if op = 'guardar' then
        if not (x ->> 'editar')::boolean then perform poi.falla('Tu rol no permite llenar «' || (x ->> 'etiqueta') || '».'); end if;
        v := btrim(coalesce(c ->> 'valor', ''));
        if length(v) not between 1 and 2000 then perform poi.falla('Escribe «' || (x ->> 'etiqueta') || '» con 1 a 2000 caracteres.'); end if;
        if v = x ->> 'valor' then continue; end if;
        insert into poi.plan_contribucion as f (periodo, grupo, id_ao, codigo, referencia, campo, valor, formulador) values (per, v_gr, v_ao, v_cod, v_ref, x ->> 'campo', v, u)
          on conflict (periodo, grupo, id_ao, codigo, referencia, campo) do update set valor = excluded.valor, formulador = excluded.formulador, formulado = now(), revision = f.revision + 1, validado_por = null, validado = null;
      else
        if not (x ->> 'validar')::boolean then perform poi.falla('No puedes validar «' || (x ->> 'etiqueta') || '»: lo valida ' || case x ->> 'valida' when 'JEFE_UPO' then 'la jefatura de UPO' else 'el sectorista de UPO' end || ', y debe ser una persona distinta de quien lo escribió.'); end if;
        update poi.plan_contribucion f set validado_por = u, validado = now(), revision = f.revision + 1
         where f.periodo = per and f.grupo = v_gr and f.id_ao = v_ao and f.codigo = v_cod and f.referencia = v_ref and f.campo = x ->> 'campo';
      end if;
      n := n + 1; campos := campos || (x ->> 'campo'); nom := concat_ws(', ', nom, lower(x ->> 'etiqueta'));
    end loop;
    if n = 0 then perform poi.falla('No hay cambios para registrar.'); end if;
    perform poi.hist_evento(u, 'contribucion', a.centro_costo, per, case op when 'guardar' then 'Registró ' else 'Validó ' end || nom || ' de la acción ' || coalesce(a.sec_func_2027, v_ao) || '.' || (fi ->> 'codigo')
      || case v_gr when 'PG' then ' en la intervención ' || v_ref || ' del Plan de Gestión' else ' en el indicador ' || split_part(v_ref, ':', 2) || ' de ' || split_part(v_ref, ':', 1) || ' del PEI' end);
  else perform poi.falla('Operación no reconocida.'); end if;
  return jsonb_build_object('ok', true, 'contribucion', poi.contribucion_json(s, rol_poi, cc, per));
end $f$;

do $p$
declare r text; f text;
begin
  foreach f in array array['contribucion_campos()', 'contribucion_rol(jsonb, text)', 'contribucion_accion(text, text)', 'contribucion_json(jsonb, text, text, int)', 'contribucion_api(jsonb, text, text, int, jsonb)'] loop
    execute 'revoke all on function poi.' || f || ' from public';
    for r in select rolname from pg_roles where rolname in ('anon', 'authenticated') loop execute format('revoke all on function poi.%s from %I', f, r); end loop;
  end loop;
  for r in select rolname from pg_roles where rolname in ('anon', 'authenticated') loop execute format('revoke all on poi.plan_contribucion, poi.plan_contribucion_pei from %I', r); end loop;
end $p$;

do $x$
declare d text := pg_get_functiondef('public.poi_api(jsonb)'::regprocedure); k int;
  a text[] := array[
    'or poi.atencion_accion(rol_poi, accion))', '''leido'', now(), ''borradores''', '    when ''resolverAlta''     then return poi.resolver_alta(s, p);'];
  b text[] := array[
    'or poi.atencion_accion(rol_poi, accion) or poi.contribucion_accion(rol_poi, accion))',
    '''leido'', now(), ''contribucion'', poi.contribucion_json(s, rol_poi, cc, coalesce(per, poi.per_activo())), ''borradores''',
    '    when ''resolverAlta''     then return poi.resolver_alta(s, p);' || chr(10) || '    when ''contribucion''     then return poi.contribucion_api(s, rol_poi, cc, per, p);'];
begin
  if position('poi.contribucion_api(' in d) > 0 then return; end if;
  for k in 1 .. 3 loop
    if length(d) - length(replace(d, a[k], '')) <> length(a[k]) then raise exception 'poi_api: no coincide la línea %', k; end if;
    d := replace(d, a[k], b[k]);
  end loop;
  execute d;
end $x$;
commit;
