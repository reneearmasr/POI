-- 76 · Seguimiento físico mensual (SM1 avance físico y SM4 sustento)
-- La unidad registra la ejecución del mes y su sustento; UPO valida u observa. OPP abre y cierra cada mes. No cambia metas ni montos.
-- Requiere 75. Se puede volver a ejecutar.
begin;
set local lock_timeout = '4s';
-- Nombres «sm_…» con columna aoi: eliminar_nueva ya impide eliminar una actividad con seguimiento
create table if not exists poi.sm_corte (periodo int not null, mes int not null check (mes between 1 and 12), abierto boolean not null default false,
  actor text not null, actualizado timestamptz not null default now(), primary key (periodo, mes));
create unique index if not exists sm_un_mes_abierto on poi.sm_corte (periodo) where abierto;
create table if not exists poi.sm_ficha (
  periodo int not null, mes int not null, cc text not null, aoi text not null, version int not null,
  estado text not null check (estado in ('BORRADOR', 'REMITIDO', 'OBSERVADO', 'EN_CORRECCION', 'SUBSANADO', 'VALIDADO')),
  valores jsonb not null, total jsonb not null, nodos jsonb not null, sustento text not null, evidencia text not null, medidas text not null, observacion text not null, respuesta text not null,
  envio text, actor text not null, actualizado timestamptz not null default now(), primary key (periodo, mes, cc, aoi), foreign key (periodo, mes) references poi.sm_corte (periodo, mes));
create table if not exists poi.sm_pdf (
  periodo int not null, mes int not null, cc text not null, aoi text not null, version int not null, enviado boolean not null default false,
  archivo bytea not null check (octet_length(archivo) between 5 and 2097152), primary key (periodo, mes, cc, aoi, version),
  foreign key (periodo, mes, cc, aoi) references poi.sm_ficha (periodo, mes, cc, aoi) on update cascade);
create table if not exists poi.sm_historial (
  periodo int not null, mes int not null, cc text not null, aoi text not null, version int not null, evento text not null, estado text not null, motivo text not null,
  actor text not null, fecha timestamptz not null default now(), registro jsonb not null, primary key (periodo, mes, cc, aoi, version),
  foreign key (periodo, mes, cc, aoi) references poi.sm_ficha (periodo, mes, cc, aoi) on update cascade);
alter table poi.sm_corte enable row level security;
alter table poi.sm_ficha enable row level security;
alter table poi.sm_pdf enable row level security;
alter table poi.sm_historial enable row level security;

-- Si la actividad nueva recibe su código AOI definitivo, sus fichas la siguen
create or replace function poi.sm_codigo_aoi() returns trigger language plpgsql set search_path to 'pg_catalog' as $f$
begin
  update poi.sm_ficha set aoi = new.codigo where periodo = new.periodo and cc = new.centro_costo and aoi = old.codigo;
  return null;
end $f$;
drop trigger if exists sm_codigo_aoi on poi.aoi;
create trigger sm_codigo_aoi after update of codigo on poi.aoi for each row when (old.codigo is distinct from new.codigo) execute function poi.sm_codigo_aoi();

create or replace function poi.sm_accion(rol_poi text, accion text) returns boolean language sql immutable set search_path to 'pg_catalog' as $$
  select coalesce(accion = 'seguimientoFisico' and rol_poi in ('UNIDAD', 'JEFE_UO', 'SEC_UP', 'SEC_UPO', 'ASIS_UP', 'ASIS_UPO', 'JEFE_UP', 'JEFE_UPO', 'JEFE_OPP'), false)
$$;
create or replace function poi.sm_um(x text) returns text language sql stable as $$ select poi.nnorm(regexp_replace(btrim(coalesce(x, '')), '^[0-9]+[ _-]+', '')) $$;

