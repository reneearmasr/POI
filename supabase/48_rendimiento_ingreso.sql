-- 48. Ingreso más rápido cuando entran muchas áreas a la vez (23/12/2026)
-- Al ingresar, el cuadre con el CMN se calcula solo para el centro de costo (antes, para todos).
-- cmn_cuadre y cmn_dif_det aceptan un segundo parámetro opcional con el centro de costo; los resultados no cambian.
-- Se puede volver a ejecutar.
do $m$
declare d text; a text; f regprocedure; x text[]; sch text := 'poi';
begin
  if to_regprocedure(sch || '.cmn_cuadre(integer,text)') is null then
    d := pg_get_functiondef((sch || '.cmn_cuadre(integer)')::regprocedure);
    foreach x slice 1 in array array[
      ['(per integer)', '(per integer, ccf text default null)'],
      ['x where x.periodo = per', 'x where x.periodo = per and (ccf is null or x.centro_costo = ccf)'],
      ['where r.periodo = per and', 'where r.periodo = per and (ccf is null or r.centro_costo = ccf) and'],
      ['where m.periodo = per and m.vigente', 'where m.periodo = per and m.vigente and (ccf is null or m.centro_costo = ccf)']] loop
      a := d; d := replace(d, x[1], x[2]); if d = a then raise exception 'cmn_cuadre: %', x[1]; end if;
    end loop;
    execute format('drop function %I.cmn_cuadre(integer)', sch); execute d;
  end if;
  if to_regprocedure(sch || '.cmn_dif_det(integer,text)') is null then
    d := pg_get_functiondef((sch || '.cmn_dif_det(integer)')::regprocedure);
    foreach x slice 1 in array array[
      ['(per integer)', '(per integer, ccf text default null)'],
      ['cmn_cuadre(per)', 'cmn_cuadre(per, ccf)'],
      ['m.vigente and m.anio = per', 'm.vigente and m.anio = per and (ccf is null or m.centro_costo = ccf)']] loop
      a := d; d := replace(d, x[1], x[2]); if d = a then raise exception 'cmn_dif_det: %', x[1]; end if;
    end loop;
    execute format('drop function %I.cmn_dif_det(integer)', sch); execute d;
    execute format('revoke all on function %I.cmn_dif_det(integer, text) from public, anon, authenticated', sch);
  end if;
  select p.oid::regprocedure into f from pg_proc p where p.pronamespace = sch::regnamespace and p.proname = 'datos_ext';
  d := pg_get_functiondef(f);
  if position('cmn_dif_det(per, cc)' in d) = 0 then
    a := d; d := replace(d, 'cmn_dif_det(per) v where', 'cmn_dif_det(per, cc) v where'); if d = a then raise exception 'datos_ext 1'; end if;
    a := d; d := replace(d, 'cmn_dif(per) d where d.centro_costo = cc and', 'cmn_dif_det(per, cc) d where d.notas is null and'); if d = a then raise exception 'datos_ext 2'; end if;
    execute d;
  end if;
  d := pg_get_functiondef((sch || '.cmn_vista(jsonb,text,integer)')::regprocedure);
  if position('cmn_cuadre(per, cc)' in d) = 0 then
    a := d; d := replace(d, 'cmn_cuadre(per) q where q.centro_costo = cc)', 'cmn_cuadre(per, cc) q)'); if d = a then raise exception 'cmn_vista 1'; end if;
    a := d; d := replace(d, 'cmn_dif_det(per) v where v.centro_costo = cc and', 'cmn_dif_det(per, cc) v where'); if d = a then raise exception 'cmn_vista 2'; end if;
    execute d;
  end if;
end $m$;
