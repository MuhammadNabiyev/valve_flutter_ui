import { execSync, spawn } from "node:child_process";
import { once } from "node:events";
import { existsSync, mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { createServer } from "../src/server.js";

export const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

export async function until(fn, what, ms = 15000) {
  const end = Date.now() + ms;
  let last;
  while (Date.now() < end) {
    last = await fn();
    if (last) return last;
    await sleep(80);
  }
  throw new Error(`gözlənilən baş vermədi: ${what}`);
}

export async function startServer(overrides = {}) {
  const dir = mkdtempSync(join(tmpdir(), "vc-"));
  const server = createServer({
    host: "127.0.0.1", databaseFile: join(dir, "t.db"), mapFile: join(dir, "none"), tokenSecret: "test-secret",
    accessMinutes: 30, refreshDays: 1, loginAttempts: 3, loginLockMinutes: 60, pollMs: 100, historyDays: 90, ...overrides,
  });
  const port = await server.listen(0);
  const base = `http://127.0.0.1:${port}`;
  const call = async (method, path, body, token) => {
    const r = await fetch(`${base}/api${path}`, {
      method, headers: { "Content-Type": "application/json", ...(token && { Authorization: `Bearer ${token}` }) },
      body: body && JSON.stringify(body),
    });
    return { status: r.status, ...(await r.json()) };
  };
  const login = async (username, password) => (await call("POST", "/auth/login", { username, password })).accessToken;
  /** admin/admin ilə girib şifrəni dəyişir. */
  const admin = async () => {
    const t = await login("admin", "admin");
    return (await call("POST", "/auth/change-password", { currentPassword: "admin", newPassword: "yeni-sifre-1" }, t)).accessToken;
  };
  const member = async (adminToken, username, role) => {
    const { temporaryPassword } = await call("POST", "/auth/register", { username, role }, adminToken);
    const t = await login(username, temporaryPassword);
    return (await call("POST", "/auth/change-password", { currentPassword: temporaryPassword, newPassword: "uzun-sifre-2" }, t)).accessToken;
  };
  return {
    server, base, port, call, login, admin, member,
    stop: async () => { await server.close(); rmSync(dir, { recursive: true, force: true }); },
  };
}

/** PLC simulyatoru: real SCL proqramı, real Modbus TCP. */
export async function startPlc(port, control) {
  const cwd = join(import.meta.dirname, "../../packages/plc_core");
  // Təzə klonda paketlər hələ yüklənməyib.
  if (!existsSync(join(cwd, ".dart_tool/package_config.json"))) execSync("dart pub get", { cwd, stdio: "pipe" });
  const p = spawn("dart", ["run", "bin/plc_sim.dart", "--port", String(port), "--control", String(control)], { cwd, shell: true });
  let out = "";
  p.stdout.on("data", (d) => (out += d));
  p.stderr.on("data", (d) => (out += d));
  const kill = async () => {
    if (p.exitCode !== null) return;
    spawn("taskkill", ["/pid", String(p.pid), "/T", "/F"], { shell: true });
    await Promise.race([once(p, "exit"), sleep(3000)]);
  };
  try {
    await until(() => out.includes("Control on") || p.exitCode !== null, "simulyator başlasın", 90000);
    if (p.exitCode !== null) throw new Error("simulyator dayandı");
  } catch (e) {
    await kill();
    throw new Error(`${e.message}\n${out}`);
  }
  const api = async (path, method = "GET") => (await fetch(`http://127.0.0.1:${control}${path}`, { method })).json();
  return {
    state: () => api("/state"),
    set: (path) => api(path, "POST"),
    stop: kill,
  };
}
