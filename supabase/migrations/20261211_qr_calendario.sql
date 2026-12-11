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

-- 5. Comprobación: deben salir los 3 QR y "true" en las dos tablas.
select codigo, nombre, destino from public.qr_codigos order by codigo;
select tablename, rowsecurity from pg_tables
where schemaname = 'public' and tablename in ('qr_codigos', 'qr_escaneos');
