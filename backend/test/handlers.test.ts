import { describe, expect, it } from "vitest";
import { getCards, MAX_CARDS, postDecision } from "../lib/handlers.js";
import { createMemoryStore } from "../lib/memoryStore.js";
import { TEST_CARDS } from "../lib/testCards.js";

const TOKEN = "t".repeat(40);
const BASE = "https://tapship.test";

function seed(n = 3) {
  return createMemoryStore(
    Array.from({ length: n }, (_, i) => {
      const tpl = TEST_CARDS[i % TEST_CARDS.length]!;
      return {
        id: `00000000-0000-4000-8000-${String(i).padStart(12, "0")}`,
        ...tpl,
        createdAt: new Date(Date.UTC(2026, 11, 15, 12, i)).toISOString(),
        status: "pending" as const,
      };
    }),
  );
}

const get = (token?: string) =>
  new Request(`${BASE}/api/watch/cards`, { headers: token ? { authorization: `Bearer ${token}` } : {} });

const post = (body: unknown, token: string | undefined = TOKEN) =>
  new Request(`${BASE}/api/watch/decision`, {
    method: "POST",
    headers: { "content-type": "application/json", ...(token ? { authorization: `Bearer ${token}` } : {}) },
    body: typeof body === "string" ? body : JSON.stringify(body),
  });

const ID0 = "00000000-0000-4000-8000-000000000000";

describe("autenticación con token de desarrollo", () => {
  it("rechaza sin token, con token malo o si el servidor no tiene token configurado", async () => {
    const { store } = seed();
    expect((await getCards(get(), { store, devToken: TOKEN })).status).toBe(401);
    expect((await getCards(get("otro"), { store, devToken: TOKEN })).status).toBe(401);
    expect((await getCards(get(TOKEN), { store, devToken: undefined })).status).toBe(401);
    expect((await getCards(get("corto"), { store, devToken: "corto" })).status).toBe(401);
    expect((await postDecision(post({ card_id: ID0, option_id: "approve" }, "otro"), { store, devToken: TOKEN })).status).toBe(401);
  });
});

describe("GET /api/watch/cards", () => {
  it("devuelve las pendientes, la más antigua primero, en formato corto y con números como texto", async () => {
    const { store } = seed();
    const res = await getCards(get(TOKEN), { store, devToken: TOKEN });
    expect(res.status).toBe(200);
    const body = await res.json();
    expect(body.ok).toBe("1");
    expect(body.n).toBe("3");
    expect(body.cards).toHaveLength(3);
    expect(body.cards[0]).toEqual({
      id: ID0,
      t: "Hola reloj",
      b: TEST_CARDS[0]!.body,
      u: "normal",
      o: [
        { id: "approve", l: "Aprobar" },
        { id: "reject", l: "Rechazar" },
      ],
    });
  });

  it(`devuelve como mucho ${MAX_CARDS} tarjetas y la respuesta cabe en 2 KB`, async () => {
    const { store } = seed(12);
    const res = await getCards(get(TOKEN), { store, devToken: TOKEN });
    const text = await res.text();
    const body = JSON.parse(text);
    expect(body.cards).toHaveLength(MAX_CARDS);
    expect(body.n).toBe("12");
    // Limite de diseño para el reloj (docs/limites-del-reloj.md), aun con textos largos
    expect(new TextEncoder().encode(text).length).toBeLessThan(2048);
  });

  it("no enseña tarjetas decididas ni caducadas", async () => {
    const { store, cards } = seed();
    cards.get(ID0)!.status = "decided";
    cards.get("00000000-0000-4000-8000-000000000001")!.expiresAt = "2000-01-01T00:00:00Z";
    const body = await (await getCards(get(TOKEN), { store, devToken: TOKEN })).json();
    expect(body.cards.map((c: { id: string }) => c.id)).toEqual(["00000000-0000-4000-8000-000000000002"]);
  });

  it("si falla la base de datos responde 500 sin detalles internos", async () => {
    const store = {
      listPendingCards: async () => { throw new Error("conexión rechazada en 10.0.0.1"); },
      decide: async () => "ok" as const,
    };
    const res = await getCards(get(TOKEN), { store, devToken: TOKEN });
    expect(res.status).toBe(500);
    expect(await res.text()).not.toContain("10.0.0.1");
  });
});

describe("POST /api/watch/decision", () => {
  it("guarda la decisión, marca la tarjeta y lo apunta en audit_log", async () => {
    const { store, cards, decisions, audit } = seed();
    const res = await postDecision(post({ card_id: ID0, option_id: "approve" }), { store, devToken: TOKEN });
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({ ok: "1", msg: "Guardado" });
    expect(cards.get(ID0)!.status).toBe("decided");
    expect(decisions).toEqual([{ cardId: ID0, optionId: "approve", actor: "dev-token" }]);
    expect(audit).toEqual([
      { actor: "watch", event: "card_decided", cardId: ID0, payload: { option_id: "approve", via: "dev-token" } },
    ]);
  });

  it("no deja decidir dos veces la misma tarjeta (409)", async () => {
    const { store, decisions } = seed();
    await postDecision(post({ card_id: ID0, option_id: "approve" }), { store, devToken: TOKEN });
    const res = await postDecision(post({ card_id: ID0, option_id: "reject" }), { store, devToken: TOKEN });
    expect(res.status).toBe(409);
    expect(decisions).toHaveLength(1);
  });

  it("404 si la tarjeta no existe", async () => {
    const { store } = seed();
    const res = await postDecision(
      post({ card_id: "11111111-1111-4111-8111-111111111111", option_id: "approve" }),
      { store, devToken: TOKEN },
    );
    expect(res.status).toBe(404);
  });

  it("400 si la opción no es de la tarjeta", async () => {
    const { store, audit } = seed();
    const res = await postDecision(post({ card_id: ID0, option_id: "merge" }), { store, devToken: TOKEN });
    expect(res.status).toBe(400);
    expect(audit).toHaveLength(0);
  });

  it.each([
    ["JSON roto", "{no es json"],
    ["sin card_id", { option_id: "approve" }],
    ["card_id que no es uuid", { card_id: "1; drop table cards", option_id: "approve" }],
    ["option_id con caracteres raros", { card_id: ID0, option_id: "Aprobar!" }],
    ["option_id que no es texto", { card_id: ID0, option_id: 1 }],
  ])("400 con %s", async (_name, body) => {
    const { store } = seed();
    expect((await postDecision(post(body), { store, devToken: TOKEN })).status).toBe(400);
  });

  it("413 si el cuerpo es demasiado grande", async () => {
    const { store } = seed();
    const res = await postDecision(post({ card_id: ID0, option_id: "approve", x: "a".repeat(2000) }), {
      store,
      devToken: TOKEN,
    });
    expect(res.status).toBe(413);
  });
});

describe("tarjetas de prueba", () => {
  it("cumplen los límites de la tabla cards (título ≤ 40, texto ≤ 240, 1-4 opciones)", () => {
    expect(TEST_CARDS).toHaveLength(3);
    for (const c of TEST_CARDS) {
      expect(c.title.length).toBeLessThanOrEqual(40);
      expect(c.body.length).toBeLessThanOrEqual(240);
      expect(c.options.length).toBeGreaterThanOrEqual(1);
      expect(c.options.length).toBeLessThanOrEqual(4);
    }
  });
});
