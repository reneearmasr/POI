-- 42_nmp_ley_32750.sql · Límites de la Ley N° 32750 (Presupuesto 2027) en la NMP. Re-ejecutable.
--   Art. 9: 2.1.1 no habilita ni se habilita (con excepciones) · 2.1.1.13 no se habilita · 2.1.3 y 2.2.1 no habilitan ·
--   2.3.2.7.1, 2.3.2.7.2, 2.3.2.2.4 y 2.3.2.7.11.99 no se habilitan. Art. 33: 2.5.6.1.1.1 y .2 no se mueven, salvo con opinión del MEF.
--   Se mira la variación neta por fuente: los cambios dentro de la misma partida sí pasan. La misma regla está en reglasLey del portal.
alter table poi.nmp add column if not exists excepcion text;

-- Restringida según la Ley del año (desde 2027, Ley 32750); antes, la lista del Tablero de ejecución
create or replace function poi.restringida(clas text, per int) returns boolean language sql stable as $$
  select case when per >= 2027 then coalesce(clas, '') ~ '^2\.(1\.1|1\.3|2\.1|3\.2\.7\.1|3\.2\.7\.2|3\.2\.2\.4)\.' or coalesce(clas, '') in ('2.3.2.7.11.99', '2.5.6.1.1.1', '2.5.6.1.1.2')
              else exists (select 1 from poi.clasif_restringido c where c.clasificador = clas) end
$$;
create or replace function poi.nmp_excepcion(k text) returns text language sql immutable as $$
  select case k when 'A' then 'Art. 9.1 a) Reforma de la estructura del Estado (opinión previa de la DGPP)'
    when 'C' then 'Art. 9.1 c) Sentencias judiciales con registro en el AIRHSP (opinión previa de la DGPP)'
    when 'D' then 'Art. 9.1 d) Sentencias judiciales sin registro en el AIRHSP'
    when 'E' then 'Art. 9.1 e) CTS y beneficios sociales por cese'
    when 'F' then 'Art. 9.1 f) Nuevos pensionistas del D. Ley 20530'
    when 'G' then 'Art. 9.1 g) Contribuciones a ESSALUD'
    when 'H' then 'Art. 9.1 h) Gratificaciones del personal CAS'
    when 'N' then 'Art. 33 Negociación colectiva descentralizada (opinión previa del MEF)' end
$$;
-- filas: [{ff, clas, net}]
create or replace function poi.reglas_ley(filas jsonb, per int, exc text) returns text[] language plpgsql immutable as $$
declare e text[] := '{}'; r record;
begin
  if per <> 2027 then return e; end if;
  for r in select x ->> 'ff' ff,
      coalesce(sum(n) filter (where c ~ '^2\.1\.1\.'), 0) rem, coalesce(sum(n) filter (where c ~ '^2\.1\.1\.13\.'), 0) cas,
      coalesce(sum(n) filter (where c ~ '^2\.1\.3\.'), 0) css, coalesce(sum(n) filter (where c ~ '^2\.2\.1\.'), 0) pen,
      coalesce(sum(n) filter (where c ~ '^2\.3\.2\.(7\.1|7\.2|2\.4)\.' or c = '2.3.2.7.11.99'), 0) con,
      coalesce(sum(n) filter (where c in ('2.5.6.1.1.1', '2.5.6.1.1.2') and n > 0), 0) nch, coalesce(sum(n) filter (where c = '2.5.6.1.1.1' and n < 0), 0) nca,
      coalesce(sum(n) filter (where c = '2.5.6.1.1.2' and n < 0), 0) ncs
    from (select x, x ->> 'clas' c, (x ->> 'net')::numeric n from jsonb_array_elements(filas) x) q group by 1 order by 1 loop
    if r.rem <> 0 and exc is null then e := e || ('Fuente ' || r.ff || ': la partida 2.1.1 (remuneraciones) ' || case when r.rem < 0 then 'habilita a otras por S/ ' else 'es habilitada por otras en S/ ' end || poi.fmt(abs(r.rem)) || '; solo procede con una excepción del art. 9.1 de la Ley 32750. Elígela si corresponde.'); end if;
    if r.cas > 0 then e := e || ('Fuente ' || r.ff || ': la partida 2.1.1.13 (CAS) no puede ser habilitada; sube S/ ' || poi.fmt(r.cas) || ' (Ley 32750, art. 9.3).'); end if;
    if r.css < 0 then e := e || ('Fuente ' || r.ff || ': la partida 2.1.3 (contribuciones a la seguridad social) no puede habilitar a otras; baja S/ ' || poi.fmt(-r.css) || ' (Ley 32750, art. 9.4).'); end if;
    if r.pen < 0 then e := e || ('Fuente ' || r.ff || ': la partida 2.2.1 (pensiones) no puede habilitar a otras; baja S/ ' || poi.fmt(-r.pen) || ' (Ley 32750, art. 9.2).'); end if;
    if r.con > 0 then e := e || ('Fuente ' || r.ff || ': consultorías, publicidad y servicios diversos (2.3.2.7.1, 2.3.2.7.2, 2.3.2.2.4, 2.3.2.7.11.99) solo pueden compensarse entre sí; suben S/ ' || poi.fmt(r.con) || ' (Ley 32750, art. 9.9).'); end if;
    if r.nch > 0 or r.ncs < 0 or (r.nca < 0 and exc is distinct from 'N') then e := e || ('Fuente ' || r.ff || ': la negociación colectiva (2.5.6.1.1) no puede habilitar ni ser habilitada (Ley 32750, art. 33)' || case when r.nca < 0 then '; la 2.5.6.1.1.1 solo con opinión previa del MEF. Elige la excepción si corresponde.' else '.' end); end if;
  end loop;
  return e;
