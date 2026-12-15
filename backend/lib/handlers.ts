import { checkDevToken } from "./auth.js";
import type { Card, Store } from "./types.js";

/** Máximo de tarjetas por respuesta: el reloj no aguanta respuestas grandes (docs/limites-del-reloj.md). */
export const MAX_CARDS = 5;
/** Tamaño máximo del cuerpo de POST /decision. */
const MAX_BODY_BYTES = 1024;
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const OPTION_RE = /^[a-z0-9_-]{1,32}$/;
/** Quién decide en la Fase 1. En la Fase 2 será el id del reloj emparejado. */
export const DEV_ACTOR = "dev-token";

export type Deps = { store: Store; devToken: string | undefined };

/**
 * Respuesta JSON para el reloj: objeto plano y valores como texto, porque el reloj
 * da errores con números y arrays en algunas versiones (docs/limites-del-reloj.md).
 */
function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" },
  });
}

const unauthorized = () => json(401, { ok: "0", msg: "Token no válido" });

/** Formato corto que entiende el reloj. */
export function toWatchCard(card: Card) {
  return {
    id: card.id,
    t: card.title,
    b: card.body,
    u: card.urgency,
    o: card.options.map((o) => ({ id: o.id, l: o.label })),
  };
}

export async function getCards(req: Request, deps: Deps): Promise<Response> {
  if (!checkDevToken(req, deps.devToken)) return unauthorized();
  try {
    const { cards, total } = await deps.store.listPendingCards(MAX_CARDS);
    return json(200, { ok: "1", n: String(total), cards: cards.map(toWatchCard) });
  } catch (err) {
    console.error("getCards", err instanceof Error ? err.message : err);
    return json(500, { ok: "0", msg: "Error del servidor" });
  }
}

export async function postDecision(req: Request, deps: Deps): Promise<Response> {
  if (!checkDevToken(req, deps.devToken)) return unauthorized();

  let body: unknown;
  try {
    const text = await req.text();
    if (text.length > MAX_BODY_BYTES) return json(413, { ok: "0", msg: "Petición demasiado grande" });
    body = JSON.parse(text);
  } catch {
    return json(400, { ok: "0", msg: "JSON no válido" });
  }

  const cardId = (body as { card_id?: unknown })?.card_id;
  const optionId = (body as { option_id?: unknown })?.option_id;
  if (typeof cardId !== "string" || !UUID_RE.test(cardId)) {
    return json(400, { ok: "0", msg: "card_id no válido" });
  }
  if (typeof optionId !== "string" || !OPTION_RE.test(optionId)) {
    return json(400, { ok: "0", msg: "option_id no válido" });
  }

  try {
    const result = await deps.store.decide(cardId, optionId, DEV_ACTOR);
    switch (result) {
      case "ok":
        return json(200, { ok: "1", msg: "Guardado" });
      case "not_found":
        return json(404, { ok: "0", msg: "La tarjeta no existe" });
      case "not_pending":
        return json(409, { ok: "0", msg: "Ya estaba decidida" });
      case "invalid_option":
        return json(400, { ok: "0", msg: "Opción no válida" });
    }
  } catch (err) {
    console.error("postDecision", err instanceof Error ? err.message : err);
    return json(500, { ok: "0", msg: "Error del servidor" });
  }
}
