// Crea las 3 tarjetas de prueba en Supabase.
// Uso (desde backend/):  npm run seed
// Lee SUPABASE_URL y SUPABASE_SERVICE_ROLE_KEY de las variables de entorno o de .env.local.
import { existsSync } from "node:fs";
import { createClient } from "@supabase/supabase-js";
import { TEST_CARDS } from "../lib/testCards.js";

if (existsSync(".env.local")) process.loadEnvFile(".env.local");

const url = process.env.SUPABASE_URL;
const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
if (!url || !key) {
  console.error("Faltan SUPABASE_URL o SUPABASE_SERVICE_ROLE_KEY (mira backend/.env.example).");
  process.exit(1);
}

const supabase = createClient(url, key, { auth: { persistSession: false } });

const { data, error } = await supabase
  .from("cards")
  .insert(TEST_CARDS.map((c) => ({ ...c, source: "test", kind: "question" })))
  .select("id,title");
if (error) {
  console.error("No se pudieron crear las tarjetas:", error.message);
  process.exit(1);
}

const { error: auditError } = await supabase.from("audit_log").insert(
  data.map((c) => ({ actor: "backend", event: "card_created", card_id: c.id, payload: { source: "seed" } })),
);
if (auditError) console.error("Aviso: no se pudo apuntar en audit_log:", auditError.message);

for (const c of data) console.log(`✔ ${c.title}  (${c.id})`);
