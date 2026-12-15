// GET /api/watch/cards — tarjetas pendientes para el reloj.
import { getCards } from "../../lib/handlers.js";
import { lazyEnvStore } from "../../lib/supabaseStore.js";

export function GET(req: Request): Promise<Response> {
  return getCards(req, { store: lazyEnvStore, devToken: process.env.TAPSHIP_DEV_TOKEN });
}
