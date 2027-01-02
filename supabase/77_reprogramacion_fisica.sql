-- 77 · Reprogramación física (SM2)
-- La unidad propone nuevas metas mensuales del 20 al 25; UPO observa o da conformidad; OPP las aplica al PA 2. No cambia montos.
-- Requiere 76. Se puede volver a ejecutar. Si se reejecuta 76, ejecutar 77 después.
begin;
set local lock_timeout = '4s';
create table if not exists poi.sm_repro (
  periodo int not null, folio int not null, cc text not null, aoi text not null, version int not null default 1,
  estado text not null check (estado in ('EN_REVISION', 'OBSERVADA', 'CONFORME', 'APLICADA', 'RETIRADA')),
  cambios jsonb not null, nodos jsonb not null, efecto jsonb not null, sustento text not null, observacion text not null default '', referencia text not null default '',
  envio text not null, creado timestamptz not null default now(), actor text not null, actualizado timestamptz not null default now(), primary key (periodo, folio));
create unique index if not exists sm_repro_en_tramite on poi.sm_repro (periodo, cc, aoi) where estado in ('EN_REVISION', 'OBSERVADA', 'CONFORME');
create table if not exists poi.sm_repro_hist (
  periodo int not null, folio int not null, version int not null, evento text not null, estado text not null, motivo text not null, actor text not null, fecha timestamptz not null default now(),
  registro jsonb not null, primary key (periodo, folio, version), foreign key (periodo, folio) references poi.sm_repro (periodo, folio));
alter table poi.sm_repro enable row level security;
alter table poi.sm_repro_hist enable row level security;

create or replace function poi.sm_codigo_aoi() returns trigger language plpgsql set search_path to 'pg_catalog' as $f$
begin
  update poi.sm_ficha set aoi = new.codigo where periodo = new.periodo and cc = new.centro_costo and aoi = old.codigo;
  update poi.sm_repro set aoi = new.codigo where periodo = new.periodo and cc = new.centro_costo and aoi = old.codigo;
  return null;
end $f$;
create or replace function poi.sm_accion(rol_poi text, accion text) returns boolean language sql immutable set search_path to 'pg_catalog' as $$
  select coalesce(accion in ('seguimientoFisico', 'reprogramacionFisica') and rol_poi in ('UNIDAD', 'JEFE_UO', 'SEC_UP', 'SEC_UPO', 'ASIS_UP', 'ASIS_UPO', 'JEFE_UP', 'JEFE_UPO', 'JEFE_OPP'), false)
$$;
create or replace function poi.sm_hoy() returns date language sql stable set search_path to 'pg_catalog' as $$ select (now() at time zone 'America/Lima')::date $$;
-- Del 20 al 25 de cada mes, desde el mes en curso
create or replace function poi.sm_ventana(per int, hoy date) returns jsonb language sql immutable set search_path to 'pg_catalog' as $$
  select jsonb_build_object('hoy', hoy, 'abierta', extract(year from hoy) = per and extract(day from hoy) between 20 and 25, 'desde', case when extract(year from hoy) < per then 1 when extract(year from hoy) = per then extract(month from hoy)::int else 13 end,
    'proxima', case when extract(year from hoy) < per then make_date(per, 1, 20) when extract(year from hoy) = per and extract(day from hoy) < 20 then make_date(per, extract(month from hoy)::int, 20)
      when extract(year from hoy) = per and extract(month from hoy) < 12 then make_date(per, extract(month from hoy)::int + 1, 20) end)
$$;
-- Meses con ficha SM1 ya enviada: su meta no se reprograma
create or replace function poi.sm_meses_fijos(per int, v_cc text, v_aoi text) returns int[] language sql stable set search_path to 'pg_catalog' as $$
  select coalesce(array_agg(mes order by mes), '{}') from poi.sm_ficha where periodo = per and cc = v_cc and aoi = v_aoi and estado <> 'BORRADOR'
$$;

