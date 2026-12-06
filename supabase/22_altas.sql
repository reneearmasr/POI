-- =====================================================================
-- 22 · Altas de tareas y recursos con aprobación de OPP (05/12/2026)
--   Cuando el registro del centro de costo ya fue enviado o validado, el
--   área ya no edita el PA 2 / PA 3. Con un "alta" propone una fila nueva:
--     · TAREA    (PA 2): código, nombre, unidad, Repr., Acum., 12 meses × 3 años
--     · RECURSO  (PA 3): tarea, partida del techo, nombre, concepto, unidad,
--                        N° previsión, ítem SIGA, cantidad y 12 meses × 3 años
--   La propuesta vive en poi.alta y NO entra en totales, techo, CMN,
--   certificaciones ni exportación hasta que OPP la aprueba.
--   Al aprobar, se reconstruye la actividad con lo vigente + la fila nueva y
--   se guarda con poi.guardar_ao: mismas validaciones (códigos, tarea padre,
--   tope de la APM) y mismos recálculos (padres, meta física, historial).
--   OPP puede aprobar, observar (el área corrige y reenvía) o rechazar.
-- Se ejecuta después de 21_prog_mensual.sql. Re-ejecutable.
-- =====================================================================

create table if not exists poi.alta (
  id            serial primary key,
  numero        text unique,
  periodo       int  not null,
  centro_costo  text not null,
  id_ao         text not null references poi.ao (id_ao),
  tipo          text not null check (tipo in ('TAREA', 'RECURSO')),
  estado        text not null default 'ENVIADO' check (estado in ('ENVIADO', 'OBSERVADO', 'APROBADO', 'RECHAZADO')),
  fila          jsonb not null,
  sustento      text,
  solicitante   text,
  registrado    timestamptz not null default now(),
  observacion   text,
  resuelto      timestamptz,
  resuelto_por  text,
  aplicado_id   text
);
create index if not exists alta_cc on poi.alta (periodo, centro_costo);
create index if not exists alta_estado on poi.alta (estado);
alter table poi.alta enable row level security;

-- Actividad tal como está hoy, en el formato que recibe poi.guardar_ao
create or replace function poi.alta_payload(v_id text) returns jsonb
language plpgsql stable as $$
declare a poi.ao; ys text[];
begin
  select * into a from poi.ao where id_ao = v_id;
  ys := poi.ys(a.periodo);
  return jsonb_build_object(
    'id_ao', v_id,
    'pa1', jsonb_strip_nulls(jsonb_build_object(
      'nombre_ao', a.nombre_ao, 'descripcion', coalesce(a.descripcion, ''), 'beneficiarios', coalesce(a.beneficiarios, ''),
      'indicador', coalesce(a.indicador, ''), 'medio', coalesce(a.medio_verificacion, ''), 'unidad_medida', a.unidad_medida,
      'prioridad', a.prioridad, 'departamento', a.departamento, 'provincia', a.provincia, 'distrito', a.distrito)),
    'pm2', coalesce((select jsonb_agg(jsonb_build_object(
        'id', t.id_tarea, 'codigo', t.codigo, 'nombre', t.nombre, 'repr', t.repr, 'acum', t.acum, 'um', t.um, 'propio', t.propio,
        'y', jsonb_build_object(ys[1], to_jsonb(t.m_a1), ys[2], to_jsonb(t.m_a2), ys[3], to_jsonb(t.m_a3)))
        order by t.codigo)
      from poi.pm2_tarea t where t.id_ao = v_id and t.estado <> 'ELIMINADA'), '[]'),
    'pm3', coalesce((select jsonb_agg(jsonb_build_object(
        'id', r.id_rec, 'tarea', r.codigo_tarea, 'nombre', r.recurso, 'um', coalesce(r.um, ''), 'llave', coalesce(r.llave, ''),
        'prev', coalesce(r.n_prevision, ''), 'item', coalesce(r.item_codigo, ''), 'concepto', coalesce(r.concepto, ''), 'num', r.num,
        'cant', jsonb_build_object(ys[1], coalesce(r.cant_a1, ''), ys[2], coalesce(r.cant_a2, ''), ys[3], coalesce(r.cant_a3, '')),
        'y', jsonb_build_object(ys[1], to_jsonb(r.m_a1), ys[2], to_jsonb(r.m_a2), ys[3], to_jsonb(r.m_a3)),
        'demanda', r.estado = 'DEMANDA ADICIONAL', 'ff', coalesce(r.ff, ''), 'clasificador', coalesce(r.clasificador, ''))
        order by r.id_rec)
      from poi.pm3_recurso r where r.id_ao = v_id and r.estado <> 'ELIMINADA'), '[]'));
