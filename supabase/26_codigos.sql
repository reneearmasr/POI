-- =====================================================================
-- 26 · Código jerárquico sec_func → tarea → recurso (aplicado el 14/12/2026)
--   PA 2: código de la tarea   = sec_func.tarea          (ej. 0028.1, 0028.1.1)
--   PA 3: código del recurso    = sec_func.tarea.num      (ej. 0028.1.1, 0028.1.2)
--   El número del recurso (pm3_recurso.num) ya existe y lo asigna el trigger
--   poi.pm3_num (siguiente número dentro de su tarea). Este script NO cambia
--   datos ni la llave (año|cadena|rubro|clasificador): solo deja el código
--   completo consultable junto a la llave, para resúmenes y comparaciones.
--   · Vistas poi.v_codigo_tarea y poi.v_codigo_recurso.
--   · Agrega al final de las hojas PM2_Tareas y PM3_Recursos del «Descargar
--     Excel» de OPP las columnas Sec_func y Código completo.
-- Se ejecuta después de 25. Re-ejecutable.
-- =====================================================================

-- sec_func de la actividad: el de 2027 (o el de 2026 con 4 dígitos si no hay)
create or replace function poi.sf_ao(p_id_ao text) returns text language sql stable as $$
  select coalesce(nullif(a.sec_func_2027, ''), lpad(coalesce(a.sec_func_2026, ''), 4, '0'))
    from poi.ao a where a.id_ao = p_id_ao limit 1
$$;

create or replace view poi.v_codigo_tarea as
select t.periodo, t.id_tarea, t.id_ao, t.centro_costo, poi.sf_ao(t.id_ao) as sec_func,
       t.codigo as codigo_tarea, poi.sf_ao(t.id_ao) || '.' || t.codigo as codigo_completo,
       t.nombre, t.repr, t.estado
  from poi.pm2_tarea t;

create or replace view poi.v_codigo_recurso as
select r.periodo, r.id_rec, r.id_ao, r.centro_costo, poi.sf_ao(r.id_ao) as sec_func,
       r.codigo_tarea, poi.sf_ao(r.id_ao) || '.' || r.codigo_tarea as codigo_tarea_completo,
       r.num, poi.sf_ao(r.id_ao) || '.' || r.codigo_tarea || '.' || coalesce(r.num::text, '?') as codigo_recurso,
       r.recurso, r.llave, r.ff, r.rubro, r.clasificador,
       case when r.estado = 'DEMANDA ADICIONAL' then 'NO PRIORIZADA' else r.estado end as estado,
       r.total_a1, r.total_a2, r.total_a3
  from poi.pm3_recurso r;

-- Descargar Excel (OPP): mismas columnas de antes y, al final, las nuevas
create or replace view poi.x_pm2_tareas as
 SELECT periodo AS "Periodo", id_tarea AS "ID_TAREA", id_ao AS "ID_AO", centro_costo AS "Centro de costo", codigo AS "Código",
    nombre AS "Actividad / Tarea / Acción",
    CASE WHEN repr THEN 'Sí'::text ELSE 'No'::text END AS "Repr.",
    CASE WHEN acum THEN 'Sí'::text ELSE 'No'::text END AS "Acum.",
    um AS "Unidad de medida",
    m_a1[1] AS "A1 Ene", m_a1[2] AS "A1 Feb", m_a1[3] AS "A1 Mar", m_a1[4] AS "A1 Abr", m_a1[5] AS "A1 May", m_a1[6] AS "A1 Jun",
    m_a1[7] AS "A1 Jul", m_a1[8] AS "A1 Ago", m_a1[9] AS "A1 Set", m_a1[10] AS "A1 Oct", m_a1[11] AS "A1 Nov", m_a1[12] AS "A1 Dic", total_a1 AS "A1 Total",
    m_a2[1] AS "A2 Ene", m_a2[2] AS "A2 Feb", m_a2[3] AS "A2 Mar", m_a2[4] AS "A2 Abr", m_a2[5] AS "A2 May", m_a2[6] AS "A2 Jun",
    m_a2[7] AS "A2 Jul", m_a2[8] AS "A2 Ago", m_a2[9] AS "A2 Set", m_a2[10] AS "A2 Oct", m_a2[11] AS "A2 Nov", m_a2[12] AS "A2 Dic", total_a2 AS "A2 Total",
    m_a3[1] AS "A3 Ene", m_a3[2] AS "A3 Feb", m_a3[3] AS "A3 Mar", m_a3[4] AS "A3 Abr", m_a3[5] AS "A3 May", m_a3[6] AS "A3 Jun",
    m_a3[7] AS "A3 Jul", m_a3[8] AS "A3 Ago", m_a3[9] AS "A3 Set", m_a3[10] AS "A3 Oct", m_a3[11] AS "A3 Nov", m_a3[12] AS "A3 Dic", total_a3 AS "A3 Total",
    CASE WHEN propio THEN 'Sí'::text ELSE 'No'::text END AS "Valor propio",
    estado AS "Estado", origen AS "Origen", actualizado AS "Actualizado", actualizado_por AS "Actualizado por",
    poi.sf_ao(id_ao) AS "Sec_func",
    poi.sf_ao(id_ao) || '.' || codigo AS "Código completo"
   FROM poi.pm2_tarea
  ORDER BY id_tarea;

