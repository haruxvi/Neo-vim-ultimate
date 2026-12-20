#!/usr/bin/env node
// Neon Vim Ultimate · teléfono acoplado junto al código (como el simulador en VS Code).
//
//   neon phone [comando] [opciones]
//     list [--json]      emuladores Android (AVD), simuladores iOS y dispositivos conectados
//     start [nombre]     arranca el emulador/simulador y lo deja al lado del código
//     mirror [serial]    refleja un Android físico (USB o Wi-Fi) con scrcpy, acoplado
//     stop               cierra el teléfono acoplado y devuelve la terminal a su tamaño
//     run                compila y lanza la app del proyecto (Flutter, Expo/React Native,
//                        Android nativo/Compose, Kotlin Multiplatform, Capacitor)
//     logs               logcat / log de iOS del teléfono acoplado
//     shot               captura de pantalla a ./screenshots/
//   Opciones: --side right|left · --no-tile · --no-top · --window (ventana propia del
//             emulador en vez de scrcpy) · --dry-run · --json
//
// Android usa el emulador sin ventana + scrcpy: una ventana limpia del teléfono que se puede
// acoplar, siempre visible y que también sirve para teléfonos reales. iOS (solo macOS) usa
// el Simulator de Xcode. Ajustes: ~/.config/neon/settings.json → "mobile": { side, tile, top, android }
import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { createInterface } from "node:readline/promises";
import {
  WIN,
  MAC,
  HOME,
  color,
  settings,
  state,
  which,
  run,
  detach,
  foreground,
  dock,
  undock,
  isMain,
  sleep,
} from "./neon-dock.mjs";

export const DEFAULTS = {
  side: "right",
  tile: true, // achica la terminal para que el teléfono no tape el código
  top: true, // siempre visible
  android: "scrcpy", // "scrcpy" (ventana limpia, recomendado) | "window" (ventana del emulador)
};
const PHONE_ASPECT = 2.17; // alto/ancho típico (20:9) si no se conoce la pantalla

// ── herramientas ──────────────────────────────────────────────────────────
export function sdkRoot() {
  const guesses = [
    process.env.ANDROID_HOME,
    process.env.ANDROID_SDK_ROOT,
    WIN ? join(process.env.LOCALAPPDATA || "", "Android", "Sdk") : MAC ? join(HOME, "Library/Android/sdk") : join(HOME, "Android/Sdk"),
    "/opt/android-sdk",
    "/usr/lib/android-sdk",
  ];
  return guesses.find((p) => p && existsSync(p)) || null;
}

/** Ruta de una herramienta del SDK (emulator, adb) o del PATH */
export function tool(name) {
  const sdk = sdkRoot();
  const sub = { emulator: "emulator", adb: "platform-tools" }[name];
  if (sdk && sub) {
    for (const ext of WIN ? [".exe", ".cmd", ".bat"] : [""]) {
      const p = join(sdk, sub, name + ext);
      if (existsSync(p)) return p;
    }
  }
  return which(name);
}

// ── dispositivos ──────────────────────────────────────────────────────────
function adbDevices(adb) {
  if (!adb) return [];
  const out = run(adb, ["devices", "-l"]).stdout.split(/\r?\n/).slice(1);
  return out
    .map((l) => l.trim().match(/^(\S+)\s+(device|offline|unauthorized|recovery)\b(.*)$/))
    .filter(Boolean)
    .map(([, serial, status, rest]) => {
      const model = (rest.match(/model:(\S+)/) || [])[1] || "";
      const emulator = serial.startsWith("emulator-");
      let avd = "";
      if (emulator && status === "device") avd = (run(adb, ["-s", serial, "emu", "avd", "name"]).stdout.split(/\r?\n/)[0] || "").trim();
      return { kind: emulator ? "android-running" : "android-device", serial, status, model: model.replace(/_/g, " "), avd, name: avd || model.replace(/_/g, " ") || serial };
    });
}

function avds(emulator) {
  if (!emulator) return [];
  return run(emulator, ["-list-avds"], { timeout: 20000 })
    .stdout.split(/\r?\n/)
    .map((l) => l.trim())
    .filter((l) => l && !/^(INFO|WARNING|ERROR)\b/i.test(l) && !l.includes(" "));
}

