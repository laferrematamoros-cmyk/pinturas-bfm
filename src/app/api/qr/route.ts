import { NextResponse, type NextRequest } from "next/server";
import { supabaseAdmin } from "@/lib/supabase";
import { codigoValido, destinoPermitido } from "@/lib/qr";
import { puenteAutorizado, puenteConfigurado } from "@/lib/qrPuente";

// Para la app de RH, con la contraseña del puente (ver lib/qrPuente.ts):
//   GET  /api/qr?anio=2027           el resumen de los escaneos (función qr_resumen)
//   POST /api/qr  { codigo, destino } cambia a dónde lleva un QR (el QR impreso no cambia)
export const dynamic = "force-dynamic";

// La tabla o la función todavía no existen: falta correr 20261211_qr_calendario.sql
const FALTA_SQL = new Set(["PGRST202", "PGRST205", "42P01", "42883"]);

function responder(cuerpo: unknown, status = 200) {
  return NextResponse.json(cuerpo, { status, headers: { "Cache-Control": "no-store" } });
}

function revisarPuente(request: NextRequest) {
  if (!puenteConfigurado()) return responder({ error: "Falta QR_PUENTE_SECRETO en Vercel." }, 503);
  if (!puenteAutorizado(request.headers.get("authorization"))) return responder({ error: "No autorizado" }, 401);
  return null;
}

export async function GET(request: NextRequest) {
  const rechazo = revisarPuente(request);
  if (rechazo) return rechazo;

  const anio = Number(request.nextUrl.searchParams.get("anio"));
  if (!Number.isInteger(anio) || anio < 2026 || anio > 2100) return responder({ error: "Año inválido" }, 400);

  const { data, error } = await supabaseAdmin.rpc("qr_resumen", { p_anio: anio });
  if (error) {
    if (FALTA_SQL.has(error.code ?? "")) return responder({ falta_sql: true });
    console.error("qr: no salió el resumen", error.code, error.message);
    return responder({ error: "La base de Pinturas no contestó." }, 502);
  }
  return responder({ resumen: data });
}

export async function POST(request: NextRequest) {
  const rechazo = revisarPuente(request);
  if (rechazo) return rechazo;

  const cuerpo = await request.json().catch(() => null);
  const codigo = String(cuerpo?.codigo ?? "").trim().toLowerCase();
  const destino = String(cuerpo?.destino ?? "").trim();
  if (!codigoValido(codigo)) return responder({ error: "Ese QR no existe." }, 400);
  if (!destinoPermitido(destino)) {
    return responder({ error: "El destino tiene que ser una dirección completa que empiece con https:// (y que no sea otro QR)." }, 400);
  }

  const { data, error } = await supabaseAdmin
    .from("qr_codigos")
    .update({ destino, cambiado_en: new Date().toISOString() })
    .eq("codigo", codigo)
    .select("codigo, nombre, destino, activo")
    .maybeSingle();
  if (error) {
    if (FALTA_SQL.has(error.code ?? "")) return responder({ falta_sql: true }, 409);
    console.error("qr: no se cambió el destino", codigo, error.code, error.message);
    return responder({ error: "La base de Pinturas no contestó." }, 502);
  }
  if (!data) return responder({ error: "Ese QR no existe." }, 404);
  return responder({ codigo: data });
}
