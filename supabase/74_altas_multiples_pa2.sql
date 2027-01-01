-- 74 · Altas múltiples del PA 2: con el registro enviado o validado, la unidad agrega varias tareas y acciones en una sola operación.
-- Usa las mismas validaciones que al guardar la meta (guardar_ao) y no requiere aprobación de OPP. Si una fila falla, no entra ninguna.
-- Con el registro en edición no se usa: las filas se agregan en la página y se registran con «Guardar meta». Se puede volver a ejecutar.
begin;
create or replace function poi.enviar_altas(s jsonb, cc text, p jsonb) returns jsonb language plpgsql
as $f$
declare a poi.ao; est text; b jsonb; f jsonb; fs jsonb := '[]'; r jsonb; an jsonb; ys text[]; n int; k int; v_num text; nums text[] := '{}'; v_cod text;
begin
  if s ->> 'r' = 'OPP' then perform poi.falla('OPP edita el PA 2 y el PA 3 directamente: las altas son para las áreas.'); end if;
  if upper(poi.t(p ->> 'tipo', 10)) <> 'TAREA' or jsonb_typeof(p -> 'filas') is distinct from 'array' then perform poi.falla('El alta múltiple es para tareas y acciones del PA 2.'); end if;
  n := jsonb_array_length(p -> 'filas');
  if n not between 1 and 60 then perform poi.falla('Agrega de 1 a 60 filas por vez.'); end if;
  perform pg_advisory_xact_lock(hashtext('poi.enviar_altas'));
  select * into a from poi.ao where id_ao = poi.t(p ->> 'id_ao') for update;
  if not found or a.centro_costo <> cc then perform poi.falla('La actividad no pertenece a tu centro de costo.'); end if;
  if (select estado from poi.periodo where anio_ini = a.periodo) <> 'ACTIVO' then perform poi.falla('El periodo ' || a.periodo || '–' || (a.periodo + 2) || ' está cerrado: solo se puede consultar.'); end if;
  est := poi.registro_estado(a.periodo, cc);
  if est in ('EN REGISTRO', 'OBSERVADO') then perform poi.falla('Tu registro está abierto: agrega las filas en el PA 2 y guarda la meta.'); end if;
  if est not in ('ENVIADO', 'VALIDADO') then perform poi.falla('Tu registro está cerrado: pide a OPP que lo habilite.'); end if;
  ys := poi.ys(a.periodo);
  for f in select x from jsonb_array_elements(p -> 'filas') with ordinality z(x, o) order by o loop
    v_cod := poi.t(f ->> 'codigo', 40);
    if v_cod !~ '^\d+(\.\d+)?$' then perform poi.falla('El código debe ser de tarea (1) o de acción (1.1).'); end if;
    if poi.t(f ->> 'nombre', 500) = '' or poi.t(f ->> 'um', 60) = '' then perform poi.falla('Completa el nombre y la unidad de medida de la fila ' || v_cod || '.'); end if;
    an := poi.anios(f -> 'y', 'Tarea ' || v_cod, ys);
    fs := fs || jsonb_build_object('codigo', v_cod, 'nombre', poi.t(f ->> 'nombre', 500), 'um', poi.t(f ->> 'um', 60), 'repr', poi.b(f -> 'repr'), 'acum', poi.b(f -> 'acum'),
      'propio', poi.b(f -> 'propio'), 'y', jsonb_build_object(ys[1], an -> '1', ys[2], an -> '2', ys[3], an -> '3'));
  end loop;
  -- Las tareas que ya existen conservan su meta. guardar_ao valida códigos repetidos, tarea padre y techo, y registra todo o nada
  b := poi.alta_payload(a.id_ao);
  b := jsonb_set(b, '{pm2}', (select coalesce(jsonb_agg(case when exists (select 1 from jsonb_array_elements(fs) z where poi.padre(z ->> 'codigo') = e ->> 'codigo') then e || '{"propio": true}' else e end), '[]')
                                from jsonb_array_elements(b -> 'pm2') e) || fs);
  r := poi.guardar_ao(s, cc, b);
  select count(*) into k from poi.alta where periodo = a.periodo;
  for f in select x from jsonb_array_elements(fs) with ordinality z(x, o) order by o loop
    loop k := k + 1; v_num := 'ALT-' || a.periodo || '-' || lpad(k::text, 4, '0'); exit when not exists (select 1 from poi.alta where numero = v_num); end loop;
    insert into poi.alta (numero, periodo, centro_costo, id_ao, tipo, estado, fila, sustento, solicitante, resuelto, resuelto_por, aplicado_id)
    values (v_num, a.periodo, cc, a.id_ao, 'TAREA', 'REGISTRADO', f, nullif(poi.t(p ->> 'sustento', 2000), ''), s ->> 'u', now(), s ->> 'u',
            (select t.id_tarea from poi.pm2_tarea t where t.id_ao = a.id_ao and t.codigo = f ->> 'codigo' and t.estado = 'ACTIVA' limit 1));
    nums := nums || v_num;
  end loop;
  perform poi.hist_evento(s ->> 'u', 'enviarAlta', cc, a.periodo, 'Registró ' || n || case when n = 1 then ' alta (' else ' altas (' end || nums[1] || case when n > 1 then ' a ' || nums[n] else '' end || ') en el PA 2 de ' || a.id_ao);
  return jsonb_build_object('ok', true, 'filas', n, 'numeros', to_jsonb(nums), 'avisos', coalesce(r -> 'avisos', '[]'));
end $f$;

do $p$
declare r text;
begin
  revoke all on function poi.enviar_altas(jsonb, text, jsonb) from public;
  for r in select rolname from pg_roles where rolname in ('anon', 'authenticated') loop execute format('revoke all on function poi.enviar_altas(jsonb, text, jsonb) from %I', r); end loop;
end $p$;

do $x$
declare d text := pg_get_functiondef('public.poi_api(jsonb)'::regprocedure);
  a constant text := 'return poi.enviar_alta(s, cc, p);';
begin
  if position('poi.enviar_altas(' in d) > 0 then return; end if;
  if length(d) - length(replace(d, a, '')) <> length(a) then raise exception 'poi_api: no coincide la línea de enviarAlta'; end if;
  execute replace(d, a, 'return case when p ? ''filas'' then poi.enviar_altas(s, cc, p) else poi.enviar_alta(s, cc, p) end;');
end $x$;
commit;
