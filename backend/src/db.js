import { DatabaseSync } from "node:sqlite";

const migrations = [
  `
  CREATE TABLE users (
    id INTEGER PRIMARY KEY,
    username TEXT NOT NULL UNIQUE COLLATE NOCASE,
    password_hash TEXT NOT NULL,
    role TEXT NOT NULL CHECK (role IN ('user','superuser','admin')),
    must_change_password INTEGER NOT NULL DEFAULT 0,
    active INTEGER NOT NULL DEFAULT 1,
    token_version INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL,
    created_by TEXT,
    last_login_at INTEGER
  );
  CREATE TABLE login_attempts (
    source TEXT PRIMARY KEY,
    attempts INTEGER NOT NULL,
    lock_until INTEGER
  );
  CREATE TABLE plants (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    address TEXT NOT NULL DEFAULT '',
    view TEXT NOT NULL DEFAULT 'plan' CHECK (view IN ('plan','map')),
    anchor TEXT,                          -- {lat,lng,metersPerUnit,rotation}: planın xəritədəki yeri
    boundary TEXT NOT NULL DEFAULT '[]',
    edges TEXT NOT NULL DEFAULT '[]',
    version INTEGER NOT NULL DEFAULT 1,   -- plan hər yadda saxlananda artır
    plc_host TEXT NOT NULL DEFAULT '',
    plc_port INTEGER NOT NULL DEFAULT 502,
    plc_unit INTEGER NOT NULL DEFAULT 1,
    plc_enabled INTEGER NOT NULL DEFAULT 0,
    estop_address INTEGER NOT NULL DEFAULT 0,
    revision INTEGER NOT NULL DEFAULT 0,  -- PLC-yə göndərilmiş son siyahı
    published TEXT,                       -- həmin siyahının registrləri
    published_at INTEGER,
    created_at INTEGER NOT NULL
  );
  CREATE TABLE nodes (
    id TEXT NOT NULL,
    plant_id INTEGER NOT NULL REFERENCES plants(id) ON DELETE CASCADE,
    kind TEXT NOT NULL,
    slot INTEGER,                         -- PLC proqramındakı yuva, 1-dən başlayır
    tag TEXT NOT NULL DEFAULT '',
    json TEXT NOT NULL,
    position INTEGER NOT NULL,
    PRIMARY KEY (plant_id, id)
  );
  CREATE UNIQUE INDEX nodes_slot ON nodes(plant_id, kind, slot) WHERE slot IS NOT NULL;
  CREATE TABLE commands (
    id INTEGER PRIMARY KEY,
    plant_id INTEGER NOT NULL REFERENCES plants(id) ON DELETE CASCADE,
    node_id TEXT NOT NULL,
    tag TEXT NOT NULL,
    username TEXT NOT NULL,
    action TEXT NOT NULL,
    value REAL,
    status TEXT NOT NULL,                 -- sent, accepted, rejected, done, failed, replaced
    reason TEXT,
    created_at INTEGER NOT NULL,
    finished_at INTEGER
  );
  CREATE INDEX commands_recent ON commands(plant_id, created_at DESC);
  CREATE TABLE alarms (
    id INTEGER PRIMARY KEY,
    plant_id INTEGER NOT NULL REFERENCES plants(id) ON DELETE CASCADE,
    node_id TEXT,
    tag TEXT NOT NULL,
    code TEXT NOT NULL,
    severity TEXT NOT NULL CHECK (severity IN ('fault','warning')),
    message TEXT NOT NULL,
    raised_at INTEGER NOT NULL,
    cleared_at INTEGER,
    acked_at INTEGER,
    acked_by TEXT
  );
  CREATE INDEX alarms_recent ON alarms(plant_id, raised_at DESC);
  CREATE TABLE events (
    id INTEGER PRIMARY KEY,
    at INTEGER NOT NULL,
    username TEXT NOT NULL,
    category TEXT NOT NULL,               -- auth, user, plant, plc, command, alarm
    action TEXT NOT NULL,
    description TEXT NOT NULL,
    plant_id INTEGER,
    ip TEXT
  );
  CREATE INDEX events_recent ON events(at DESC);
  CREATE TABLE samples (
    plant_id INTEGER NOT NULL,
    node_id TEXT NOT NULL,
    at INTEGER NOT NULL,
    value REAL,                           -- NULL = bu anda ölçü yox idi
    PRIMARY KEY (plant_id, node_id, at)
  ) WITHOUT ROWID;
  `,
];

/** node:sqlite üzərində nazik qat: hazırlanmış sorğular və tranzaksiya. */
export class Db {
  #raw;
  #cache = new Map();

  constructor(file) {
    this.#raw = new DatabaseSync(file);
    this.#raw.exec("PRAGMA journal_mode = WAL; PRAGMA synchronous = NORMAL; PRAGMA foreign_keys = ON;");
    const { user_version: at } = this.get("PRAGMA user_version");
    for (let v = at; v < migrations.length; v++) {
      this.tx(() => {
        this.#raw.exec(migrations[v]);
        this.#raw.exec(`PRAGMA user_version = ${v + 1}`);
      });
    }
  }

  #prepare(sql) {
    let s = this.#cache.get(sql);
    if (!s) this.#cache.set(sql, (s = this.#raw.prepare(sql)));
    return s;
  }
  get(sql, ...args) {
    return this.#prepare(sql).get(...args);
  }
  all(sql, ...args) {
    return this.#prepare(sql).all(...args);
  }
  run(sql, ...args) {
    return this.#prepare(sql).run(...args);
  }
  tx(fn) {
    this.#raw.exec("BEGIN IMMEDIATE");
    try {
      const r = fn();
      this.#raw.exec("COMMIT");
      return r;
    } catch (e) {
      this.#raw.exec("ROLLBACK");
      throw e;
    }
  }
  close() {
    this.#cache.clear();
    this.#raw.close();
  }
}
