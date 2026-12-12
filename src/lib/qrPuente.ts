import { createHash, timingSafeEqual } from "node:crypto";

// Puente con la app de RH (bfm-rrhh → Regalos → "¿Se usan los calendarios?").
//
//   navegador de RH ──su sesión──▶ función de RH ──QR_PUENTE_SECRETO──▶ /api/qr de esta app
//
// La contraseña vive solo en Vercel (en los dos proyectos) y nunca llega a un navegador.
// Se compara con sha256 + timingSafeEqual para no dar pistas por el tiempo de respuesta.

const LARGO_MINIMO = 32;

export function secretoDelPuente(): string {
  return (process.env.QR_PUENTE_SECRETO ?? "").trim();
}

export function puenteConfigurado(secreto = secretoDelPuente()): boolean {
  return secreto.length >= LARGO_MINIMO;
}

// "Bearer <contraseña>" → true solo si es la del puente.
export function puenteAutorizado(header: string | null, secreto = secretoDelPuente()): boolean {
  if (!puenteConfigurado(secreto)) return false;
  const llega = /^Bearer\s+(\S+)$/i.exec((header ?? "").trim())?.[1];
  if (!llega) return false;
  const a = createHash("sha256").update(llega).digest();
  const b = createHash("sha256").update(secreto).digest();
  return timingSafeEqual(a, b);
}