-- Niveles de una actividad con la meta mensual del PA 2 del primer año: k llave, p nivel superior, n nivel (0 actividad, 1 meta, 2 tarea, 3 acción).
-- auto: la ejecución se suma de los niveles que contribuyen, solo si tienen la misma unidad de medida y su meta se programó como esa misma suma.
create or replace function poi.sm_nodos(per int, v_cc text, v_aoi text) returns jsonb language sql stable as $$
  with a0 as (select a.*, row_number() over (order by a.orden, a.id_ao) rn, bool_or(coalesce(a.pa_repr, false)) over () hay
                from poi.ao a where a.periodo = per and a.centro_costo = v_cc and coalesce(nullif(a.aoi_codigo, ''), a.id_ao) = v_aoi),
  t0 as (select t.id_ao, t.codigo, t.nombre, coalesce(t.repr, false) rep, coalesce(t.acum, true) acum, coalesce(t.um, '') um, coalesce(t.propio, false) propio, coalesce(t.m_a1, array_fill(0::numeric, array[12])) m,
                case when position('.' in t.codigo) > 0 then regexp_replace(t.codigo, '[.][^.]+$', '') end pad
           from poi.pm2_tarea t join a0 on a0.id_ao = t.id_ao where upper(t.estado) <> 'ELIMINADA'),
  ts as (select p.*, h.n hijos, h.todos, h.contrib, h.misma
           from t0 p left join lateral (select count(distinct x.codigo) n, (select array_agg(q.s order by q.o) from (select o, round(sum(v), 2) s from t0 y, unnest(y.m) with ordinality e(v, o) where y.id_ao = p.id_ao and y.pad = p.codigo group by o) q) todos,
                  (select array_agg(q.s order by q.o) from (select o, round(sum(v), 2) s from t0 y, unnest(y.m) with ordinality e(v, o) where y.id_ao = p.id_ao and y.pad = p.codigo and y.rep group by o) q) contrib,
                  bool_and(poi.sm_um(x.um) = poi.sm_um(p.um)) filter (where x.rep) misma from t0 x where x.id_ao = p.id_ao and x.pad = p.codigo) h on true),
  tt as (select ts.*, case when propio or hijos = 0 then (select array_agg(round(coalesce(v, 0), 2) order by o) from unnest(ts.m) with ordinality e(v, o)) else todos end mm from ts),
  ta as (select tt.*, coalesce(misma and contrib = mm, false) auto from tt),
  aa as (select a0.*, coalesce(nullif(a0.pa_um, ''), a0.unidad_medida, '') u, s.contrib, s.misma,
                case when a0.pa_propio and a0.pa_m is not null then (select array_agg(round(coalesce(v, 0), 2) order by o) from unnest(a0.pa_m) with ordinality e(v, o)) else coalesce(s.contrib, array_fill(0::numeric, array[12])) end mm,
                case when a0.hay then coalesce(a0.pa_repr, false) else a0.rn = 1 end rp
           from a0 left join lateral (select bool_and(poi.sm_um(y.um) = poi.sm_um(coalesce(nullif(a0.pa_um, ''), a0.unidad_medida))) misma,
                  (select array_agg(q.s order by q.o) from (select o, sum(v) s from ta z, unnest(z.mm) with ordinality e(v, o) where z.id_ao = a0.id_ao and z.pad is null and z.rep group by o) q) contrib
                  from ta y where y.id_ao = a0.id_ao and y.pad is null and y.rep) s on true),
  n as (select array[0]::int[] ord, jsonb_build_object('k', 'a', 'p', null, 'n', 0, 'cod', v_aoi, 'nom', coalesce((select x.nombre from poi.aoi x where x.periodo = per and x.codigo = v_aoi), (select coalesce(nullif(nombre_ao, ''), finalidad) from aa where rp order by rn limit 1), ''),
                 'um', coalesce((select nullif(x.unidad_medida, '') from poi.aoi x where x.periodo = per and x.codigo = v_aoi), (select u from aa where rp order by rn limit 1), ''), 'rep', true,
                 'acum', coalesce((select coalesce(pa_acum, true) from aa where rp order by rn limit 1), true), 'auto', true,
                 'm', (select to_jsonb(array_agg(q.s order by q.o)) from (select o, sum(v) s from aa, unnest(aa.mm) with ordinality e(v, o) where aa.rp group by o) q)) j
          where exists (select 1 from aa)
        union all
        select array[1, rn::int], jsonb_build_object('k', 'm:' || id_ao, 'p', 'a', 'n', 1, 'cod', coalesce(sec_func_2027, id_ao), 'nom', coalesce(nullif(nombre_ao, ''), finalidad, ''), 'um', u, 'rep', rp, 'acum', coalesce(pa_acum, true),
               'auto', coalesce(misma and contrib = mm, false), 'm', to_jsonb(mm)) from aa
        union all
        select array[1, aa.rn::int, 1] || string_to_array(regexp_replace(ta.codigo, '[^0-9.]', '', 'g'), '.')::int[], jsonb_build_object('k', 't:' || ta.id_ao || ':' || ta.codigo,
               'p', case when exists (select 1 from ta q where q.id_ao = ta.id_ao and q.codigo = ta.pad) then 't:' || ta.id_ao || ':' || ta.pad else 'm:' || ta.id_ao end, 'n', case when ta.pad is null then 2 else 3 end,
               'cod', coalesce(aa.sec_func_2027, aa.id_ao) || '.' || ta.codigo, 'nom', coalesce(ta.nombre, ''), 'um', ta.um, 'rep', ta.rep and (ta.pad is null or exists (select 1 from ta q where q.id_ao = ta.id_ao and q.codigo = ta.pad)),
               'acum', ta.acum, 'auto', ta.auto, 'm', to_jsonb(ta.mm)) from ta join aa on aa.id_ao = ta.id_ao)
  select coalesce(jsonb_agg(j order by ord), '[]') from n
