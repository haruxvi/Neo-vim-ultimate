#!/usr/bin/env node
// Neon Vim Ultimate · navegador a elección acoplado junto a la terminal (estilo Wave).
//
//   neon web [url|puerto|archivo|búsqueda] [opciones]
//     -b, --browser <id>    brave, chrome, chromium, edge, vivaldi, opera, operagx, arc, thorium,
//                           firefox, firefox-dev, librewolf, zen, floorp, waterfox, mullvad, tor,
//                           safari, orion, carbonyl, browsh, w3m, lynx, system
//     --side right|left|full · --width <%> · --no-tile · --tab (sin acoplar)
//     --private · --tor (Brave) · --app (sin barra) · --devtools · --profile neon|default
//     --list [--json]       navegadores instalados          --servers [--json]  dev servers
//     --pick                elegir dev server o escribir URL --choose            elegir navegador
//     --default <id>        guarda tu navegador preferido   --close              cerrar y restaurar
//     --dry-run             muestra el plan (JSON) sin abrir nada
//
// Ajustes en ~/.config/neon/settings.json → "browser": { default, side, width, tile, profile, search }
import { spawnSync } from "node:child_process";
import { closeSync, existsSync, openSync, readFileSync, readlinkSync } from "node:fs";
import net from "node:net";
import { basename, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { createInterface } from "node:readline/promises";
import {
  WIN,
  MAC,
  LINUX,
  HOME,
  STATE_DIR,
  color,
  settings,
  saveSetting,
  state,
  expand,
  which,
  run,
  detach,
  dock,
  undock,
  isMain,
} from "./neon-dock.mjs";

export const DEFAULTS = {
  default: "auto", // id del catálogo, "auto" (el del sistema) o "system"
  side: "right",
  width: 40, // % de la pantalla
  tile: true, // achica la terminal para que el código quede al lado
  profile: "neon", // Chromium: perfil de desarrollo aislado (se acopla perfecto); "default": tu perfil
  app: false, // Chromium: ventana sin pestañas ni barra
  search: "https://duckduckgo.com/?q=%s",
  ports: [],
};

const PF = "%ProgramFiles%";
const PF86 = "%ProgramFiles(x86)%";
const LAD = "%LOCALAPPDATA%";
const SCOOP = "~/scoop/apps";

// family: chromium | gecko | webkit | term
export const CATALOG = [
  { id: "brave", name: "Brave", family: "chromium", priv: "--incognito", procs: ["brave"], cls: ["brave"],
    win: [`${PF}/BraveSoftware/Brave-Browser/Application/brave.exe`, `${PF86}/BraveSoftware/Brave-Browser/Application/brave.exe`, `${LAD}/BraveSoftware/Brave-Browser/Application/brave.exe`],
    mac: ["Brave Browser.app"], linux: ["brave-browser", "brave", "brave-browser-stable"], flatpak: "com.brave.Browser", snap: "brave" },
  { id: "chrome", name: "Google Chrome", family: "chromium", priv: "--incognito", procs: ["chrome"], cls: ["google-chrome"],
    win: [`${PF}/Google/Chrome/Application/chrome.exe`, `${PF86}/Google/Chrome/Application/chrome.exe`, `${LAD}/Google/Chrome/Application/chrome.exe`],
    mac: ["Google Chrome.app"], linux: ["google-chrome", "google-chrome-stable"], flatpak: "com.google.Chrome" },
  { id: "chromium", name: "Chromium", family: "chromium", priv: "--incognito", procs: ["chrome", "chromium"], cls: ["chromium"],
    win: [`${LAD}/Chromium/Application/chrome.exe`, `${SCOOP}/chromium/current/chrome.exe`, `${SCOOP}/ungoogled-chromium/current/chrome.exe`],
    mac: ["Chromium.app"], linux: ["chromium", "chromium-browser", "ungoogled-chromium"], flatpak: "org.chromium.Chromium", snap: "chromium" },
  { id: "edge", name: "Microsoft Edge", family: "chromium", priv: "--inprivate", procs: ["msedge"], cls: ["microsoft-edge"],
    win: [`${PF86}/Microsoft/Edge/Application/msedge.exe`, `${PF}/Microsoft/Edge/Application/msedge.exe`],
    mac: ["Microsoft Edge.app"], linux: ["microsoft-edge", "microsoft-edge-stable"], flatpak: "com.microsoft.Edge" },
  { id: "vivaldi", name: "Vivaldi", family: "chromium", priv: "--incognito", procs: ["vivaldi"], cls: ["vivaldi"],
    win: [`${LAD}/Vivaldi/Application/vivaldi.exe`, `${PF}/Vivaldi/Application/vivaldi.exe`, `${SCOOP}/vivaldi/current/Application/vivaldi.exe`],
    mac: ["Vivaldi.app"], linux: ["vivaldi", "vivaldi-stable"], flatpak: "com.vivaldi.Vivaldi" },
  { id: "opera", name: "Opera", family: "chromium", priv: "--private", procs: ["opera"], cls: ["opera"],
    win: [`${LAD}/Programs/Opera/opera.exe`, `${PF}/Opera/opera.exe`],
    mac: ["Opera.app"], linux: ["opera"], flatpak: "com.opera.Opera", snap: "opera" },
  { id: "operagx", name: "Opera GX", family: "chromium", priv: "--private", procs: ["opera"], cls: ["opera"],
    win: [`${LAD}/Programs/Opera GX/opera.exe`], mac: ["Opera GX.app"] },
  { id: "arc", name: "Arc", family: "chromium", procs: ["arc"], mac: ["Arc.app"] },
  { id: "thorium", name: "Thorium", family: "chromium", priv: "--incognito", procs: ["thorium"], cls: ["thorium"],
    win: [`${LAD}/Thorium/Application/thorium.exe`, `${PF}/Thorium/Application/thorium.exe`], mac: ["Thorium.app"], linux: ["thorium-browser"] },
  { id: "firefox", name: "Firefox", family: "gecko", priv: "-private-window", procs: ["firefox"], cls: ["firefox", "navigator"],
    win: [`${PF}/Mozilla Firefox/firefox.exe`, `${PF86}/Mozilla Firefox/firefox.exe`, `${LAD}/Mozilla Firefox/firefox.exe`, `${SCOOP}/firefox/current/firefox.exe`],
    mac: ["Firefox.app"], linux: ["firefox", "firefox-esr"], flatpak: "org.mozilla.firefox", snap: "firefox" },
  { id: "firefox-dev", name: "Firefox Developer Edition", family: "gecko", priv: "-private-window", procs: ["firefox"], cls: ["firefox"],
    win: [`${PF}/Firefox Developer Edition/firefox.exe`, `${SCOOP}/firefox-developer/current/firefox.exe`],
    mac: ["Firefox Developer Edition.app"], linux: ["firefox-developer-edition"] },
  { id: "librewolf", name: "LibreWolf", family: "gecko", priv: "-private-window", procs: ["librewolf"], cls: ["librewolf"],
    win: [`${PF}/LibreWolf/librewolf.exe`, `${SCOOP}/librewolf/current/librewolf.exe`],
    mac: ["LibreWolf.app"], linux: ["librewolf"], flatpak: "io.gitlab.librewolf-community" },
  { id: "zen", name: "Zen", family: "gecko", priv: "-private-window", procs: ["zen"], cls: ["zen"],
    win: [`${PF}/Zen Browser/zen.exe`, `${SCOOP}/zen-browser/current/zen.exe`],
    mac: ["Zen.app", "Zen Browser.app"], linux: ["zen-browser", "zen"], flatpak: "app.zen_browser.zen" },
  { id: "floorp", name: "Floorp", family: "gecko", priv: "-private-window", procs: ["floorp"], cls: ["floorp"],
    win: [`${PF}/Ablaze Floorp/floorp.exe`, `${PF}/Floorp/floorp.exe`], mac: ["Floorp.app"], linux: ["floorp"], flatpak: "one.ablaze.floorp" },
  { id: "waterfox", name: "Waterfox", family: "gecko", priv: "-private-window", procs: ["waterfox"], cls: ["waterfox"],
    win: [`${PF}/Waterfox/waterfox.exe`], mac: ["Waterfox.app"], linux: ["waterfox"], flatpak: "net.waterfox.waterfox" },
  { id: "mullvad", name: "Mullvad Browser", family: "gecko", procs: ["mullvadbrowser"], cls: ["mullvad"], alwaysPrivate: true,
    win: [`${LAD}/Mullvad/MullvadBrowser/Release/mullvadbrowser.exe`, `${PF}/Mullvad Browser/Browser/mullvadbrowser.exe`, `${SCOOP}/mullvad-browser/current/mullvadbrowser.exe`],
    mac: ["Mullvad Browser.app"], linux: ["mullvad-browser", "~/mullvad-browser/Browser/start-mullvad-browser"], flatpak: "net.mullvad.MullvadBrowser" },
  { id: "tor", name: "Tor Browser", family: "gecko", procs: ["firefox", "tor browser"], cls: ["tor browser"], alwaysPrivate: true, noLocalhost: true,
    win: ["~/Desktop/Tor Browser/Browser/firefox.exe", "~/OneDrive/Desktop/Tor Browser/Browser/firefox.exe", "~/OneDrive/Escritorio/Tor Browser/Browser/firefox.exe", "~/Escritorio/Tor Browser/Browser/firefox.exe", `${PF}/Tor Browser/Browser/firefox.exe`, `${SCOOP}/tor-browser/current/Browser/firefox.exe`],
    mac: ["Tor Browser.app"],
    linux: ["torbrowser-launcher", "~/.local/share/torbrowser/tbb/x86_64/tor-browser/Browser/start-tor-browser", "~/tor-browser/Browser/start-tor-browser", "/opt/tor-browser/Browser/start-tor-browser"],
    flatpak: "org.torproject.torbrowser-launcher" },
  { id: "safari", name: "Safari", family: "webkit", mac: ["Safari.app"] },
  { id: "orion", name: "Orion", family: "webkit", mac: ["Orion.app"] },
  { id: "carbonyl", name: "Carbonyl (Chromium en la terminal)", family: "term", bin: "carbonyl", cmd: (u) => ["carbonyl", u] },
  { id: "browsh", name: "Browsh (Firefox en la terminal)", family: "term", bin: "browsh", cmd: (u) => ["browsh", "--startup-url", u] },
  { id: "w3m", name: "w3m (texto)", family: "term", bin: "w3m", cmd: (u) => ["w3m", u] },
  { id: "lynx", name: "Lynx (texto)", family: "term", bin: "lynx", cmd: (u) => ["lynx", u] },
];

const AUTO_ORDER = ["brave", "chrome", "edge", "vivaldi", "chromium", "thorium", "opera", "arc", "firefox", "librewolf", "zen", "floorp", "waterfox", "safari", "orion", "mullvad", "tor"];

// ── detección ─────────────────────────────────────────────────────────────
function macApp(names) {
  for (const dir of ["/Applications", join(HOME, "Applications"), "/System/Applications", "/Applications/Setapp"]) {
    for (const n of names) {
      const app = join(dir, n);
      if (existsSync(app)) {
        const plist = join(app, "Contents", "Info.plist");
        const read = (key) => run("plutil", ["-extract", key, "raw", "-o", "-", plist]).stdout;
        const exe = read("CFBundleExecutable");
        return { app, bundle: read("CFBundleIdentifier"), exe: exe ? join(app, "Contents", "MacOS", exe) : null };
      }
    }
  }
  return null;
}

function flatpakBin(id) {
  for (const dir of ["/var/lib/flatpak/exports/bin", join(HOME, ".local/share/flatpak/exports/bin")]) {
    if (existsSync(join(dir, id))) return join(dir, id);
  }
  return null;
}

let registryCache;
/** Navegadores registrados en Windows (HKLM/HKCU\SOFTWARE\Clients\StartMenuInternet) */
function windowsRegistered() {
  if (registryCache) return registryCache;
  registryCache = [];
  for (const hive of ["HKCU", "HKLM"]) {
    const r = run("reg", ["query", `${hive}\\SOFTWARE\\Clients\\StartMenuInternet`, "/s"]);
    const lines = r.stdout.split(/\r?\n/);
    for (let i = 0; i < lines.length; i++) {
      if (!/\\shell\\open\\command$/i.test(lines[i].trim())) continue;
      const m = (lines[i + 1] || "").match(/REG_(?:EXPAND_)?SZ\s+"?([^"]+\.exe)"?/i);
      if (m) registryCache.push(expand(m[1]));
    }
  }
  return registryCache;
}