function iosSims() {
  if (!MAC || !which("xcrun")) return [];
  const r = run("xcrun", ["simctl", "list", "devices", "available", "--json"], { timeout: 30000 });
  try {
    const all = JSON.parse(r.stdout).devices;
    return Object.entries(all).flatMap(([runtime, list]) =>
      list
        .filter((d) => /iOS|iPadOS|watchOS|visionOS|tvOS/.test(runtime))
        .map((d) => ({
          kind: "ios-sim",
          udid: d.udid,
          name: d.name,
          runtime: runtime.replace(/^com\.apple\.CoreSimulator\.SimRuntime\./, "").replace(/-/g, "."),
          booted: d.state === "Booted",
        }))
    );
  } catch {
    return [];
  }
}

/** iPhone/iPad conectados por USB (libimobiledevice, lo instala el perfil mobile junto a xtool) */
function iosDevices() {
  const ids = which("idevice_id");
  if (!ids) return [];
  const info = which("ideviceinfo");
  return run(ids, ["-l"])
    .stdout.split(/\r?\n/)
    .map((l) => l.trim())
    .filter((l) => /^[0-9A-Fa-f-]{20,}$/.test(l))
    .map((udid) => {
      const name = info ? run(info, ["-u", udid, "-k", "DeviceName"]).stdout.trim() : "";
      return { kind: "ios-device", udid, status: "device", name: name || `iPhone ${udid.slice(0, 8)}` };
    });
}

/** Todo lo que se puede acoplar: AVDs (apagados o corriendo), teléfonos reales y simuladores iOS */
export function list() {
  const adb = tool("adb");
  const emulator = tool("emulator");
  const running = adbDevices(adb);
  const runningAvds = new Set(running.filter((d) => d.avd).map((d) => d.avd));
  const off = avds(emulator)
    .filter((a) => !runningAvds.has(a))
    .map((a) => ({ kind: "android-avd", name: a, avd: a }));
  return [...running, ...off, ...iosSims(), ...iosDevices()];
}

function label(d) {
  const tag = {
    "android-avd": color.dim("emulador Android"),
    "android-running": color.green("emulador encendido"),
    "android-device": color.cyan(`teléfono ${d.status === "device" ? "conectado" : d.status}`),
    "ios-sim": d.booted ? color.green(`iOS ${d.runtime} encendido`) : color.dim(`simulador ${d.runtime}`),
    "ios-device": color.cyan("iPhone conectado (phone run con xtool)"),
  }[d.kind];
  return `${d.name.padEnd(28)} ${tag}${d.serial ? color.dim(`  ${d.serial}`) : ""}`;
}

// ── acoplar ───────────────────────────────────────────────────────────────
function freeEmulatorPort(adb) {
  const used = new Set(adbDevices(adb).map((d) => Number((d.serial.match(/^emulator-(\d+)/) || [])[1])).filter(Boolean));
  for (let p = 5554; p <= 5682; p += 2) if (!used.has(p)) return p;
  return 5554;
}

async function waitBoot(adb, serial, seconds = 180) {
  for (let i = 0; i < seconds; i++) {
    const r = run(adb, ["-s", serial, "shell", "getprop", "sys.boot_completed"], { timeout: 5000 });
    if (r.stdout.trim() === "1") return true;
    await sleep(1000);
  }
  return false;
}

function screenAspect(adb, serial) {
  const m = run(adb, ["-s", serial, "shell", "wm", "size"]).stdout.match(/(\d+)x(\d+)\s*$/m);
  if (!m) return PHONE_ASPECT;
  const [w, h] = [Number(m[1]), Number(m[2])];
  return Math.max(w, h) / Math.min(w, h);
}

