# Avisos del POI al correo personal

De lunes a viernes, a las 7:30 a. m., cada persona que lo autorizó recibe cuántos pendientes tiene. Sin pendientes no llega nada. Los de programación se avisan solo los lunes. El correo no lleva montos, nombres ni números de expediente.

**Está apagado.** Para encenderlo hace falta, en este orden:

1. Instalar `supabase/82_alertas_correo.sql` y publicar la página.
2. Una cuenta de correo para enviar (de preferencia institucional, coordinada con la UTI), con su servidor SMTP, puerto (465 o 587), usuario y contraseña de aplicación.
3. Crear la clave del envío en el SQL Editor de Supabase. Se muestra una sola vez; la base guarda solo su huella:

   ```sql
   with k as (select encode(extensions.gen_random_bytes(32), 'hex') k),
        g as (insert into poi.config (clave, valor) select 'correo_clave', encode(extensions.digest(k, 'sha256'), 'hex') from k
              on conflict (clave) do update set valor = excluded.valor)
   select k as clave from k;
   ```

4. En GitHub, *Settings > Secrets and variables > Actions*, crear los secretos `POI_CORREO_CLAVE`, `SMTP_HOST`, `SMTP_PUERTO`, `SMTP_USUARIO` y `SMTP_CLAVE`, y la variable `ALERTAS_CORREO` con el valor `si`.
5. En *Actions > Alertas del POI por correo > Run workflow*, probar con `contar` (no envía) y después con `enviar`.

Para apagarlo: borrar la variable `ALERTAS_CORREO`, o `delete from poi.config where clave = 'correo_clave';`.

El repositorio es público: no escribir claves ni correos en los archivos. El registro del proceso solo muestra cantidades.