$$;

-- Ejecución de cada nivel a partir de lo registrado. Si falta un dato que contribuye, el nivel superior queda sin dato (no es cero)
create or replace function poi.sm_total(nodos jsonb, valores jsonb) returns jsonb language plpgsql immutable set search_path to 'pg_catalog' as $f$
declare z jsonb; o jsonb := '{}'; x numeric;
begin
  for z in select e from jsonb_array_elements(nodos) e order by (e ->> 'n')::int desc loop
    if (z ->> 'auto')::boolean then
      select case when count(*) > 0 and count(*) = count(q.v) then round(sum(q.v), 2) end into x
        from (select (o ->> (h ->> 'k'))::numeric v from jsonb_array_elements(nodos) h where h ->> 'p' = z ->> 'k' and (h ->> 'rep')::boolean) q;
    else x := (valores ->> (z ->> 'k'))::numeric; end if;
    if x is not null then o := o || jsonb_build_object(z ->> 'k', x); end if;
  end loop;
  return o;
end $f$;

create or replace function poi.sm_api(s jsonb, rol_poi text, v_cc text, per int, p jsonb) returns jsonb language plpgsql as $f$
declare
  rol text := poi.contribucion_rol(s, rol_poi); op text := coalesce(p ->> 'op', ''); u text := s ->> 'u'; m int; a text := poi.t(p ->> 'aoi', 30); abierto boolean; activo boolean; f poi.sm_ficha; nue poi.sm_ficha; nod jsonb; req text[]; act int; est text; bin bytea;
  pdf text := nullif(p ->> 'pdf', ''); v jsonb := p -> 'valores'; sus text := btrim(coalesce(p ->> 'sustento', '')); evi text := btrim(coalesce(p ->> 'evidencia', '')); med text := btrim(coalesce(p ->> 'medidas', ''));
  obs text := btrim(coalesce(p ->> 'observacion', '')); res text := btrim(coalesce(p ->> 'respuesta', '')); eje numeric; met numeric; nom text[] := '{enero,febrero,marzo,abril,mayo,junio,julio,agosto,setiembre,octubre,noviembre,diciembre}'; otro int; tot jsonb;