-- Niveles con «t»: d = la meta se escribe · s = suma de todos sus niveles inferiores · c = suma de los niveles que contribuyen
create or replace function poi.sm_repro_nodos(per int, v_cc text, v_aoi text) returns jsonb language sql stable as $$
  with z as (select e, o from jsonb_array_elements(poi.sm_nodos(per, v_cc, v_aoi)) with ordinality q(e, o))
  select coalesce(jsonb_agg(z.e || jsonb_build_object('t', case
      when z.e ->> 'n' = '0' then 'c'
      when z.e ->> 'n' = '1' then case when a.pa_propio and a.pa_m is not null and not (z.e ->> 'auto')::boolean then 'd' else 'c' end
      when not coalesce(t.propio, false) and exists (select 1 from z h where h.e ->> 'p' = z.e ->> 'k') then 's'
      when (z.e ->> 'auto')::boolean then 'c' else 'd' end) order by z.o), '[]')
    from z left join poi.ao a on z.e ->> 'n' = '1' and a.id_ao = split_part(z.e ->> 'k', ':', 2)
    left join poi.pm2_tarea t on (z.e ->> 'n')::int > 1 and t.id_ao = split_part(z.e ->> 'k', ':', 2) and t.codigo = split_part(z.e ->> 'k', ':', 3) and upper(t.estado) <> 'ELIMINADA'
$$;

-- Escribe las metas en el PA 2 y actualiza los niveles superiores que se calculan
create or replace function poi.sm_repro_escribe(per int, v_cc text, v_aoi text, cambios jsonb, u text) returns void language plpgsql as $f$
declare nod jsonb := poi.sm_repro_nodos(per, v_cc, v_aoi); z jsonb; c jsonb; w numeric[]; i int; x numeric; n int; meses int[];
begin
  select array_agg(distinct (e ->> 'mes')::int) into meses from jsonb_array_elements(cambios) e;
  for z in select e from jsonb_array_elements(nod) e where (e ->> 'n')::int > 1 and e ->> 't' = 'd' and exists (select 1 from jsonb_array_elements(cambios) q where q ->> 'k' = e ->> 'k') loop
    select t.m_a1 into w from poi.pm2_tarea t where t.id_ao = split_part(z ->> 'k', ':', 2) and t.codigo = split_part(z ->> 'k', ':', 3) and upper(t.estado) <> 'ELIMINADA';
    for c in select e from jsonb_array_elements(cambios) e where e ->> 'k' = z ->> 'k' loop w[(c ->> 'mes')::int] := (c ->> 'meta')::numeric; end loop;
    update poi.pm2_tarea t set m_a1 = w, total_a1 = poi.tot(w, t.acum), origen = 'SM2', actualizado = now(), actualizado_por = u
     where t.id_ao = split_part(z ->> 'k', ':', 2) and t.codigo = split_part(z ->> 'k', ':', 3) and upper(t.estado) <> 'ELIMINADA';
    get diagnostics n = row_count;
    if n <> 1 then perform poi.falla('No se encontró la tarea ' || (z ->> 'cod') || ' en el PA 2.'); end if;
  end loop;
  -- Tareas cuya meta sale de sus acciones
  for z in select e from jsonb_array_elements(nod) e where e ->> 'n' = '2' and e ->> 't' in ('s', 'c')
      and exists (select 1 from jsonb_array_elements(nod) y join jsonb_array_elements(cambios) q on q ->> 'k' = y ->> 'k' where y ->> 'p' = e ->> 'k') loop
    select t.m_a1 into w from poi.pm2_tarea t where t.id_ao = split_part(z ->> 'k', ':', 2) and t.codigo = split_part(z ->> 'k', ':', 3) and upper(t.estado) <> 'ELIMINADA';
    foreach i in array meses loop
      select round(sum(coalesce(t.m_a1[i], 0)), 2) into x from jsonb_array_elements(nod) y
        join poi.pm2_tarea t on t.id_ao = split_part(y ->> 'k', ':', 2) and t.codigo = split_part(y ->> 'k', ':', 3) and upper(t.estado) <> 'ELIMINADA'
       where y ->> 'p' = z ->> 'k' and (z ->> 't' = 's' or (y ->> 'rep')::boolean);
      w[i] := x;
    end loop;
    update poi.pm2_tarea t set m_a1 = w, total_a1 = poi.tot(w, t.acum), origen = 'SM2', actualizado = now(), actualizado_por = u
     where t.id_ao = split_part(z ->> 'k', ':', 2) and t.codigo = split_part(z ->> 'k', ':', 3) and upper(t.estado) <> 'ELIMINADA' and t.m_a1 is distinct from w;
  end loop;
  -- Metas (sec_func)
  for z in select e from jsonb_array_elements(nod) e where e ->> 'n' = '1' and exists (select 1 from jsonb_array_elements(cambios) q where split_part(q ->> 'k', ':', 2) = split_part(e ->> 'k', ':', 2)) loop
    select case when a.pa_propio then a.pa_m end into w from poi.ao a where a.id_ao = split_part(z ->> 'k', ':', 2);
    if w is not null then
      if z ->> 't' = 'd' then
        for c in select e from jsonb_array_elements(cambios) e where e ->> 'k' = z ->> 'k' loop w[(c ->> 'mes')::int] := (c ->> 'meta')::numeric; end loop;
      else
        foreach i in array meses loop
          select round(sum(coalesce(t.m_a1[i], 0)), 2) into x from jsonb_array_elements(nod) y
            join poi.pm2_tarea t on t.id_ao = split_part(y ->> 'k', ':', 2) and t.codigo = split_part(y ->> 'k', ':', 3) and upper(t.estado) <> 'ELIMINADA'
           where y ->> 'p' = z ->> 'k' and (y ->> 'rep')::boolean;
          w[i] := x;
        end loop;
      end if;
    end if;
    update poi.ao a set pa_m = coalesce(w, a.pa_m), actualizado = now(), actualizado_por = u,
           meta_a1 = case when w is not null then poi.tot(w, coalesce(a.pa_acum, true)) else (select round(coalesce(sum(poi.tot(t.m_a1, t.acum)), 0), 2) from poi.pm2_tarea t where t.id_ao = a.id_ao and t.estado <> 'ELIMINADA' and t.repr and t.codigo !~ '\.') end
     where a.id_ao = split_part(z ->> 'k', ':', 2);
  end loop;