/** scrcpy acoplado (emulador sin ventana o teléfono real) */
async function mirrorAndroid(serial, title, o) {
  const scrcpy = which("scrcpy");
  if (!scrcpy) throw new Error("Falta scrcpy (lo instala `neon install` con el perfil mobile; o: brew/scoop/apt install scrcpy)");
  const adb = tool("adb");
  const aspect = o.dryRun ? PHONE_ASPECT : screenAspect(adb, serial);
  const args = (rect) => {
    const a = ["-s", serial, "--window-title", title, "--stay-awake"];
    if (o.top) a.push("--always-on-top");
    // Con barra de título: la altura útil es un poco menor que la del área de trabajo
    if (rect) a.push(`--window-x=${rect[0]}`, `--window-y=${rect[1] + 30}`, `--window-height=${rect[3] - 40}`);
    return a;
  };
  if (o.dryRun) return { serial, exe: scrcpy, args: args([0, 0, 400, 860]), aspect };
  const res = await dock({ exe: scrcpy, args, procs: ["scrcpy"], classes: ["scrcpy"], selfPlaced: !WIN, side: o.side, aspect, tile: o.tile, topMost: o.top });
  return { serial, ...res };
}

async function startAvd(d, o) {
  const emulator = tool("emulator");
  const adb = tool("adb");
  if (!emulator || !adb) throw new Error("No encuentro el Android SDK (emulator/adb). Instala Android Studio o define ANDROID_HOME");
  const window = o.android === "window" || !which("scrcpy");
  const port = d.serial ? Number(d.serial.split("-")[1]) : freeEmulatorPort(adb);
  const serial = d.serial || `emulator-${port}`;
  const emuArgs = ["-avd", d.avd, "-port", String(port), "-no-boot-anim", "-no-snapshot-save"];
  if (!window) emuArgs.push("-no-window");
  if (o.dryRun) {
    return {
      device: d,
      serial,
      emulator: d.kind === "android-avd" ? [emulator, ...emuArgs] : null,
      mirror: window ? null : (await mirrorAndroid(serial, `Neon · ${d.name}`, o)).args,
    };
  }
  const started = d.kind === "android-avd"; // al cerrar solo se apaga lo que arrancó Neon
  if (started) {
    if (window) {
      const res = await dock({ exe: emulator, args: emuArgs, procs: ["qemu-system-x86_64", "qemu-system-aarch64", "emulator"], classes: ["emulator", "qemu"], side: o.side, aspect: PHONE_ASPECT * 0.85, tile: o.tile, topMost: o.top, timeout: 120 });
      return { serial, mode: "window", started, ...res };
    }
    console.log(color.dim(`Arrancando ${d.avd} sin ventana (${serial})...`));
    detach(emulator, emuArgs);
    run(adb, ["-s", serial, "wait-for-device"], { timeout: 120000 });
    if (!(await waitBoot(adb, serial))) throw new Error(`${d.avd} no terminó de arrancar en 3 minutos`);
  } else if (window) {
    return { serial, mode: "window", started, placed: false, hint: "Ese emulador ya está abierto en su propia ventana (instala scrcpy para acoplarlo)" };
  }
  const res = await mirrorAndroid(serial, `Neon · ${d.name}`, o);
  return { mode: "scrcpy", started, ...res };
}

async function startIos(d, o) {
  if (o.dryRun) return { device: d, cmd: ["xcrun", "simctl", "boot", d.udid] };
  if (!d.booted) run("xcrun", ["simctl", "boot", d.udid], { timeout: 120000 });
  const res = await dock({
    open: ["-a", "Simulator", "--args", "-CurrentDeviceUDID", d.udid],
    args: [],
    bundle: "com.apple.iphonesimulator",
    anyWindow: true, // el Simulator puede tener ya su ventana abierta
    side: o.side,
    aspect: PHONE_ASPECT * 0.92, // el Simulator agrega marco y barra
    tile: o.tile,
  });
  return { udid: d.udid, mode: "simulator", ...res };
}

async function choose(items, prompt) {
  if (items.length <= 1) return items[0] || null;
  items.forEach((d, i) => console.log(`  ${color.cyan(String(i + 1).padStart(2))}  ${label(d)}`));
  if (!process.stdin.isTTY) return items[0];
  const rl = createInterface({ input: process.stdin, output: process.stdout });
  const n = Number((await rl.question(prompt)).trim());
  rl.close();
  return items[n - 1] || null;
}

