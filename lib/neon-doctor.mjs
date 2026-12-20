#!/usr/bin/env node
// Neon Vim Ultimate · diagnóstico y reparación automática de los problemas comunes.
//   neon doctor            herramientas instaladas y cada problema común: bien, mal y cómo se arregla
//   neon fix               lo arregla solo: muestra cada comando antes de correrlo y pregunta una vez
//   neon fix --dry-run     qué haría, sin tocar nada
//   neon fix font java     solo esos problemas (los nombres salen en neon doctor)
//   --yes sin preguntas · --json salida para :checkhealth neon, los instaladores y las pruebas
// Sin dependencias: solo Node. Lo usan bin/neon, bin/neon.ps1, install.sh/.ps1 y :checkhealth neon.
import { execFile } from "node:child_process";
import { copyFileSync, existsSync, lstatSync, mkdirSync, readFileSync, readdirSync, realpathSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { createInterface } from "node:readline/promises";
import {
  HOME,
  LIB,
  LINUX,
  MAC,
  SETTINGS_PATH,
  WIN,
  color,
  expand,
  foreground,
  isMain,
  linuxSession,
  readJson,
  run,
  viaCmd,
  which,
  writeJson,
} from "./neon-dock.mjs";
import { OPSEC_ENV, OPSEC_STARSHIP, opsecOn } from "./neon-opsec.mjs";

export const NEON_HOME = dirname(LIB);
const env = process.env;
const SAC_EXIT = 4551; // Windows: Smart App Control / Device Guard no dejó correr el programa
/** ¿Windows bloqueó el programa? Un .exe directo ni se crea (libuv lo llama UNKNOWN); un .cmd da 4551;
 *  el shim de Scoop dice "Could not create process" */
const sacBlocked = (r) =>
  WIN &&
  (r.code === SAC_EXIT ||
    /Application Control|Control de aplicaciones|Device Guard|Could not create process/i.test(`${r.stderr}\n${r.stdout}`) ||
    (r.code === -1 && /\bUNKNOWN\b/.test(r.stderr)));
const readText = (p) => {
  try {
    return readFileSync(p, "utf8");
  } catch {
    return "";
  }
};
const list = (dir) => {
  try {
    return readdirSync(dir);
  } catch {
    return [];
  }
};
const tilde = (p) => (p && HOME && p.startsWith(HOME) ? "~" + p.slice(HOME.length) : p);
const WSL = LINUX && /microsoft/i.test(readText("/proc/version"));
const LOCAL = env.LOCALAPPDATA || join(HOME, "AppData", "Local");
const SCOOP = env.SCOOP || join(HOME, "scoop");
const xdg = (name, ...rest) => env[name] || join(HOME, ...rest);
export const PATHS = {
  nvimConfig: WIN ? join(LOCAL, "nvim") : join(xdg("XDG_CONFIG_HOME", ".config"), "nvim"),
  nvimData: WIN ? join(LOCAL, "nvim-data") : join(xdg("XDG_DATA_HOME", ".local", "share"), "nvim"),
  nvimState: WIN ? join(LOCAL, "nvim-data") : join(xdg("XDG_STATE_HOME", ".local", "state"), "nvim"),
  neonData: WIN ? join(LOCAL, "neon") : join(xdg("XDG_DATA_HOME", ".local", "share"), "neon"),
};
const stamp = () => {
  const d = new Date();
  const p = (n) => String(n).padStart(2, "0");
  return `${d.getFullYear()}${p(d.getMonth() + 1)}${p(d.getDate())}-${p(d.getHours())}${p(d.getMinutes())}${p(d.getSeconds())}`;
};

/** KEY=valor por línea (config/privacy.env, opsec.env) */
export function envFile(path) {
  const vars = {};
  for (const line of readText(path).split(/\r?\n/)) {
    const m = line.match(/^([A-Za-z_][A-Za-z0-9_]*)=(.*)$/);
    if (m) vars[m[1]] = m[2];
  }
  return vars;
}
const privacyVars = () => envFile(join(NEON_HOME, "config", "privacy.env"));

// ── settings.json ─────────────────────────────────────────────────────────
export const PROFILES = ["web", "backend", "mobile", "data", "devops", "ai", "extra", "ultimate"];
const DEFAULT_ON = { web: true, backend: true, mobile: true, data: true, devops: true, ai: true, extra: false, ultimate: false };
const ALIAS = { ia: "ai", datos: "data", movil: "mobile", "móvil": "mobile", todo: "ultimate", todos: "ultimate", all: "ultimate", full: "ultimate" };
const BOOL = { true: true, si: true, "sí": true, yes: true, on: true, 1: true, false: false, no: false, off: false, 0: false };

/** Arregla lo típico de un JSON editado a mano: BOM, comentarios, comas de más y comillas simples */
export function repairJson(text) {
  let out = "";
  let quote = null;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (quote) {
      if (c === "\\") {
        const next = text[++i] ?? "";
        out += next === "'" ? "'" : c + next;
      } else if (c === quote) {
        out += '"';
        quote = null;
      } else {
        out += c === '"' ? '\\"' : c === "\n" ? "\\n" : c;
      }
      continue;
    }
    if (c === "\uFEFF") continue;
    if (c === '"' || c === "'") {
      quote = c;
      out += '"';
    } else if (c === "/" && text[i + 1] === "/") {
      while (i < text.length && text[i] !== "\n") i++;
      out += "\n";
    } else if (c === "/" && text[i + 1] === "*") {
      const end = text.indexOf("*/", i + 2);
      i = end < 0 ? text.length : end + 1;
    } else {
      if (c === "}" || c === "]") out = out.replace(/,\s*$/, "");
      out += c;
    }
  }
  return out;
}

function distance(a, b) {
  const row = Array.from({ length: b.length + 1 }, (_, j) => j);
  for (let i = 1; i <= a.length; i++) {
    let prev = row[0];
    row[0] = i;
    for (let j = 1; j <= b.length; j++) {
      const tmp = row[j];
      row[j] = Math.min(row[j] + 1, row[j - 1] + 1, prev + (a[i - 1] === b[j - 1] ? 0 : 1));
      prev = tmp;
    }
  }
  return row[b.length];
}

/** El perfil que quisiste escribir ("backed" → backend), solo si no hay dudas */
function closest(word, options) {
  const max = word.length <= 4 ? 1 : 2;
  let best = null;
  let bestD = max + 1;
  let ties = 0;
  for (const o of options) {
    const d = distance(word, o);
    if (d < bestD) [best, bestD, ties] = [o, d, 0];
    else if (d === bestD) ties++;
  }
  return ties ? null : best;
}

