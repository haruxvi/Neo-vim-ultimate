#!/usr/bin/env node
// Neon Vim Ultimate · modo OPSEC: nada se ejecuta ni sale de tu equipo sin que lo pidas.
//   neon opsec          estado: qué cubre y si esta terminal ya lo cargó
//   neon opsec on       lo activa (settings.json + ~/.config/neon/opsec.env)
//   neon opsec off      lo apaga
// Neovim (security.opsec): sin IA, sin descargas al abrir, sin formatear al guardar y sin las
// funciones de LSP que ejecutan código del proyecto. Shells (opsec.env, lo cargan fish, zsh, bash
// y PowerShell): git que un .git/config ajeno no puede usar para ejecutar nada, toolchains y npm
// sin código ni descargas que elija el proyecto, prompt sin toolchains y menos historiales.
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { HOME, LIB, SETTINGS_PATH, WIN, color, isMain, readJson, run, saveSetting, which } from "./neon-dock.mjs";

const DIR = join(HOME, ".config", "neon");
export const OPSEC_ENV = join(DIR, "opsec.env");
export const OPSEC_STARSHIP = join(DIR, "starship-opsec.toml");
const NO_HOOKS = join(DIR, "no-git-hooks");
const NUL = WIN ? "NUL" : "/dev/null";

/** Valores de una clave en la config de sistema o global de git (nunca la del repo actual) */
function gitValues(scope, key) {
  if (!which("git")) return [];
  const out = run("git", ["config", scope, "--includes", "-z", "--get-all", key]).stdout;
  return out ? out.split("\0").slice(0, -1) : []; // -z: distingue un valor vacío de "sin valor"
}
const mine = (key) => gitValues("--global", key).pop() || gitValues("--system", key).pop();

/** Variables de opsec.env (se recalculan en cada `neon opsec on`) */
export function opsecVars() {
  // Un .git/config ajeno (repo bajado en un .zip, carpeta compartida) puede hacer que git ejecute
  // comandos en un simple `git status` (el prompt, gitsigns, lazygit). GIT_CONFIG_* le gana al repo.
  const cfg = [
    ["core.fsmonitor", "false"],
    ["core.hooksPath", NO_HOOKS],
    ["core.sshCommand", "ssh"],
    ["core.pager", mine("core.pager") || "less"],
    ["core.editor", mine("core.editor") || process.env.VISUAL || process.env.EDITOR || "nvim"],
    ["protocol.git.allow", "never"], // git:// viaja sin cifrar ni autenticar
  ];
  // Un valor vacío vuelve al default y descarta los helpers del repo; después van los tuyos (sistema
  // y global, en orden). Windows no admite variables de entorno vacías: ahí se omiten estas dos.
  if (!WIN) {
    cfg.push(["core.askPass", ""], ["credential.helper", ""]);
    const helpers = [];
    for (const h of [...gitValues("--system", "credential.helper"), ...gitValues("--global", "credential.helper")]) {
      if (h) helpers.push(h);
      else helpers.length = 0; // un helper vacío en tu config también reinicia la lista
    }
    for (const h of helpers) cfg.push(["credential.helper", h]);
  }
  const vars = { GIT_CONFIG_COUNT: String(cfg.length) };
  cfg.forEach(([key, value], i) => Object.assign(vars, { [`GIT_CONFIG_KEY_${i}`]: key, [`GIT_CONFIG_VALUE_${i}`]: value }));
  return {
    ...vars,
    GOTOOLCHAIN: "local", // un go.mod ajeno no baja ni ejecuta otro toolchain
    RUSTUP_AUTO_INSTALL: "0", // un rust-toolchain.toml tampoco
    npm_config_ignore_scripts: "true", // sin postinstall: los scripts de un paquete corren solo con `npm rebuild <pkg>`
    HOMEBREW_NO_AUTO_UPDATE: "1",
    STARSHIP_CONFIG: OPSEC_STARSHIP,
    LESSHISTFILE: "-",
    NODE_REPL_HISTORY: NUL,
    PSQL_HISTORY: NUL,
    ...(WIN ? {} : { SQLITE_HISTORY: NUL, PYTHON_HISTORY: NUL }),
  };
}

/** El prompt de Neon sin los módulos que ejecutan el toolchain que elige el proyecto (.nvmrc, rust-toolchain.toml...) */
export function starshipOpsec(toml) {
  return toml.replace(/\$(java|kotlin|nodejs|bun|python|golang|rust|dart|swift)(?![a-z_])/g, "");
}

export function opsecOn() {
  saveSetting("security", "opsec", true); // primero: si settings.json tiene errores, no se toca nada
  mkdirSync(NO_HOOKS, { recursive: true });
  const toml = readFileSync(join(dirname(LIB), "config", "starship", "starship.toml"), "utf8");
  writeFileSync(OPSEC_STARSHIP, `# Generado por \`neon opsec on\`: el prompt de Neon sin toolchains del proyecto\n${starshipOpsec(toml)}`);
  const lines = Object.entries(opsecVars()).map(([k, v]) => `${k}=${v}`);
  const head = "# Generado por `neon opsec on` (lo borra `neon opsec off`). Lo cargan fish, zsh, bash y PowerShell.";
  writeFileSync(OPSEC_ENV, [head, ...lines, ""].join("\n"));
}

export function opsecOff() {
  saveSetting("security", "opsec", false);
  for (const f of [OPSEC_ENV, OPSEC_STARSHIP]) rmSync(f, { force: true });
}

export function opsecStatus() {
  return {
    on: readJson(SETTINGS_PATH, {})?.security?.opsec === true,
    file: existsSync(OPSEC_ENV),
    loaded: process.env.STARSHIP_CONFIG === OPSEC_STARSHIP && Boolean(process.env.GIT_CONFIG_COUNT),
  };
}

function report() {
  const s = opsecStatus();
  const mark = (ok) => (ok ? color.green("✔") : color.red("✘"));
  console.log(`${color.cyan("OPSEC")}: ${s.on ? color.green("activo") : "apagado"}`);
  if (!s.on && !s.file) {
    console.log(color.dim("  neon opsec on → nada se ejecuta ni sale de tu equipo sin que lo pidas"));
    return;
  }
  console.log(`  ${mark(s.on)} Neovim: sin IA, sin descargas al abrir, sin formatear al guardar, LSP sin ejecutar código del proyecto`);
  console.log(`  ${mark(s.file)} shells: git endurecido, toolchains y npm sin código del proyecto, prompt sin toolchains, sin historiales`);
  if (s.on && s.file && !s.loaded) console.log(color.yellow("  ! esta terminal todavía no lo cargó: abre una nueva (y reinicia Neovim)"));
}

if (isMain(import.meta.url)) {
  const cmd = process.argv[2] || "status";
  try {
    if (cmd === "on") {
      opsecOn();
      report();
      console.log(color.dim("  Abre una terminal nueva y reinicia Neovim. Para instalar o actualizar plugins: neon sync"));
    } else if (cmd === "off") {
      opsecOff();
      report();
      console.log(color.dim("  Abre una terminal nueva y reinicia Neovim."));
    } else if (cmd === "status") {
      report();
    } else {
      console.log("Uso: neon opsec [status|on|off]");
      process.exitCode = cmd === "help" || cmd === "--help" ? 0 : 2;
    }
  } catch (e) {
    console.error(color.red(e.message));
    process.exitCode = 1;
  }
}