export async function start(name, o) {
  // un iPhone real no se puede reflejar desde aquí: se usa con `phone run` (xtool)
  const all = list().filter((d) => d.kind !== "ios-device" && (d.kind !== "android-device" || o.mirror));
  const candidates = o.mirror ? all.filter((d) => d.kind === "android-device" || d.kind === "android-running") : all;
  const match = name ? candidates.filter((d) => [d.name, d.avd, d.serial, d.udid].some((v) => v && v.toLowerCase().includes(name.toLowerCase()))) : candidates;
  if (!match.length) {
    if (!candidates.length) throw new Error(o.mirror ? "No hay teléfonos Android conectados (activa la depuración USB)" : "No encontré emuladores ni simuladores. Crea uno en Android Studio (Device Manager) o Xcode");
    throw new Error(`Nada coincide con "${name}". Mira: neon phone list`);
  }
  const d = name && match.length > 1 ? match[0] : await choose(match, "Teléfono> ");
  if (!d) return null;
  const res = d.kind === "ios-sim" ? await startIos(d, o) : await startAvd(d, o);
  if (!o.dryRun) state.write("phone", { device: d, at: Date.now(), ...res });
  return { device: d, ...res };
}

export function stop() {
  const saved = state.read("phone");
  if (!saved) return false;
  const adb = tool("adb");
  if (saved.mode === "scrcpy" && !WIN && saved.pid) {
    try {
      process.kill(saved.pid);
    } catch {
      // ya cerrado
    }
  }
  undock(saved, { closeWindow: saved.mode === "scrcpy" });
  if (saved.started && saved.serial && adb) run(adb, ["-s", saved.serial, "emu", "kill"]);
  if (saved.mode === "simulator" && saved.udid) run("xcrun", ["simctl", "shutdown", saved.udid]);
  state.clear("phone");
  return true;
}

// ── proyecto ──────────────────────────────────────────────────────────────
function readText(p) {
  try {
    return readFileSync(p, "utf8");
  } catch {
    return "";
  }
}

/** De `wsl -l -q`, la distro del usuario: las de Docker Desktop, Rancher Desktop y Podman son internas (sin bash) */
export function userDistro(list) {
  const names = String(list || "").replace(/[\0\uFEFF]/g, "").split(/\r?\n/).map((l) => l.trim());
  return names.find((d) => d && !/^(docker-desktop|rancher-desktop|podman-machine)/i.test(d)) || null;
}

/** xtool en Windows corre dentro de WSL; con shell de login para tener ~/.local/bin y Swift */
function xtoolCmd(dir, args, distro) {
  if (!WIN) return ["xtool", ...args];
  return ["wsl.exe", ...(distro ? ["-d", distro] : []), "--cd", dir, "--", "bash", "-lc", ["xtool", ...args].join(" ")];
}

/**
 * Qué tipo de app móvil hay en `dir` y cómo correrla (o compilarla con build = true) en el
 * teléfono acoplado
 */