/** Corrige "profiles" en el lugar (tipos, nombres mal escritos, lista en vez de objeto) */
export function normalizeProfiles(data) {
  const changes = [];
  if (Array.isArray(data.profiles)) {
    const names = data.profiles.map((n) => String(n).trim().toLowerCase());
    data.profiles = Object.fromEntries(PROFILES.map((p) => [p, names.includes(p)]));
    changes.push('"profiles" era una lista: ahora es { "perfil": true/false }');
  }
  const p = data.profiles;
  if (!p || typeof p !== "object") return changes;
  for (const key of Object.keys(p)) {
    let value = p[key];
    if (typeof value !== "boolean") {
      const b = BOOL[String(value).trim().toLowerCase()];
      if (b === undefined) continue;
      changes.push(`profiles.${key}: ${JSON.stringify(value)} → ${b}`);
      value = p[key] = b;
    }
    if (PROFILES.includes(key)) continue;
    const lower = key.trim().toLowerCase();
    const name = PROFILES.includes(lower) ? lower : ALIAS[lower] || closest(lower, PROFILES);
    if (!name || name in p) continue;
    delete p[key];
    p[name] = value;
    changes.push(`perfil "${key}" → "${name}"`);
  }
  return changes;
}

function loadSettings() {
  if (!existsSync(SETTINGS_PATH)) return { exists: false, data: {} };
  const text = readText(SETTINGS_PATH);
  try {
    return { exists: true, text, data: JSON.parse(text.replace(/^\uFEFF/, "")) };
  } catch (error) {
    let data = {};
    try {
      data = JSON.parse(repairJson(text));
    } catch {}
    return { exists: true, text, data, error };
  }
}

/** Mismos perfiles que ve Neovim (lua/neon/init.lua) */
function profilesOf(data) {
  const own = data && typeof data.profiles === "object" && !Array.isArray(data.profiles) ? data.profiles : {};
  const p = { ...DEFAULT_ON };
  for (const k of PROFILES) if (typeof own[k] === "boolean") p[k] = own[k];
  if (p.ultimate) for (const k of PROFILES) p[k] = true;
  if (data?.security?.opsec === true) p.ai = false; // OPSEC apaga la IA
  return p;
}

function context() {
  const settings = loadSettings();
  return { settings, profiles: profilesOf(settings.data), opsec: settings.data?.security?.opsec === true };
}

// ── arreglos ──────────────────────────────────────────────────────────────
// Un arreglo: { label, steps?: [{ argv, mayFail?, env?, noStdin? }], run?(), manual?, restart?, thenRepair? }
const auto = (fix) => Boolean(fix && (fix.steps?.length || fix.run));

function scoopFix(label, ...apps) {
  if (!which("scoop")) return { label, manual: "instala Scoop (lo hace install.ps1) y vuelve a correr neon fix" };
  const buckets = [...new Set(apps.filter((a) => a.includes("/")).map((a) => a.split("/")[0]))];
  return {
    label,
    steps: [
      ...buckets.map((b) => ({ argv: ["scoop", "bucket", "add", b], mayFail: true })), // si ya estaba, sale con error
      ...apps.map((a) => ({ argv: ["scoop", existsSync(join(SCOOP, "apps", a.split("/").pop())) ? "update" : "install", a] })),
    ],
  };
}

function brewFix(label, names, cask = false) {
  const pkgs = [].concat(names);
  const argv = ["brew", "install", ...(cask ? ["--cask"] : []), ...pkgs];
  if (!which("brew")) return { label, manual: `instala Homebrew (lo hace install.sh) y corre: ${argv.join(" ")}` };
  return { label, steps: [{ argv }] };
}

/** Paquetes del sistema en Linux (piden tu contraseña de sudo) */
function systemFix(label, pkgs) {
  const mgr = ["apt-get", "dnf", "pacman", "zypper"].find((m) => which(m));
  const root = typeof process.getuid === "function" && process.getuid() === 0;
  const sudo = root ? [] : which("sudo") ? ["sudo"] : null;
  if (!mgr || !sudo) return { label, manual: `instala ${pkgs.join(" ")} con el gestor de paquetes de tu distro` };
  const install = {
    "apt-get": ["install", "-y"],
    dnf: ["install", "-y"],
    pacman: ["-S", "--needed", "--noconfirm"],
    zypper: ["--non-interactive", "install"],
  }[mgr];
  return {
    label,
    steps: [
      ...(mgr === "apt-get" ? [{ argv: [...sudo, "apt-get", "update", "-qq"], mayFail: true }] : []),
      { argv: [...sudo, mgr, ...install, ...pkgs] },
    ],
  };
}

/** PowerShell 7 si está (también la de la Microsoft Store, un alias de 0 bytes que existsSync no ve) */
function pwsh() {
  const found = which("pwsh");
  if (found || !WIN) return found;
  const alias = join(LOCAL, "Microsoft", "WindowsApps", "pwsh.exe");
  try {
    lstatSync(alias);
    return alias;
  } catch {
    return null;
  }
}
const powershell = () => pwsh() || "powershell";

/** Un paso del instalador (install.sh --only / install.ps1 -Only) con tus perfiles actuales */
function installerFix(label, step, ctx) {
  const names = PROFILES.filter((p) => p !== "ultimate" && ctx.profiles[p]);
  const profiles = ctx.profiles.ultimate ? "ultimate" : names.join(",") || "none";
  const argv = WIN
    ? [powershell(), "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", join(NEON_HOME, "install.ps1")]
        .concat(["-Only", step, "-Profiles", profiles, "-Yes"])
    : ["bash", join(NEON_HOME, "install.sh"), "--only", step, "--profiles", profiles, "--yes"];
  return { label, steps: [{ argv }] };
}

/** El bootstrap de Neovim en modo reparación: instala lo que falte sin actualizar plugins */
function repairFix(label = "reparar Neovim: instalar lo que falte sin actualizar plugins") {
  const boot = join(NEON_HOME, "scripts", "nvim-bootstrap.lua").replace(/\\/g, "/");
  return {
    label,
    steps: [
      {
        argv: ["nvim", "--headless", "-c", `lua dofile([[${boot}]])`],
        env: { NEON_SYNC: "1", NEON_BOOTSTRAP_MODE: "repair" },
        noStdin: true, // si un plugin pidiera input, con stdin vacío no se cuelga
      },
    ],
  };
}

function merge(label, ...fixes) {
  const parts = fixes.filter(Boolean);
  const manual = parts
    .map((f) => f.manual)
    .filter(Boolean)
    .join(" · ");
  return { label, steps: parts.flatMap((f) => f.steps || []), manual: manual || undefined };
}

// ── privacidad: lo que no se apaga con una variable de entorno ────────────
function mergeJson(file, patch) {
  const data = existsSync(file) ? JSON.parse(readText(file).replace(/^\uFEFF/, "")) : {};
  const deep = (dst, src) => {
    for (const [k, v] of Object.entries(src)) {
      dst[k] = v && typeof v === "object" && !Array.isArray(v) ? deep(dst[k] && typeof dst[k] === "object" ? dst[k] : {}, v) : v;
    }
    return dst;
  };
  writeJson(file, deep(data, patch));
}

