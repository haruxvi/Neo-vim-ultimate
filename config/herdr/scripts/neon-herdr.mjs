#!/usr/bin/env node
// Neon Vim Ultimate · acciones para atajos de Herdr (macOS / Linux / Windows).
//   node neon-herdr.mjs <nvim|lazygit|lazysql|lazydocker|files|ide|web|phone>
// Herdr inyecta HERDR_BIN_PATH, HERDR_ACTIVE_PANE_ID y HERDR_ACTIVE_PANE_CWD a los comandos.
import { execFileSync, spawnSync } from "node:child_process";
import { existsSync, realpathSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const WIN = process.platform === "win32";
const HERDR = process.env.HERDR_BIN_PATH || "herdr";
const PANE = process.env.HERDR_ACTIVE_PANE_ID;
const CWD = process.env.HERDR_ACTIVE_PANE_CWD || process.cwd();
const FILES_LABEL = "neon-files";

function herdr(...args) {
  const out = execFileSync(HERDR, args, { encoding: "utf8", windowsHide: true });
  return out.trim() ? JSON.parse(out) : null;
}

function has(bin) {
  const probe = WIN ? spawnSync("where.exe", [bin], { stdio: "ignore" }) : spawnSync("sh", ["-c", `command -v ${bin}`], { stdio: "ignore" });
  return probe.status === 0;
}

function gitRoot(dir) {
  for (let d = dir; ; d = dirname(d)) {
    if (existsSync(join(d, ".git"))) return d;
    if (dirname(d) === d) return dir;
  }
}

// Ejecuta una TUI en el pane temporal que abre Herdr (type = "pane")
function runTui(bin, args = [], cwd = CWD) {
  if (!has(bin)) {
    console.error(`${bin} no está instalado. Ejecuta el instalador de Neon o instálalo a mano.`);
    spawnSync(WIN ? "pause" : "sh", WIN ? [] : ["-c", "read -r _"], { stdio: "inherit", shell: WIN });
    process.exit(1);
  }
  const res = spawnSync(bin, args, { cwd, stdio: "inherit", shell: WIN && !bin.endsWith(".exe") });
  process.exit(res.status ?? 0);
}

function panesInActiveTab() {
  const panes = herdr("pane", "list")?.result?.panes ?? [];
  const active = panes.find((p) => p.pane_id === PANE) || panes.find((p) => p.focused);
  return { panes: panes.filter((p) => !active || p.tab_id === active.tab_id), active };
}

function split(paneId, direction, ratio, cwd) {
  const res = herdr("pane", "split", paneId, "--direction", direction, "--ratio", String(ratio), "--cwd", cwd, "--no-focus");
  return res?.result?.pane?.pane_id;
}

function toggleFiles() {
  const { panes, active } = panesInActiveTab();
  const existing = panes.find((p) => p.label === FILES_LABEL);
  if (existing) {
    herdr("pane", "close", existing.pane_id);
    return;
  }
  if (!active) return;
  const pane = split(active.pane_id, "right", 0.72, CWD);
  if (!pane) return;
  try {
    herdr("pane", "rename", pane, FILES_LABEL);
  } catch {
    // versiones antiguas de herdr sin `pane rename`
  }
  herdr("pane", "run", pane, "yazi");
}

function ideLayout() {
  const { active } = panesInActiveTab();
  if (!active) return;
  const root = gitRoot(CWD);
  const agent = ["claude", "opencode", "codex", "gemini"].find(has);
  // derecha: agente (38%) · abajo-izquierda: shell (25%) · arriba-izquierda: nvim
  const agentPane = split(active.pane_id, "right", 0.62, root);
  const shellPane = split(active.pane_id, "down", 0.75, root);
  if (agentPane && agent) herdr("pane", "run", agentPane, agent);
  if (shellPane) herdr("pane", "run", shellPane, WIN ? "git status" : "git status -sb");
  herdr("pane", "run", active.pane_id, "nvim");
}

// Navegador y teléfono viven en <repo>/lib: esta carpeta de scripts es un enlace a
// <repo>/config/herdr/scripts, así que se sube desde la ruta real.
function neonLib(script) {
  const real = realpathSync(fileURLToPath(import.meta.url));
  return join(dirname(dirname(dirname(dirname(real)))), "lib", script);
}

// Popup interactivo: elegir dev server / URL (web) o emulador (phone) y acoplarlo
function runLib(script, args) {
  const res = spawnSync(process.execPath, [neonLib(script), ...args], { cwd: CWD, stdio: "inherit" });
  process.exit(res.status ?? 0);
}

const action = process.argv[2];
try {
  switch (action) {
    case "web":
      runLib("neon-web.mjs", ["--pick"]);
      break;
    case "phone":
      runLib("neon-mobile.mjs", ["start"]);
      break;
    case "nvim":
      runTui("nvim", [], gitRoot(CWD));
      break;
    case "lazygit":
      runTui("lazygit", [], gitRoot(CWD));
      break;
    case "lazysql":
      runTui("lazysql");
      break;
    case "lazydocker":
      runTui("lazydocker");
      break;
    case "files":
      toggleFiles();
      break;
    case "ide":
      ideLayout();
      break;
    default:
      console.error("uso: neon-herdr.mjs <nvim|lazygit|lazysql|lazydocker|files|ide|web|phone>");
      process.exit(2);
  }
} catch (err) {
  console.error(`neon-herdr: ${err.message}`);
  process.exit(1);
}