export function projectPlan(dir, target = {}, build = false) {
  const has = (f) => existsSync(join(dir, f));
  const pkg = (() => {
    try {
      return JSON.parse(readText(join(dir, "package.json")));
    } catch {
      return null;
    }
  })();
  const deps = pkg ? { ...pkg.dependencies, ...pkg.devDependencies } : {};
  const ios = target.kind === "ios-sim" || target.kind === "ios-device";
  const id = target.serial || target.udid;
  const gradlew = WIN ? "gradlew.bat" : "./gradlew";
  // xtool: iOS con SwiftPM sin Xcode (Linux, WSL y macOS) · github.com/xtool-org/xtool
  if (has("xtool.yml")) {
    // WSL_UTF8: sin eso, wsl.exe responde en UTF-16
    const wsl = WIN ? run("wsl.exe", ["-l", "-q"], { env: { ...process.env, WSL_UTF8: "1" }, timeout: 15000 }) : null;
    const distro = wsl && wsl.code === 0 ? userDistro(wsl.stdout) : null;
    const plan = { type: "xtool", cmd: xtoolCmd(dir, build ? ["dev", "build"] : ["dev"], distro) };
    if (WIN && !distro) plan.hint = "xtool necesita una distro de WSL (la de Docker Desktop no sirve): wsl --install -d Ubuntu y luego install.sh con el perfil mobile dentro de WSL";
    return plan;
  }
  if (has("pubspec.yaml")) {
    if (build) return { type: "flutter", cmd: ["flutter", "build", ios && MAC ? "ios" : "apk", "--debug", ...(ios && MAC ? ["--no-codesign"] : [])] };
    return { type: "flutter", cmd: ["flutter", "run", ...(id ? ["-d", id] : [])] };
  }
  if (deps.expo) {
    if (build) return { type: "expo", cmd: ["npx", "expo", "prebuild", "--platform", ios ? "ios" : "android"] };
    if (has(ios ? "ios" : "android")) return { type: "expo", cmd: ["npx", "expo", ios ? "run:ios" : "run:android", ...(id && !ios ? ["--device", target.avd || id] : [])] };
    return { type: "expo", cmd: ["npx", "expo", "start", ios ? "--ios" : "--android"] };
  }
  if (deps["@capacitor/core"]) {
    if (build) return { type: "capacitor", cmd: ["npx", "cap", "sync", ios ? "ios" : "android"] };
    return { type: "capacitor", cmd: ["npx", "cap", "run", ios ? "ios" : "android", ...(id ? ["--target", id] : [])] };
  }
  if (deps["react-native"]) {
    if (build) return { type: "react-native", cmd: ["npx", "react-native", ios ? "build-ios" : "build-android"] };
    return { type: "react-native", cmd: ["npx", "react-native", ios ? "run-ios" : "run-android", ...(id ? (ios ? ["--udid", id] : ["--deviceId", id]) : [])] };
  }
  if (has("composeApp") && has(WIN ? "gradlew.bat" : "gradlew")) {
    return { type: "kmp", cmd: [gradlew, build ? ":composeApp:assembleDebug" : ":composeApp:installDebug"], launch: build ? undefined : appId(join(dir, "composeApp")) };
  }
  if (has(WIN ? "gradlew.bat" : "gradlew") && has("app")) {
    return { type: "android", cmd: [gradlew, build ? "assembleDebug" : "installDebug"], launch: build ? undefined : appId(join(dir, "app")) };
  }
  const xcode = readdirSync(dir).find((f) => /\.(xcworkspace|xcodeproj)$/.test(f));
  if (xcode) return { type: "ios", hint: `Proyecto Xcode (${xcode}): en Neovim usa <leader>X (xcodebuild.nvim) para compilar y correr en el simulador` };
  return null;
}

