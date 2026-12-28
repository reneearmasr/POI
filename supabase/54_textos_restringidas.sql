-- 54_textos_restringidas.sql · Términos presupuestales en los límites de la Ley N° 32750 (solo textos; las reglas no cambian). Re-ejecutable.
--   «sube / baja / suben» → «crédito neto / anulación neta». Mismos textos que reglasLey del portal.
do $do$ declare d text; begin
  d := pg_get_functiondef('poi.reglas_ley'::regproc);
  if position('crédito neto' in d) = 0 then
    if position('; sube S/ ' in d) = 0 or position('; baja S/ ' in d) = 0 or position('solo pueden compensarse entre sí; suben S/ ' in d) = 0 then raise exception 'reglas_ley'; end if;
    d := replace(d, 'no puede ser habilitada; sube S/ ', 'no puede ser habilitada; tiene un crédito neto de S/ ');
    d := replace(d, 'no puede habilitar a otras; baja S/ ', 'no puede habilitar a otras; tiene una anulación neta de S/ ');
    d := replace(d, 'solo pueden compensarse entre sí; suben S/ ', 'no pueden ser habilitadas, salvo entre ellas mismas; tienen un crédito neto de S/ ');
    execute d;
  end if;
end $do$;