end $$;

-- Fila propuesta: valida y la deja con la forma de un elemento de pm2 / pm3
create or replace function poi.alta_fila(a poi.ao, tipo text, f jsonb, v_num text) returns jsonb
language plpgsql stable as $$
declare ys text[] := poi.ys(a.periodo); cod text; pad text; nom text; an jsonb; o jsonb; tar text; ll text; pr poi.partida;
begin
  if tipo = 'TAREA' then
    cod := poi.t(f ->> 'codigo', 40); nom := poi.t(f ->> 'nombre', 500);
    if cod !~ '^\d+(\.\d+)*$' then perform poi.falla('El código de la tarea debe ser tipo 1, 1.1, 1.1.1.'); end if;
    if nom = '' then perform poi.falla('Escribe el nombre de la tarea.'); end if;
    if poi.t(f ->> 'um', 60) = '' then perform poi.falla('La tarea necesita unidad de medida.'); end if;
    if exists (select 1 from poi.pm2_tarea where id_ao = a.id_ao and estado <> 'ELIMINADA' and codigo = cod) then
      perform poi.falla('El código ' || cod || ' ya existe en el PA 2 de ' || a.id_ao || '.');
    end if;
    if exists (select 1 from poi.alta x where x.id_ao = a.id_ao and x.tipo = 'TAREA' and x.estado in ('ENVIADO', 'OBSERVADO')
                 and x.fila ->> 'codigo' = cod and x.numero is distinct from v_num) then
      perform poi.falla('Ya hay un alta pendiente con el código ' || cod || ' en ' || a.id_ao || '.');
    end if;
    pad := poi.padre(cod);
    if pad <> '' and not exists (select 1 from poi.pm2_tarea where id_ao = a.id_ao and estado <> 'ELIMINADA' and codigo = pad) then
      perform poi.falla('La tarea ' || cod || ' necesita que exista su tarea padre ' || pad || ' en el PA 2.');
    end if;
    an := poi.anios(f -> 'y', 'Tarea ' || cod, ys);
    o := jsonb_build_object('codigo', cod, 'nombre', nom, 'um', poi.t(f ->> 'um', 60), 'repr', poi.b(f -> 'repr'), 'acum', poi.b(f -> 'acum'),
                            'propio', false, 'y', jsonb_build_object(ys[1], an -> '1', ys[2], an -> '2', ys[3], an -> '3'));
  else
    tar := poi.t(f ->> 'tarea', 40); nom := poi.t(f ->> 'nombre', 300); ll := poi.t(f ->> 'llave');
    if nom = '' then perform poi.falla('Escribe la descripción del recurso.'); end if;
    if not exists (select 1 from poi.pm2_tarea where id_ao = a.id_ao and estado <> 'ELIMINADA' and codigo = tar) then
      perform poi.falla('El recurso debe ir en una tarea que ya exista en el PA 2 (' || coalesce(nullif(tar, ''), 'sin tarea') || ').');
    end if;
    select * into pr from poi.partida where id_ao = a.id_ao and llave = ll;
    if not found then perform poi.falla('Elige una partida (FF y clasificador) del techo de esta actividad.'); end if;
    an := poi.anios(f -> 'y', 'Recurso ' || nom, ys);
    if poi.suma(poi.arr(an -> '1')) + poi.suma(poi.arr(an -> '2')) + poi.suma(poi.arr(an -> '3')) = 0 then
      perform poi.falla('El recurso no tiene montos: programa al menos un mes.');
    end if;
    o := jsonb_build_object('tarea', tar, 'nombre', nom, 'um', poi.t(f ->> 'um', 60), 'llave', ll, 'prev', poi.t(f ->> 'prev', 60),
                            'item', regexp_replace(poi.t(f ->> 'item', 20), '\s', '', 'g'), 'concepto', poi.t(f ->> 'concepto', 120),
                            'cant', jsonb_build_object(ys[1], poi.t(f -> 'cant' ->> ys[1], 20), ys[2], poi.t(f -> 'cant' ->> ys[2], 20), ys[3], poi.t(f -> 'cant' ->> ys[3], 20)),
                            'y', jsonb_build_object(ys[1], an -> '1', ys[2], an -> '2', ys[3], an -> '3'),
                            'demanda', false, 'ff', pr.ff, 'clasificador', pr.clasificador);
  end if;
  return o;
