import { createHash, timingSafeEqual } from "node:crypto";

/**
 * Autenticación provisional de la Fase 1: un único token de desarrollo en
 * TAPSHIP_DEV_TOKEN. Si la variable falta o es corta, se rechaza todo.
 */
export function checkDevToken(req: Request, devToken: string | undefined): boolean {
  if (!devToken || devToken.length < 32) return false;
  const header = req.headers.get("authorization") ?? "";
  const match = /^Bearer (.+)$/.exec(header);
  if (!match?.[1]) return false;
  // Se comparan los hashes para que la comparación dure lo mismo sea cual sea la longitud.
  const a = createHash("sha256").update(match[1]).digest();
  const b = createHash("sha256").update(devToken).digest();
  return timingSafeEqual(a, b);
}
