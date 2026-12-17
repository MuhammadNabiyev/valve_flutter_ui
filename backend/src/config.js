import { randomBytes } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
if (existsSync(join(root, ".env"))) process.loadEnvFile(join(root, ".env"));

const env = process.env;
const num = (name, fallback) => {
  const v = Number(env[name] ?? fallback);
  if (!Number.isFinite(v)) throw new Error(`${name} rəqəm olmalıdır`);
  return v;
};

const dataDir = resolve(root, env.DATA_DIR ?? "data");
mkdirSync(dataDir, { recursive: true });

/** Token açarı ilk işə salınmada yaradılır və yalnız bu serverdə qalır. */
function tokenSecret() {
  if (env.TOKEN_SECRET) return env.TOKEN_SECRET;
  const file = join(dataDir, "token.key");
  if (!existsSync(file)) writeFileSync(file, randomBytes(48).toString("base64url"), { mode: 0o600 });
  return readFileSync(file, "utf8").trim();
}

export const config = {
  port: num("PORT", 4000),
  host: env.HOST ?? "0.0.0.0",
  dataDir,
  databaseFile: env.DATABASE_FILE ?? join(dataDir, "valvecontrol.db"),
  mapFile: resolve(root, env.MAP_FILE ?? join(dataDir, "map.mbtiles")),
  tokenSecret: tokenSecret(),
  accessMinutes: num("ACCESS_MINUTES", 30),
  refreshDays: num("REFRESH_DAYS", 14),
  /** Traffic Light və PumpJack ilə eyni: 3 uğursuz cəhd = 1 saat. */
  loginAttempts: num("LOGIN_ATTEMPTS", 3),
  loginLockMinutes: num("LOGIN_LOCK_MINUTES", 60),
  pollMs: num("POLL_MS", 200),
  historyDays: num("HISTORY_DAYS", 90),
};