end $f$;

-- Efecto de los cambios en todos los niveles: escribe, lee y deshace, para que lo mostrado sea lo que se aplicará
create or replace function poi.sm_repro_efecto(per int, v_cc text, v_aoi text, cambios jsonb) returns jsonb language plpgsql as $f$
declare ini jsonb := poi.sm_repro_nodos(per, v_cc, v_aoi); fin jsonb;
begin
  begin
    perform poi.sm_repro_escribe(per, v_cc, v_aoi, cambios, 'sistema');
    fin := poi.sm_nodos(per, v_cc, v_aoi);
    raise exception using errcode = 'SM200', message = 'deshacer';
  exception when sqlstate 'SM200' then null; end;
  return (select coalesce(jsonb_agg(jsonb_build_object('k', i ->> 'k', 'mes', g, 'antes', i -> 'm' -> (g - 1), 'despues', f -> 'm' -> (g - 1)) order by o, g), '[]')
            from jsonb_array_elements(ini) with ordinality a(i, o) join jsonb_array_elements(fin) f on f ->> 'k' = i ->> 'k' cross join generate_series(1, 12) g where i -> 'm' -> (g - 1) is distinct from f -> 'm' -> (g - 1));
end $f$;

create or replace function poi.sm_repro_api(s jsonb, rol_poi text, v_cc text, per int, p jsonb) returns jsonb language plpgsql as $f$
declare
  rol text := poi.contribucion_rol(s, rol_poi); op text := coalesce(p ->> 'op', ''); u text := s ->> 'u'; activo boolean; ven jsonb; f poi.sm_repro; nue poi.sm_repro; nod jsonb; cam jsonb := p -> 'cambios'; lim jsonb; c jsonb; fijos int[]; i int;
  sus text := btrim(coalesce(p ->> 'sustento', '')); obs text := btrim(coalesce(p ->> 'observacion', '')); ref text := btrim(coalesce(p ->> 'referencia', '')); a text := poi.t(p ->> 'aoi', 30); num text;
  nom text[] := '{enero,febrero,marzo,abril,mayo,junio,julio,agosto,setiembre,octubre,noviembre,diciembre}';
