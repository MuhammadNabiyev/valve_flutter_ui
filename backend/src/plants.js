import { z } from "zod";
import { designSchema, isDevice, prepareDesign } from "./design.js";
import { ApiError, parse } from "./http.js";
import { NOT_WIRED } from "./plc/registers.js";
import { PlantRuntime, alarmView, commandView } from "./runtime.js";

const anchor = z
  .object({
    lat: z.number().min(-85).max(85), lng: z.number().min(-180).max(180),
    metersPerUnit: z.number().min(0.01).max(20).default(0.25), rotation: z.number().min(-360).max(360).default(0),
  })
  .nullable();
const plantSchema = z.object({
  name: z.string({ error: "Zavodun adını yazın." }).trim().min(2, "Zavodun adını yazın.").max(80, "Ad 80 simvoldan uzun ola bilməz."),
  address: z.string().trim().max(160).default(""),
  view: z.enum(["plan", "map"]).default("plan"),
  anchor: anchor.default(null),
  boundary: z.array(z.tuple([z.number(), z.number()])).max(200).default([]),
});
const plcSchema = z.object({
  host: z.string().trim().max(100).regex(/^[A-Za-z0-9.-]*$/, "PLC ünvanı səhvdir. Məsələn: 192.168.1.10"),
  port: z.number().int().min(1, "Port 1-65535 arasında olmalıdır.").max(65535, "Port 1-65535 arasında olmalıdır."),
  unit: z.number().int().min(0).max(255).default(1),
  enabled: z.boolean().default(true),
  estopAddress: z.number().int().min(0).max(NOT_WIRED).default(0),
});

export class Plants {
  #runtimes = new Map();

  constructor(db, { emit, log, pollMs }) {
    Object.assign(this, { db, log, options: { emit, log, pollMs } });
    for (const p of db.all("SELECT * FROM plants ORDER BY id")) this.#runtimes.set(p.id, new PlantRuntime(db, p, this.#nodes(p.id), this.options));
  }

  async stop() {
    await Promise.all([...this.#runtimes.values()].map((r) => r.stop()));
  }

  #row(id) {
    const p = this.db.get("SELECT * FROM plants WHERE id = ?", Number(id));
    if (!p) throw new ApiError(404, "Zavod tapılmadı.");
    return p;
  }
  #nodes(id) {
    return this.db.all("SELECT * FROM nodes WHERE plant_id = ? ORDER BY position", id).map((r) => ({ ...JSON.parse(r.json), slot: r.slot }));
  }
  #reload(id) {
    this.runtime(id).configure(this.#row(id), this.#nodes(Number(id)));
  }
  runtime(id) {
    const r = this.#runtimes.get(Number(id));
    if (!r) throw new ApiError(404, "Zavod tapılmadı.");
    return r;
  }

