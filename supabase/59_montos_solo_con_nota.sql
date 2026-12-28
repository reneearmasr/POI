-- 59_montos_solo_con_nota.sql · Los montos solo cambian con nota de modificación (pedido de Renee, 28/12/2026). Re-ejecutable.
-- Circuito: el recurso, la tarea o el sec_func nuevo se crea en Programación con S/ 0; una NMP le da crédito; después se certifica.
-- 1) guardar_ao (portal): no acepta cambios de monto ni de clasificador en recursos con monto, ni quitarlos. La importación de formatos de OPP no cambia.
-- 2) Un recurso nuevo con un clasificador que la meta no tiene en la Ley crea su partida en S/ 0 (reserva = 'Nueva'), para que la NMP la habilite.
-- 3) enviar_nmp ya no acepta recursos nuevos. 4) Las altas de recursos entran con S/ 0.
create or replace function poi.partida_nueva(a poi.ao, v_ff text, v_cl text, v_nom text) returns text language plpgsql as $f$
declare f record; c record; ll text;
begin
  v_cl := regexp_replace(coalesce(v_cl, ''), '\s', '', 'g');
  if coalesce(v_ff, '') = '' or v_cl = '' then perform poi.falla('Elige la fuente y el clasificador del recurso "' || v_nom || '".'); end if;
  if v_cl !~ '^2\.[1-8](\.\d{1,2}){4}$' then perform poi.falla('El clasificador ' || v_cl || ' del recurso "' || v_nom || '" no es válido: usa el código completo, como 2.3.2.7.11.99.'); end if;
  select p.ff, p.rubro into f from poi.partida p where split_part(p.ff, '-', 1) = substring(v_ff from '^\s*(\d)') order by p.orden limit 1;
  if not found then perform poi.falla('La fuente del recurso "' || v_nom || '" no es válida.'); end if;
  select p.llave into ll from poi.partida p where p.id_ao = a.id_ao and p.rubro = f.rubro and p.clasificador = v_cl limit 1;
  if found then return ll; end if;
  select p.clasificador_desc, p.concepto1, p.concepto2 into c from poi.partida p where p.clasificador = v_cl and p.reserva is distinct from 'Nueva' order by p.orden limit 1;
  ll := a.periodo || '|' || a.cu_efp || '|' || f.rubro || '|' || v_cl;
  insert into poi.partida (llave, orden, id_ao, cu_efp, centro_costo, ff, rubro, clasificador, clasificador_desc, concepto1, concepto2, reserva, apm_a1, apm_a2, apm_a3, meses, periodo)
  values (ll, (select coalesce(max(orden), 0) + 1 from poi.partida where periodo = a.periodo), a.id_ao, a.cu_efp, a.centro_costo, f.ff, f.rubro, v_cl,
          coalesce(c.clasificador_desc, v_cl), coalesce(c.concepto1, left(v_nom, 120)), coalesce(c.concepto2, left(v_nom, 120)), 'Nueva', 0, 0, 0, poi.ceros(), a.periodo);
  return ll;
end $f$;
revoke all on function poi.partida_nueva(poi.ao, text, text, text) from public, anon, authenticated;

create or replace function pg_temp.parche(fn regprocedure, marca text, v text[]) returns void language plpgsql as $f$
declare d text := pg_get_functiondef(fn); i int;
begin
  if strpos(d, marca) > 0 then return; end if;
  for i in 1..array_length(v, 1) by 2 loop
    if length(d) - length(replace(d, v[i], '')) <> length(v[i]) then raise exception '% (%)', fn, (i + 1) / 2; end if;
    d := replace(d, v[i], v[i + 1]);
  end loop;
  execute d;
end $f$;