/** Valor de `key` en `[table]` (o en el nivel superior si table es null) de un TOML simple */
function tomlRange(text, table) {
  if (!table) {
    const first = text.search(/^\s*\[/m);
    return [0, first < 0 ? text.length : first];
  }
  const m = new RegExp(`^\\s*\\[${table}\\]\\s*$`, "m").exec(text);
  if (!m) return null;
  const start = m.index + m[0].length;
  const next = text.slice(start).search(/^\s*\[/m);
  return [start, next < 0 ? text.length : start + next];
}
export function tomlGet(text, table, key) {
  const r = tomlRange(text, table);
  const m = r && new RegExp(`^\\s*${key}\\s*=\\s*(.+?)\\s*$`, "m").exec(text.slice(r[0], r[1]));
  return m ? m[1] : undefined;
}
export function tomlSet(text, table, key, value) {
  const line = `${key} = ${value}`;
  const keyRe = new RegExp(`^\\s*${key}\\s*=.*$`, "m");
  const r = tomlRange(text, table);
  if (!r) return `${text.replace(/\s*$/, "")}${text.trim() ? "\n\n" : ""}[${table}]\n${line}\n`;
  const body = text.slice(r[0], r[1]);
  const next = keyRe.test(body) ? body.replace(keyRe, line) : table ? `\n${line}${body}` : `${line}\n${body}`;
  return text.slice(0, r[0]) + next + text.slice(r[1]);
}
function editToml(file, table, key, value) {
  mkdirSync(dirname(file), { recursive: true });
  writeFileSync(file, tomlSet(readText(file), table, key, value));
}

/** Windows: PowerShell lee POWERSHELL_TELEMETRY_OPTOUT antes del perfil, así que van como variables del usuario */
function setUserEnv(vars) {
  const q = (s) => String(s).replace(/'/g, "''");
  const entries = Object.entries(vars);
  const script = entries
    .map(([k, v]) => `Set-ItemProperty -Path 'HKCU:\\Environment' -Name '${q(k)}' -Value '${q(v)}'`)
    .concat(entries.slice(-1).map(([k, v]) => `[Environment]::SetEnvironmentVariable('${q(k)}', '${q(v)}', 'User')`)) // avisa a Windows una vez
    .join("; ");
  const shell = powershell();
  const r = run(shell, ["-NoProfile", "-NonInteractive", "-EncodedCommand", Buffer.from(script, "utf16le").toString("base64")], {
    timeout: 60000,
  });
  return r.code === 0;
}

function privacyItems() {
  const items = [];
  if (WIN) {
    const want = privacyVars();
    const reg = run("reg", ["query", "HKCU\\Environment"]).stdout;
    const missing = Object.keys(want).filter((k) => !new RegExp(`^\\s+${k}\\s+REG_`, "mi").test(reg));
    if (missing.length) {
      items.push({
        name: `Windows (${missing.length} variables del usuario)`,
        run: () => setUserEnv(Object.fromEntries(missing.map((k) => [k, want[k]]))),
      });
    }
  }
  if (which("brew")) {
    const repo = run("brew", ["--repository"]).stdout;
    if (repo && run("git", ["-C", repo, "config", "--get", "homebrew.analyticsdisabled"]).stdout !== "true") {
      items.push({ name: "Homebrew", steps: [{ argv: ["brew", "analytics", "off"] }] });
    }
  }
  if (which("go")) {
    const r = run("go", ["telemetry"]);
    if (r.code === 0 && r.stdout !== "off") items.push({ name: "Go", steps: [{ argv: ["go", "telemetry", "off"] }] });
  }
  if (which("flutter") || which("dart")) {
    // package:unified_analytics guarda la decisión en ~/.dart-tool (en Windows bajo %APPDATA%)
    const base = WIN ? env.APPDATA || join(HOME, "AppData", "Roaming") : HOME;
    const config = join(base, ".dart-tool", "dart-flutter-telemetry.config");
    if (!/^reporting=0/m.test(readText(config))) {
      items.push({
        name: "Flutter/Dart",
        steps: [
          which("flutter") && { argv: ["flutter", "--disable-analytics"], mayFail: true },
          which("dart") && { argv: ["dart", "--disable-analytics"], mayFail: true },
        ].filter(Boolean),
        // en CI (cualquier "bot") los dos ignoran --disable-analytics sin avisar: se deja escrito igual
        run() {
          const text = readText(config);
          if (/^reporting=0/m.test(text)) return;
          mkdirSync(dirname(config), { recursive: true });
          writeFileSync(config, /^reporting=/m.test(text) ? text.replace(/^reporting=.*$/m, "reporting=0") : `${text}reporting=0\n`);
        },
      });
    }
  }
  const gemini = join(HOME, ".gemini", "settings.json");
  if ((which("gemini") || existsSync(dirname(gemini))) && readJson(gemini, {})?.privacy?.usageStatisticsEnabled !== false) {
    items.push({ name: "Gemini CLI", run: () => mergeJson(gemini, { privacy: { usageStatisticsEnabled: false } }) });
  }
  const codex = join(env.CODEX_HOME || join(HOME, ".codex"), "config.toml");
  if ((which("codex") || existsSync(dirname(codex))) && tomlGet(readText(codex), "analytics", "enabled") !== "false") {
    items.push({ name: "Codex", run: () => editToml(codex, "analytics", "enabled", "false") });
  }
  const atuin = join(env.ATUIN_CONFIG_DIR || join(xdg("XDG_CONFIG_HOME", ".config"), "atuin"), "config.toml");
  if (which("atuin") && tomlGet(readText(atuin), null, "update_check") !== "false") {
    items.push({ name: "atuin (chequeo de versión)", run: () => editToml(atuin, null, "update_check", "false") });
  }
  return items;
}

// ── qué se revisa ─────────────────────────────────────────────────────────
const ok = (detail) => ({ status: "ok", detail });
const warn = (detail, fix) => ({ status: "warn", detail, fix });
const fail = (detail, fix) => ({ status: "fail", detail, fix });
const skip = (detail) => ({ status: "skip", detail });

const JAVA_RE = /JAVA_VERSION="25/;
function findJdk25() {
  const homes = [env.JAVA_HOME, join(SCOOP, "apps", "temurin25-jdk", "current")];
  const mise = env.MISE_DATA_DIR || (WIN ? join(LOCAL, "mise") : join(xdg("XDG_DATA_HOME", ".local", "share"), "mise"));
  const miseJava = join(mise, "installs", "java");
  homes.push(...list(miseJava).filter((d) => /^temurin-25/.test(d)).map((d) => join(miseJava, d)));
  const macJvm = "/Library/Java/JavaVirtualMachines";
  homes.push(...list(macJvm).filter((d) => /25/.test(d)).map((d) => join(macJvm, d, "Contents", "Home")));
  homes.push(...list("/usr/lib/jvm").filter((d) => /-25(?:\D|$)/.test(d)).map((d) => join("/usr/lib/jvm", d)));
  return homes.find((h) => h && JAVA_RE.test(readText(join(h, "release"))));
}

function documentsDir() {
  const key = "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\User Shell Folders";
  const m = run("reg", ["query", key, "/v", "Personal"]).stdout.match(/Personal\s+REG_\w+\s+(.+)/);
  return m ? expand(m[1].trim()) : join(HOME, "Documents");
}

const realpath = (p) => {
  try {
    return realpathSync(p);
  } catch {
    return null;
  }
};
const samePath = (a, b) => Boolean(a && b) && (WIN ? a.toLowerCase() === b.toLowerCase() : a === b);

function pythonFix(ctx) {
  const step = installerFix("crear el Python de Neovim y el kernel neon-ds (uv)", "python", ctx);
  if (which("uv")) return { ...step, thenRepair: true };
  return { ...merge(`instalar uv y ${step.label}`, WIN ? scoopFix("", "uv") : brewFix("", "uv"), step), thenRepair: true };
}

export const CHECKS = [
  {
    id: "settings",
    title: "settings.json",
    run(ctx) {
      const s = ctx.settings;
      if (!s.exists) return ok("no existe: Neovim usa los valores por defecto");
      const manual = { label: "corregir settings.json", manual: 'ábrelo con "neon settings" y corrige esa línea' };
      let data;
      const changes = [];
      if (s.error) {
        try {
          data = JSON.parse(repairJson(s.text));
          changes.push("JSON reparado (comas de más, comentarios o comillas simples)");
        } catch {
          return fail(`JSON inválido: ${s.error.message}`, manual);
        }
      } else {
        data = structuredClone(s.data);
      }
      if (!data || typeof data !== "object" || Array.isArray(data)) return fail("debe ser un objeto { ... }", manual);
      changes.push(...normalizeProfiles(data));
      if (!changes.length) return ok(tilde(SETTINGS_PATH));
      return fail(changes.join(" · "), {
        label: "reparar settings.json (queda un respaldo .bak)",
        run() {
          copyFileSync(SETTINGS_PATH, `${SETTINGS_PATH}.bak-${stamp()}`);
          writeJson(SETTINGS_PATH, data);
        },
      });
    },
  },
  {
    id: "links",
    title: "configuración",
    run(ctx) {
      const issues = [];
      const cfg = realpath(PATHS.nvimConfig);
      if (!samePath(cfg, realpath(join(NEON_HOME, "config", "nvim")))) {
        issues.push(cfg ? `${tilde(PATHS.nvimConfig)} es otra config de Neovim` : `falta ${tilde(PATHS.nvimConfig)}`);
      }
      if (WIN) {
        const profile = join(documentsDir(), "PowerShell", "Microsoft.PowerShell_profile.ps1");
        if (!readText(profile).includes("neon-vim-ultimate")) issues.push("tu perfil de PowerShell no carga Neon");
      } else {
        for (const rc of [".zshrc", ".bashrc"]) {
          if (!readText(join(HOME, rc)).includes("neon-vim-ultimate")) issues.push(`~/${rc} no carga Neon`);
        }
      }
      if (which("git") && !run("git", ["config", "--global", "--get-all", "include.path"]).stdout.includes("neon.gitconfig")) {
        issues.push("~/.gitconfig no incluye neon.gitconfig");
      }
      if (!issues.length) return ok(`enlazada a ${tilde(NEON_HOME)}`);
      return fail(issues.join(" · "), installerFix("enlazar las configs (respalda lo que reemplace)", "links", ctx));
    },
  },
  {
    id: "shell",
    title: "shell",
    run(ctx) {
      const want = privacyVars();
      const missing = Object.keys(want).filter((k) => env[k] !== want[k]);
      if (!missing.length) return ok("esta terminal cargó Neon: telemetría de las CLIs apagada");
      const fix = { ...installerFix("conectar Neon a tus shells", "links", ctx), restart: true };
      if (missing.length <= Object.keys(want).length / 2) {
        const names = missing.slice(0, 3).join(", ") + (missing.length > 3 ? ` y ${missing.length - 3} más` : "");
        return warn(`cambiaste ${names} (config/privacy.env)`);
      }
      return fail("esta terminal no cargó Neon (fish, zsh, bash o PowerShell): la telemetría de las CLIs sigue encendida", fix);
    },
  },
  {
    id: "nvim",
    title: "Neovim",
    run() {
      const exe = which("nvim");
      const fix = WIN ? scoopFix("instalar o actualizar Neovim", "neovim") : brewFix("instalar o actualizar Neovim", "neovim");
      if (!exe) return fail("no está instalado", fix);
      const m = run(exe, ["--version"]).stdout.match(/NVIM v(\d+)\.(\d+)\.(\d+)/);
      if (!m) return warn(`no pude leer la versión de ${tilde(exe)}`);
      const [maj, min, patch] = m.slice(1).map(Number);
      if (maj === 0 && (min < 11 || (min === 11 && patch < 2))) {
        return fail(`${maj}.${min}.${patch} es antiguo: LazyVim necesita 0.11.2 o más nuevo (${tilde(exe)})`, fix);
      }
      return ok(`${maj}.${min}.${patch}`);
    },
  },
  {
    id: "tools",
    title: "herramientas",
    run(ctx) {
      const core = ["git", "rg", "fd", "fzf", "lazygit", "starship", "zoxide", "bat", "eza", "delta", "yazi", "uv"];
      if (ctx.profiles.devops) core.push("kubectl", "helm", "k9s");
      if (ctx.profiles.mobile) core.push("adb", "scrcpy"); // neon phone acopla el teléfono con scrcpy
      const missing = core.filter((t) => !which(t));
      if (!missing.length) return ok(`las ${core.length} de tus perfiles`);
      return fail(`faltan ${missing.join(", ")}`, installerFix("instalar lo que falte (Homebrew / Scoop)", "packages", ctx));
    },
  },
  {
    id: "font",
    title: "fuente",
    run(ctx) {
      if (env.SSH_CONNECTION || env.SSH_TTY) return skip("sesión SSH: la fuente va en el equipo desde el que te conectas");
      const re = /^BlexMono.*\.(ttf|otf)$/i;
      const has = (dirs) => dirs.some((d) => list(d).some((f) => re.test(f)));
      let found;
      if (WIN) found = has([join(LOCAL, "Microsoft", "Windows", "Fonts"), join(env.WINDIR || "C:\\Windows", "Fonts")]);
      else if (MAC) found = has([join(HOME, "Library", "Fonts"), "/Library/Fonts"]);
      else if (WSL) {
        const users = list("/mnt/c/Users").map((u) => join("/mnt/c/Users", u, "AppData", "Local", "Microsoft", "Windows", "Fonts"));
        found = has(["/mnt/c/Windows/Fonts", ...users]);
      } else if (which("fc-list")) found = /BlexMono/i.test(run("fc-list", [":", "family"]).stdout);
      else found = has([join(HOME, ".local", "share", "fonts", "NerdFonts")]);
      const own = ["WezTerm", "ghostty"].includes(env.TERM_PROGRAM) || Boolean(env.WT_SESSION);
      const hint = own ? "" : " · si ves cuadrados, elígela en los ajustes de tu terminal";
      if (found) return ok(`BlexMono Nerd Font${hint}`);
      const label = "instalar BlexMono Nerd Font";
      const fix = WIN
        ? scoopFix(label, "nerd-fonts/IBMPlexMono-NF")
        : MAC
          ? brewFix(label, "font-blex-mono-nerd-font", true)
          : WSL
            ? { label, manual: "en PowerShell de Windows: neon fix font (la fuente vive en Windows, no en WSL)" }
            : installerFix(label, "fonts", ctx);
      return fail("BlexMono Nerd Font no está instalada: los íconos se ven como cuadrados", fix);
    },
  },
  {
    id: "treesitter",
    title: "Treesitter",
    run(ctx) {
      const masonBin = join(PATHS.nvimData, "mason", "bin");
      const cli =
        which("tree-sitter") ||
        ["tree-sitter", "tree-sitter.cmd", "tree-sitter.exe"].map((n) => join(masonBin, n)).find((p) => existsSync(p));
      const cc = (WIN ? ["gcc", "clang", "cl", "zig"] : ["cc", "gcc", "clang"]).find((c) => which(c));
      if (cli && cc) return ok(`tree-sitter + ${cc}`);
      const missing = [!cli && "el CLI tree-sitter", !cc && "un compilador de C"].filter(Boolean).join(" y ");
      let fix;
      if (WIN) fix = scoopFix("instalar gcc y tree-sitter", ...[!cc && "gcc", !cli && "tree-sitter"].filter(Boolean));
      else if (MAC) {
        fix = merge(
          "instalar el compilador y tree-sitter",
          !cc && { steps: [{ argv: ["xcode-select", "--install"] }], manual: "acepta el diálogo de macOS" },
          !cli && brewFix("", "tree-sitter-cli")
        );
      } else {
        fix = merge("instalar el compilador y tree-sitter", !cc && installerFix("", "prereqs", ctx), !cli && brewFix("", "tree-sitter-cli"));
      }
      return fail(`falta ${missing}: no se pueden compilar parsers (sin resaltado ni indentación)`, { ...fix, thenRepair: true });
    },
  },
  {
    id: "java",
    title: "Java 25",
    run(ctx) {
      if (!ctx.profiles.backend && !ctx.profiles.mobile) return skip("perfiles backend y mobile apagados");
      const home = findJdk25();
      if (home) return ok(`jdtls corre con ${tilde(home)}`);
      const label = "instalar Temurin 25";
      const fix = WIN
        ? scoopFix(label, "java/temurin25-jdk")
        : merge(label, !which("mise") && brewFix("", "mise"), { steps: [{ argv: ["mise", "use", "-g", "--yes", "java@temurin-25"] }] });
      return fail("jdtls (Java) necesita Java 25 para arrancar; tus proyectos pueden seguir en 17 o 21", fix);
    },
  },
  {
    id: "python",
    title: "Python de Neovim",
    run(ctx) {
      const py = WIN ? join(PATHS.neonData, "venv", "Scripts", "python.exe") : join(PATHS.neonData, "venv", "bin", "python");
      if (!existsSync(py)) return fail("falta (pynvim + Jupyter): molten y los notebooks no funcionan", pythonFix(ctx));
      const r = run(py, ["-c", "import pynvim, jupyter_client"]);
      if (sacBlocked(r)) {
        return fail("Smart App Control bloquea su python.exe (sin firma): se rehace desde un Python firmado", pythonFix(ctx));
      }
      if (r.code !== 0) return fail(`está incompleto: ${r.stderr.split(/\r?\n/).pop()}`, pythonFix(ctx));
      return ok(tilde(py));
    },
  },
  {
    id: "kernel",
    title: "kernel neon-ds",
    run(ctx) {
      if (!ctx.profiles.data) return skip("perfil data apagado");
      const dir =
        env.JUPYTER_DATA_DIR ||
        (WIN
          ? join(env.APPDATA || join(HOME, "AppData", "Roaming"), "jupyter")
          : MAC
            ? join(HOME, "Library", "Jupyter")
            : join(xdg("XDG_DATA_HOME", ".local", "share"), "jupyter"));
      const spec = join(dir, "kernels", "neon-ds", "kernel.json");
      if (!existsSync(spec)) return fail('no está registrado (molten: "No such kernel")', pythonFix(ctx));
      const kernel = readJson(spec, {});
      const py = kernel.argv?.[0];
      if (py && !existsSync(py)) return fail(`apunta a un Python que ya no existe (${tilde(py)})`, pythonFix(ctx));
      if (py && sacBlocked(run(py, ["-c", "pass"]))) {
        return fail("Smart App Control bloquea su python.exe (sin firma): se rehace desde un Python firmado", pythonFix(ctx));
      }
      const startup = kernel.env?.PYTHONSTARTUP;
      if (!startup || !existsSync(startup)) {
        return fail("sin los paneles de Spyder (variables, tablas y gráficos desde que arranca)", pythonFix(ctx));
      }
      return ok("listo para molten y JupyterLab, con los paneles de Spyder");
    },
  },
  {
    id: "flutter",
    title: "Flutter",
    run(ctx) {
      if (!ctx.profiles.mobile) return skip("perfil mobile apagado");
      if (!which("flutter")) {
        const label = "instalar Flutter";
        const fix = WIN ? scoopFix(label, "extras/flutter") : MAC ? brewFix(label, "flutter", true) : installerFix(label, "runtimes", ctx);
        return fail("no está instalado", fix);
      }
      const defaultSdk = WIN ? join(LOCAL, "Android", "Sdk") : MAC ? join(HOME, "Library", "Android", "sdk") : join(HOME, "Android", "Sdk");
      const sdk = [env.ANDROID_HOME, env.ANDROID_SDK_ROOT, defaultSdk].find((d) => d && existsSync(join(d, "platform-tools")));
      if (sdk) return ok(`con el Android SDK de ${tilde(sdk)}`);
      return warn("sin Android SDK: no hay emuladores ni builds de Android", {
        label: "instalar Android Studio",
        manual: "neon install te lo ofrece con el perfil mobile; después corre flutter doctor --android-licenses",
      });
    },
  },
  {
    id: "docker",
    title: "Docker",
    run(ctx) {
      if (!ctx.profiles.devops && !ctx.profiles.backend) return skip("perfiles devops y backend apagados");
      if (!which("docker")) {
        const manual = MAC
          ? "brew install colima docker docker-compose && colima start (o Docker Desktop)"
          : WIN
            ? "winget install Docker.DockerDesktop"
            : "el paquete de tu distro (docker.io en Debian/Ubuntu) o Docker Desktop";
        return warn("no está instalado: los contenedores (;D, lazydocker) lo necesitan", { label: "instalar Docker", manual });
      }
      const r = run("docker", ["info", "--format", "{{.ServerVersion}}"], { timeout: 15000 });
      if (r.code === 0 && r.stdout) return ok(`motor ${r.stdout}`);
      if (MAC && which("colima")) return fail("el motor no está corriendo", { label: "arrancar colima", steps: [{ argv: ["colima", "start"] }] });
      return warn("el motor no está corriendo", { label: "arrancar Docker", manual: WIN || MAC ? "abre Docker Desktop" : "sudo systemctl start docker" });
    },
  },
  {
    id: "clipboard",
    title: "portapapeles",
    run() {
      if (!LINUX) return skip("macOS y Windows lo traen");
      if (WSL && which("win32yank.exe")) return ok("win32yank");
      if (env.WAYLAND_DISPLAY) {
        if (which("wl-copy")) return ok(WSL ? "WSLg (wl-clipboard)" : "wl-clipboard");
        return fail("Wayland sin wl-clipboard: copiar y pegar con el sistema no funciona en Neovim", systemFix("instalar wl-clipboard", ["wl-clipboard"]));
      }
      if (env.DISPLAY) {
        const tool = ["xclip", "xsel"].find((t) => which(t));
        return tool ? ok(tool) : fail("X11 sin xclip: copiar y pegar con el sistema no funciona en Neovim", systemFix("instalar xclip", ["xclip"]));
      }
      if (WSL) {
        return fail("WSL sin WSLg ni win32yank: Neovim no llega al portapapeles de Windows", {
          label: "conectar el portapapeles",
          manual: "actualiza WSL (wsl --update, trae WSLg) o pon win32yank.exe en el PATH",
        });
      }
      return ok(env.SSH_TTY ? "SSH: Neovim copia con OSC 52 si tu terminal lo soporta" : "sin entorno gráfico");
    },
  },
  {
    id: "dock",
    title: "acoplar ventanas",
    run() {
      if (WIN) return ok("Windows no pide permisos");
      if (WSL) return skip("en WSL, neon web y neon phone se usan desde Windows");
      if (MAC) {
        const r = run("osascript", ["-l", "JavaScript", "-e", 'ObjC.import("ApplicationServices"); $.AXIsProcessTrusted()']);
        if (r.stdout === "true") return ok("tu terminal tiene permiso de Accesibilidad");
        if (r.stdout !== "false") return warn("no pude comprobar el permiso de Accesibilidad");
        return fail("tu terminal no tiene permiso de Accesibilidad: el navegador y el teléfono no se acoplan", {
          label: "abrir Ajustes → Privacidad y seguridad → Accesibilidad",
          steps: [{ argv: ["open", "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"] }],
          manual: "activa tu terminal en la lista y vuelve a abrirla",
          restart: true,
        });
      }
      const session = linuxSession();
      if (session === "none") return skip("sin entorno gráfico");
      if (session === "wayland") return ok("Wayland: acopla con Super+←/→ (no deja mover ventanas de otras apps)");
      if (session !== "x11") return ok(`${session} acomoda las ventanas solo`);
      const missing = ["xdotool", "wmctrl"].filter((t) => !which(t));
      if (!missing.length) return ok("X11 con xdotool y wmctrl");
      return fail(`X11 sin ${missing.join(" ni ")}: el navegador y el teléfono no se acoplan`, systemFix(`instalar ${missing.join(" y ")}`, missing));
    },
  },
  {
    id: "sac",
    title: "Smart App Control",
    run() {
      if (!WIN) return skip("solo Windows");
      const key = "HKLM\\SYSTEM\\CurrentControlSet\\Control\\CI\\Policy";
      const state = Number.parseInt((run("reg", ["query", key, "/v", "VerifiedAndReputablePolicyState"]).stdout.match(/0x([0-9a-f]+)/i) || [])[1] ?? "0", 16);
      if (!state) return ok("apagado");
      const mode = state === 2 ? "en evaluación" : "activo";
      const masonBin = join(PATHS.nvimData, "mason", "bin");
      const names = ["wezterm", "lazygit", "lazydocker", "gopls", "goimports", "gofumpt", "tree-sitter", "yazi", "delta", "rg", "fd"];
      const tools = [...names, "jupyter-lab", "vd", "helm", "k9s", "scrcpy", "herdr"].map(
        (name) => [name, which(name) || ["cmd", "exe"].map((e) => join(masonBin, `${name}.${e}`)).find((p) => existsSync(p))]
      );
      tools.push(["Python de Neovim", join(PATHS.neonData, "venv", "Scripts", "python.exe")]);
      tools.push(["Python de neon-ds", join(PATHS.neonData, "ds", "Scripts", "python.exe")]);
      const blocked = tools
        .filter(([, exe]) => exe && existsSync(exe) && sacBlocked(run(exe, ["--version"], { timeout: 15000 })))
        .map(([name]) => name);
      if (!blocked.length) return ok(`${mode}, sin bloquear nada de Neon`);
      // WezTerm no tiene firma: con Smart App Control la terminal de Neon es Windows Terminal
      const terminal = blocked.includes("wezterm") ? "Usa Windows Terminal con el perfil «Neon · PowerShell 7» en vez de WezTerm. " : "";
      return warn(`${mode}: bloquea ${blocked.join(", ")}`, {
        label: "convivir con Smart App Control",
        manual:
          terminal +
          "Si bloquea un Python de Neon, neon fix python lo rehace desde uno firmado. Los formateadores bloqueados se saltan y " +
          "Neon te explica si bloquea un LSP. No admite excepciones por programa: déjalo así o apágalo en Seguridad de Windows → " +
          "Control de aplicaciones (volver a encenderlo puede exigir reinstalar Windows)",
      });
    },
  },
  {
    id: "ai",
    title: "Claude Code",
    run(ctx) {
      if (ctx.opsec) return skip("OPSEC: la IA está apagada");
      if (!ctx.profiles.ai) return skip("perfil ai apagado");
      if (!which("claude")) return fail("no está instalado", installerFix("instalar los agentes de IA", "ai", ctx));
      return ok("si no aparece conectado a Neovim, escribe /ide en Claude y elige Neovim");
    },
  },
  {
    id: "privacy",
    title: "telemetría",
    run() {
      const pending = privacyItems();
      if (!pending.length) return ok("apagada en las herramientas instaladas");
      return fail(`encendida en ${pending.map((i) => i.name).join(", ")}`, {
        label: "apagar telemetría y avisos de versión",
        steps: pending.flatMap((i) => i.steps || []),
        run() {
          let good = true;
          for (const item of pending.filter((i) => i.run)) {
            try {
              if (item.run() === false) throw new Error("no se pudo");
            } catch (e) {
              good = false;
              console.error(color.red(`    ${item.name}: ${e.message}`));
            }
          }
          return good;
        },
      });
    },
  },
  {
    id: "opsec",
    title: "OPSEC",
    run(ctx) {
      if (!ctx.opsec) return skip("apagado (neon opsec on)");
      if (!existsSync(OPSEC_ENV) || !existsSync(OPSEC_STARSHIP)) {
        return fail("settings.json lo pide pero falta ~/.config/neon/opsec.env", {
          label: "regenerar los archivos de OPSEC",
          run: opsecOn,
          restart: true,
        });
      }
      if (env.STARSHIP_CONFIG !== OPSEC_STARSHIP) {
        return fail("esta terminal no cargó opsec.env (git y toolchains sin endurecer)", {
          ...installerFix("conectar Neon a tus shells", "links", ctx),
          restart: true,
        });
      }
      return ok("sin IA ni descargas automáticas; git, toolchains y npm no ejecutan código del proyecto");
    },
  },
  {
    id: "neovim",
    title: "plugins y LSPs",
    run(ctx) {
      if (!which("nvim")) return skip("Neovim no está instalado");
      const data = PATHS.nvimData;
      const issues = [];
      if (!existsSync(join(data, "lazy", "lazy.nvim"))) issues.push("plugins sin instalar");
      const last = readJson(join(PATHS.nvimState, "neon-bootstrap.json"), null);
      if (last) {
        if (last.mason_failed?.length) issues.push(`Mason no instaló ${last.mason_failed.join(", ")}`);
        if (last.treesitter_missing?.length) issues.push(`faltan parsers: ${last.treesitter_missing.join(", ")}`);
      } else if (!list(join(data, "mason", "packages")).length) {
        issues.push("LSPs sin instalar");
      }
      if (ctx.profiles.data && !/MoltenInit/.test(readText(env.NVIM_RPLUGIN_MANIFEST || join(data, "rplugin.vim")))) {
        issues.push("molten sin registrar");
      }
      if (!issues.length) return ok(last?.date ? `al día (última sincronización: ${last.date})` : "instalados");
      return fail(issues.join(" · "), repairFix());
    },
  },
];

function runChecks(ctx, ids = []) {
  return CHECKS.filter((c) => !ids.length || ids.includes(c.id)).map((c) => {
    let result;
    try {
      result = c.run(ctx);
    } catch (e) {
      result = warn(`no pude comprobarlo: ${e.message}`);
    }
    return { id: c.id, title: c.title, ...result };
  });
}

// ── salida ────────────────────────────────────────────────────────────────
const display = (argv) => argv.map((a) => (/[\s"'$&|;<>()[\]]/.test(a) ? `"${a.replace(/"/g, '\\"')}"` : a)).join(" ");
const MARK = { ok: color.green("✔"), warn: color.yellow("!"), fail: color.red("✘"), skip: color.dim("○") };

function publicCheck(c) {
  const fix = c.fix && {
    label: c.fix.label,
    auto: auto(c.fix),
    commands: (c.fix.steps || []).map((s) => display(s.argv)),
    manual: c.fix.manual,
  };
  return { id: c.id, title: c.title, status: c.status, detail: c.detail, fix };
}

function printCheck(c) {
  const detail = c.status === "skip" ? color.dim(c.detail) : c.detail;
  console.log(`  ${MARK[c.status]} ${c.title.padEnd(18)} ${detail}`);
  if (c.status !== "ok" && c.status !== "skip" && c.fix) {
    const how = auto(c.fix) ? `→ neon fix ${c.id}: ${c.fix.label}` : `→ ${c.fix.label}`;
    console.log(color.dim(`      ${how}${c.fix.manual ? ` · ${c.fix.manual}` : ""}`));
  }
}

// Herramientas que lista `neon doctor` (versión de cada una, en paralelo)
const INVENTORY = [
  "nvim", "git", "gh", "herdr", ...(WIN ? ["pwsh", "wezterm"] : ["tmux", "fish", "zsh"]), "starship", "lazygit", "lazydocker",
  "lazysql", "yazi", "rg", "fd", "fzf", "bat", "eza", "zoxide", "delta", "tree-sitter", ...(WIN ? ["gcc"] : []), "node", "npm",
  "uv", WIN ? "python" : "python3", "java", "mvn", "gradle", "go", "cargo", "kotlin", "flutter", "dart", "adb", "scrcpy",
  ...(WIN ? [] : ["swift", "xtool", "usbmuxd"]), "sqlite3", "duckdb", "docker", "kubectl", "helm", "k9s", "claude", "codex",
  "gemini", "opencode", ...(WIN ? [] : ["engram", "gentle-ai"]), "nmap", "trivy", "gitleaks",
]; // prettier-ignore
const VERSION_ARGS = { go: ["version"], kubectl: ["version", "--client"], helm: ["version", "--short"], k9s: ["version", "--short"], kotlin: ["-version"] };

function probe(bin) {
  const exe = bin === "pwsh" ? pwsh() : which(bin);
  if (!exe) return Promise.resolve({ bin, found: false });
  const args = VERSION_ARGS[bin] || ["--version"];
  const shim = viaCmd(exe, args);
  const [cmd, a, extra] = shim ? [shim[0], shim[1], { windowsVerbatimArguments: true }] : [exe, args, {}];
  return new Promise((resolve) => {
    execFile(cmd, a, { timeout: 10000, windowsHide: true, encoding: "utf8", ...extra }, (err, stdout, stderr) => {
      const code = typeof err?.code === "number" ? err.code : err?.code === "UNKNOWN" ? -1 : 0;
      if (sacBlocked({ code, stdout: stdout || "", stderr: `${stderr || ""}${code === -1 ? " UNKNOWN" : ""}` })) {
        return resolve({ bin, found: true, blocked: true });
      }
      const lines = `${stdout || ""}\n${stderr || ""}`.split(/\r?\n/).map((l) => l.trim());
      const line = lines.find((l) => /\d+\.\d+/.test(l)) || lines.find(Boolean) || "";
      resolve({ bin, found: true, version: line.slice(0, 60) });
    });
  });
}

async function pool(items, size, fn) {
  const out = new Array(items.length);
  let next = 0;
  const worker = async () => {
    while (next < items.length) {
      const i = next++;
      out[i] = await fn(items[i]);
    }
  };
  await Promise.all(Array.from({ length: Math.min(size, items.length) }, worker));
  return out;
}

const platform = () => (WIN ? "windows" : MAC ? "macos" : WSL ? "wsl" : "linux");

async function doctor(o) {
  const ctx = context();
  const checks = runChecks(ctx, o.ids);
  if (o.json) {
    const out = { neon_home: NEON_HOME, platform: platform(), profiles: ctx.profiles, opsec: ctx.opsec, checks: checks.map(publicCheck) };
    console.log(JSON.stringify(out, null, 2));
    return 0;
  }
  console.log(`${color.cyan("Neon Vim Ultimate")} · ${platform()} · ${tilde(NEON_HOME)}`);
  if (!o.ids.length) {
    console.log(`\n${color.bold("▌ Herramientas")}`);
    for (const t of await pool(INVENTORY, 8, probe)) {
      if (!t.found) console.log(`  ${color.dim("·")} ${t.bin.padEnd(12)} ${color.dim("(no instalado)")}`);
      else if (t.blocked) console.log(`  ${MARK.warn} ${t.bin.padEnd(12)} ${color.yellow("Windows no lo deja correr (Smart App Control)")}`);
      else console.log(`  ${MARK.ok} ${t.bin.padEnd(12)} ${color.dim(t.version)}`);
    }
  }
  console.log(`\n${color.bold("▌ Problemas comunes")}`);
  checks.forEach(printCheck);
  const bad = checks.filter((c) => c.status === "fail");
  console.log();
  if (!bad.length) console.log(color.green("Todo en orden."));
  else {
    const fixable = bad.filter((c) => auto(c.fix)).length;
    console.log(`${bad.length} por arreglar${fixable ? ` · ${color.cyan("neon fix")} arregla ${fixable === bad.length ? "todo" : fixable} solo` : ""}`);
  }
  console.log(color.dim("Dentro de Neovim: :checkhealth neon · :NeonFix"));
  return 0;
}

async function fix(o) {
  const log = (s = "") => (o.json ? console.error(s) : console.log(s));
  const checks = runChecks(context(), o.ids);
  const todo = checks.filter((c) => (c.status === "fail" || c.status === "warn") && auto(c.fix));
  const manual = checks.filter((c) => (c.status === "fail" || c.status === "warn") && c.fix && !auto(c.fix));
  if (todo.some((c) => c.fix.thenRepair) && !todo.some((c) => c.id === "neovim")) {
    // parsers y molten después de lo demás; solo si eso salió bien (ver abajo)
    todo.push({ id: "neovim", title: "plugins y LSPs", status: "fail", detail: "", fix: repairFix(), afterOthers: true });
  }
  log(`${color.cyan("Neon Vim Ultimate")} · neon fix${o.dryRun ? color.dim(" (simulación: no cambia nada)") : ""}\n`);
  checks.filter((c) => c.status === "fail" || c.status === "warn").forEach((c) => (o.json ? null : printCheck(c)));
  if (!todo.length) {
    log(manual.length ? "Nada que se pueda arreglar solo." : color.green("Todo en orden: no hay nada que arreglar."));
  }
  if (todo.length && !o.dryRun && !o.yes && !o.json && process.stdin.isTTY) {
    const rl = createInterface({ input: process.stdin, output: process.stdout });
    const answer = (await rl.question(`\n${color.yellow("?")} Aplicar ${todo.length} arreglo(s) [S/n] `)).trim();
    rl.close();
    if (/^n/i.test(answer)) return 1;
  }
  const actions = [];
  const done = new Map(); // paso → salió bien; varios arreglos pueden compartir uno (p. ej. el instalador)
  for (const c of todo) {
    // La reparación de Neovim que pidió otro arreglo (p. ej. el Python) sin ese arreglo hecho no sirve:
    // registraría molten sin un Python que funcione
    if (c.afterOthers && !o.dryRun && !actions.some((a) => a.good && todo.find((t) => t.id === a.id)?.fix.thenRepair)) {
      log(`\n${color.dim(`○ ${c.title}: se omite, falló lo que la necesitaba`)}`);
      continue;
    }
    log(`\n${color.cyan("▸")} ${c.title}: ${c.fix.label}`);
    let good = true;
    for (const s of c.fix.steps || []) {
      log(color.dim(`    $ ${display(s.argv)}`));
      const key = JSON.stringify(s.argv);
      if (o.dryRun) continue;
      if (done.has(key)) {
        good = good && done.get(key) !== false;
        continue;
      }
      const stdio = [s.noStdin ? "ignore" : "inherit", o.json ? 2 : "inherit", "inherit"];
      const code = foreground(which(s.argv[0]) || s.argv[0], s.argv.slice(1), { env: { ...env, ...s.env }, stdio });
      done.set(key, code === 0 || Boolean(s.mayFail));
      if (code !== 0 && !s.mayFail) {
        good = false;
        log(color.red(`    falló (código ${code})`));
        break;
      }
    }
    if (good && c.fix.run && !o.dryRun) {
      try {
        good = c.fix.run() !== false;
      } catch (e) {
        good = false;
        log(color.red(`    ${e.message}`));
      }
    }
    if (c.fix.manual) log(color.yellow(`    → ${c.fix.manual}`));
    actions.push({ id: c.id, label: c.fix.label, commands: (c.fix.steps || []).map((s) => display(s.argv)), good, restart: c.fix.restart });
  }
  // se vuelve a revisar con lo nuevo (settings.json, PATH de esta sesión, archivos)
  const after = o.dryRun ? [] : runChecks(context(), [...new Set(actions.map((a) => a.id))]);
  for (const a of actions) {
    const now = after.find((c) => c.id === a.id);
    a.result = o.dryRun ? "planned" : !a.good ? "failed" : a.restart ? "restart" : now && now.status === "fail" ? "pending" : "fixed";
  }
  if (o.json) {
    console.log(JSON.stringify({ dryRun: o.dryRun, actions, manual: manual.map(publicCheck) }, null, 2));
  } else if (actions.length && !o.dryRun) {
    const count = (r) => actions.filter((a) => a.result === r).length;
    console.log(
      `\n${color.bold("Listo:")} ${color.green(`${count("fixed")} arreglado(s)`)}` +
        (count("restart") ? ` · ${count("restart")} al abrir una terminal nueva` : "") +
        (count("pending") ? ` · ${color.yellow(`${count("pending")} sigue(n) pendiente(s)`)}` : "") +
        (count("failed") ? ` · ${color.red(`${count("failed")} falló/fallaron`)}` : "")
    );
    for (const a of actions.filter((x) => x.result === "pending" || x.result === "failed")) {
      const c = after.find((x) => x.id === a.id);
      console.log(`  ${MARK.fail} ${a.id}: ${c ? c.detail : a.label}`);
    }
  }
  if (manual.length && !o.json) {
    console.log(`\n${color.bold("Necesitan tu decisión:")}`);
    for (const c of manual) console.log(`  ${MARK[c.status]} ${c.title}: ${c.fix.label}${c.fix.manual ? ` — ${c.fix.manual}` : ""}`);
  }
  return actions.some((a) => a.result === "failed" || a.result === "pending") ? 1 : 0;
}

const HELP = readText(new URL(import.meta.url))
  .split("\n")
  .slice(1, 8)
  .map((l) => l.replace(/^\/\/ ?/, ""))
  .join("\n");

if (isMain(import.meta.url)) {
  const argv = process.argv.slice(2);
  const flags = new Set(argv.filter((a) => a.startsWith("-")));
  const words = argv.filter((a) => !a.startsWith("-"));
  const cmd = ["doctor", "fix"].includes(words[0]) ? words.shift() : "doctor";
  if (flags.has("--help") || flags.has("-h") || words[0] === "help") {
    console.log(HELP);
  } else {
    const o = { json: flags.has("--json"), yes: flags.has("--yes") || flags.has("-y"), dryRun: flags.has("--dry-run"), ids: words };
    const unknown = o.ids.filter((id) => !CHECKS.some((c) => c.id === id));
    if (unknown.length) {
      console.error(`No conozco ${unknown.join(", ")}. Puedes elegir: ${CHECKS.map((c) => c.id).join(", ")}`);
      process.exitCode = 2;
    } else {
      process.exitCode = await (cmd === "fix" ? fix(o) : doctor(o));
    }
  }
}
