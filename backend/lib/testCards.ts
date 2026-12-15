import type { CardOption } from "./types.js";

const APPROVE_REJECT: CardOption[] = [
  { id: "approve", label: "Aprobar" },
  { id: "reject", label: "Rechazar" },
];

/** Las 3 tarjetas de prueba de la Fase 1. */
export const TEST_CARDS: { title: string; body: string; urgency: "baja" | "normal" | "alta"; options: CardOption[] }[] = [
  {
    title: "Hola reloj",
    body: "Primera tarjeta de Tapship. Si lees esto en la muñeca, la Fase 1 funciona.",
    urgency: "normal",
    options: APPROVE_REJECT,
  },
  {
    title: "¿Desplegar la demo?",
    body: "Un agente de prueba pregunta si puede publicar la demo de hoy. Nada se publica de verdad.",
    urgency: "alta",
    options: APPROVE_REJECT,
  },
  {
    title: "Texto largo de prueba",
    body:
      "Esta tarjeta sirve para comprobar cómo se corta el texto en la pantalla redonda de 218 px. " +
      "Tiene casi el máximo de 240 caracteres que permite la tabla cards, con tildes y eñes: " +
      "camión, pingüino, año.",
    urgency: "baja",
    options: APPROVE_REJECT,
  },
];