end $$;

-- Área: proponer (o corregir y reenviar una observada)
create or replace function poi.enviar_alta(s jsonb, cc text, p jsonb) returns jsonb
language plpgsql as $$
declare a poi.ao; v_tipo text := upper(poi.t(p ->> 'tipo', 10)); v_num text := nullif(poi.t(p ->> 'numero', 30), '');
        est text; o jsonb; x poi.alta; n int; avisos text[] := '{}'; ys text[]; k int; apm numeric; prog numeric; pr poi.partida;
begin
  if s ->> 'r' = 'OPP' then perform poi.falla('OPP edita el PA 2 y el PA 3 directamente: las altas son para las áreas.'); end if;
  if v_tipo not in ('TAREA', 'RECURSO') then perform poi.falla('Tipo de alta no válido.'); end if;
  select * into a from poi.ao where id_ao = poi.t(p ->> 'id_ao');
  if not found or a.centro_costo <> cc then perform poi.falla('La actividad no pertenece a tu centro de costo.'); end if;
  if (select estado from poi.periodo where anio_ini = a.periodo) <> 'ACTIVO' then
    perform poi.falla('El periodo ' || a.periodo || '–' || (a.periodo + 2) || ' está cerrado: solo se puede consultar.');
  end if;
  est := poi.registro_estado(a.periodo, cc);
  if est in ('EN REGISTRO', 'OBSERVADO') then
    perform poi.falla(case est when 'EN REGISTRO' then 'Tu registro aún no se envía a OPP' else 'Tu registro está observado' end
                      || ': agrega la fila directamente en el PA y guarda la actividad.');
  end if;
  if est = 'CERRADO' then perform poi.falla('Tu registro está cerrado: pide a OPP que lo habilite.'); end if;
  if poi.t(p ->> 'sustento', 2000) = '' then perform poi.falla('Escribe el sustento del alta (por qué se necesita).'); end if;
  if v_num is not null then
    select * into x from poi.alta where numero = v_num;
    if not found or x.centro_costo <> cc then perform poi.falla('El alta ' || v_num || ' no es de tu centro de costo.'); end if;
    if x.estado <> 'OBSERVADO' then perform poi.falla('Solo se puede corregir un alta observada (' || v_num || ' está ' || lower(x.estado) || ').'); end if;
  end if;
  o := poi.alta_fila(a, v_tipo, coalesce(p -> 'fila', '{}'), v_num);

  -- Aviso (no bloquea): cómo quedaría la partida frente a la APM; OPP lo vuelve a verificar al aprobar
  if v_tipo = 'RECURSO' then
    ys := poi.ys(a.periodo);
    select * into pr from poi.partida where id_ao = a.id_ao and llave = o ->> 'llave';
    for k in 1..3 loop
      apm := round(coalesce(case k when 1 then pr.apm_a1 + coalesce((select sum(q.credito - q.anulacion) from poi.nmp q where q.llave = pr.llave and q.estado = 'APROBADO'), 0)
                                   when 2 then pr.apm_a2 else pr.apm_a3 end, 0), 2);
      select round(coalesce(sum(poi.suma(case k when 1 then m_a1 when 2 then m_a2 else m_a3 end)), 0), 2) into prog
        from poi.pm3_recurso where id_ao = a.id_ao and llave = pr.llave and estado = 'ACTIVA';
      prog := prog + poi.suma(poi.arr(o -> 'y' -> ys[k]));
      if prog > apm then
        avisos := avisos || (ys[k] || ': con esta alta la partida ' || pr.clasificador || ' llega a S/ ' || poi.fmt(prog) || ' y su techo es S/ ' || poi.fmt(apm) || '. OPP no podrá aprobarla sin una NMP.');
      end if;
    end loop;
  end if;

  if v_num is null then
    select count(*) + 1 into n from poi.alta where periodo = a.periodo;
    v_num := 'ALT-' || a.periodo || '-' || lpad(n::text, 4, '0');
    while exists (select 1 from poi.alta where numero = v_num) loop n := n + 1; v_num := 'ALT-' || a.periodo || '-' || lpad(n::text, 4, '0'); end loop;
    insert into poi.alta (numero, periodo, centro_costo, id_ao, tipo, fila, sustento, solicitante)
    values (v_num, a.periodo, cc, a.id_ao, v_tipo, o, poi.t(p ->> 'sustento', 2000), s ->> 'u');
  else
    update poi.alta set tipo = v_tipo, fila = o, sustento = poi.t(p ->> 'sustento', 2000), estado = 'ENVIADO',
           registrado = now(), solicitante = s ->> 'u', resuelto = null, resuelto_por = null
     where numero = v_num;
  end if;
  perform poi.hist_evento(s ->> 'u', 'enviarAlta', cc, a.periodo,
    'Envió a OPP el alta ' || v_num || ' (' || lower(v_tipo) || ' «' || coalesce(o ->> 'codigo', o ->> 'nombre') || '» en ' || a.id_ao || ')');
  return jsonb_build_object('ok', true, 'numero', v_num, 'avisos', to_jsonb(avisos));
