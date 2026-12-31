-- 70_alertas_poi.sql · Alertas de hoy en el Inicio (aprobado por Renee, 31/12/2026). Re-ejecutable. Va después de 69. No toca datos.
-- Reglas sin IA y de solo lectura: solicitudes en espera u observadas y programación incompleta. No devuelve nombres, RUC ni DNI.
-- Las de Ejecución (SIAF) todavía no pasan al POI real. k: regla (su texto está en index.html, POIAlertas) · f: 1 = atender primero · m: monto · d: días
create or replace function poi.alertas_poi(s jsonb, cc text, per0 int) returns jsonb
 language plpgsql stable set search_path to 'poi', 'extensions', 'public'
as $function$
#variable_conflict use_column
declare
  per int := coalesce(per0, poi.per_activo()); ccf text := nullif(cc, ''); hoy date := (now() at time zone 'America/Lima')::date;
  r jsonb;
begin
  if s ->> 'r' <> 'OPP' and ccf is null then perform poi.falla('Tu usuario no tiene centro de costo.'); end if;
  -- 1. Solicitudes. Las observadas se reenvían con otro número: solo avisan 15 días.
  with c as (
    select x.numero, x.centro_costo, x.via, x.estado, (select sum(i.monto) from poi.cert_item i where i.cert_id = x.id) m,
           greatest(0, hoy - ((case x.estado when 'POR DERIVAR' then x.registrado when 'ENVIADO' then coalesce(x.derivado, x.registrado) else x.resuelto end) at time zone 'America/Lima')::date) d
      from poi.cert x
     where x.periodo = per and x.numero is not null and x.estado in ('POR DERIVAR', 'ENVIADO', 'OBSERVADO')
       and (ccf is null or x.centro_costo = ccf or (x.estado = 'POR DERIVAR' and coalesce(poi.cert_revisa(ccf, x.via), false)))
  ), n as (
    select x.numero, min(x.centro_costo) cc, min(x.estado) estado, sum(x.credito) m,
           greatest(0, hoy - (max(case when x.estado = 'OBSERVADO' then x.resuelto else x.registrado end) at time zone 'America/Lima')::date) d
      from poi.nmp x where x.periodo = per and x.numero is not null and (x.estado like 'EN REVISI%' or x.estado = 'OBSERVADO') and (ccf is null or x.centro_costo = ccf) group by 1
  ), u as (
    select case estado when 'POR DERIVAR' then 'cert_derivar' when 'ENVIADO' then 'cert_revisar' else 'cert_obs' end k, centro_costo cc, numero id, case when estado = 'POR DERIVAR' then 'En ' || via else '' end t, m, d from c
    union all select case when estado = 'OBSERVADO' then 'nmp_obs' else 'nmp_revisar' end, cc, numero, '', m, d from n
  )
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('k', k, 'cc', cc, 'id', id, 't', nullif(t, ''), 'm', m, 'd', d, 'f', case when d >= 5 then 1 end)) order by d desc, id), '[]')
    into r from u where k not like '%\_obs' or d <= 15;

  -- 2. Programación incompleta: las mismas condiciones de «Metas con programación completa», solo con techo o recursos programados.
  with pp as (
    select p.id_ao, p.apm_a1 + coalesce((select sum(m.credito - m.anulacion) from poi.nmp m where m.llave = p.llave and m.estado = 'APROBADO'), 0) techo,
           coalesce((select sum(q.total_a1) from poi.pm3_recurso q where q.llave = p.llave and q.estado = 'ACTIVA'), 0) prog
      from poi.partida p where p.periodo = per and (ccf is null or p.centro_costo = ccf)
  ), t as (select id_ao, sum(techo) techo, sum(prog) prog, sum(abs(round(prog, 2) - round(techo, 2))) filter (where abs(round(prog, 2) - round(techo, 2)) > 1) dif from pp group by 1
  ), x as materialized (
    select a.*, t.dif, coalesce(nullif(a.nombre_ao, ''), a.finalidad) nom from poi.ao a left join t using (id_ao)
     where a.periodo = per and (ccf is null or a.centro_costo = ccf) and (coalesce(t.techo, 0) > 0 or coalesce(t.prog, 0) > 0)
  ), cm as materialized (select distinct id_ao from poi.cmn_dif_det(per, ccf) where notas is null and id_ao is not null
  ), u as (
    select 'sin_aoi' k, x.id_ao, x.centro_costo cc, x.nom, null::numeric m, x.sec_func_2027 sf from x where coalesce(x.aoi_codigo, '') = ''
    union all select 'sin_ficha', x.id_ao, x.centro_costo, x.nom, null, x.sec_func_2027 from x where coalesce(x.descripcion, '') = '' or coalesce(x.indicador, '') = '' or coalesce(x.medio_verificacion, '') = ''
    union all select 'sin_meta', x.id_ao, x.centro_costo, x.nom, null, x.sec_func_2027 from x where coalesce(x.meta_a1, 0) <= 0
    union all select 'pa3_dif', x.id_ao, x.centro_costo, x.nom, x.dif, x.sec_func_2027 from x where x.dif > 0
    union all select 'cmn_dif', x.id_ao, x.centro_costo, x.nom, null, x.sec_func_2027 from x join cm using (id_ao)
    union all select 'sf_conf', a.id_ao, a.centro_costo, coalesce(nullif(a.nombre_ao, ''), a.finalidad), null, a.sec_func_2027 from poi.ao a join poi.sec_func_pend p on p.id_ao = a.id_ao where a.periodo = per and (ccf is null or a.centro_costo = ccf)
  )
  select r || coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('k', k, 'cc', cc, 'id', coalesce(nullif(sf, ''), id_ao), 't', nom, 'm', m)) order by m desc nulls last, cc, id_ao), '[]') into r from u;

  return jsonb_build_object('ok', true, 'hoy', to_char(hoy, 'DD/MM/YYYY'), 'alertas', r);
end $function$;
revoke all on function poi.alertas_poi(jsonb, text, int) from public, anon, authenticated;
do $do$
declare d text := pg_get_functiondef('public.poi_api(jsonb)'::regprocedure); a text := $q$    when 'historial'        then$q$;
begin
  if strpos(d, 'alertasPoi') > 0 then return; end if;
  if length(d) - length(replace(d, a, '')) <> length(a) then raise exception 'poi_api cambió: revisar el punto de inserción.'; end if;
  execute replace(d, a, $q$    when 'alertasPoi'       then return poi.alertas_poi(s, cc, per);
$q$ || a);
end $do$;
