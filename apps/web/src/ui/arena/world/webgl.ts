/** Whether this browser can draw the board's three.js layers at all (WebGL 2), asked once. Kept apart from three.js so the
 * menus can ask without loading it. */
let webgl2: boolean | undefined;
export function canDrawWorlds(): boolean {
  if (webgl2 !== undefined) return webgl2;
  try {
    const gl = document.createElement("canvas").getContext("webgl2");
    webgl2 = !!gl;
    gl?.getExtension("WEBGL_lose_context")?.loseContext();
  } catch { webgl2 = false; }
  return webgl2;
}
