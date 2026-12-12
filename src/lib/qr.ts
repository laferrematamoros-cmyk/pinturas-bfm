// QR del calendario 2027: reglas de la ruta /q/<codigo>.
//
// El QR impreso lleva a pinturas-bfm.vercel.app/q/<codigo>. La ruta anota el
// escaneo en qr_escaneos y manda a la persona a su destino. Estas funciones no
// tocan la base, para poder probarlas solas.

// Destinos de respaldo: los mismos que traían los QR del diseño. Se usan si la
// base no contesta o si la tabla qr_codigos todavía no existe, para que el QR
// impreso nunca se quede sin funcionar. El destino de la base manda sobre este.
export const DESTINOS_DE_RESPALDO: Record<string, string> = {
  laferre: "https://maps.app.goo.gl/LK6dmazLfywfAEMD9",
  bfm: "https://maps.app.goo.gl/SjjsuHUX2YJooWjs9",
  pinturas: "https://pinturas-bfm.vercel.app/",
};

// A dónde va un código que no existe: la página principal.
export const DESTINO_DESCONOCIDO = "https://pinturas-bfm.vercel.app/";

export const COOKIE_TELEFONO = "bfm_qr";
export const DOS_ANIOS = 60 * 60 * 24 * 365 * 2;

export function codigoValido(codigo: string): boolean {
  return /^[a-z0-9-]{1,40}$/.test(codigo);
}

// Solo https y una dirección que se pueda leer; cualquier otra cosa no sirve
// como destino (evita que un dato raro en la base mande a otro lado).
export function destinoValido(destino: unknown): destino is string {
  if (typeof destino !== "string") return false;
  try {
    return new URL(destino).protocol === "https:";
  } catch {
    return false;
  }
}

// Lo que se puede poner como destino desde RH: https, sin espacios, de largo
// razonable y que no regrese a /q/ de esta misma app (se quedaría dando vueltas).
export function destinoPermitido(destino: unknown): destino is string {
  if (!destinoValido(destino) || destino.length > 500 || /\s/.test(destino)) return false;
  const u = new URL(destino);
  const host = u.hostname.toLowerCase();
  const estaApp = host === "pinturas-bfm.vercel.app" || (host.startsWith("pinturas-bfm") && host.endsWith(".vercel.app"));
  return !(estaApp && /^\/q(\/|$)/i.test(u.pathname));
}

export function dispositivoDe(ua: string): "iphone" | "android" | "otro" {
  if (/iphone|ipad|ipod/i.test(ua)) return "iphone";
  if (/android/i.test(ua)) return "android";
  return "otro";
}

// Robots y vistas previas (WhatsApp, Facebook, buscadores, curl): redirigen
// igual, pero no cuentan como escaneo.
export function esRobot(ua: string): boolean {
  if (!ua.trim()) return true;
  return /bot|crawl|spider|slurp|preview|facebookexternalhit|whatsapp|telegram|discord|curl|wget|python|node-fetch|axios|headless|lighthouse/i.test(ua);
}

export function telefonoValido(valor: string | undefined): valor is string {
  return !!valor && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(valor);
}
