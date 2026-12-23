-- 44_plan_gestion.sql · Pestaña «Plan de gestión»: intervenciones del plan vinculadas con las acciones (subtareas) del POI. Re-ejecutable.
-- Fuente: PA2_ampliado_revisar.xlsx (columnas AC-AF e «Contribuye al PEI»), 23/12/2026. El vínculo se lee en vivo del PA 2:
-- primero por nombre de la acción dentro de la actividad; si solo coincide el código se marca REVISAR; si no hay nada, SIN VINCULO.
create table if not exists poi.plan_gestion (
  periodo int not null, numero text not null, asunto text not null, descripcion text not null, primary key (periodo, numero));
create table if not exists poi.plan_gestion_vinculo (
  periodo int not null, numero text not null, id_ao text not null, codigo text not null, nombre text not null, contribuye_pei boolean not null default false,
  primary key (periodo, numero, id_ao, codigo), foreign key (periodo, numero) references poi.plan_gestion (periodo, numero) on delete cascade);
alter table poi.plan_gestion enable row level security;
alter table poi.plan_gestion_vinculo enable row level security;

insert into poi.plan_gestion (periodo, numero, asunto, descripcion) select 2027, * from (values
 ('1.1.2','Capacitaciones Institucionales','Capacitaciones de Deberes y derechos, accesibilidad, género y seguridad vial en el SIT'),
 ('1.2.1','Fiscalización Operativa','Servicio de Alquiler de minibuses'),
 ('1.3.1','Chatarreo Institucional','Chatarreo Obligatorio'),
 ('1.3.2','Chatarreo Institucional','Chatarreo Voluntario. Programa de chatarreo (PCH) de vehículos que brindan el servicio de transporte público regular (convencional) en Lima y Callao.'),
 ('1.4.1','Mecanismos Ambientales','Cumplimiento compromisos climáticos NDC: Desembolso KfW'),
 ('1.7.6, 1.7.7, 1.7.8','Regulación Normativa','Actualización de Ley Nº 30900: Integración semafórica, Conurbaciones y Explotación comercial'),
 ('2.1.2','Aplicaciones del SIT','Plataforma tecnológica del Observatorio de Movilidad'),
 ('3.1.3','Tarjeta Interoperable','Distribución y operación de TITs en L2'),
 ('3.2.1','Sistema de Validación interoperable implementado','Creación de Librería para el SRU'),
 ('3.2.4','Sistema de Validación interoperable implementado','Adenda 13 - Mantenimiento en validadores de COSAC I'),
 ('3.4.2','Administración fiduciaria del Recaudo','Estructura de Fideicomiso Maestro'),
 ('3.5.1','Homologación Tecnológica del SRU','Centro de Conformidad / Homologación del SRU'),
 ('3.6.2','Adecuación contractual y habilitación operativa del SRU','Adenda 15 - SRU de integración del COSAC I'),
 ('4.1.2','Planes de Transporte de Ley N° 30900','Plan de Desarrollo Logístico'),
 ('4.1.3','Planes de Transporte de Ley N° 30900','Plan Maestro de Transporte Público'),
 ('4.2.2','Planes Complementarios','Plan de Infraestructuras Complementarias para el SIT'),
 ('4.2.6','Planes Complementarios','Plan de Segregación "Corredor Bus" 2045'),
 ('4.2.7','Planes Complementarios','Plan de Optimización y Transición de Servicios Autorizados y Concesiones'),
 ('4.3.1','Guía de Movilidad Sostenible','Plan Institucional de Movilidad Accesible Sostenible'),
 ('5.2.1','Metro Línea 02','UNMSM Edificio Multiproposito'),
 ('5.2.2','Metro Línea 02','UNMSM Edificio Multiproposito - Supervisión'),
 ('5.2.3','Metro Línea 02','UNMSM Residencial y Guardería'),
 ('5.2.4','Metro Línea 02','UNMSM Residencial y Guardería - Supervisión'),
 ('5.2.7','Metro Línea 02','PNP Complejo DIRANDRO de saldo de Obra - Supervisión'),
 ('5.2.12','Metro Línea 02','UNMSM Liberacion canales E24 Linea 2 - Supervisión'),
 ('5.9.1','Normativa de Transporte Ferroviario','Proyecto Reglamento de Transporte Ferroviario'),
 ('6.2.2','COSAC I: Metropolitano - BRT','Adenda Estructural del contrato de concesión COSAC I'),
 ('7.5.2','Normativa de Transporte Terrestre Concesionado','Proyecto de Reglamento del Plan de Contabilidad Regulatoria aplicable a los corredores complementarios'),
 ('7.5.3','Normativa de Transporte Terrestre Concesionado','Manual de Contabilidad Regulatoria aplicable a los corredores complementarios'),
 ('7.5.4','Normativa de Transporte Terrestre Concesionado','Proyecto de Reglamento General de Tarifas'),
 ('8.5.1','Mejoramiento Operativo del servicio','Sistema Integral de videovigilancia para Transporte Regular: Concesión, Adquisición y Operación'),
 ('8.5.2','Mejoramiento Operativo del servicio','Convenio de Explotación, renovación y mantenimiento de infraestructura complementaria (paraderos y locales)'),
 ('9.3.2','Normativa de Transporte Especial','Proyecto de Reglamento del servicio público del transporte para pasajeros por cable (Teleférico) Lima y Callao (Op/Mtto/Gestión)')
) v on conflict do nothing;

