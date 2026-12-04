/**
 * The AI players as people (Caleb, 2026-12-03): a name and a face for every AI seat, in the draft, at the table and on the
 * versus screen, instead of a deck name. Their face is their commander's art once they have one, framed in their colour;
 * before that, their initial on it. Same list and order as iOS AIPersonas.swift.
 */
import { mixSeed } from "./draft/packDraft";

export interface AIPersona { id: string; name: string; title: string; color: string }

export const AI_PERSONAS: AIPersona[] = [
  { id: "tobin", name: "Old Tobin", title: "The Innkeeper", color: "#c98b4a" },
  { id: "sable", name: "Sable", title: "The Card Sharp", color: "#7f6bd6" },
  { id: "wick", name: "Wick", title: "The Candlemaker", color: "#e0a03a" },
  { id: "hollis", name: "Hollis", title: "The Ferryman", color: "#4f9bb8" },
  { id: "brannoc", name: "Brannoc", title: "The Smith", color: "#c4553a" },
  { id: "ysolde", name: "Ysolde", title: "The Herbalist", color: "#5aa35e" },
  { id: "pip", name: "Pip", title: "The Pickpocket", color: "#b8b8c8" },
  { id: "corvin", name: "Corvin", title: "The Gravedigger", color: "#8a6f9e" },
  { id: "thessaly", name: "Thessaly", title: "The Cartographer", color: "#d4c27a" },
  { id: "garrow", name: "Garrow", title: "The Hunter", color: "#7a8c4a" },
  { id: "lune", name: "Lune", title: "The Stargazer", color: "#6f8fe0" },
  { id: "marta", name: "Marta", title: "The Brewer", color: "#c97a5a" },
];

/** `count` different personas for a table or a draft, chosen from its seed (the same on every device). */
export function personasFor(seed: number, count: number): AIPersona[] {
  const order = AI_PERSONAS.map((persona, i) => ({ persona, key: mixSeed(seed, i, 0, 9) })).sort((a, b) => a.key - b.key);
  return order.slice(0, Math.min(count, order.length)).map((x) => x.persona);
}

export const personaInitial = (persona: AIPersona) => persona.name.replace(/^Old /, "")[0] ?? "?";
