import type { Card, DecideResult, Store } from "./types.js";

type MemCard = Card & { status: "pending" | "decided" | "expired" | "cancelled"; expiresAt?: string };
export type AuditEntry = { actor: string; event: string; cardId: string; payload: Record<string, string> };

/** Store en memoria con las mismas reglas que decide_card() en SQL. Para tests. */
export function createMemoryStore(initial: MemCard[] = []) {
  const cards = new Map(initial.map((c) => [c.id, { ...c }]));
  const decisions: { cardId: string; optionId: string; actor: string }[] = [];
  const audit: AuditEntry[] = [];

  const isPending = (c: MemCard) =>
    c.status === "pending" && (!c.expiresAt || new Date(c.expiresAt) > new Date());

  const store: Store = {
    async listPendingCards(limit) {
      const pending = [...cards.values()]
        .filter(isPending)
        .sort((a, b) => a.createdAt.localeCompare(b.createdAt));
      return { cards: pending.slice(0, limit), total: pending.length };
    },
    async decide(cardId, optionId, actor): Promise<DecideResult> {
      const card = cards.get(cardId);
      if (!card) return "not_found";
      if (!isPending(card)) return "not_pending";
      if (!card.options.some((o) => o.id === optionId)) return "invalid_option";
      decisions.push({ cardId, optionId, actor });
      card.status = "decided";
      audit.push({ actor: "watch", event: "card_decided", cardId, payload: { option_id: optionId, via: actor } });
      return "ok";
    },
  };
  return { store, cards, decisions, audit };
}