insert into poi.plan_gestion_vinculo (periodo, numero, id_ao, codigo, nombre, contribuye_pei)
select 2027, v.n, a.id_ao, v.c, t.nombre, v.p from (values
 ('1.1.2','0017','3.1',true),('1.1.2','0017','3.2',true),('1.1.2','0017','3.3',true),('1.1.2','0017','3.4',true),('1.2.1','0029','2.7',false),('1.3.1','0025','5.5',false),('1.3.2','0016','1.2',false),
 ('1.4.1','0016','2.1',false),('1.4.1','0016','2.2',false),('1.7.6, 1.7.7, 1.7.8','0024','3.2',false),('2.1.2','0028','3.1',false),('3.1.3','0064','3.3',false),('3.2.1','0028','1.6',true),('3.2.4','0067','3.15',true),
 ('3.4.2','0028','1.4',true),('3.5.1','0028','1.2',true),('3.6.2','0028','1.5',true),('4.1.2','0022','1.3',true),('4.1.3','0022','1.1',false),('4.2.2','0022','2.6',false),('4.2.6','0022','2.2',false),('4.2.7','0022','2.5',false),
 ('4.3.1','0022','2.1',false),('5.2.1','0108','1.1',false),('5.2.2','0015','2.4',false),('5.2.3','0107','1.1',false),('5.2.4','0015','2.5',false),('5.2.7','0015','2.3',false),('5.2.12','0015','2.2',false),('5.9.1','0024','1.2',false),
 ('6.2.2','0031','1.2',false),('7.5.2','0024','2.3',false),('7.5.3','0024','2.4',false),('7.5.4','0024','2.2',false),('8.5.1','0104','1.1',false),('8.5.2','0026','2.2',false),('8.5.2','0026','2.3',false),('8.5.2','0026','2.4',false),
 ('8.5.2','0026','2.5',false),('9.3.2','0024','1.3',false)
) v(n, sf, c, p) join poi.ao a on a.periodo = 2027 and a.sec_func_2027 = v.sf join poi.pm2_tarea t on t.id_ao = a.id_ao and t.codigo = v.c and t.estado <> 'ELIMINADA'
on conflict do nothing;

create or replace function poi.plan_json(per int, cc text) returns jsonb language sql stable as $$
  select coalesce(jsonb_agg(jsonb_build_object('numero', g.numero, 'asunto', g.asunto, 'descripcion', g.descripcion, 'cc', a.centro_costo, 'id_ao', v.id_ao,
           'actividad', coalesce(nullif(a.nombre_ao, ''), a.finalidad, ''), 'sec_func', coalesce(a.sec_func_2027, ''), 'aoi', coalesce(a.aoi_codigo, ''),
           'codigo', coalesce(t.codigo, v.codigo), 'accion', coalesce(t.nombre, v.nombre), 'accion_ref', v.nombre, 'um', coalesce(t.um, ''), 'meta', coalesce(t.total_a1, 0), 'm', to_jsonb(coalesce(t.m_a1, poi.ceros())),
           'aei', coalesce(x.cod, ''), 'aei_nombre', coalesce(e.descripcion, ''), 'pei', v.contribuye_pei,
           'tarea', coalesce(p.codigo, ''), 'tarea_nombre', coalesce(p.nombre, ''), 'monto', coalesce(r.monto, 0),
           'estado', case when t.id_tarea is null then 'SIN VINCULO' when poi.nnorm(t.nombre) = poi.nnorm(v.nombre) then 'OK' else 'REVISAR' end)
         order by string_to_array(split_part(g.numero, ',', 1), '.')::int[], a.sec_func_2027, string_to_array(v.codigo, '.')::int[]), '[]')
    from poi.plan_gestion g join poi.plan_gestion_vinculo v using (periodo, numero) left join poi.ao a on a.id_ao = v.id_ao
    left join lateral (select 'AEI.' || regexp_replace(nullif(a.cod_aei, ''), '^AEI[. ]*', '') cod) x on true
    left join poi.pei_elemento e on e.codigo = x.cod
    left join lateral (select q.* from poi.pm2_tarea q where q.id_ao = v.id_ao and q.estado <> 'ELIMINADA' and (poi.nnorm(q.nombre) = poi.nnorm(v.nombre) or q.codigo = v.codigo)
                        order by (poi.nnorm(q.nombre) = poi.nnorm(v.nombre)) desc, (q.codigo = v.codigo) desc limit 1) t on true
    left join lateral (select q.codigo, q.nombre from poi.pm2_tarea q where q.id_ao = v.id_ao and q.estado <> 'ELIMINADA' and q.codigo = split_part(t.codigo, '.', 1) limit 1) p on true
    left join lateral (select sum(q.total_a1) monto from poi.pm3_recurso q where q.id_ao = v.id_ao and q.estado = 'ACTIVA' and split_part(q.codigo_tarea, '.', 1) = split_part(t.codigo, '.', 1)) r on true
   where g.periodo = per and (coalesce(cc, '') = '' or a.centro_costo = cc)
$$;

do $do$ declare d text := pg_get_functiondef('poi.datos_ext(jsonb,text,integer)'::regprocedure); o text; begin
  if position('plan_json' in d) = 0 then
    o := d; d := replace(d, $q$return r || jsonb_build_object('pei', poi.pei_json(per),$q$, $q$return r || jsonb_build_object('plan', poi.plan_json(per, cc), 'pei', poi.pei_json(per),$q$);
    if (length(d) - length(o)) <> 2 * length($q$'plan', poi.plan_json(per, cc), $q$) then raise exception 'datos_ext cambió'; end if; execute d;
  end if;
end $do$;
