// Neon Vim Ultimate · acoplar ventanas junto a la terminal (navegador, teléfono).
// Lo comparten lib/neon-web.mjs y lib/neon-mobile.mjs. Sin dependencias: solo Node.
//
// Una terminal no puede incrustar un navegador ni un emulador gráfico (Wave lo hace porque
// es una app Electron). Neon hace lo equivalente con ventanas reales: las abre pegadas a un
// costado de la pantalla y achica la terminal para que el código quede al lado, como el
// simulador acoplado de VS Code.
//   Windows  user32 vía lib/neon-dock.ps1 (sin permisos especiales)
//   macOS    flags de Chromium, AppleScript del navegador o System Events (Accesibilidad)
//   Linux    X11 con xdotool/wmctrl · Hyprland, sway, i3, niri... colocan la ventana solos
import { spawn, spawnSync } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, realpathSync, rmSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { delimiter, dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

export const WIN = process.platform === "win32";
export const MAC = process.platform === "darwin";
export const LINUX = !WIN && !MAC;
export const HOME = homedir();
export const LIB = dirname(fileURLToPath(import.meta.url));
export const SETTINGS_PATH = process.env.NEON_SETTINGS || join(HOME, ".config", "neon", "settings.json");
export const STATE_DIR =
  process.env.NEON_STATE_DIR ||
  (WIN
    ? join(process.env.LOCALAPPDATA || join(HOME, "AppData", "Local"), "neon", "state")
    : join(process.env.XDG_STATE_HOME || join(HOME, ".local", "state"), "neon"));

const tty = process.stdout.isTTY && !process.env.NO_COLOR;
const paint = (n) => (s) => (tty ? `\x1b[${n}m${s}\x1b[0m` : String(s));
export const color = { cyan: paint(36), green: paint(32), yellow: paint(33), red: paint(31), dim: paint(2), bold: paint(1) };
export const ACCESS_HINT =
  "macOS: dale permiso de Accesibilidad a tu terminal (Ajustes del Sistema → Privacidad y seguridad → Accesibilidad) para acoplar ventanas";

/** ¿El módulo es el script que se ejecutó (y no un import)? Resuelve symlinks/junctions. */
export function isMain(metaUrl) {
  if (!process.argv[1]) return false;
  try {
    const a = realpathSync(process.argv[1]);
    const b = realpathSync(fileURLToPath(metaUrl));
    return WIN ? a.toLowerCase() === b.toLowerCase() : a === b;
  } catch {
    return false;
  }
}

// ── ajustes y estado ──────────────────────────────────────────────────────
export function readJson(path, fallback = {}) {
  try {
    return JSON.parse(readFileSync(path, "utf8").replace(/^﻿/, ""));
  } catch {
    return fallback;
  }
}

export function writeJson(path, data) {
  mkdirSync(dirname(path), { recursive: true });
  writeFileSync(path, JSON.stringify(data, null, 2) + "\n");
}

/** Sección de ~/.config/neon/settings.json mezclada con sus valores por defecto */
export function settings(section, defaults) {
  const all = readJson(SETTINGS_PATH, {});
  const own = all && typeof all[section] === "object" && all[section] ? all[section] : {};
  return { ...defaults, ...own };
}

export function saveSetting(section, key, value) {
  const all = existsSync(SETTINGS_PATH) ? readJson(SETTINGS_PATH, null) : {};
  // un settings.json con errores no se pisa: se perderían perfiles y ajustes
  if (!all || typeof all !== "object" || Array.isArray(all)) {
    throw new Error(`${SETTINGS_PATH} no es JSON válido: corrígelo (neon settings) y vuelve a intentar`);
  }
  const own = typeof all[section] === "object" && all[section] ? all[section] : {};
  all[section] = { ...own, [key]: value };
  writeJson(SETTINGS_PATH, all);
}

export const state = {
  read: (name) => readJson(join(STATE_DIR, `${name}.json`), null),
  write: (name, data) => writeJson(join(STATE_DIR, `${name}.json`), data),
  clear: (name) => rmSync(join(STATE_DIR, `${name}.json`), { force: true }),
};

// ── procesos ──────────────────────────────────────────────────────────────
/** ~ y %VAR% (Windows) */
export function expand(p) {
  if (!p) return p;
  return p
    .replace(/^~(?=$|[\\/])/, HOME)
    .replace(/%([^%]+)%/g, (m, v) => process.env[v] ?? process.env[v.toUpperCase()] ?? m);
}

export function which(bin) {
  if (!bin) return null;
  if (/[\\/]/.test(bin)) return existsSync(bin) ? bin : null;
  const exts = WIN && !/\.[a-z0-9]+$/i.test(bin) ? (process.env.PATHEXT || ".EXE;.CMD;.BAT;.COM").split(";") : [""];
  for (const dir of (process.env.PATH || "").split(delimiter)) {
    if (!dir) continue;
    for (const ext of exts) {
      const p = join(dir, bin + ext.toLowerCase());
      if (existsSync(p)) return p;
    }
  }
  return null;
}

// Node no ejecuta .cmd/.bat sin shell (flutter.bat, shims de npm): pasan por cmd.exe
export function viaCmd(cmd, args) {
  if (!WIN || !/\.(cmd|bat)$/i.test(cmd)) return null;
  return [process.env.ComSpec || "cmd.exe", ["/d", "/s", "/c", `"${[cmd, ...args].map(winQuote).join(" ")}"`]];
}

export function run(cmd, args = [], opts = {}) {
  const shim = viaCmd(cmd, args);
  const [c, a, extra] = shim ? [shim[0], shim[1], { windowsVerbatimArguments: true }] : [cmd, args, {}];
  const r = spawnSync(c, a, { encoding: "utf8", windowsHide: true, timeout: 30000, ...extra, ...opts });
  return {
    code: r.status ?? (r.error ? -1 : 0),
    stdout: (r.stdout || "").trim(),
    stderr: (r.stderr || (r.error ? r.error.message : "")).trim(),
  };
}

/** Lanza un programa gráfico que sobrevive a este proceso */
export function detach(cmd, args = [], opts = {}) {
  const shim = viaCmd(cmd, args);
  const [c, a, extra] = shim ? [shim[0], shim[1], { windowsVerbatimArguments: true }] : [cmd, args, {}];
  const child = spawn(c, a, { detached: true, stdio: "ignore", windowsHide: Boolean(shim), ...extra, ...opts });
  child.on("error", (e) => console.error(color.red(`No pude abrir ${cmd}: ${e.message}`)));
  child.unref();
  return child;
}

/** Corre un comando en esta terminal (hereda stdin/stdout) y devuelve su código */
export function foreground(cmd, args = [], opts = {}) {
  const shim = viaCmd(cmd, args);
  const [c, a, extra] = shim ? [shim[0], shim[1], { windowsVerbatimArguments: true }] : [cmd, args, {}];
  const r = spawnSync(c, a, { stdio: "inherit", ...extra, ...opts });
  return r.status ?? 1;
}

/** Comillas de línea de comandos de Windows (reglas de CommandLineToArgvW) */
export function winQuote(arg) {
  if (arg === "") return '""';
  if (!/[\s"]/.test(arg)) return arg;
  let out = '"';
  let slashes = 0;
  for (const ch of arg) {
    if (ch === "\\") {
      slashes++;
      continue;
    }
    if (ch === '"') {
      out += "\\".repeat(slashes * 2 + 1) + '"';
    } else {
      out += "\\".repeat(slashes) + ch;
    }
    slashes = 0;
  }
  return out + "\\".repeat(slashes * 2) + '"';
}

export const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const clamp = (n, lo, hi) => Math.min(Math.max(n, lo), hi);

// ── geometría ─────────────────────────────────────────────────────────────
/**
 * Divide el área de trabajo: `dock` para la ventana nueva, `rest` para la terminal.
 * aspect = alto/ancho (un teléfono ronda 2.1): el ancho sale del alto disponible.
 */
export function layout(work, side = "right", percent = 40, aspect = 0) {
  const [x, y, w, h] = work;
  let dw = aspect > 0 ? Math.round(h / aspect) : Math.round((w * clamp(percent, 10, 90)) / 100);
  dw = clamp(dw, Math.min(240, w), w);
  if (side === "full") return { dock: [x, y, w, h], rest: null };
  if (side === "left") return { dock: [x, y, dw, h], rest: [x + dw, y, w - dw, h] };
  return { dock: [x + w - dw, y, dw, h], rest: [x, y, w - dw, h] };
}

// ── Windows ───────────────────────────────────────────────────────────────
function ps(args) {
  const script = join(LIB, "neon-dock.ps1");
  const r = run("powershell.exe", ["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", script, ...args], {
    timeout: 90000,
  });
  const last = r.stdout.split(/\r?\n/).filter(Boolean).pop() || "";
  try {
    return JSON.parse(last);
  } catch {
    return { placed: false, error: (r.stderr || r.stdout || `powershell salió con ${r.code}`).slice(0, 400) };
  }
}

function dockWindows(o, side, percent) {
  const args = ["-Action", o.launch === false ? "place" : "launch", "-Side", side, "-Percent", String(percent)];
  if (o.aspect) args.push("-Aspect", String(o.aspect));
  if (o.launch !== false) {
    args.push("-Exe", o.exe);
    const list = typeof o.args === "function" ? o.args(null) : o.args || [];
    if (list.length) args.push("-ArgB64", Buffer.from(list.map(winQuote).join(" "), "utf8").toString("base64"));
  }
  if (o.procs?.length) args.push("-Process", o.procs.join(","));
  // La terminal es la ventana con el foco; NEON_DOCK_TERMINAL fija otra (pruebas, scripts)
  if (process.env.NEON_DOCK_TERMINAL) args.push("-Terminal", process.env.NEON_DOCK_TERMINAL);
  if (o.tile) args.push("-Tile");
  if (o.topMost) args.push("-TopMost");
  if (o.timeout) args.push("-Timeout", String(o.timeout));
  return ps(args);
}

// ── macOS ─────────────────────────────────────────────────────────────────
function osa(script, argv = [], lang) {
  const args = lang ? ["-l", lang, "-e", script] : ["-e", script];
  return run("osascript", [...args, ...argv], { timeout: 20000 });
}

/** Bundle id de la app con el foco (la terminal, si se llama antes de abrir nada) */
export function macFrontBundle() {
  const front = run("lsappinfo", ["front"]).stdout;
  if (front) {
    const m = run("lsappinfo", ["info", "-only", "bundleid", front]).stdout.match(/"CFBundleIdentifier"="([^"]+)"/);
    if (m) return m[1];
  }
  const r = osa("id of app (path to frontmost application as text)");
  return r.code === 0 ? r.stdout : null;
}

/** Área visible de la pantalla principal (sin barra de menú ni Dock), origen arriba-izquierda */
export function macWorkArea() {
  const js = `ObjC.import("AppKit");
const v = $.NSScreen.mainScreen.visibleFrame;
const top = $.NSScreen.screens.objectAtIndex(0).frame.size.height;
JSON.stringify([v.origin.x, top - (v.origin.y + v.size.height), v.size.width, v.size.height].map(Math.round));`;
  const r = osa(js, [], "JavaScript");
  try {
    return JSON.parse(r.stdout);
  } catch {
    return [0, 25, 1440, 875];
  }
}

// System Events necesita permiso de Accesibilidad para leer o mover ventanas de otra app.
// "set" espera a que la app tenga más de `minCount` ventanas (la nueva queda como window 1).
const MAC_WINDOW = `on run argv
  set bid to item 1 of argv
  set mode to item 2 of argv
  set tries to (item 3 of argv) as integer
  set minCount to (item 4 of argv) as integer
  repeat tries times
    tell application "System Events"
      set ps to (application processes whose bundle identifier is bid)
      if (count of ps) > 0 then
        set p to item 1 of ps
        if mode is "count" then return (count of windows of p) as text
        if (count of windows of p) > minCount then
          tell window 1 of p
            if mode is "get" then
              set {px, py} to position
              set {sw, sh} to size
              return (px as text) & "," & (py as text) & "," & (sw as text) & "," & (sh as text)
            end if
            set position to {(item 5 of argv) as integer, (item 6 of argv) as integer}
            set size to {(item 7 of argv) as integer, (item 8 of argv) as integer}
          end tell
          return "ok"
        end if
      else if mode is "count" then
        return "0"
      end if
    end tell
    delay 0.15
  end repeat
  return "timeout"
end run`;

/** Lee (rect = null) o fija la posición/tamaño de la ventana de enfrente de una app */
export function macWindow(bundle, rect, tries = 60, minCount = 0) {
  const r = osa(MAC_WINDOW, [bundle, rect ? "set" : "get", String(tries), String(minCount), ...(rect || [0, 0, 0, 0]).map(String)]);
  if (!rect) return /^-?\d+,/.test(r.stdout) ? r.stdout.split(",").map(Number) : null;
  return r.stdout === "ok";
}

export function macWindowCount(bundle) {
  return Number(osa(MAC_WINDOW, [bundle, "count", "1", "0", "0", "0", "0", "0"]).stdout) || 0;
}

function dockMac(o, side, percent) {
  const terminal = macFrontBundle();
  const work = macWorkArea();
  const { dock, rest } = layout(work, side, percent, o.aspect);
  const terminalRect = o.tile && terminal ? macWindow(terminal, null, 1) : null;
  const before = o.bundle && !o.selfPlaced && !o.place && !o.anyWindow ? macWindowCount(o.bundle) : 0;
  let child = null;
  if (o.launch !== false) {
    const list = typeof o.args === "function" ? o.args(dock) : o.args || [];
    if (o.open) detach("open", [...o.open, ...(list.length ? ["--args", ...list] : [])]);
    else child = detach(o.exe, list);
  }
  let placed = Boolean(o.selfPlaced);
  if (!placed && o.place) placed = o.place(dock) === true; // AppleScript propio (Safari, Chrome...)
  if (!placed && o.bundle) placed = macWindow(o.bundle, dock, 80, before);
  const tiled = Boolean(o.tile && rest && terminal && terminal !== o.bundle && macWindow(terminal, rest, 3));
  return {
    placed,
    pid: child?.pid,
    rect: dock,
    terminal,
    terminalRect,
    tiled,
    hint: placed && (tiled || !o.tile) ? undefined : ACCESS_HINT,
  };
}

// ── Linux ─────────────────────────────────────────────────────────────────
export function linuxSession() {
  if (process.env.HYPRLAND_INSTANCE_SIGNATURE) return "hyprland";
  if (process.env.NIRI_SOCKET) return "niri";
  if (process.env.SWAYSOCK) return "sway";
  if (process.env.I3SOCK || /i3/i.test(process.env.XDG_CURRENT_DESKTOP || "")) return "i3";
  if (/bspwm|awesome|qtile|dwm|river|xmonad|herbstluft/i.test(process.env.XDG_CURRENT_DESKTOP || process.env.DESKTOP_SESSION || ""))
    return "tiling";
  if (process.env.XDG_SESSION_TYPE === "wayland" || (process.env.WAYLAND_DISPLAY && !process.env.DISPLAY)) return "wayland";
  return process.env.DISPLAY ? "x11" : "none";
}

function xGeometry(id) {
  const r = run("xdotool", ["getwindowgeometry", "--shell", id]);
  const get = (k) => Number((r.stdout.match(new RegExp(`^${k}=(-?\\d+)`, "m")) || [])[1]);
  return r.code === 0 ? [get("X"), get("Y"), get("WIDTH"), get("HEIGHT")] : null;
}

/** Área de trabajo del monitor donde está la terminal (intersección monitor ∩ _NET_WORKAREA) */
function xWorkArea(terminal) {
  let work = null;
  const wa = run("xprop", ["-root", "_NET_WORKAREA"]).stdout.match(/=\s*(-?\d+),\s*(-?\d+),\s*(\d+),\s*(\d+)/);
  if (wa) work = wa.slice(1, 5).map(Number);
  const g = terminal ? xGeometry(terminal) : null;
  const mons = [...run("xrandr", ["--listactivemonitors"]).stdout.matchAll(/(\d+)\/\d+x(\d+)\/\d+\+(-?\d+)\+(-?\d+)/g)].map(
    (m) => [Number(m[3]), Number(m[4]), Number(m[1]), Number(m[2])]
  );
  let mon = mons[0];
  if (g) {
    const cx = g[0] + g[2] / 2;
    const cy = g[1] + g[3] / 2;
    mon = mons.find(([x, y, w, h]) => cx >= x && cx < x + w && cy >= y && cy < y + h) || mon;
  }
  if (!mon) {
    const d = run("xdotool", ["getdisplaygeometry"]).stdout.split(/\s+/).map(Number);
    mon = [0, 0, d[0] || 1920, d[1] || 1080];
  }
  if (!work) return mon;
  const x = Math.max(mon[0], work[0]);
  const y = Math.max(mon[1], work[1]);
  const r = Math.min(mon[0] + mon[2], work[0] + work[2]);
  const b = Math.min(mon[1] + mon[3], work[1] + work[3]);
  return r - x > 200 && b - y > 200 ? [x, y, r - x, b - y] : mon;
}

function xWindows(classes) {
  if (!classes?.length) return [];
  const r = run("xdotool", ["search", "--onlyvisible", "--class", classes.join("|")]);
  return r.code === 0 ? r.stdout.split(/\s+/).filter(Boolean) : [];
}

function xPlace(id, [x, y, w, h]) {
  if (which("wmctrl")) run("wmctrl", ["-i", "-r", id, "-b", "remove,maximized_vert,maximized_horz,fullscreen"]);
  run("xdotool", ["windowsize", id, String(w), String(h), "windowmove", id, String(x), String(y)]);
}

async function dockLinux(o, side, percent) {
  const session = linuxSession();
  const list = (rect) => (typeof o.args === "function" ? o.args(rect) : o.args || []);
  // Los WM en mosaico ponen la ventana nueva al lado de la que tiene el foco: eso ya es acoplar
  if (["hyprland", "niri", "sway", "i3", "tiling"].includes(session)) {
    if (session === "sway") run("swaymsg", ["split", "h"]);
    if (session === "i3") run("i3-msg", ["split", "h"]);
    const child = o.launch !== false ? detach(o.exe, list(null)) : null;
    return { placed: true, method: session, pid: child?.pid };
  }
  if (session !== "x11" || !which("xdotool")) {
    const child = o.launch !== false ? detach(o.exe, list(null)) : null;
    return {
      placed: false,
      pid: child?.pid,
      method: session,
      hint:
        session === "wayland"
          ? "En GNOME/KDE con Wayland las apps no pueden mover ventanas: acóplala con Super+→"
          : "Instala xdotool (y wmctrl) para acoplar ventanas en X11",
    };
  }
  const terminal = run("xdotool", ["getactivewindow"]).stdout || null;
  const terminalRect = terminal ? xGeometry(terminal) : null;
  const { dock, rest } = layout(xWorkArea(terminal), side, percent, o.aspect);
  const before = new Set(xWindows(o.classes));
  const child = o.launch !== false ? detach(o.exe, list(dock)) : null;
  let id = null;
  for (let i = 0; i < (o.timeout || 25) * 5 && !id; i++) {
    await sleep(200);
    id = xWindows(o.classes).find((w) => !before.has(w)) || null;
  }
  if (id) xPlace(id, dock);
  const tiled = Boolean(o.tile && rest && terminal && id !== terminal);
  if (tiled) xPlace(terminal, rest);
  if (terminal) run("xdotool", ["windowactivate", terminal]);
  return { placed: Boolean(id), pid: child?.pid, window: id, rect: dock, terminal, terminalRect, tiled };
}

// ── API ───────────────────────────────────────────────────────────────────
/**
 * Abre (opcional) y acopla una ventana junto a la terminal.
 * @param {object} o
 * @param {string} [o.exe]                 ejecutable a lanzar
 * @param {string[]|(rect)=>string[]} [o.args]  argumentos; como función recibe el rect (macOS/Linux)
 * @param {string[]} [o.open]              macOS: argumentos de `open` (p. ej. ["-na", "/Applications/X.app"])
 * @param {string[]} [o.procs]             Windows: nombres de proceso de la ventana nueva
 * @param {string[]} [o.classes]           X11: clases de ventana (WM_CLASS)
 * @param {string} [o.bundle]              macOS: bundle id de la ventana a mover
 * @param {(rect)=>boolean} [o.place]      macOS: colocador propio (AppleScript de la app)
 * @param {boolean} [o.selfPlaced]         macOS: la app ya se coloca sola (flags de Chromium)
 * @param {"right"|"left"|"full"} [o.side]
 * @param {number} [o.percent]             ancho en % del monitor
 * @param {number} [o.aspect]              alto/ancho: ancho según el alto (teléfonos)
 * @param {boolean} [o.tile]               achicar la terminal al espacio que queda
 * @param {boolean} [o.topMost]            siempre visible (Windows)
 * @param {boolean} [o.launch=true]        false: solo acoplar una ventana que abrió otro
 */
export async function dock(o) {
  const side = ["left", "right", "full"].includes(o.side) ? o.side : "right";
  const percent = clamp(Number(o.percent) || 40, 15, 85);
  try {
    if (WIN) return dockWindows(o, side, percent);
    if (MAC) return dockMac(o, side, percent);
    return await dockLinux(o, side, percent);
  } catch (e) {
    return { placed: false, error: e.message };
  }
}

/** Devuelve la terminal a su tamaño y cierra la ventana acoplada (si se indica) */
export function undock(saved, { closeWindow = true } = {}) {
  if (!saved) return false;
  if (WIN) {
    const owner = (pid) => (pid ? ["-OwnerPid", String(pid)] : []);
    if (closeWindow && saved.hwnd) ps(["-Action", "close", "-Hwnd", String(saved.hwnd), ...owner(saved.pid)]);
    if (saved.tiled && saved.terminal) {
      const args = ["-Action", "restore", "-Hwnd", String(saved.terminal), ...owner(saved.terminalPid)];
      if (saved.terminalMax) args.push("-Max");
      else if (saved.terminalRect) args.push("-Rect", saved.terminalRect.join(","));
      ps(args);
    }
    return true;
  }
  if (MAC) {
    if (saved.tiled && saved.terminal && saved.terminalRect) macWindow(saved.terminal, saved.terminalRect, 3);
    return true;
  }
  if (closeWindow && saved.window) run("xdotool", ["windowclose", saved.window]);
  if (saved.tiled && saved.terminal && saved.terminalRect) xPlace(saved.terminal, saved.terminalRect);
  return true;
}