function appId(moduleDir) {
  const gradle = readText(join(moduleDir, "build.gradle.kts")) || readText(join(moduleDir, "build.gradle"));
  return (gradle.match(/applicationId\s*=?\s*["']([\w.]+)["']/) || [])[1] || null;
}

function runProject(o, build = false) {
  const saved = state.read("phone");
  const target = saved?.device ? { ...saved.device, serial: saved.serial || saved.device.serial, udid: saved.udid } : {};
  const p = projectPlan(process.cwd(), target, build);
  if (!p) throw new Error("No reconozco un proyecto móvil aquí (xtool/iOS, Flutter, Expo/React Native, Android, KMP, Capacitor, Xcode)");
  if (o.dryRun) return p;
  if (p.hint && !p.cmd) return console.log(p.hint);
  if (p.hint) console.log(color.yellow(p.hint));
  if (p.type === "xtool" && !build) {
    console.log(color.dim("xtool: compila, firma e instala en el iPhone conectado por USB (la primera vez: xtool setup)"));
  }
  console.log(color.cyan(`▸ ${p.type}: ${p.cmd.join(" ")}`));
  const code = foreground(which(p.cmd[0]) || p.cmd[0], p.cmd.slice(1));
  if (code === 0 && p.launch && target.serial) {
    run(tool("adb"), ["-s", target.serial, "shell", "monkey", "-p", p.launch, "-c", "android.intent.category.LAUNCHER", "1"]);
  }
  process.exitCode = code;
}

function logs() {
  const saved = state.read("phone");
  if (saved?.udid) return foreground("xcrun", ["simctl", "spawn", saved.udid, "log", "stream", "--style", "compact", "--level", "info"]);
  const adb = tool("adb");
  if (!adb) throw new Error("No encuentro adb");
  return foreground(adb, [...(saved?.serial ? ["-s", saved.serial] : []), "logcat", "-v", "color"]);
}

/** Captura de pantalla del teléfono acoplado → ./screenshots/phone-<fecha>.png */
function shot() {
  const saved = state.read("phone");
  const dir = resolve("screenshots");
  mkdirSync(dir, { recursive: true });
  const file = join(dir, `phone-${new Date().toISOString().replace(/[:.]/g, "-")}.png`);
  if (saved?.udid) {
    run("xcrun", ["simctl", "io", saved.udid, "screenshot", file]);
    return file;
  }
  const adb = tool("adb");
  if (!adb) throw new Error("No encuentro adb");
  // PNG binario: sin encoding de texto, directo al archivo
  const r = spawnSync(adb, [...(saved?.serial ? ["-s", saved.serial] : []), "exec-out", "screencap", "-p"], {
    maxBuffer: 64 * 1024 * 1024,
    windowsHide: true,
  });
  if (!r.stdout?.length) throw new Error("No pude capturar la pantalla (¿hay un teléfono acoplado?)");
  writeFileSync(file, r.stdout);
  return file;
}

// ── CLI ───────────────────────────────────────────────────────────────────
function parse(argv) {
  const o = { _: [], ...settings("mobile", DEFAULTS) };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--json") o.json = true;
    else if (a === "--dry-run") o.dryRun = true;
    else if (a === "--no-tile") o.tile = false;
    else if (a === "--tile") o.tile = true;
    else if (a === "--no-top") o.top = false;
    else if (a === "--top") o.top = true;
    else if (a === "--window") o.android = "window";
    else if (a === "--side") o.side = argv[++i];
    else if (a === "-h" || a === "--help") o.help = true;
    else o._.push(a);
  }
  return o;
}

async function main() {
  const o = parse(process.argv.slice(2));
  const known = ["list", "start", "mirror", "stop", "run", "build", "logs", "shot", "help"];
  const [cmd, ...rest] = known.includes(o._[0]) ? o._ : ["start", ...o._]; // `neon phone Pixel` = start Pixel
  const print = (x) => console.log(JSON.stringify(x, null, o.json ? 0 : 2));
  if (o.help || cmd === "help") {
    const src = readFileSync(fileURLToPath(import.meta.url), "utf8");
    return console.log(src.split("\n").slice(1, 23).map((l) => l.replace(/^\/\/ ?/, "")).join("\n"));
  }
  switch (cmd) {
    case "list": {
      const all = list();
      if (o.json) return print(all);
      if (!all.length) {
        console.log("No hay emuladores, simuladores ni teléfonos conectados.");
        console.log(color.dim(`Android SDK: ${sdkRoot() || "no encontrado"} · scrcpy: ${which("scrcpy") ? "sí" : "no"}`));
        return;
      }
      return all.forEach((d) => console.log("  " + label(d)));
    }
    case "start":
    case "mirror": {
      const res = await start(rest.join(" ") || undefined, { ...o, mirror: cmd === "mirror" });
      if (!res) return;
      if (o.json || o.dryRun) return print(res);
      console.log(`${color.green("✔")} ${res.device.name} ${res.placed ? "acoplado junto al código" : "abierto"}`);
      if (res.hint) console.log(color.yellow(res.hint));
      if (res.error) console.log(color.yellow(res.error));
      return;
    }
    case "stop":
      return console.log(stop() ? "Teléfono cerrado" : "No hay teléfono acoplado");
    case "run":
    case "build": {
      const r = runProject(o, cmd === "build");
      if (o.dryRun) print(r);
      return;
    }
    case "logs":
      process.exitCode = logs();
      return;
    case "shot":
      return console.log(`${color.green("✔")} ${shot()}`);
  }
}

if (isMain(import.meta.url)) {
  main().catch((e) => {
    console.error(color.red(e.message));
    process.exit(1);
  });
}
