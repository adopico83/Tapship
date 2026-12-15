import { createClient, type SupabaseClient } from "@supabase/supabase-js";
import type { Card, CardOption, DecideResult, Store } from "./types.js";

type CardRow = {
  id: string;
  title: string;
  body: string;
  options: CardOption[];
  urgency: Card["urgency"];
  created_at: string;
};

export function createSupabaseStore(client: SupabaseClient): Store {
  return {
    async listPendingCards(limit) {
      const now = new Date().toISOString();
      const { data, error, count } = await client
        .from("cards")
        .select("id,title,body,options,urgency,created_at", { count: "exact" })
        .eq("status", "pending")
        .or(`expires_at.is.null,expires_at.gt.${now}`)
        .order("created_at", { ascending: true })
        .limit(limit);
      if (error) throw new Error(`cards: ${error.message}`);
      const cards = ((data ?? []) as CardRow[]).map((r) => ({
        id: r.id,
        title: r.title,
        body: r.body,
        options: r.options,
        urgency: r.urgency,
        createdAt: r.created_at,
      }));
      return { cards, total: count ?? cards.length };
    },

    async decide(cardId, optionId, actor) {
      const { data, error } = await client.rpc("decide_card", {
        p_card_id: cardId,
        p_option_id: optionId,
        p_actor: actor,
      });
      if (error) throw new Error(`decide_card: ${error.message}`);
      return (data as { result: DecideResult }).result;
    },
  };
}

let cached: Store | undefined;

/** Cliente de Supabase con la clave de servicio, leído de las variables de entorno. */
export function storeFromEnv(): Store {
  if (cached) return cached;
  const url = process.env.SUPABASE_URL;
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !key) throw new Error("Faltan SUPABASE_URL o SUPABASE_SERVICE_ROLE_KEY");
  cached = createSupabaseStore(
    createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } }),
  );
  return cached;
}

/** Store que solo se conecta a Supabase cuando se usa (después de comprobar el token). */
export const lazyEnvStore: Store = {
  listPendingCards: (limit) => storeFromEnv().listPendingCards(limit),
  decide: (cardId, optionId, actor) => storeFromEnv().decide(cardId, optionId, actor),
};