begin
  per := coalesce(per, poi.per_activo());
  if rol = '' then perform poi.falla('Tu rol no permite esta operación.'); end if;
  if coalesce(p ->> 'mes', '') !~ '^([1-9]|1[0-2])$' then perform poi.falla('Selecciona un mes válido.'); end if;
  m := (p ->> 'mes')::int;
  select x.estado = 'ACTIVO' into activo from poi.periodo x where x.anio_ini = per;
  if activo is null then perform poi.falla('Periodo no disponible.'); end if;

  if op = 'mes' then
    if rol <> 'ADMIN' then perform poi.falla('Solo OPP abre o cierra el registro de un mes.'); end if;
    if not activo then perform poi.falla('El periodo está cerrado: solo se puede consultar.'); end if;
    perform pg_advisory_xact_lock(hashtext('poi.sm_corte'));
    if (p ->> 'abrir') = 'true' then
      if make_date(per, m, 1) > (now() at time zone 'America/Lima')::date then perform poi.falla('Todavía no empieza ' || nom[m] || ' de ' || per || '.'); end if;
      select c.mes into otro from poi.sm_corte c where c.periodo = per and c.abierto and c.mes <> m;
      if found then perform poi.falla('El registro de ' || nom[otro] || ' sigue abierto. Ciérralo primero.'); end if;
    end if;
    insert into poi.sm_corte as c (periodo, mes, abierto, actor) values (per, m, (p ->> 'abrir') = 'true', u)
      on conflict (periodo, mes) do update set abierto = excluded.abierto, actor = excluded.actor, actualizado = now();
    perform poi.hist_evento(u, 'seguimientoFisico', null, per, case when (p ->> 'abrir') = 'true' then 'Abrió' else 'Cerró' end || ' el registro de seguimiento físico de ' || nom[m] || ' ' || per);
  end if;
  -- El candado compartido evita registrar mientras OPP cierra el mes
  if op in ('guardar', 'remitir', 'observar', 'validar') then perform 1 from poi.sm_corte c where c.periodo = per and c.mes = m for share; end if;
  select c.abierto and activo into abierto from poi.sm_corte c where c.periodo = per and c.mes = m;
  abierto := coalesce(abierto, false);

  if op in ('ver', 'mes') then
    if coalesce(v_cc, '') = '' then
      if rol <> 'ADMIN' then perform poi.falla('Selecciona un centro de costo.'); end if;
      return jsonb_build_object('ok', true, 'mes', m, 'abierto', abierto, 'mes_abierto', (select c.mes from poi.sm_corte c where c.periodo = per and c.abierto), 'puede_mes', activo, 'resumen', (
        select coalesce(jsonb_agg(to_jsonb(r) order by r.cc), '[]') from (
          select e.cc, count(*) n, count(*) filter (where x.estado is null) sin, count(*) filter (where x.estado = 'BORRADOR') bor, count(*) filter (where x.estado in ('REMITIDO', 'SUBSANADO')) rev,
                 count(*) filter (where x.estado in ('OBSERVADO', 'EN_CORRECCION')) obs, count(*) filter (where x.estado = 'VALIDADO') val
            from (select distinct b.centro_costo cc, coalesce(nullif(b.aoi_codigo, ''), b.id_ao) k from poi.ao b where b.periodo = per) e
            left join poi.sm_ficha x on x.periodo = per and x.mes = m and x.cc = e.cc and x.aoi = e.k group by e.cc) r));
    end if;
    return jsonb_build_object('ok', true, 'mes', m, 'abierto', abierto, 'mes_abierto', (select c.mes from poi.sm_corte c where c.periodo = per and c.abierto), 'puede_mes', activo and rol = 'ADMIN', 'fichas', (
      select coalesce(jsonb_agg(jsonb_build_object('aoi', g.k, 'estado', coalesce(x.estado, 'SIN_REGISTRO'), 'version', coalesce(x.version, 0), 'sustento', coalesce(x.sustento, ''), 'evidencia', coalesce(x.evidencia, ''), 'medidas', coalesce(x.medidas, ''),
          'observacion', coalesce(x.observacion, ''), 'respuesta', coalesce(x.respuesta, ''), 'valores', coalesce(x.valores, '{}'),
          'nodos', case when x.estado in ('REMITIDO', 'SUBSANADO', 'VALIDADO') then x.nodos else g.viva end,
          'cambio', coalesce(x.estado in ('REMITIDO', 'SUBSANADO', 'VALIDADO') and x.nodos -> 0 -> 'm' -> (m - 1) is distinct from g.viva -> 0 -> 'm' -> (m - 1), false), 'meta_hoy', g.viva -> 0 -> 'm' -> (m - 1),
          'pdf', exists (select 1 from poi.sm_pdf d where d.periodo = per and d.mes = m and d.cc = v_cc and d.aoi = g.k),
          'editar', abierto and rol in ('ADMIN', 'UNIDAD') and (x.estado is null or x.estado in ('BORRADOR', 'OBSERVADO', 'EN_CORRECCION')),
          'validar', abierto and rol in ('ADMIN', 'SEC_UPO') and coalesce(x.estado in ('REMITIDO', 'SUBSANADO') and x.envio is distinct from u, false),
          'devolver', abierto and rol in ('ADMIN', 'SEC_UPO') and coalesce(x.estado in ('REMITIDO', 'SUBSANADO', 'VALIDADO') and x.envio is distinct from u, false),
          'meses', (select coalesce(jsonb_object_agg(y.mes, jsonb_build_object('e', y.estado, 't', y.total, 'm', y.nodos -> 0 -> 'm' -> (y.mes - 1))), '{}') from poi.sm_ficha y where y.periodo = per and y.cc = v_cc and y.aoi = g.k),
          'hist', (select coalesce(jsonb_agg(jsonb_build_object('e', h.evento, 's', h.estado, 'm', h.motivo, 'f', to_char(h.fecha at time zone 'America/Lima', 'DD/MM/YYYY HH24:MI'), 'u', coalesce((select nullif(z.nombre, '') from poi.usuario z where z.usuario = h.actor), h.actor)) order by h.version desc), '[]')
                     from poi.sm_historial h where h.periodo = per and h.mes = m and h.cc = v_cc and h.aoi = g.k)) order by g.o), '[]')
        from (select q.k, q.o, poi.sm_nodos(per, v_cc, q.k) viva from (select coalesce(nullif(b.aoi_codigo, ''), b.id_ao) k, min(b.orden) o from poi.ao b where b.periodo = per and b.centro_costo = v_cc group by 1) q) g
        left join poi.sm_ficha x on x.periodo = per and x.mes = m and x.cc = v_cc and x.aoi = g.k));
  end if;

  if coalesce(v_cc, '') = '' then perform poi.falla('Selecciona un centro de costo.'); end if;
  if not exists (select 1 from poi.ao b where b.periodo = per and b.centro_costo = v_cc and coalesce(nullif(b.aoi_codigo, ''), b.id_ao) = a) then perform poi.falla('La actividad no pertenece a tu centro de costo.'); end if;
  if op = 'pdf' then
    select d.archivo into bin from poi.sm_pdf d where d.periodo = per and d.mes = m and d.cc = v_cc and d.aoi = a order by d.version desc limit 1;
    if bin is null then perform poi.falla('La ficha no tiene un PDF de evidencia.'); end if;
    return jsonb_build_object('ok', true, 'pdf', replace(encode(bin, 'base64'), chr(10), ''));
  end if;

  if op not in ('guardar', 'remitir', 'observar', 'validar') then perform poi.falla('Operación no reconocida.'); end if;
  if not abierto then perform poi.falla('El registro de ' || nom[m] || ' está cerrado: solo se puede consultar.'); end if;
  perform pg_advisory_xact_lock(hashtextextended(jsonb_build_array('sm', per, m, v_cc, a)::text, 0));
  select * into f from poi.sm_ficha x where x.periodo = per and x.mes = m and x.cc = v_cc and x.aoi = a for update;
  act := coalesce(f.version, 0);
  if p ->> 'version' is distinct from act::text then perform poi.falla('Otra persona cambió la ficha. Vuelve a abrirla antes de guardar.'); end if;
  nue := f; nue.periodo := per; nue.mes := m; nue.cc := v_cc; nue.aoi := a;

  if op in ('guardar', 'remitir') then
    if rol not in ('ADMIN', 'UNIDAD') then perform poi.falla('La ficha la registra la unidad.'); end if;
    if coalesce(f.estado, 'BORRADOR') not in ('BORRADOR', 'OBSERVADO', 'EN_CORRECCION') then perform poi.falla('La ficha ya se envió a UPO: no se puede modificar.'); end if;
    if jsonb_typeof(v) is distinct from 'object' then perform poi.falla('Revisa los valores registrados.'); end if;
    if length(sus) > 1800 or length(med) > 1800 or length(evi) > 1800 or length(res) > 600 then perform poi.falla('El sustento, la evidencia y las medidas admiten hasta 1800 caracteres; la respuesta, hasta 600.'); end if;
    nod := poi.sm_nodos(per, v_cc, a);
    select coalesce(array_agg(z ->> 'k'), '{}') into req from jsonb_array_elements(nod) z where not (z ->> 'auto')::boolean;
    if exists (select 1 from jsonb_each(v) q where not q.key = any(req)) then perform poi.falla('La programación del PA 2 cambió. Vuelve a abrir la ficha.'); end if;
    if exists (select 1 from jsonb_each(v) q where case when jsonb_typeof(q.value) = 'number' then (q.value #>> '{}')::numeric < 0 or (q.value #>> '{}')::numeric > 999999999999 or round((q.value #>> '{}')::numeric, 2) <> (q.value #>> '{}')::numeric else true end) then
      perform poi.falla('La ejecución debe ser cero o un número positivo, con hasta dos decimales.');
    end if;
    if pdf is not null then
      if length(pdf) > 2796204 or pdf !~ '^[A-Za-z0-9+/]+={0,2}$' or length(pdf) % 4 <> 0 then perform poi.falla('Adjunta un PDF de hasta 2 MB.'); end if;
      bin := decode(pdf, 'base64');
      if octet_length(bin) not between 5 and 2097152 or substring(bin for 5) <> decode('255044462d', 'hex') then perform poi.falla('Adjunta un PDF válido de hasta 2 MB.'); end if;
    end if;
    tot := poi.sm_total(nod, v);
    if op = 'remitir' then
      if not v ?& req then perform poi.falla('Completa la ejecución de todos los niveles. Registra 0 si no hubo ejecución.'); end if;
      eje := (tot ->> 'a')::numeric; met := (nod -> 0 -> 'm' ->> (m - 1))::numeric;
      if eje is null then perform poi.falla('No se pudo calcular la ejecución de la actividad.'); end if;
      if eje is distinct from met and (sus = '' or med = '') then perform poi.falla('La ejecución difiere de la meta: explica la desviación y registra las medidas.'); end if;
      if bin is null and length(evi) < 10 and not exists (select 1 from poi.sm_pdf d where d.periodo = per and d.mes = m and d.cc = v_cc and d.aoi = a) then
        perform poi.falla('Adjunta el PDF de evidencia o escribe dónde se encuentra (por ejemplo, el número de expediente).');
      end if;
      if f.estado in ('OBSERVADO', 'EN_CORRECCION') and res = '' then perform poi.falla('Responde la observación antes de volver a enviar.'); end if;
      nue.envio := u;
    end if;
    nue.estado := case when op = 'remitir' then case when f.estado in ('OBSERVADO', 'EN_CORRECCION') then 'SUBSANADO' else 'REMITIDO' end when f.estado in ('OBSERVADO', 'EN_CORRECCION') then 'EN_CORRECCION' else 'BORRADOR' end;
    nue.valores := v; nue.total := tot; nue.nodos := nod; nue.sustento := sus; nue.evidencia := evi; nue.medidas := med; nue.observacion := coalesce(f.observacion, ''); nue.respuesta := res;
  else
    if rol not in ('ADMIN', 'SEC_UPO') then perform poi.falla('La ficha la revisa UPO.'); end if;
    if f.version is null or not (f.estado in ('REMITIDO', 'SUBSANADO') or (op = 'observar' and f.estado = 'VALIDADO')) then perform poi.falla('La ficha no está por revisar.'); end if;
    if f.envio = u then perform poi.falla('Debe revisarla una persona distinta de quien la envió.'); end if;
    if op = 'observar' then
      if length(obs) not between 10 and 600 then perform poi.falla('Escribe la observación (de 10 a 600 caracteres).'); end if;
      nue.observacion := obs; nue.respuesta := '';
    end if;
    nue.estado := case op when 'observar' then 'OBSERVADO' else 'VALIDADO' end;
  end if;

  nue.version := act + 1; nue.actor := u; nue.actualizado := now();
  if f.version is null then insert into poi.sm_ficha values (nue.*);
  else update poi.sm_ficha x set version = nue.version, estado = nue.estado, valores = nue.valores, total = nue.total, nodos = nue.nodos, sustento = nue.sustento, evidencia = nue.evidencia, medidas = nue.medidas, observacion = nue.observacion,
         respuesta = nue.respuesta, envio = nue.envio, actor = nue.actor, actualizado = nue.actualizado where x.periodo = per and x.mes = m and x.cc = v_cc and x.aoi = a;
  end if;
  -- Se conservan los PDF que llegaron a UPO; el de un borrador se reemplaza
  if bin is not null then
    delete from poi.sm_pdf d where d.periodo = per and d.mes = m and d.cc = v_cc and d.aoi = a and not d.enviado;
    insert into poi.sm_pdf values (per, m, v_cc, a, nue.version, false, bin);
  end if;
  if op = 'remitir' then update poi.sm_pdf d set enviado = true where d.periodo = per and d.mes = m and d.cc = v_cc and d.aoi = a and not d.enviado; end if;
  insert into poi.sm_historial (periodo, mes, cc, aoi, version, evento, estado, motivo, actor, registro)
    values (per, m, v_cc, a, nue.version, op, nue.estado, case op when 'observar' then obs when 'remitir' then res else '' end, u, to_jsonb(nue) - 'nodos');
  if op <> 'guardar' then
    perform poi.hist_evento(u, 'seguimientoFisico', v_cc, per, case op when 'remitir' then 'Envió a UPO' when 'observar' then 'Observó' else 'Validó' end || ' la ficha de seguimiento físico de ' || nom[m] || ' de la actividad ' || a);
  end if;
  return poi.sm_api(s, rol_poi, v_cc, per, jsonb_build_object('op', 'ver', 'mes', m));
end $f$;

do $p$
declare r text; f text;
begin
  foreach f in array array['sm_codigo_aoi()', 'sm_accion(text, text)', 'sm_um(text)', 'sm_nodos(int, text, text)', 'sm_total(jsonb, jsonb)', 'sm_api(jsonb, text, text, int, jsonb)'] loop
    execute 'revoke all on function poi.' || f || ' from public';
    for r in select rolname from pg_roles where rolname in ('anon', 'authenticated') loop execute format('revoke all on function poi.%s from %I', f, r); end loop;
  end loop;
  for r in select rolname from pg_roles where rolname in ('anon', 'authenticated') loop execute format('revoke all on poi.sm_corte, poi.sm_ficha, poi.sm_pdf, poi.sm_historial from %I', r); end loop;
end $p$;

do $x$
declare d text := pg_get_functiondef('public.poi_api(jsonb)'::regprocedure); k int;
  a text[] := array['or poi.contribucion_accion(rol_poi, accion))', '''leido'', now(), ''contribucion''', '    when ''contribucion''     then return poi.contribucion_api(s, rol_poi, cc, per, p);'];
  b text[] := array['or poi.contribucion_accion(rol_poi, accion) or poi.sm_accion(rol_poi, accion))', '''leido'', now(), ''sm'', true, ''contribucion''',
    '    when ''contribucion''     then return poi.contribucion_api(s, rol_poi, cc, per, p);' || chr(10) || '    when ''seguimientoFisico'' then return poi.sm_api(s, rol_poi, cc, per, p);'];
begin
  if position('poi.sm_api(' in d) > 0 then return; end if;
  for k in 1 .. 3 loop
    if length(d) - length(replace(d, a[k], '')) <> length(a[k]) then raise exception 'poi_api: no coincide la línea %', k; end if;
    d := replace(d, a[k], b[k]);
  end loop;
  execute d;
end $x$;
commit;