begin
  per := coalesce(per, poi.per_activo());
  if rol = '' then perform poi.falla('Tu rol no permite esta operación.'); end if;
  select x.estado = 'ACTIVO' into activo from poi.periodo x where x.anio_ini = per;
  if activo is null then perform poi.falla('Periodo no disponible.'); end if;
  ven := poi.sm_ventana(per, poi.sm_hoy()) || jsonb_build_object('enviar', activo and rol in ('ADMIN', 'UNIDAD'));
  if coalesce(v_cc, '') = '' then
    if op <> 'ver' or rol <> 'ADMIN' then perform poi.falla('Selecciona un centro de costo.'); end if;
    return jsonb_build_object('ok', true, 'ventana', ven, 'todas', (select coalesce(jsonb_agg(jsonb_build_object('folio', x.folio, 'cc', x.cc, 'aoi', x.aoi, 'nom', x.nodos -> 0 ->> 'nom', 'estado', x.estado, 'n', jsonb_array_length(x.cambios),
      'f', to_char(x.actualizado at time zone 'America/Lima', 'DD/MM/YYYY')) order by x.estado in ('EN_REVISION', 'OBSERVADA', 'CONFORME') desc, x.folio desc), '[]') from (select * from poi.sm_repro where periodo = per order by estado in ('EN_REVISION', 'OBSERVADA', 'CONFORME') desc, folio desc limit 200) x));
  end if;

  if op = 'ver' then
    return jsonb_build_object('ok', true, 'ventana', ven,
      'actividades', (select coalesce(jsonb_agg(jsonb_build_object('aoi', q.k, 'nodos', poi.sm_repro_nodos(per, v_cc, q.k), 'fijos', to_jsonb(poi.sm_meses_fijos(per, v_cc, q.k)),
          'tramite', (select x.folio from poi.sm_repro x where x.periodo = per and x.cc = v_cc and x.aoi = q.k and x.estado in ('EN_REVISION', 'OBSERVADA', 'CONFORME'))) order by q.o), '[]')
        from (select coalesce(nullif(b.aoi_codigo, ''), b.id_ao) k, min(b.orden) o from poi.ao b where b.periodo = per and b.centro_costo = v_cc group by 1) q),
      'folios', (select coalesce(jsonb_agg(jsonb_build_object('folio', x.folio, 'aoi', x.aoi, 'version', x.version, 'estado', x.estado, 'cambios', x.cambios, 'nodos', x.nodos, 'efecto', x.efecto, 'sustento', x.sustento, 'observacion', x.observacion, 'referencia', x.referencia,
          'f', to_char(x.creado at time zone 'America/Lima', 'DD/MM/YYYY'), 'reenviar', activo and rol in ('ADMIN', 'UNIDAD') and x.estado = 'OBSERVADA', 'retirar', activo and rol in ('ADMIN', 'UNIDAD') and x.estado in ('EN_REVISION', 'OBSERVADA'),
          'conformar', activo and rol in ('ADMIN', 'SEC_UPO') and x.estado = 'EN_REVISION' and x.envio <> u, 'observar', activo and rol in ('ADMIN', 'SEC_UPO') and x.estado in ('EN_REVISION', 'CONFORME') and x.envio <> u, 'aplicar', activo and rol = 'ADMIN' and x.estado = 'CONFORME',
          'hist', (select jsonb_agg(jsonb_build_object('e', h.evento, 'm', h.motivo, 'f', to_char(h.fecha at time zone 'America/Lima', 'DD/MM/YYYY HH24:MI'), 'u', coalesce((select nullif(z.nombre, '') from poi.usuario z where z.usuario = h.actor), h.actor)) order by h.version desc)
                     from poi.sm_repro_hist h where h.periodo = per and h.folio = x.folio)) order by x.folio desc), '[]') from (select * from poi.sm_repro where periodo = per and cc = v_cc order by folio desc limit 100) x));
  end if;

  if op not in ('enviar', 'retirar', 'observar', 'conformar', 'aplicar') then perform poi.falla('Operación no reconocida.'); end if;
  if not activo then perform poi.falla('El periodo está cerrado: solo se puede consultar.'); end if;
  perform pg_advisory_xact_lock(2027001); -- el mismo candado de las notas de modificación
  if coalesce(p ->> 'folio', '') <> '' then
    if p ->> 'folio' !~ '^[1-9][0-9]{0,8}$' then perform poi.falla('Solicitud no disponible.'); end if;
    select * into f from poi.sm_repro x where x.periodo = per and x.folio = (p ->> 'folio')::int and x.cc = v_cc for update;
    if not found then perform poi.falla('Solicitud no disponible.'); end if;
    if p ->> 'version' is distinct from f.version::text then perform poi.falla('Otra persona cambió la solicitud. Vuelve a abrirla.'); end if;
    a := f.aoi;
  elsif op <> 'enviar' then perform poi.falla('Solicitud no disponible.');
  elsif not exists (select 1 from poi.ao b where b.periodo = per and b.centro_costo = v_cc and coalesce(nullif(b.aoi_codigo, ''), b.id_ao) = a) then perform poi.falla('La actividad no pertenece a tu centro de costo.');
  end if;
  nue := f; fijos := poi.sm_meses_fijos(per, v_cc, a);

  if op = 'enviar' then
    if rol not in ('ADMIN', 'UNIDAD') then perform poi.falla('La reprogramación la solicita la unidad.'); end if;
    if not (ven ->> 'abierta')::boolean then perform poi.falla('La reprogramación se envía del 20 al 25 de cada mes.'); end if;
    if f.folio is not null and f.estado <> 'OBSERVADA' then perform poi.falla('La solicitud ya se envió: no se puede modificar.'); end if;
    if f.folio is null and exists (select 1 from poi.sm_repro x where x.periodo = per and x.cc = v_cc and x.aoi = a and x.estado in ('EN_REVISION', 'OBSERVADA', 'CONFORME')) then perform poi.falla('La actividad ya tiene una solicitud en trámite.'); end if;
    if length(sus) not between 20 and 2500 then perform poi.falla('Escribe el sustento (de 20 a 2500 caracteres).'); end if;
    if jsonb_typeof(cam) is distinct from 'array' then perform poi.falla('Cambia al menos una meta.'); end if;
    if jsonb_array_length(cam) not between 1 and 400 then perform poi.falla('Cambia al menos una meta (máximo 400 por solicitud).'); end if;
    nod := poi.sm_repro_nodos(per, v_cc, a); lim := '[]';
    for c in select e from jsonb_array_elements(cam) e loop
      if coalesce(c ->> 'mes', '') !~ '^([1-9]|1[0-2])$' or jsonb_typeof(c -> 'meta') is distinct from 'number' or jsonb_typeof(c -> 'base') is distinct from 'number' then perform poi.falla('Revisa las metas propuestas.'); end if;
      i := (c ->> 'mes')::int;
      if (c ->> 'meta')::numeric < 0 or (c ->> 'meta')::numeric > 999999999 or round((c ->> 'meta')::numeric, 2) <> (c ->> 'meta')::numeric then perform poi.falla('La meta debe ser cero o un número positivo, con hasta dos decimales.'); end if;
      if i < (ven ->> 'desde')::int then perform poi.falla('No se puede reprogramar ' || nom[i] || ': ya pasó.'); end if;
      if i = any (fijos) then perform poi.falla('No se puede reprogramar ' || nom[i] || ': su ficha de avance ya se envió.'); end if;
      if exists (select 1 from jsonb_array_elements(lim) e where e ->> 'k' = c ->> 'k' and e -> 'mes' = c -> 'mes') then perform poi.falla('Hay una meta repetida.'); end if;
      if not exists (select 1 from jsonb_array_elements(nod) z where z ->> 'k' = c ->> 'k' and z ->> 't' = 'd' and (z -> 'm' ->> (i - 1))::numeric = (c ->> 'base')::numeric) then
        perform poi.falla('La programación del PA 2 cambió. Vuelve a abrir la actividad.');
      end if;
      if (c ->> 'meta')::numeric <> (c ->> 'base')::numeric then lim := lim || jsonb_build_array(jsonb_build_object('k', c ->> 'k', 'mes', i, 'base', c -> 'base', 'meta', c -> 'meta')); end if;
    end loop;
    if lim = '[]' then perform poi.falla('Cambia al menos una meta.'); end if;
    if f.folio is null then
      select coalesce(max(x.folio), 0) + 1 into nue.folio from poi.sm_repro x where x.periodo = per;
      nue.periodo := per; nue.cc := v_cc; nue.aoi := a; nue.version := 0; nue.observacion := ''; nue.referencia := ''; nue.creado := now();
    end if;
    nue.estado := 'EN_REVISION'; nue.cambios := lim; nue.nodos := nod; nue.efecto := poi.sm_repro_efecto(per, v_cc, a, lim); nue.sustento := sus; nue.envio := u;
  elsif op = 'retirar' then
    if rol not in ('ADMIN', 'UNIDAD') or f.estado not in ('EN_REVISION', 'OBSERVADA') then perform poi.falla('La solicitud ya no se puede retirar.'); end if;
    nue.estado := 'RETIRADA';
  elsif op = 'aplicar' then
    if rol <> 'ADMIN' then perform poi.falla('Solo OPP aplica la reprogramación al PA 2.'); end if;
    if f.estado <> 'CONFORME' then perform poi.falla('La solicitud no tiene la conformidad de UPO.'); end if;
    if length(ref) not between 3 and 300 then perform poi.falla('Indica el documento de aprobación.'); end if;
    for i in select distinct (e ->> 'mes')::int from jsonb_array_elements(f.cambios) e order by 1 loop
      perform pg_advisory_xact_lock(hashtextextended(jsonb_build_array('sm', per, i, v_cc, a)::text, 0));
      if i < (ven ->> 'desde')::int then perform poi.falla('No se puede aplicar: ' || nom[i] || ' ya pasó. Obsérvala para que la unidad la corrija.'); end if;
    end loop;
    fijos := poi.sm_meses_fijos(per, v_cc, a);
    if exists (select 1 from jsonb_array_elements(f.cambios) e where (e ->> 'mes')::int = any (fijos)) then perform poi.falla('No se puede aplicar: un mes ya tiene su ficha de avance enviada. Obsérvala para que la unidad la corrija.'); end if;
    perform 1 from poi.ao b where b.periodo = per and b.centro_costo = v_cc and coalesce(nullif(b.aoi_codigo, ''), b.id_ao) = a order by b.id_ao for update;
    perform 1 from poi.pm2_tarea t join poi.ao b on b.id_ao = t.id_ao where b.periodo = per and b.centro_costo = v_cc and coalesce(nullif(b.aoi_codigo, ''), b.id_ao) = a order by t.id_tarea for update of t;
    if poi.sm_repro_efecto(per, v_cc, a, f.cambios) is distinct from f.efecto then perform poi.falla('No se puede aplicar: el PA 2 cambió después del envío. Obsérvala para que la unidad la envíe de nuevo.'); end if;
    perform poi.sm_repro_escribe(per, v_cc, a, f.cambios, u);
    nue.estado := 'APLICADA'; nue.referencia := ref;
  else
    if rol not in ('ADMIN', 'SEC_UPO') then perform poi.falla('La solicitud la revisa UPO.'); end if;
    if f.envio = u then perform poi.falla('Debe revisarla una persona distinta de quien la envió.'); end if;
    if not (f.estado = 'EN_REVISION' or (op = 'observar' and f.estado = 'CONFORME')) then perform poi.falla('La solicitud no está por revisar.'); end if;
    if op = 'observar' then
      if length(obs) not between 10 and 1000 then perform poi.falla('Escribe la observación (de 10 a 1000 caracteres).'); end if;
      nue.observacion := obs;
    end if;
    nue.estado := case op when 'observar' then 'OBSERVADA' else 'CONFORME' end;
  end if;

  nue.version := nue.version + 1; nue.actor := u; nue.actualizado := now();
  if f.folio is null then insert into poi.sm_repro values (nue.*);
  else update poi.sm_repro x set version = nue.version, estado = nue.estado, cambios = nue.cambios, nodos = nue.nodos, efecto = nue.efecto, sustento = nue.sustento, observacion = nue.observacion, referencia = nue.referencia, envio = nue.envio, actor = nue.actor, actualizado = nue.actualizado
         where x.periodo = per and x.folio = f.folio;
  end if;
  insert into poi.sm_repro_hist (periodo, folio, version, evento, estado, motivo, actor, registro) values (per, nue.folio, nue.version, op, nue.estado, case op when 'observar' then obs when 'aplicar' then ref else '' end, u, to_jsonb(nue) - 'nodos');
  num := 'SM2-' || per || '-' || lpad(nue.folio::text, 4, '0');
  perform poi.hist_evento(u, 'reprogramacionFisica', v_cc, per, case op when 'enviar' then 'Envió a UPO' when 'retirar' then 'Retiró' when 'observar' then 'Observó' when 'conformar' then 'Dio conformidad a' else 'Aplicó al PA 2' end || ' la reprogramación física ' || num || ' de la actividad ' || a);
  return poi.sm_repro_api(s, rol_poi, v_cc, per, '{"op": "ver"}') || jsonb_build_object('folio', nue.folio);
