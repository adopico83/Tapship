// POST /api/watch/decision — guarda la opción elegida en el reloj.
// Cuerpo: { "card_id": "<uuid>", "option_id": "approve" }
import { postDecision } from "../../lib/handlers.js";
import { lazyEnvStore } from "../../lib/supabaseStore.js";

export function POST(req: Request): Promise<Response> {
  return postDecision(req, { store: lazyEnvStore, devToken: process.env.TAPSHIP_DEV_TOKEN });
}
