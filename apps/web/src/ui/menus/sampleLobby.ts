/** Sample tables for the table browser in development (`?tables`), to see it without a server. */
import type { Lobby } from "../../core/tableBrowser";

export const SAMPLE_LOBBY: Lobby = {
  online: 23,
  tables: [
    { code: "ABC234", kind: "game", host: "Jed", seats: 4, openSeats: 2, bracket: 3, rules: ["extraTurns", "stax"], players: ["Ana"], since: 40, tags: ["casual", "voice"], brackets: [3, 3], commander: "Oloro, Ageless Ascetic" },
    { code: "DEF567", kind: "draft", host: "Maren", seats: 4, openSeats: 3, rules: [], players: [], since: 260 },
    { code: "GHJ892", kind: "game", host: "Wildfire Willa", seats: 2, openSeats: 1, bracket: 2, rules: [], players: [], since: 610, tags: ["precons", "newPlayers"], commander: "Emmara, Soul of the Accord" },
    { code: "KMN345", kind: "game", host: "Theo", seats: 3, openSeats: 1, bracket: 4, rules: ["combos", "theft", "chaos"], players: ["Priya"], since: 1500, tags: ["highPower"], brackets: [4, 5], commander: "Kambal, Consul of Allocation" },
    { code: "PQR678", kind: "draft", host: "Sol", seats: 2, openSeats: 1, rules: ["landDestruction"], players: [], since: 5 },
  ],
};