end $f$;

do $p$
declare r text; f text;
begin
  foreach f in array array['sm_codigo_aoi()', 'sm_accion(text, text)', 'sm_hoy()', 'sm_ventana(int, date)', 'sm_meses_fijos(int, text, text)', 'sm_repro_nodos(int, text, text)', 'sm_repro_escribe(int, text, text, jsonb, text)', 'sm_repro_efecto(int, text, text, jsonb)', 'sm_repro_api(jsonb, text, text, int, jsonb)'] loop
    execute 'revoke all on function poi.' || f || ' from public';
    for r in select rolname from pg_roles where rolname in ('anon', 'authenticated') loop execute format('revoke all on function poi.%s from %I', f, r); end loop;
  end loop;
  for r in select rolname from pg_roles where rolname in ('anon', 'authenticated') loop execute format('revoke all on poi.sm_repro, poi.sm_repro_hist from %I', r); end loop;
end $p$;

do $x$
declare d text := pg_get_functiondef('public.poi_api(jsonb)'::regprocedure); k int;
  a text[] := array['''sm'', true,', '    when ''seguimientoFisico'' then return poi.sm_api(s, rol_poi, cc, per, p);'];
  b text[] := array['''sm'', true, ''sm2'', true,', '    when ''seguimientoFisico'' then return poi.sm_api(s, rol_poi, cc, per, p);' || chr(10) || '    when ''reprogramacionFisica'' then return poi.sm_repro_api(s, rol_poi, cc, per, p);'];
begin
  if position('poi.sm_repro_api(' in d) > 0 then return; end if;
  for k in 1 .. 2 loop
    if length(d) - length(replace(d, a[k], '')) <> length(a[k]) then raise exception 'poi_api: no coincide la línea %', k; end if;
    d := replace(d, a[k], b[k]);
  end loop;
  execute d;
end $x$;
commit;
