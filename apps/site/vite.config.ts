import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
// The deck pages scripts/build-decks.mjs wrote, built beside the home page.
import decks from "./decks/pages.json";

export default defineConfig({
  plugins: [react()],
  build: { rollupOptions: { input: ["index.html", ...decks], output: { manualChunks: { three: ["three"] } } } },
});
