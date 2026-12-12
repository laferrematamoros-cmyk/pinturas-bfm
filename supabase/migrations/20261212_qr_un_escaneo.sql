-- ============================================================
-- QR del calendario 2027 — un escaneo cuenta UNA vez (pinturas-bfm)
-- ============================================================
-- Ejecutar en: Supabase Dashboard → SQL Editor (proyecto de pinturas-bfm),
-- después de 20261211_qr_calendario.sql. Se puede correr dos veces.
--
-- Lo que pasaba (11 de diciembre): al escanear con el iPhone, Safari pide la
-- página dos veces casi juntas (entre 6 y 330 milésimas), con la misma marca
-- de teléfono. La ruta anotaba las dos y un escaneo contaba doble.
--
-- El arreglo: la ruta ya no escribe directo en qr_escaneos; llama a qr_anotar,
-- que no anota si ESE teléfono ya escaneó ESE QR en los últimos 10 segundos.
-- Las dos visitas llegan al mismo tiempo, así que la revisión se hace con un
-- candado por teléfono y QR: la segunda espera a que la primera termine y ya
-- la ve. (Si la revisión la hiciera la página, las dos pasarían a la vez.)
-- ============================================================

-- 1. Anotar un escaneo, juntando el doble del iPhone.
--    Devuelve true si lo anotó y false si era el doble de uno de hace segundos.
create or replace function public.qr_anotar(
  p_codigo      text,
  p_telefono    uuid,
  p_dispositivo text,
  p_prueba      boolean default false
)
returns boolean
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if p_telefono is not null then
    -- Un candado por teléfono y QR que se suelta solo al terminar.
    perform pg_advisory_xact_lock(hashtextextended('qr|' || p_codigo || '|' || p_telefono::text, 0));
    if exists (
      select 1 from public.qr_escaneos
       where codigo = p_codigo
         and telefono = p_telefono
         and creado_en > clock_timestamp() - interval '10 seconds'
    ) then
      return false;
    end if;
  end if;

  insert into public.qr_escaneos (codigo, telefono, dispositivo, prueba)
  values (p_codigo, p_telefono, p_dispositivo, coalesce(p_prueba, false));
  return true;
end;
$$;

-- Solo el servidor la puede llamar (las funciones nacen abiertas a todos).
revoke all on function public.qr_anotar(text, uuid, text, boolean) from public, anon, authenticated;
grant execute on function public.qr_anotar(text, uuid, text, boolean) to service_role;

-- 2. Lo escaneado antes del 13 de diciembre de 2026 fueron pruebas: todavía no
--    había ningún calendario impreso con estos QR. Se marcan como prueba (no se
--    borran) para que los números empiecen limpios.
update public.qr_escaneos
   set prueba = true
 where not prueba
   and creado_en < timestamptz '2026-12-13 00:00:00-06';

-- 3. Comprobación: debe salir "true" y la lista de escaneos, todos como prueba.
select has_function_privilege('service_role', 'public.qr_anotar(text, uuid, text, boolean)', 'execute') as servidor_puede;
select id, codigo,
       to_char(creado_en at time zone 'America/Matamoros', 'DD/MM HH24:MI:SS.MS') as hora,
       left(telefono::text, 8) as telefono, dispositivo, prueba
  from public.qr_escaneos
 order by id;
