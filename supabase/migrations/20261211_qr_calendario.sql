-- ============================================================
-- QR del calendario 2027 — contar los escaneos (pinturas-bfm)
-- ============================================================
-- Ejecutar en: Supabase Dashboard → SQL Editor (proyecto de pinturas-bfm)
--
-- Los 3 QR del calendario llevan a pinturas-bfm.vercel.app/q/<codigo>.
-- Esa ruta anota el escaneo aquí y en ese momento manda a la persona a su
-- destino (el mapa de cada tienda o la página de Pinturas). Si esta tabla
-- todavía no existe o la base falla, la ruta IGUAL redirige: el QR impreso
-- nunca se queda sin funcionar.
--
-- Solo el servidor (service_role) lee y escribe. La llave pública no ve nada,
-- igual que en 20261029_cerrar_llave_publica.sql.
-- No se guarda nada personal: ni IP, ni nombre, ni teléfono. "telefono" es un
-- número al azar que se guarda en el navegador de quien escanea, para contar
-- teléfonos distintos.
-- ============================================================

-- 1. A dónde lleva cada QR. El QR impreso nunca cambia; esto sí.
create table if not exists public.qr_codigos (
  codigo      text primary key check (codigo ~ '^[a-z0-9-]{1,40}$'),
  nombre      text not null,
  destino     text not null check (destino ~ '^https://'),
  activo      boolean not null default true,
  creado_en   timestamptz not null default now(),
  cambiado_en timestamptz not null default now()
);

-- 2. Un renglón por escaneo.
create table if not exists public.qr_escaneos (
  id          bigint generated always as identity primary key,
  codigo      text not null references public.qr_codigos (codigo) on update cascade,
  creado_en   timestamptz not null default now(),
  telefono    uuid,
  dispositivo text check (dispositivo in ('iphone', 'android', 'otro')),
  prueba      boolean not null default false
);

create index if not exists qr_escaneos_codigo_fecha on public.qr_escaneos (codigo, creado_en);

-- 3. RLS prendido y sin políticas: anon y authenticated no ven ni escriben nada.
alter table public.qr_codigos  enable row level security;
alter table public.qr_escaneos enable row level security;
revoke all on public.qr_codigos  from anon, authenticated;
revoke all on public.qr_escaneos from anon, authenticated;

-- 4. Los 3 QR, con el destino que ya traían los QR del diseño.
insert into public.qr_codigos (codigo, nombre, destino) values
  ('laferre',  'La Ferre',     'https://maps.app.goo.gl/LK6dmazLfywfAEMD9'),
  ('bfm',      'BFM',          'https://maps.app.goo.gl/SjjsuHUX2YJooWjs9'),
  ('pinturas', 'Pinturas BFM', 'https://pinturas-bfm.vercel.app/')
on conflict (codigo) do nothing;

-- 5. El resumen que pide la app de RH (Regalos → "¿Se usan los calendarios?").
--    Lo llama /api/qr de esta app con su contraseña; RH nunca entra a esta base.
--    Cuenta en hora de Matamoros. Los escaneos de prueba no cuentan.
--    p_anio = el año del calendario (2027): sus 12 meses, y aparte lo de antes
--    de enero (cuando se reparten, en diciembre).
create or replace function public.qr_resumen(p_anio integer)
returns jsonb
language sql
stable
set search_path = public, pg_temp
as $$
  with e as (
    select s.codigo, s.telefono, (s.creado_en at time zone 'America/Matamoros') as hora
    from public.qr_escaneos s
    where not s.prueba
  ),
  primero as (
    select telefono, min(hora) as hora from e where telefono is not null group by telefono
  ),
  del_anio as (
    select codigo, telefono, extract(month from hora)::int as mes
    from e where extract(year from hora)::int = p_anio
  )
  select jsonb_build_object(
    'anio', p_anio,
    'codigos', coalesce((
      select jsonb_agg(jsonb_build_object(
        'codigo', c.codigo, 'nombre', c.nombre, 'destino', c.destino, 'activo', c.activo,
        'escaneos', (select count(*) from e where e.codigo = c.codigo),
        'telefonos', (select count(distinct e.telefono) from e where e.codigo = c.codigo),
        'ultimo', (select max(s.creado_en) from public.qr_escaneos s where s.codigo = c.codigo and not s.prueba)
      ) order by c.creado_en, c.codigo)
      from public.qr_codigos c), '[]'::jsonb),
    'meses', coalesce((
      select jsonb_agg(jsonb_build_object('mes', m.mes, 'codigo', m.codigo, 'escaneos', m.n) order by m.mes, m.codigo)
      from (select mes, codigo, count(*) as n from del_anio group by mes, codigo) m), '[]'::jsonb),
    'telefonos_mes', coalesce((
      select jsonb_agg(jsonb_build_object('mes', t.mes, 'telefonos', t.tel, 'nuevos', t.nuevos) order by t.mes)
      from (
        select d.mes, count(distinct d.telefono) as tel,
          (select count(*) from primero p
            where extract(year from p.hora)::int = p_anio and extract(month from p.hora)::int = d.mes) as nuevos
        from del_anio d group by d.mes
      ) t), '[]'::jsonb),
    'antes', (select count(*) from e where e.hora < make_timestamp(p_anio, 1, 1, 0, 0, 0)),
    'escaneos', (select count(*) from e),
    'telefonos', (select count(distinct e.telefono) from e),
    'volvieron', (select count(*) from (
      select telefono from e where telefono is not null
      group by telefono having count(distinct date_trunc('month', hora)) >= 2) v),
    'pruebas', (select count(*) from public.qr_escaneos where prueba)
  );
$$;

-- Solo el servidor la puede llamar (las funciones nacen abiertas a todos).
revoke all on function public.qr_resumen(integer) from public, anon, authenticated;
grant execute on function public.qr_resumen(integer) to service_role;

-- 6. Comprobación: deben salir los 3 QR, "true" en las dos tablas y el resumen
--    (con ceros mientras nadie escanee).
select codigo, nombre, destino from public.qr_codigos order by codigo;
select tablename, rowsecurity from pg_tables
where schemaname = 'public' and tablename in ('qr_codigos', 'qr_escaneos');
select public.qr_resumen(2027) -> 'codigos' as codigos;
