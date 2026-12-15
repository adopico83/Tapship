export type CardOption = { id: string; label: string };

export type Card = {
  id: string;
  title: string;
  body: string;
  options: CardOption[];
  urgency: "baja" | "normal" | "alta";
  createdAt: string;
};

export type DecideResult = "ok" | "not_found" | "not_pending" | "invalid_option";

/** Acceso a datos. En producción va contra Supabase; en los tests, en memoria. */
export interface Store {
  /** Tarjetas pendientes y sin caducar, de la más antigua a la más nueva. */
  listPendingCards(limit: number): Promise<{ cards: Card[]; total: number }>;
  /** Guarda la decisión y la apunta en audit_log de forma atómica. */
  decide(cardId: string, optionId: string, actor: string): Promise<DecideResult>;
}