create or replace view poi.x_pm3_recursos as
 SELECT periodo AS "Periodo", id_rec AS "ID_REC", id_ao AS "ID_AO", centro_costo AS "Centro de costo", codigo_tarea AS "Código tarea",
    recurso AS "Recurso", um AS "Unidad de medida", ff AS "FF", rubro AS "Rubro", clasificador AS "Clasificador", llave AS "Llave",
    n_prevision AS "N° previsión", cant_a1 AS "Cant A1",
    m_a1[1] AS "A1 Ene", m_a1[2] AS "A1 Feb", m_a1[3] AS "A1 Mar", m_a1[4] AS "A1 Abr", m_a1[5] AS "A1 May", m_a1[6] AS "A1 Jun",
    m_a1[7] AS "A1 Jul", m_a1[8] AS "A1 Ago", m_a1[9] AS "A1 Set", m_a1[10] AS "A1 Oct", m_a1[11] AS "A1 Nov", m_a1[12] AS "A1 Dic", total_a1 AS "A1 Total",
    cant_a2 AS "Cant A2",
    m_a2[1] AS "A2 Ene", m_a2[2] AS "A2 Feb", m_a2[3] AS "A2 Mar", m_a2[4] AS "A2 Abr", m_a2[5] AS "A2 May", m_a2[6] AS "A2 Jun",
    m_a2[7] AS "A2 Jul", m_a2[8] AS "A2 Ago", m_a2[9] AS "A2 Set", m_a2[10] AS "A2 Oct", m_a2[11] AS "A2 Nov", m_a2[12] AS "A2 Dic", total_a2 AS "A2 Total",
    cant_a3 AS "Cant A3",
    m_a3[1] AS "A3 Ene", m_a3[2] AS "A3 Feb", m_a3[3] AS "A3 Mar", m_a3[4] AS "A3 Abr", m_a3[5] AS "A3 May", m_a3[6] AS "A3 Jun",
    m_a3[7] AS "A3 Jul", m_a3[8] AS "A3 Ago", m_a3[9] AS "A3 Set", m_a3[10] AS "A3 Oct", m_a3[11] AS "A3 Nov", m_a3[12] AS "A3 Dic", total_a3 AS "A3 Total",
    CASE WHEN estado = 'DEMANDA ADICIONAL'::text THEN 'NO PRIORIZADA'::text ELSE estado END AS "Estado",
    origen AS "Origen", actualizado AS "Actualizado", actualizado_por AS "Actualizado por",
    poi.sf_ao(id_ao) AS "Sec_func",
    poi.sf_ao(id_ao) || '.' || codigo_tarea AS "Código tarea completo",
    poi.sf_ao(id_ao) || '.' || codigo_tarea || '.' || coalesce(num::text, '?') AS "Código recurso"
   FROM poi.pm3_recurso
  ORDER BY id_rec;

-- Comprobación: códigos de recurso repetidos (mismo recurso partido en priorizado y no priorizado)
-- select codigo_recurso, count(*), string_agg(estado || ' ' || total_a1, ' / ') from poi.v_codigo_recurso group by 1 having count(*) > 1;