  #card(p) {
    return {
      id: p.id, name: p.name, address: p.address, view: p.view,
      anchor: p.anchor ? JSON.parse(p.anchor) : null, boundary: JSON.parse(p.boundary),
      ...this.runtime(p.id).summary(),
    };
  }
  list() {
    return this.db.all("SELECT * FROM plants ORDER BY name").map((p) => this.#card(p));
  }

  details(id) {
    const p = this.#row(id);
    const nodes = this.#nodes(p.id);
    return {
      ...this.#card(p), version: p.version, nodes, edges: JSON.parse(p.edges),
      plcSettings: {
        host: p.plc_host, port: p.plc_port, unit: p.plc_unit, enabled: !!p.plc_enabled, estopAddress: p.estop_address,
        revision: p.revision, publishedAt: p.published_at,
      },
      live: this.runtime(p.id).snapshot(),
    };
  }

  create(user, body, ip) {
    const d = parse(plantSchema, body);
    const { lastInsertRowid } = this.db.run(
      "INSERT INTO plants (name, address, view, anchor, boundary, created_at) VALUES (?,?,?,?,?,?)",
      d.name, d.address, d.view, d.anchor && JSON.stringify(d.anchor), JSON.stringify(d.boundary), Date.now(),
    );
    const id = Number(lastInsertRowid);
    this.#runtimes.set(id, new PlantRuntime(this.db, this.#row(id), [], this.options));
    this.log({ username: user.username, category: "plant", action: "create", plantId: id, description: `"${d.name}" zavodunu yaratdı`, ip });
    return this.details(id);
  }

  update(user, id, body, ip) {
    const p = this.#row(id);
    const d = parse(plantSchema.partial(), body);
    const pick = (k, v) => (body && k in body ? v : p[k]);
    this.db.run(
      "UPDATE plants SET name = ?, address = ?, view = ?, anchor = ?, boundary = ? WHERE id = ?",
      pick("name", d.name), pick("address", d.address), pick("view", d.view),
      pick("anchor", d.anchor ? JSON.stringify(d.anchor) : null), pick("boundary", JSON.stringify(d.boundary ?? [])), p.id,
    );
    this.#reload(id);
    this.log({ username: user.username, category: "plant", action: "update", plantId: p.id, description: `"${p.name}" zavodunun məlumatını dəyişdi`, ip });
    return this.details(id);
  }

  async remove(user, id, ip) {
    const p = this.#row(id);
    await this.runtime(id).stop();
    this.#runtimes.delete(p.id);
    this.db.tx(() => {
      this.db.run("DELETE FROM samples WHERE plant_id = ?", p.id);
      this.db.run("DELETE FROM plants WHERE id = ?", p.id);
    });
    this.log({ username: user.username, category: "plant", action: "delete", description: `"${p.name}" zavodunu sildi`, ip });
  }

  /** Bütün plan bir dəfəyə saxlanır. Başqası arada dəyişibsə, onun işi silinmir. */
  saveDesign(user, id, body, ip) {
    const p = this.#row(id);
    const design = parse(designSchema, body);
    if (design.version !== p.version) {
      throw new ApiError(409, "Planı bu arada başqa istifadəçi dəyişib. Səhifəni yeniləyin.", { code: "stale", version: p.version });
    }
    const existing = this.db.all("SELECT id, kind, slot, tag FROM nodes WHERE plant_id = ?", p.id);
    prepareDesign(design, existing, p.estop_address);
    const keep = new Set(design.nodes.map((n) => n.id));
    const removed = existing.filter((e) => e.slot && !keep.has(e.id));
    if (removed.length && user.role !== "admin") {
      throw new ApiError(403, `Avadanlığı yalnız admin silə bilər: ${removed.map((r) => r.tag).join(", ")}.`);
    }
    this.db.tx(() => {
      this.db.run("DELETE FROM nodes WHERE plant_id = ?", p.id);
      design.nodes.forEach(({ slot, ...n }, i) => {
        this.db.run("INSERT INTO nodes (id, plant_id, kind, slot, tag, json, position) VALUES (?,?,?,?,?,?,?)", n.id, p.id, n.kind, slot ?? null, n.tag, JSON.stringify(n), i);
      });
      for (const r of removed) this.db.run("DELETE FROM samples WHERE plant_id = ? AND node_id = ?", p.id, r.id);
      this.db.run("UPDATE plants SET edges = ?, boundary = ?, version = version + 1 WHERE id = ?", JSON.stringify(design.edges), JSON.stringify(design.boundary), p.id);
    });
    this.#reload(id);
    const n = design.nodes.filter(isDevice).length;
    this.log({
      username: user.username, category: "plant", action: "design", plantId: p.id, ip,
      description: `Planı yadda saxladı: ${n} avadanlıq${removed.length ? `, silindi: ${removed.map((r) => r.tag).join(", ")}` : ""}`,
    });
    this.options.emit("design", { plantId: p.id, version: p.version + 1, by: user.username });
    return this.details(id);
  }

  savePlc(user, id, body, ip) {
    const p = this.#row(id);
    const d = parse(plcSchema, body);
    const clash = this.#nodes(p.id).find((n) => Object.entries(n.props?.io ?? {}).some(([k, a]) => k.startsWith("di") && a === d.estopAddress && a !== NOT_WIRED));
    if (clash) throw new ApiError(400, `Qəza stopunun ünvanı ${clash.tag} üçün işlənir.`, { field: "estopAddress" });
    this.db.run(
      "UPDATE plants SET plc_host = ?, plc_port = ?, plc_unit = ?, plc_enabled = ?, estop_address = ? WHERE id = ?",
      d.host, d.port, d.unit, d.enabled ? 1 : 0, d.estopAddress, p.id,
    );
    this.#reload(id);
    this.log({ username: user.username, category: "plc", action: "settings", plantId: p.id, description: `PLC ayarları: ${d.host || "—"}:${d.port}, ${d.enabled ? "yandırılıb" : "söndürülüb"}`, ip });
    return this.details(id);
  }

  async publish(user, id, ip) {
    const p = this.#row(id);
    const { revision, published } = await this.runtime(id).publish();
    this.db.run("UPDATE plants SET revision = ?, published = ?, published_at = ? WHERE id = ?", revision, published, Date.now(), p.id);
    this.#reload(id);
    this.log({ username: user.username, category: "plc", action: "publish", plantId: p.id, description: `Avadanlıq siyahısını PLC-yə göndərdi, № ${revision}`, ip });
    return this.details(id);
  }

  // ---- siyahılar ---------------------------------------------------------------------------------

  alarms(id, { scope, before }) {
    this.#row(id);
    const open = scope === "open";
    return this.db
      .all(
        `SELECT * FROM alarms WHERE plant_id = ? AND id < ? ${open ? "AND (cleared_at IS NULL OR acked_at IS NULL)" : ""} ORDER BY id DESC LIMIT 200`,
        Number(id), Number(before) || Number.MAX_SAFE_INTEGER,
      )
      .map(alarmView);
  }

  commands(id, { node, before }) {
    this.#row(id);
    return this.db
      .all(
        `SELECT * FROM commands WHERE plant_id = ? AND id < ? ${node ? "AND node_id = ?" : ""} ORDER BY id DESC LIMIT 100`,
        ...[Number(id), Number(before) || Number.MAX_SAFE_INTEGER, ...(node ? [String(node)] : [])],
      )
      .map(commandView);
  }

  /** Dövr üzrə ən çox 400 nöqtə: hər aralıqda orta, ən kiçik və ən böyük dəyər. */
  history(id, node, { from, to }) {
    this.#row(id);
    const end = Number(to) || Date.now();
    const start = Number(from) || end - 3600_000;
    if (!(end > start)) throw new ApiError(400, "Tarix aralığı səhvdir.");
    const step = Math.max(1000, Math.ceil((end - start) / 400));
    const before = this.db.get("SELECT at, value FROM samples WHERE plant_id = ? AND node_id = ? AND at < ? ORDER BY at DESC LIMIT 1", Number(id), node, start);
    const rows = this.db.all(
      `SELECT MIN(at) t, AVG(value) v, MIN(value) lo, MAX(value) hi, SUM(value IS NULL) gaps
       FROM samples WHERE plant_id = ? AND node_id = ? AND at BETWEEN ? AND ? GROUP BY at / ? ORDER BY t`,
      Number(id), node, start, end, step,
    );
    const points = rows.map((r) => ({ t: r.t, v: r.gaps ? null : r.v, lo: r.lo, hi: r.hi }));
    if (before && before.value !== null) points.unshift({ t: start, v: before.value, lo: before.value, hi: before.value });
    return { from: start, to: end, points };
  }
}