end $$;
-- Opiniones o condiciones que OPP debe verificar
create or replace function poi.nmp_avisos(num text) returns jsonb language sql stable as $$
  select to_jsonb(array_remove(array[
    (select poi.nmp_excepcion(max(excepcion)) from poi.nmp where numero = num),
    (select 'Anula recursos de proyectos: requiere opinión previa de la OPMI y de la oficina de presupuesto (Ley 32750, art. 11.1 y 11.2)' from poi.nmp where numero = num and anulacion > 0 and producto like '2%' limit 1),
    (select 'Habilita proyectos con recursos de otros proyectos: requiere opinión de la DGPMI del MEF (Ley 32750, art. 11.3)' from poi.nmp where numero = num and credito > 0 and producto like '2%'
       and exists (select 1 from poi.nmp q where q.numero = num and q.anulacion > 0 and q.producto like '2%') limit 1),
    (select 'Anula productos del programa 0148: solo si ya alcanzaron su meta física y para otros productos de programas presupuestales (Ley 32750, art. 37 a)' from poi.nmp where numero = num and anulacion > 0 and categoria = '0148' and producto like '3%' limit 1)
  ], null))
$$;

do $do$ declare d text; o text; begin
  d := pg_get_functiondef('poi.enviar_nmp'::regproc);
  if position('reglas_ley' in d) = 0 then
    o := d; d := replace(d, $q$  -- ===== Anexo 02: reprogramación física =====$q$, $q$  errores := errores || poi.reglas_ley((select coalesce(jsonb_agg(jsonb_build_object('ff', p.ff, 'clas', p.clasificador, 'net', n.net)), '[]')
                                          from _np n join poi.partida p on p.llave = n.llave), per, v_exc);

  -- ===== Anexo 02: reprogramación física =====$q$);
    if d = o then raise exception 'enviar_nmp (1)'; end if;
    o := d; d := replace(d, $q$  sust_a text :=$q$, $q$  v_exc text := case when poi.nmp_excepcion(b ->> 'excepcion') is not null then b ->> 'excepcion' end;
  sust_a text :=$q$);
    if d = o then raise exception 'enviar_nmp (2)'; end if;
    o := d; d := replace(d, $q$saldo, sec_func, categoria, producto, actividad)$q$, $q$saldo, sec_func, categoria, producto, actividad, excepcion)$q$);
    if d = o then raise exception 'enviar_nmp (3)'; end if;
    o := d; d := replace(d, $q$split_part(coalesce(a.actividad_efp, ''), '.', 1)
    from _np n$q$, $q$split_part(coalesce(a.actividad_efp, ''), '.', 1), v_exc
    from _np n$q$);
    if d = o then raise exception 'enviar_nmp (4)'; end if; execute d;
  end if;
  d := pg_get_functiondef('poi.nmp_anexos'::regproc);
  if position('nmp_excepcion' in d) = 0 then
    o := d; d := replace(d, $q$exists (select 1 from poi.clasif_restringido c where c.clasificador = n.clasificador)$q$, $q$poi.restringida(n.clasificador, per)$q$);
    if d = o then raise exception 'nmp_anexos (1)'; end if;
    o := d; d := replace(d, $q$'anio', per::text,$q$, $q$'anio', per::text, 'excepcion', (select coalesce(poi.nmp_excepcion(max(excepcion)), '') from poi.nmp where numero = v_num),$q$);
    if d = o then raise exception 'nmp_anexos (2)'; end if; execute d;
  end if;
  d := pg_get_functiondef('poi.datos(jsonb,text,integer)'::regprocedure);
  if position('nmp_avisos' in d) = 0 then
    o := d; d := replace(d, $q$exists (select 1 from poi.clasif_restringido cr where cr.clasificador = p.clasificador)$q$, $q$poi.restringida(p.clasificador, per)$q$);
    if d = o then raise exception 'datos (1)'; end if;
    o := d; d := replace(d, $q$from poi.nmp q join poi.clasif_restringido cr on cr.clasificador = q.clasificador where q.numero = b.numero))$q$, $q$from poi.nmp q where q.numero = b.numero and poi.restringida(q.clasificador, per)), 'avisos', poi.nmp_avisos(b.numero))$q$);
    if d = o then raise exception 'datos (2)'; end if; execute d;
  end if;
end $do$;