end $$;

-- OPP: aprobar (aplica la fila con poi.guardar_ao), observar o rechazar
create or replace function poi.resolver_alta(s jsonb, p jsonb) returns jsonb
language plpgsql as $$
declare x poi.alta; a poi.ao; v_est text := upper(poi.t(p ->> 'estado', 20)); v_obs text := poi.t(p ->> 'observacion', 1000);
        b jsonb; o jsonb; r jsonb; nid text;
begin
  if s ->> 'r' <> 'OPP' then perform poi.falla('Solo OPP resuelve las altas.'); end if;
  if v_est not in ('APROBADO', 'OBSERVADO', 'RECHAZADO') then perform poi.falla('Estado no válido.'); end if;
  select * into x from poi.alta where numero = poi.t(p ->> 'numero', 30) for update;
  if not found then perform poi.falla('No existe el alta ' || coalesce(p ->> 'numero', '') || '.'); end if;
  if x.estado <> 'ENVIADO' then perform poi.falla('El alta ' || x.numero || ' ya está ' || lower(x.estado) || '.'); end if;
  if v_est <> 'APROBADO' and v_obs = '' then perform poi.falla('Escribe el motivo para el área.'); end if;

  if v_est = 'APROBADO' then
    select * into a from poi.ao where id_ao = x.id_ao;
    if (select estado from poi.periodo where anio_ini = a.periodo) <> 'ACTIVO' then perform poi.falla('El periodo de esta alta está cerrado.'); end if;
    o := poi.alta_fila(a, x.tipo, x.fila, x.numero);   -- vuelve a validar con el PA de hoy
    b := poi.alta_payload(x.id_ao);
    if x.tipo = 'TAREA' then
      -- La tarea padre conserva su meta (queda con valor propio): el alta no cambia metas que ya existen; eso va por NMP
      b := jsonb_set(b, '{pm2}', coalesce((select jsonb_agg(case when e ->> 'codigo' = poi.padre(o ->> 'codigo') then e || '{"propio": true}' else e end)
                                    from jsonb_array_elements(b -> 'pm2') e), '[]') || jsonb_build_array(o));
    else b := jsonb_set(b, '{pm3}', (b -> 'pm3') || jsonb_build_array(o)); end if;
    r := poi.guardar_ao(s, x.centro_costo, b);         -- si supera la APM o algo no cuadra, falla y no se aprueba
    if x.tipo = 'TAREA' then
      select id_tarea into nid from poi.pm2_tarea where id_ao = x.id_ao and codigo = o ->> 'codigo' and estado = 'ACTIVA' limit 1;
    else
      select id_rec into nid from poi.pm3_recurso where id_ao = x.id_ao and estado = 'ACTIVA' and recurso = o ->> 'nombre'
       order by substring(id_rec from '-R(\d+)$')::int desc limit 1;
    end if;
  end if;

  update poi.alta set estado = v_est, observacion = nullif(v_obs, ''), resuelto = now(), resuelto_por = s ->> 'u', aplicado_id = nid
   where id = x.id;
  perform poi.hist_evento(s ->> 'u', 'resolverAlta', x.centro_costo, x.periodo,
    initcap(lower(v_est)) || ' el alta ' || x.numero || ' (' || lower(x.tipo) || ' en ' || x.id_ao || ')' || case when v_obs <> '' then ': ' || v_obs else '' end);
  return jsonb_build_object('ok', true, 'numero', x.numero, 'estado', v_est, 'id', nid, 'avisos', coalesce(r -> 'avisos', '[]'));
