-- =====================================================================
-- 29 · «Completa» sin exigir la prioridad (16/12/2026)
--   Decisión de Renee: mientras el Grupo de Trabajo no defina la prioridad
--   (Muy alta / Alta / Media) de las actividades, no se exige para contar
--   una actividad como completa en poi.panel. En el portal lo controla la
--   constante EXIGE_PRIORIDAD (index.html).
--   Para volver a exigirla: re-ejecutar 27_completa_2027.sql y poner
--   EXIGE_PRIORIDAD = true en index.html.
-- Re-ejecutable (si ya no está la condición, no hace nada).
-- =====================================================================
do $$ declare d text; n text; begin
  d := pg_get_functiondef('poi.panel(integer)'::regprocedure);
  n := regexp_replace(d, '\s+and a\.prioridad is not null\)', ')');
  if n <> d then execute n; end if;
end $$;
