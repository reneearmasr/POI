-- 72_roles_activar.sql · Enciende los roles y «Solicitar acceso». Se ejecuta UNA vez, después de 71 y junto con la publicación de la página.
-- La cuenta OPP activa queda como administrador principal y debe volver a ingresar. Las cuentas por unidad no cambian.
select poi.roles_activar((select usuario from poi.usuario where rol = 'OPP' and activo));