select pg_temp.parche('poi.guardar_ao(jsonb,text,jsonb)', 'partida_nueva', array[
$q$    v_dem := poi.b(e -> 'demanda');
$q$, $q$    v_dem := poi.b(e -> 'demanda');
    if v_origen = 'Portal' and not v_elim and not v_dem and poi.t(e ->> 'llave') = '' then
      e := e || jsonb_build_object('llave', poi.partida_nueva(a, poi.t(e ->> 'ff'), poi.t(e ->> 'clasificador'), v_nom));
    end if;
$q$,
$q$  -- meta sin partidas: basta un recurso no priorizado
$q$, $q$  if v_origen = 'Portal' then
    -- Los montos solo cambian con una nota de modificación (59_montos_solo_con_nota.sql)
    for r in select coalesce(q.recurso, z.nombre) nom, q.id_rec, z.id zid, z.elim, z.llave zl, q.llave ql,
                    coalesce(poi.suma(q.m_a1), 0) + coalesce(poi.suma(q.m_a2), 0) + coalesce(poi.suma(q.m_a3), 0) hay,
                    exists (select 1 from generate_series(1, 12) i where abs(coalesce(z.m1[i], 0) - coalesce(q.m_a1[i], 0)) > 0.01
                              or abs(coalesce(z.m2[i], 0) - coalesce(q.m_a2[i], 0)) > 0.01 or abs(coalesce(z.m3[i], 0) - coalesce(q.m_a3[i], 0)) > 0.01) cambia
               from (select * from poi.pm3_recurso where id_ao = v_id and estado <> 'ELIMINADA') q full join _r z on z.id = q.id_rec loop
      if r.hay <> 0 and (r.zid is null or r.elim) then
        perform poi.falla('El recurso "' || r.nom || '" tiene S/ ' || poi.fmt(r.hay) || ' programados: primero anúlalos con una nota de modificación y luego podrás quitarlo.');
      elsif r.zid is null or r.elim then continue;
      elsif r.cambia then
        perform poi.falla('Los montos no se modifican en Programación (recurso "' || r.nom || '"). Guarda el recurso con S/ 0 y dale crédito con una nota de modificación.');
      elsif r.hay <> 0 and r.zl is distinct from r.ql then
        perform poi.falla('El recurso "' || r.nom || '" tiene S/ ' || poi.fmt(r.hay) || ' programados: su clasificador solo cambia con una nota de modificación (anula aquí y da crédito en otro recurso).');
      end if;
    end loop;
    update _r z set m1 = coalesce(q.m_a1, poi.ceros()), m2 = coalesce(q.m_a2, poi.ceros()), m3 = coalesce(q.m_a3, poi.ceros()) from poi.pm3_recurso q where q.id_rec = z.id and not z.elim;
  end if;
  -- meta sin partidas: basta un recurso no priorizado
$q$,
$q$  insert into poi.bitacora (usuario, accion, detalle)
$q$, $q$  -- partidas nuevas en S/ 0 que ya nadie usa
  delete from poi.partida p where p.id_ao = v_id and p.reserva = 'Nueva' and p.apm_a1 = 0 and p.apm_a2 = 0 and p.apm_a3 = 0
     and not exists (select 1 from poi.pm3_recurso q where q.llave = p.llave and q.estado <> 'ELIMINADA')
     and not exists (select 1 from poi.nmp q where q.llave = p.llave) and not exists (select 1 from poi.nmp_recurso q where q.llave = p.llave)
     and not exists (select 1 from poi.cert_item q where q.llave = p.llave) and not exists (select 1 from poi.ccp q where q.llave = p.llave) and not exists (select 1 from poi.prevision q where q.llave = p.llave);

  insert into poi.bitacora (usuario, accion, detalle)
$q$]);

select pg_temp.parche('poi.enviar_nmp(jsonb,text,jsonb)', 'agrégalo primero en Programación', array[
$q$  -- ===== Anexo 01: crédito o anulación por partida$q$, $q$  if jsonb_typeof(b -> 'nuevos') = 'array' and jsonb_array_length(b -> 'nuevos') > 0 then
    errores := errores || 'La nota ya no crea recursos: agrégalo primero en Programación con S/ 0 y luego dale crédito aquí.'::text;
  end if;
  -- ===== Anexo 01: crédito o anulación por partida$q$]);

select pg_temp.parche('poi.alta_fila(poi.ao,text,jsonb,text)', 'entra con S/ 0', array[
$q$    select * into pr from poi.partida where id_ao = a.id_ao and llave = ll;
    if not found then$q$, $q$    if ll = '' and poi.t(f ->> 'ff') <> '' and poi.t(f ->> 'clasificador') <> '' then
      pr.ff := poi.t(f ->> 'ff'); pr.clasificador := poi.t(f ->> 'clasificador'); -- guardar_ao crea su partida en S/ 0
    else
      select * into pr from poi.partida where id_ao = a.id_ao and llave = ll;
    end if;
    if pr.clasificador is null then$q$,
$q$poi.suma(poi.arr(an -> '3')) = 0 then
      perform poi.falla('El recurso no tiene montos: programa al menos un mes.');$q$, $q$poi.suma(poi.arr(an -> '3')) <> 0 then
      perform poi.falla('El recurso nuevo entra con S/ 0: su monto se asigna con una nota de modificación.');$q$]);
