/**
 * Reduce motion (Options, and the system's own setting): idle animation, card tilts, pack tears and reveals step instead
 * of moving. The web's half of iOS PerformanceSettings.reduceMotion; the menus also put `reduce-motion` on <html>.
 */
import { useEffect, useState } from "react";
import { storage } from "./storage";

export const REDUCE_MOTION_KEY = "mm.web.reduceMotion";
const listeners = new Set<() => void>();

const systemReduced = () => typeof matchMedia === "function" && matchMedia("(prefers-reduced-motion: reduce)").matches;

/** "on", "off" or "system" (the default: follow the system). */
export const reduceMotionChoice = (): "on" | "off" | "system" => {
  const value = storage.get(REDUCE_MOTION_KEY);
  return value === "on" || value === "off" ? value : "system";
};
export const reducedMotion = () => { const c = reduceMotionChoice(); return c === "on" || (c === "system" && systemReduced()); };

export function setReduceMotion(choice: "on" | "off" | "system") {
  storage.set(REDUCE_MOTION_KEY, choice);
  apply();
  listeners.forEach((l) => l());
}

function apply() { if (typeof document !== "undefined") document.documentElement.classList.toggle("reduce-motion", reducedMotion()); }
apply();

export function useReducedMotion(): boolean {
  const [value, setValue] = useState(reducedMotion);
  useEffect(() => {
    const update = () => setValue(reducedMotion());
    listeners.add(update);
    const query = typeof matchMedia === "function" ? matchMedia("(prefers-reduced-motion: reduce)") : undefined;
    query?.addEventListener?.("change", update);
    return () => { listeners.delete(update); query?.removeEventListener?.("change", update); };
  }, []);
  return value;
}