function findWindows(b) {
  for (const p of b.win || []) {
    const full = expand(p).replace(/\//g, "\\");
    if (existsSync(full)) return full;
  }
  const exeName = (b.win?.[0] || "").split("/").pop()?.toLowerCase();
  // Varios navegadores comparten ejecutable (chrome.exe, firefox.exe, opera.exe): se
  // distinguen por la carpeta
  const must = { chrome: /google/i, chromium: /chromium/i, operagx: /opera gx/i, "firefox-dev": /developer/i, tor: /tor browser/i };
  const mustNot = { opera: /opera gx/i, firefox: /developer|tor browser/i };
  return (
    windowsRegistered().find((p) => {
      if (!exeName || basename(p).toLowerCase() !== exeName) return false;
      if (must[b.id] && !must[b.id].test(p)) return false;
      return !(mustNot[b.id] && mustNot[b.id].test(p));
    }) || null
  );
}

/** Navegadores instalados en este equipo, en el orden del catálogo */
export function detect() {
  const found = [];
  for (const b of CATALOG) {
    let hit = null;
    if (b.family === "term") {
      const exe = which(b.bin);
      if (exe) hit = { exe };
    } else if (WIN) {
      const exe = findWindows(b);
      if (exe) hit = { exe };
    } else if (MAC) {
      hit = b.mac ? macApp(b.mac) : null;
    } else {
      for (const p of b.linux || []) {
        const exe = p.includes("/") ? (existsSync(expand(p)) ? expand(p) : null) : which(p);
        if (exe) {
          hit = { exe };
          break;
        }
      }
      if (!hit && b.flatpak && flatpakBin(b.flatpak)) hit = { exe: "flatpak", pre: ["run", b.flatpak], flatpak: b.flatpak };
      if (!hit && b.snap && existsSync(`/snap/bin/${b.snap}`)) hit = { exe: `/snap/bin/${b.snap}` };
    }
    if (hit) found.push({ ...b, ...hit });
  }
  return found;
}

/** id del navegador predeterminado del sistema (si es uno del catálogo) */
export function systemDefault(installed) {
  if (WIN) {
    const r = run("reg", ["query", "HKCU\\Software\\Microsoft\\Windows\\Shell\\Associations\\UrlAssociations\\https\\UserChoice", "/v", "ProgId"]);
    const prog = (r.stdout.match(/ProgId\s+REG_SZ\s+(\S+)/i) || [])[1] || "";
    // El ProgId engaña (Zen se registra como "FirefoxURL-..."): se mira el ejecutable real
    const cmd = run("reg", ["query", `HKCR\\${prog}\\shell\\open\\command`, "/ve"]).stdout;
    const exe = (cmd.match(/REG_(?:EXPAND_)?SZ\s+"?([^"]+?\.exe)/i) || [])[1];
    if (prog && exe) {
      const hit = (installed || detect()).find((b) => b.exe && b.exe.toLowerCase() === expand(exe).toLowerCase());
      if (hit) return hit.id;
    }
    const map = [[/^Brave/i, "brave"], [/^ChromeHTML/i, "chrome"], [/^Chromium/i, "chromium"], [/^MSEdge/i, "edge"], [/^Vivaldi/i, "vivaldi"],
      [/^Opera ?GX/i, "operagx"], [/^Opera/i, "opera"], [/^Thorium/i, "thorium"], [/^Firefox/i, "firefox"], [/^LibreWolf/i, "librewolf"],
      [/^Zen/i, "zen"], [/^Floorp/i, "floorp"], [/^Waterfox/i, "waterfox"], [/^Mullvad/i, "mullvad"]];
    return (map.find(([re]) => re.test(prog)) || [])[1] || null;
  }
  if (MAC) {
    const plist = join(HOME, "Library/Preferences/com.apple.LaunchServices/com.apple.launchservices.secure.plist");
    const r = run("plutil", ["-convert", "json", "-o", "-", plist]);
    try {
      const h = JSON.parse(r.stdout).LSHandlers.find((x) => x.LSHandlerURLScheme === "https");
      const bundle = (h?.LSHandlerRoleAll || "").toLowerCase();
      return (installed || detect()).find((b) => b.bundle && b.bundle.toLowerCase() === bundle)?.id || (bundle ? null : "safari");
    } catch {
      return "safari";
    }
  }
  const desktop = run("xdg-settings", ["get", "default-web-browser"]).stdout.toLowerCase();
  const map = [["brave", "brave"], ["google-chrome", "chrome"], ["chromium", "chromium"], ["microsoft-edge", "edge"], ["vivaldi", "vivaldi"],
    ["opera", "opera"], ["thorium", "thorium"], ["librewolf", "librewolf"], ["zen", "zen"], ["floorp", "floorp"], ["waterfox", "waterfox"],
    ["mullvad", "mullvad"], ["torbrowser", "tor"], ["firefox", "firefox"]];
  return (map.find(([k]) => desktop.includes(k)) || [])[1] || null;
}