end $$;

-- Lista para la pantalla: las del centro de costo, o todas las del periodo (bandeja OPP)
create or replace function poi.altas_json(cc text, per int) returns jsonb
language sql stable as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'numero', x.numero, 'cc', x.centro_costo, 'id_ao', x.id_ao, 'sec_func', coalesce(nullif(a.sec_func_2027, ''), lpad(coalesce(a.sec_func_2026, ''), 4, '0')),'aoi', coalesce(a.aoi_codigo, ''),
           'tipo', x.tipo, 'estado', x.estado, 'fila', x.fila, 'sustento', coalesce(x.sustento, ''), 'solicitante', coalesce(x.solicitante, ''),
           'fecha', to_char(x.registrado at time zone 'America/Lima', 'DD/MM/YYYY HH24:MI'), 'observacion', coalesce(x.observacion, ''),
           'resuelto_por', coalesce(x.resuelto_por, ''), 'aplicado_id', coalesce(x.aplicado_id, ''))
         order by (x.estado = 'ENVIADO') desc, x.registrado desc), '[]')
  from poi.alta x join poi.ao a on a.id_ao = x.id_ao
  where x.periodo = per and (cc = '*' or x.centro_costo = cc)
$$;

create or replace function poi.altas_ext(r jsonb, s jsonb, cc text, per int) returns jsonb
language plpgsql stable as $$
begin
  if coalesce((r ->> 'ok')::boolean, false) is false then return r; end if;
  per := coalesce((r -> 'periodo' ->> 'anio_ini')::int, per, poi.per_activo());
  if coalesce(cc, '') = '' then
    if s ->> 'r' = 'OPP' then return r || jsonb_build_object('altas', poi.altas_json('*', per)); end if;
    return r;
  end if;
  return r || jsonb_build_object('altas', poi.altas_json(cc, per));
end $$;

-- ---------- poi_api: acciones enviarAlta / resolverAlta y altas en 'datos' ----------
-- Respaldo de la definición anterior de poi_api (para volver atrás)
create table if not exists poi.bk_20261205_poi_api as
  select now() as fecha, pg_get_functiondef('public.poi_api(jsonb)'::regprocedure) as definicion;
alter table poi.bk_20261205_poi_api enable row level security;

do $do$
declare d text;
begin
  d := pg_get_functiondef('public.poi_api(jsonb)'::regprocedure);
  if position('enviarAlta' in d) = 0 then
    d := replace(d, $q$if accion in ('guardarAO', 'guardarAOI', 'enviarNMP', 'enviarCert')$q$,
                    $q$if accion in ('guardarAO', 'guardarAOI', 'enviarNMP', 'enviarCert', 'enviarAlta')$q$);
    d := replace(d, $q$return poi.cert_ext(poi.datos_ext(r, cc, per), s, cc, per);$q$,
                    $q$return poi.altas_ext(poi.cert_ext(poi.datos_ext(r, cc, per), s, cc, per), s, cc, per);$q$);
    d := replace(d, $q$when 'resolverCert'     then return poi.resolver_cert(s, p);$q$,
                    $q$when 'resolverCert'     then return poi.resolver_cert(s, p);
    when 'enviarAlta'       then return poi.enviar_alta(s, cc, p);
    when 'resolverAlta'     then return poi.resolver_alta(s, p);$q$);
    if position('poi.enviar_alta' in d) = 0 or position('poi.altas_ext' in d) = 0 or position($q$'enviarCert', 'enviarAlta'$q$ in d) = 0 then
      raise exception 'poi_api: no se aplicaron los cambios de altas';
    end if;
    execute d;
  end if;
end $do$;
