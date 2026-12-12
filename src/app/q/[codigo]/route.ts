import { after, NextResponse, type NextRequest } from "next/server";
import { supabaseAdmin } from "@/lib/supabase";
import {
  COOKIE_TELEFONO,
  DESTINO_DESCONOCIDO,
  DESTINOS_DE_RESPALDO,
  DOS_ANIOS,
  anotarEscaneo,
  codigoValido,
  destinoValido,
  dispositivoDe,
  esRobot,
  telefonoValido,
} from "@/lib/qr";

// QR del calendario 2027: pinturas-bfm.vercel.app/q/<codigo>
// Anota el escaneo (sin hacer esperar a la persona) y la manda a su destino.
// Pase lo que pase con la base, siempre redirige.
export const dynamic = "force-dynamic";

type Contexto = { params: Promise<{ codigo: string }> };
type Destino = { destino: string; cuenta: boolean };

const ESPERA_MAXIMA_MS = 1500;

async function buscarDestino(codigo: string): Promise<Destino> {
  const respaldo = DESTINOS_DE_RESPALDO[codigo];
  if (codigoValido(codigo)) {
    try {
      const consulta = supabaseAdmin
        .from("qr_codigos")
        .select("destino, activo")
        .eq("codigo", codigo)
        .maybeSingle()
        .then((r) => r);
      const tarde = new Promise<null>((listo) => setTimeout(() => listo(null), ESPERA_MAXIMA_MS));
      const r = await Promise.race([consulta, tarde]);
      if (r && !r.error && r.data) {
        if (r.data.activo === false) return { destino: DESTINO_DESCONOCIDO, cuenta: false };
        if (destinoValido(r.data.destino)) return { destino: r.data.destino, cuenta: true };
      }
    } catch {
      // La base no contestó: se usa el destino de respaldo.
    }
  }
  if (respaldo) return { destino: respaldo, cuenta: true };
  return { destino: DESTINO_DESCONOCIDO, cuenta: false };
}

function redirigir(destino: string, telefono?: string) {
  const res = NextResponse.redirect(destino, 302);
  res.headers.set("Cache-Control", "no-store, max-age=0");
  res.headers.set("X-Robots-Tag", "noindex");
  if (telefono) {
    res.cookies.set(COOKIE_TELEFONO, telefono, {
      maxAge: DOS_ANIOS,
      path: "/q",
      httpOnly: true,
      secure: true,
      sameSite: "lax",
    });
  }
  return res;
}

export async function GET(request: NextRequest, { params }: Contexto) {
  const codigo = (await params).codigo.toLowerCase();
  const { destino, cuenta } = await buscarDestino(codigo);

  const ua = request.headers.get("user-agent") ?? "";
  if (!cuenta || esRobot(ua)) return redirigir(destino);

  const guardado = request.cookies.get(COOKIE_TELEFONO)?.value;
  const telefono = telefonoValido(guardado) ? guardado : crypto.randomUUID();
  const prueba = request.nextUrl.searchParams.get("prueba") === "1";

  // El iPhone pide la página dos veces casi juntas: anotarEscaneo cuenta una sola.
  after(async () => {
    const { error } = await anotarEscaneo(supabaseAdmin, {
      codigo,
      telefono,
      dispositivo: dispositivoDe(ua),
      prueba,
    });
    if (error) console.error("qr: no se anotó el escaneo", codigo, error.message);
  });

  return redirigir(destino, telefono);
}

// Revisores de enlaces: redirigen igual, sin contar.
export async function HEAD(_request: NextRequest, { params }: Contexto) {
  const codigo = (await params).codigo.toLowerCase();
  const { destino } = await buscarDestino(codigo);
  return redirigir(destino);
}
