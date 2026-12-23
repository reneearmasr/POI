-- 45. Corregir una NMP observada (23/12/2026)
-- poi.nmp_anexos devuelve además el id y la partida (llave) de cada recurso y el código de la excepción,
-- para que el portal vuelva a llenar el formulario. No cambia datos. Se puede volver a ejecutar.
do $m$
declare d text := pg_get_functiondef('poi.nmp_anexos(jsonb,jsonb)'::regprocedure); a text;
begin
  if position('exc_cod' in d) > 0 then raise notice 'Ya aplicado'; return; end if;
  a := d;
  d := replace(d, $q$'estado', (select min(estado)$q$, $q$'exc_cod', (select coalesce(max(excepcion), '') from poi.nmp where numero = v_num),
    'estado', (select min(estado)$q$);
  if d = a then raise exception 'No se encontró el punto 1'; end if;
  a := d;
  d := replace(d, $q$jsonb_build_object('id_ao', id_ao, 'tarea', codigo_tarea,$q$, $q$jsonb_build_object('id_ao', id_ao, 'id_rec', coalesce(id_rec, ''), 'llave', llave, 'tarea', codigo_tarea,$q$);
  if d = a then raise exception 'No se encontró el punto 2'; end if;
  execute d;
end $m$;