/** Elige el navegador: el pedido, el de los ajustes, el del sistema o el primero instalado */
export function pick(id, installed = detect()) {
  let want = (id || settings("browser", DEFAULTS).default || "auto").toLowerCase();
  const byId = (x) => installed.find((b) => b.id === x);
  if (want !== "auto" && want !== "system") {
    const alias = { "google-chrome": "chrome", msedge: "edge", ff: "firefox", lw: "librewolf", "tor-browser": "tor", "mullvad-browser": "mullvad", gx: "operagx" };
    const b = byId(alias[want] || want);
    if (b) return b;
    const known = CATALOG.find((x) => x.id === (alias[want] || want));
    const msg = known ? `${known.name} no está instalado en este equipo` : `Navegador desconocido: ${want} (mira neon web --list)`;
    if (id) throw new Error(msg);
    console.error(color.yellow(`${msg}: uso el del sistema (cámbialo con neon web --default <id>)`));
    want = "auto";
  }
  const sys = systemDefault(installed);
  if (want === "system") return byId(sys) || { id: "system", name: "Predeterminado del sistema", family: "system" };
  return byId(sys) || AUTO_ORDER.map(byId).find(Boolean) || { id: "system", name: "Predeterminado del sistema", family: "system" };
}

// ── URLs y dev servers ────────────────────────────────────────────────────
export function resolveTarget(input, search = DEFAULTS.search) {
  const s = String(input ?? "").trim();
  if (!s) return null;
  if (/^\d{2,5}$/.test(s)) return `http://localhost:${s}`;
  if (/^:\d{2,5}(\/.*)?$/.test(s)) return `http://localhost${s}`;
  if (/^(localhost|127\.0\.0\.1|0\.0\.0\.0|\[::1\])(:\d+)?(\/\S*)?$/i.test(s)) return `http://${s.replace(/^0\.0\.0\.0/, "localhost")}`;
  if (/^[a-z][a-z0-9+.-]*:\/\//i.test(s) || /^(about|chrome|edge|brave|vivaldi|opera|view-source|data|mailto):/i.test(s)) return s;
  // archivo o carpeta local (las rutas de Windows suelen tener espacios: "Neon vim ultimate")
  const path = expand(s);
  if (existsSync(path)) return pathToFileURL(resolve(path)).href;
  if (/^[\w-]+(\.[\w-]+)+(:\d+)?([/?#]\S*)?$/.test(s)) return `https://${s}`;
  return search.replace("%s", encodeURIComponent(s));
}

export const DEV_PORTS = [3000, 3001, 3002, 3333, 4000, 4173, 4200, 4321, 4280, 5000, 5001, 5173, 5174, 5500, 6006, 7860, 8000, 8080, 8081, 8100, 8501, 8787, 8888, 9000, 19006, 1313];

function probe(port, host) {
  return new Promise((done) => {
    const sock = net.connect({ port, host });
    const end = (ok) => {
      sock.destroy();
      done(ok);
    };
    sock.setTimeout(350, () => end(false));
    sock.once("connect", () => end(true));
    sock.once("error", () => end(false));
  });
}

/** Servidores de desarrollo escuchando en localhost, con el <title> de la página */
export async function devServers(extra = []) {
  const ports = [...new Set([...DEV_PORTS, ...extra.map(Number).filter(Boolean)])];
  const open = await Promise.all(ports.map(async (p) => ((await probe(p, "127.0.0.1")) || (await probe(p, "::1")) ? p : null)));
  return Promise.all(
    open.filter(Boolean).map(async (port) => {
      const url = `http://localhost:${port}`;
      let title = "";
      let server = "";
      try {
        const res = await fetch(url, { signal: AbortSignal.timeout(1500), redirect: "follow" });
        server = res.headers.get("x-powered-by") || res.headers.get("server") || "";
        if ((res.headers.get("content-type") || "").includes("html")) {
          const html = (await res.text()).slice(0, 20000);
          title = (html.match(/<title[^>]*>([^<]*)<\/title>/i) || [])[1]?.trim() || "";
        }
      } catch {
        // no es HTTP o tarda: igual se lista
      }
      return { port, url, title, server };
    })
  );
}

// ── apertura ──────────────────────────────────────────────────────────────
function profileDir(b) {
  return join(STATE_DIR, "browser-profiles", b.id);
}

/** ¿Ya corre la instancia de Chromium con el perfil de Neon? (entonces solo se abre una pestaña) */
function profileRunning(dir) {
  if (WIN) {
    const lock = join(dir, "lockfile");
    if (!existsSync(lock)) return false;
    try {
      closeSync(openSync(lock, "r+"));
      return false;
    } catch {
      return true; // Chromium lo mantiene abierto en exclusiva
    }
  }
  try {
    const pid = Number(readlinkSync(join(dir, "SingletonLock")).split("-").pop());
    process.kill(pid, 0);
    return true;
  } catch {
    return false;
  }
}

function withPre(b, args) {
  return [...(b.pre || []), ...args];
}

/** Plan de apertura acoplada (lo que recibe dock()) */
export function plan(b, url, o) {
  const prof = o.profile === "default" ? null : profileDir(b);
  if (b.family === "chromium") {
    const base = [];
    if (prof) base.push(`--user-data-dir=${prof}`, "--no-first-run", "--no-default-browser-check");
    if (prof && LINUX) base.push("--class=neon-web");
    if (o.private && b.priv) base.push(b.priv);
    if (o.tor && b.id === "brave") base.push("--tor");
    if (o.devtools) base.push("--auto-open-devtools-for-tabs");
    const target = o.app ? [`--app=${url}`] : ["--new-window", url];
    const args = (rect) => {
      const geo = rect && !WIN ? [`--window-position=${rect[0]},${rect[1]}`, `--window-size=${rect[2]},${rect[3]}`] : [];
      return withPre(b, [...base, ...geo, ...target]);
    };
    if (MAC) {
      if (prof) return { open: ["-na", b.app], args, selfPlaced: true, profile: prof };
      return { place: chromiumWindow(b.bundle, url), placeOnly: true }; // tu perfil: AppleScript del navegador
    }
    return { exe: b.exe, args, procs: b.procs, classes: prof ? ["neon-web"] : b.cls, profile: prof };
  }
  if (b.family === "gecko") {
    const launcher = /start-tor-browser|start-mullvad-browser|torbrowser-launcher/.test(b.exe || "");
    const target = launcher ? [url] : o.private && b.priv && !b.alwaysPrivate ? [b.priv, url] : ["-new-window", url];
    return { exe: b.exe, args: withPre(b, target), procs: b.procs, classes: b.cls, bundle: b.bundle };
  }
  if (b.family === "webkit") {
    if (b.id === "safari") return { place: safariOpen(url), placeOnly: true };
    return { open: ["-a", b.app, url], args: [], bundle: b.bundle };
  }
  return null;
}

// Chromium en macOS (Chrome, Brave, Edge, Vivaldi...) tiene diccionario AppleScript: ventana
// nueva con la URL y posición exacta, solo con el permiso de Automatización (no Accesibilidad)
function chromiumWindow(bundle, url) {
  return ([x, y, w, h]) => {
    const script = `on run argv
  tell application id "${bundle}"
    make new window
    set URL of active tab of front window to (item 1 of argv)
    set bounds of front window to {${x}, ${y}, ${x + w}, ${y + h}}
  end tell
end run`;
    return run("osascript", ["-e", script, url]).code === 0;
  };
}

function safariOpen(url) {
  return ([x, y, w, h]) => {
    const script = `on run argv
  tell application "Safari"
    make new document with properties {URL:(item 1 of argv)}
    set bounds of front window to {${x}, ${y}, ${x + w}, ${y + h}}
  end tell
end run`;
    return run("osascript", ["-e", script, url]).code === 0;
  };
}

/** Abre en una pestaña/ventana normal, sin acoplar */
function openPlain(b, url, o) {
  if (b.family === "system" || !b.exe) {
    if (WIN) return detach("rundll32.exe", ["url.dll,FileProtocolHandler", url]);
    return detach(MAC ? "open" : "xdg-open", [url]);
  }
  if (MAC && b.app) return detach("open", ["-a", b.app, url]);
  const args = b.family === "gecko" ? [o.private && b.priv && !b.alwaysPrivate ? b.priv : "-new-tab", url] : [...(o.private && b.priv ? [b.priv] : []), url];
  return detach(b.exe, withPre(b, args));
}

/** Comando listo para escribir en una shell: cada argumento entre comillas simples */
export function shellLine(argv, pwsh = WIN) {
  const quote = pwsh ? (a) => `'${a.replace(/'/g, "''")}'` : (a) => `'${a.replace(/'/g, `'\\''`)}'`;
  return (pwsh ? "& " : "") + argv.map(quote).join(" ");
}

/** Navegador de terminal: en un panel nuevo de Herdr / tmux / WezTerm / kitty o aquí mismo */
function openInTerminal(b, url, o) {
  const cmd = b.cmd(url);
  const herdr = process.env.HERDR_BIN_PATH || (process.env.HERDR_PANE_ID ? "herdr" : null);
  if (herdr && process.env.HERDR_PANE_ID) {
    const res = run(herdr, ["pane", "split", process.env.HERDR_PANE_ID, "--direction", "right", "--ratio", String((100 - (o.width || 40)) / 100)]);
    const pane = (() => {
      try {
        return JSON.parse(res.stdout)?.result?.pane?.pane_id;
      } catch {
        return null;
      }
    })();
    // herdr escribe el comando en la shell del panel (pwsh en Windows): la URL va entre comillas
    if (pane) return run(herdr, ["pane", "run", pane, shellLine(cmd)]);
  }
  // tmux pasa el comando a /bin/sh: & ; $( ) de la URL quedan inertes entre comillas simples
  if (process.env.TMUX) return run("tmux", ["split-window", "-h", "-l", `${o.width || 40}%`, shellLine(cmd, false)]);
  if (process.env.WEZTERM_PANE) return run("wezterm", ["cli", "split-pane", "--right", "--percent", String(o.width || 40), "--", ...cmd]);
  if (process.env.KITTY_WINDOW_ID) return run("kitty", ["@", "launch", "--location=vsplit", ...cmd]);
  return spawnSync(cmd[0], cmd.slice(1), { stdio: "inherit" });
}

export async function open(input, o = {}) {
  const cfg = settings("browser", DEFAULTS);
  const opts = { ...cfg, ...Object.fromEntries(Object.entries(o).filter(([, v]) => v !== undefined)) };
  const url = resolveTarget(input, cfg.search) || "about:blank";
  const b = pick(opts.browser);
  if (b.noLocalhost && /^https?:\/\/(localhost|127\.|\[::1\])/i.test(url)) {
    console.error(color.yellow(`${b.name} no abre localhost (pasa todo por Tor). Usa otro navegador para tus dev servers.`));
  }
  if (b.family === "term") {
    if (opts.dryRun) return { browser: b.id, url, mode: "terminal", cmd: b.cmd(url) };
    openInTerminal(b, url, opts);
    return { browser: b.id, url, mode: "terminal" };
  }
  const tab = opts.tab || b.family === "system" || opts.side === "none";
  const p = tab ? null : plan(b, url, opts);
  if (opts.dryRun) {
    return {
      browser: b.id,
      name: b.name,
      url,
      mode: p ? "dock" : "tab",
      exe: p?.exe || b.exe || null,
      args: p ? (typeof p.args === "function" ? p.args([0, 0, 800, 600]) : p.args) : null,
      side: opts.side,
      width: opts.width,
      tile: opts.tile,
      profile: p?.profile || null,
    };
  }
  if (!p) {
    openPlain(b, url, opts);
    return { browser: b.id, url, mode: "tab" };
  }
  // Perfil de Neon ya abierto: la URL va como pestaña nueva a la ventana acoplada
  if (p.profile && profileRunning(p.profile)) {
    const args = (typeof p.args === "function" ? p.args(null) : p.args).filter((a) => a !== "--new-window" && !a.startsWith("--app="));
    const withUrl = args.includes(url) ? args : [...args, url];
    if (MAC) detach("open", ["-na", b.app, "--args", ...withUrl]);
    else detach(p.exe, withUrl);
    return { browser: b.id, url, mode: "tab", reused: true };
  }
  const res = await dock({
    exe: p.exe,
    args: p.args,
    open: p.open,
    procs: p.procs,
    classes: p.classes,
    bundle: p.bundle,
    place: p.place,
    selfPlaced: p.selfPlaced,
    launch: !p.placeOnly,
    side: opts.side,
    percent: opts.width,
    tile: opts.tile,
  });
  state.write("web", { browser: b.id, url, profile: p.profile || null, at: Date.now(), ...res });
  return { browser: b.id, url, mode: "dock", ...res };
}

export function close() {
  const saved = state.read("web");
  if (!saved) return false;
  if (saved.profile && !WIN) run("pkill", ["-f", `--user-data-dir=${saved.profile}`]);
  undock(saved, { closeWindow: true });
  state.clear("web");
  return true;
}

// ── interfaz ──────────────────────────────────────────────────────────────
async function choose(items, label, prompt) {
  if (!items.length) return null;
  if (which("fzf") && process.stdin.isTTY) {
    const r = spawnSync("fzf", ["--print-query", "--prompt", prompt, "--height", "40%", "--reverse"], {
      input: items.map(label).join("\n"),
      stdio: ["pipe", "pipe", "inherit"],
      encoding: "utf8",
    });
    const [query, sel] = (r.stdout || "").split(/\r?\n/);
    if (sel) return items[items.map(label).indexOf(sel)] ?? null;
    return query ? { query } : null;
  }
  items.forEach((it, i) => console.log(`  ${color.cyan(String(i + 1).padStart(2))}  ${label(it)}`));
  const rl = createInterface({ input: process.stdin, output: process.stdout });
  const answer = (await rl.question(prompt)).trim();
  rl.close();
  const n = Number(answer);
  if (n >= 1 && n <= items.length) return items[n - 1];
  return answer ? { query: answer } : null;
}

function parse(argv) {
  const o = { _: [] };
  const flags = { "--list": "list", "--json": "json", "--servers": "servers", "--pick": "pick", "--choose": "choose", "--close": "close",
    "--dry-run": "dryRun", "--tab": "tab", "--private": "private", "--tor": "tor", "--app": "app", "--devtools": "devtools",
    "--tile": "tile", "-h": "help", "--help": "help" };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--no-tile") o.tile = false;
    else if (flags[a]) o[flags[a]] = true;
    else if (["-b", "--browser"].includes(a)) o.browser = argv[++i];
    else if (a === "--side") o.side = argv[++i];
    else if (a === "--width") o.width = Number(argv[++i]);
    else if (a === "--profile") o.profile = argv[++i];
    else if (a === "--default") o.setDefault = argv[++i];
    else if (a.startsWith("--browser=")) o.browser = a.slice(10);
    else o._.push(a);
  }
  return o;
}

async function main() {
  const o = parse(process.argv.slice(2));
  const print = (x) => console.log(typeof x === "string" ? x : JSON.stringify(x, null, o.json ? 0 : 2));
  if (o.help) {
    const src = readFileSync(fileURLToPath(import.meta.url), "utf8");
    console.log(src.split("\n").slice(1, 16).map((l) => l.replace(/^\/\/ ?/, "")).join("\n"));
    return;
  }
  if (o.list) {
    const list = detect();
    const def = (() => {
      try {
        return pick(undefined, list).id;
      } catch {
        return null;
      }
    })();
    if (o.json) return print(list.map((b) => ({ id: b.id, name: b.name, family: b.family, path: b.app || b.exe || null, default: b.id === def })));
    if (!list.length) return console.log("No encontré navegadores. Instala uno o usa --browser system.");
    for (const b of list) {
      console.log(`${b.id === def ? color.green("●") : " "} ${color.cyan(b.id.padEnd(12))} ${b.name.padEnd(36)} ${color.dim(b.app || b.exe || "")}`);
    }
    return;
  }
  if (o.setDefault) {
    const id = o.setDefault.toLowerCase();
    if (!["auto", "system"].includes(id)) pick(id); // valida que exista
    saveSetting("browser", "default", id);
    return console.log(`${color.green("✔")} navegador por defecto: ${id}`);
  }
  if (o.close) return console.log(close() ? "Navegador acoplado cerrado" : "No hay navegador acoplado");
  if (o.servers) {
    const list = await devServers(settings("browser", DEFAULTS).ports);
    if (o.json) return print(list);
    if (!list.length) return console.log("No hay servidores de desarrollo escuchando en localhost");
    for (const s of list) console.log(`  ${color.cyan(s.url.padEnd(24))} ${s.title || ""} ${color.dim(s.server)}`);
    return;
  }
  if (o.choose) {
    const list = detect();
    const b = await choose(list, (x) => `${x.id.padEnd(12)} ${x.name}`, "Navegador> ");
    if (!b || b.query) return;
    o.browser = b.id;
  }
  let input = o._.join(" ");
  if (o.pick && !input) {
    const servers = await devServers(settings("browser", DEFAULTS).ports);
    const sel = await choose(servers, (s) => `${s.url}  ${s.title || s.server || ""}`.trim(), "URL, puerto o búsqueda> ");
    if (!sel) return;
    input = sel.query || sel.url;
  }
  if (!input && !o.dryRun) {
    const servers = await devServers(settings("browser", DEFAULTS).ports);
    input = servers[0]?.url || "about:blank";
  }
  const res = await open(input, o);
  if (o.dryRun || o.json) return print(res);
  const where = res.mode === "dock" ? (res.placed ? "acoplado" : "abierto (sin acoplar)") : res.mode === "terminal" ? "en la terminal" : "en una pestaña";
  console.log(`${color.green("✔")} ${res.url} → ${res.browser} ${color.dim(where)}`);
  if (res.hint) console.log(color.yellow(res.hint));
  if (res.error) console.log(color.yellow(res.error));
}

if (isMain(import.meta.url)) {
  main().catch((e) => {
    console.error(color.red(e.message));
    process.exit(1);
  });
}
