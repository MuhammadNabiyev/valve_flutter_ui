/** İşləyən bir zavod: PLC əlaqəsi, canlı vəziyyət, həyəcanlar, əmrlərin izlənməsi, tarixçə. */
import { compileConfig, fingerprint, isDevice } from "./design.js";
import { ApiError } from "./http.js";
import { PlcLink, PlcRefused } from "./plc/link.js";
import { FAULTS, PUMP_CODE, VALVE_CODE } from "./plc/registers.js";

/** 8.5, "bar" -> "8,5 bar"; faiz işarəsi rəqəmə bitişik yazılır. */
const withUnit = (v, unit) => `${String(v).replace(".", ",")}${unit === "%" ? "" : " "}${unit}`.trim();
const round = (v, d) => (v === null || v === undefined ? v : Number(v.toFixed(d)));
const ACTION_TEXT = {
  open: "Aç", close: "Bağla", goto: "Mövqeyə get", stop: "Dayandır", reset: "Nasazlığı sıfırla", start: "İşə sal", speed: "Sürəti dəyiş",
};

export class PlantRuntime {
  #db; #emit; #log;
  #link = null;
  #live = new Map();      // nodeId -> canlı vəziyyət
  #sent = new Map();      // nodeId -> son göndərilən JSON
  #alarms = new Map();    // "nodeId|kod" -> sətir
  #commands = new Map();  // nodeId -> icra olunan əmr
  #lastSample = new Map();
  #samples = [];
  #summaryJson = "";
  #republishing = false;

  constructor(db, plant, nodes, { emit, log, pollMs }) {
    this.#db = db;
    this.#emit = emit;
    this.#log = log;
    this.pollMs = pollMs;
    for (const a of db.all("SELECT * FROM alarms WHERE plant_id = ? AND cleared_at IS NULL", plant.id)) {
      this.#alarms.set(`${a.node_id ?? ""}|${a.code}`, a);
    }
    // Server sönəndə yarımçıq qalan əmrlərin nəticəsi məlum deyil.
    db.run(
      "UPDATE commands SET status = 'failed', reason = 'Server yenidən işə salındı.', finished_at = ? WHERE plant_id = ? AND status IN ('sent','accepted')",
      Date.now(), plant.id,
    );
    this.flushTimer = setInterval(() => this.#flush(), 1000);
    this.configure(plant, nodes);
  }

  /** Plan və ya PLC ayarları dəyişəndə. */
  configure(plant, nodes) {
    const was = this.plant;
    this.plant = plant;
    this.nodes = nodes;
    this.published = plant.published ? JSON.parse(plant.published) : null;
    this.unpublished = !this.published || fingerprint(compileConfig(nodes, plant.estop_address)) !== fingerprint(this.published);
    for (const id of this.#live.keys()) if (!nodes.some((n) => n.id === id)) this.#live.delete(id);
    for (const [key, a] of this.#alarms) {
      if (a.node_id && !nodes.some((n) => n.id === a.node_id)) this.#clear(a.node_id, a.code, key);
    }
    const same = was && ["plc_host", "plc_port", "plc_unit", "plc_enabled"].every((k) => was[k] === plant[k]);
    if (!same) this.#connect();
    if (this.#link) this.#link.used = this.published?.count ? highestSlots(this.published) : { valve: 0, pump: 0, sensor: 0 };
    this.#update();
  }

  #connect() {
    this.#link?.removeAllListeners();
    this.#link?.stop();
    this.#link = null;
    const p = this.plant;
    if (!p.plc_enabled || !p.plc_host) {
      this.#clear(null, "plc.offline");
      return;
    }
    this.#link = new PlcLink({ host: p.plc_host, port: p.plc_port, unit: p.plc_unit, pollMs: this.pollMs }).start();
    this.#link.on("state", () => {
      try {
        this.#update();
      } catch (e) {
        console.error(`zavod ${p.id}:`, e);
      }
    });
  }

  async stop() {
    clearInterval(this.flushTimer);
    this.#flush();
    await this.#link?.stop();
  }

  // ---- canlı vəziyyət ----------------------------------------------------------------------------

  get plc() {
    const p = this.plant, s = this.#link?.state;
    if (!p.plc_host) return { state: "none", text: "PLC ünvanı yazılmayıb." };
    if (!p.plc_enabled) return { state: "disabled", text: "PLC əlaqəsi söndürülüb." };
    if (!s?.online) return { state: "offline", text: s?.reason ?? "PLC-yə qoşulur…" };
    if (s.system.revision !== p.revision) return { state: "mismatch", text: "PLC-də başqa avadanlıq siyahısı işləyir. Siyahını yenidən göndərin." };
    return { state: "online", text: "PLC ilə əlaqə var.", estop: s.system.estop };
  }

  #update() {
    const plc = this.plc, s = this.#link?.state;
    this.#plcAlarms(plc);

    // PLC sıfırlanıb: son göndərilmiş siyahı bərpa olunur.
    if (plc.state === "mismatch" && s.system.revision === 0 && this.published && !this.#republishing) {
      this.#republishing = true;
      this.#link
        .publish(this.published, this.plant.revision)
        .then(() => this.#log({ username: "system", category: "plc", action: "restore", plantId: this.plant.id, description: "Boş PLC-yə avadanlıq siyahısı bərpa edildi" }))
        .catch((e) => console.error("siyahı bərpa olunmadı:", e.message))
        .finally(() => setTimeout(() => (this.#republishing = false), 3000).unref());
    }

    const online = plc.state === "online";
    const slots = this.published?.slots ?? {};
    const sensors = new Map();
    for (const n of this.nodes) {
      if (!isDevice(n)) continue;
      // Yuvada hələ də köhnə avadanlıq ola bilər: yalnız PLC-yə göndərilmiş avadanlıq canlı sayılır.
      const known = slots[n.kind]?.[n.slot] === n.id;
      const raw = online && known ? s[`${n.kind}s`][n.slot - 1] : null;
      const live = raw?.configured ? this.#device(n, raw) : { online: false, ...(known ? {} : { unpublished: true }) };
      if (n.kind === "sensor") sensors.set(n.id, live);
      this.#live.set(n.id, live);
    }
    for (const n of this.nodes) {
      if (n.kind !== "tank" || !n.props.sensorId) continue;
      const m = sensors.get(n.props.sensorId);
      this.#live.set(n.id, m ? { online: m.online, value: m.value ?? null, valueText: m.valueText } : { online: false });
    }

    this.#trackCommands();
    const changed = {};
    for (const [id, live] of this.#live) {
      const pending = this.#commands.get(id)?.status === "sent";
      const json = JSON.stringify(pending ? { ...live, pending: true } : live);
      if (this.#sent.get(id) === json) continue;
      this.#sent.set(id, json);
      changed[id] = JSON.parse(json);
    }
    if (Object.keys(changed).length) this.#emit("live", { plantId: this.plant.id, devices: changed });
    this.#summary();
  }

  #device(n, raw) {
    const fault = raw.fault ? (FAULTS[n.kind]?.[raw.fault] ?? ["unknown", `Naməlum nasazlıq (${raw.fault}).`]) : null;
    if (n.kind !== "sensor") this.#faultAlarm(n, fault);

    if (n.kind === "valve") {
      const position = round(raw.position, 3);
      this.#sample(n, position === null ? null : position * 100, 0.5);
      return {
        online: true, position, estimated: raw.estimated, openLimit: raw.openLimit, closedLimit: raw.closedLimit,
        motion: raw.motion, target: round(raw.target, 3), fault: !!fault, faultText: fault?.[1],
        local: raw.local, interlocked: raw.interlocked, ready: raw.ready, cycles: raw.cycles, lastTravel: raw.lastTravel,
      };
    }
    if (n.kind === "pump") {
      const speed = round(raw.speed, 3);
      this.#sample(n, speed * 100, 0.5);
      return {
        online: true, running: raw.running, motion: raw.motion, speed, speedSet: round(raw.speedSet, 3),
        fault: !!fault, faultText: fault?.[1], local: raw.local, interlocked: raw.interlocked, ready: raw.ready,
        hours: raw.hours, starts: raw.starts,
      };
    }

    const p = n.props;
    const ok = raw.ratio !== null;
    const real = ok ? p.min + raw.ratio * (p.max - p.min) : null;
    this.#check(n, "signal", !ok, "fault", "Ötürücüdən siqnal gəlmir. Naqili və qidalanmanı yoxlayın.");
    // Sərhəddə titrəməsin deyə həyəcan 1 % geri qayıdanda sönür.
    const gap = (p.max - p.min) * 0.01;
    const limit = (code, on, text) => ok && this.#check(n, code, on, "warning", text);
    const open = (code) => this.#alarms.has(`${n.id}|${code}`);
    if (typeof p.low === "number") limit("low", real < p.low + (open("low") ? gap : 0), `Aşağı hədd keçildi: ${withUnit(p.low, p.unit)}`);
    else this.#clear(n.id, "low");
    if (typeof p.high === "number") limit("high", real > p.high - (open("high") ? gap : 0), `Yuxarı hədd keçildi: ${withUnit(p.high, p.unit)}`);
    else this.#clear(n.id, "high");
    this.#sample(n, real, (p.max - p.min) * 0.004);
    return {
      online: true, fault: !ok, faultText: ok ? undefined : "Siqnal yoxdur", warning: open("low") || open("high"),
      value: round(raw.ratio, 3), valueText: ok ? withUnit(real.toFixed(p.decimals), p.unit) : "—",
      reading: round(real, p.decimals),
    };
  }

  snapshot() {
    return {
      plantId: this.plant.id,
      plc: this.plc,
      unpublished: this.unpublished,
      devices: Object.fromEntries([...this.#sent].filter(([id]) => this.#live.has(id)).map(([id, j]) => [id, JSON.parse(j)])),
    };
  }

  summary() {
    const n = (kind) => this.nodes.filter((x) => x.kind === kind).length;
    let faults = 0, warnings = 0, unacked = 0;
    for (const a of this.#alarms.values()) {
      if (a.severity === "fault") faults++;
      else warnings++;
      if (!a.acked_at) unacked++;
    }
    return {
      plantId: this.plant.id, plc: this.plc, unpublished: this.unpublished, faults, warnings, unacked,
      valves: n("valve"), pumps: n("pump"), sensors: n("sensor"),
    };
  }

  #summary() {
    const s = this.summary(), json = JSON.stringify(s);
    if (json === this.#summaryJson) return;
    this.#summaryJson = json;
    this.#emit("summary", s, true);
  }

  // ---- həyəcanlar --------------------------------------------------------------------------------

  #plcAlarms(plc) {
    this.#checkPlant("plc.offline", plc.state === "offline" && this.#link !== null && !this.#link.state.connecting, "fault", plc.text);
    if (plc.state === "online") this.#checkPlant("plc.estop", plc.estop, "fault", "Qəza stopu basılıb. Bütün hərəkət dayandırılıb.");
  }
  #checkPlant(code, on, severity, message) {
    if (on) this.#raise(null, "PLC", code, severity, message);
    else this.#clear(null, code);
  }
  #check(n, code, on, severity, message) {
    if (on) this.#raise(n.id, n.tag, code, severity, message);
    else this.#clear(n.id, code);
  }
  #faultAlarm(n, fault) {
    const prefix = `${n.id}|fault.`;
    for (const key of [...this.#alarms.keys()]) {
      if (key.startsWith(prefix) && key !== prefix + fault?.[0]) this.#clear(n.id, key.slice(n.id.length + 1));
    }
    if (fault) this.#raise(n.id, n.tag, `fault.${fault[0]}`, "fault", fault[1]);
  }

  #raise(nodeId, tag, code, severity, message) {
    const key = `${nodeId ?? ""}|${code}`;
    if (this.#alarms.has(key)) return;
    const { lastInsertRowid } = this.#db.run(
      "INSERT INTO alarms (plant_id, node_id, tag, code, severity, message, raised_at) VALUES (?,?,?,?,?,?,?)",
      this.plant.id, nodeId, tag, code, severity, message, Date.now(),
    );
    const row = this.#db.get("SELECT * FROM alarms WHERE id = ?", lastInsertRowid);
    this.#alarms.set(key, row);
    this.#emit("alarm", { plantId: this.plant.id, alarm: alarmView(row) });
  }

  #clear(nodeId, code, key = `${nodeId ?? ""}|${code}`) {
    const a = this.#alarms.get(key);
    if (!a) return;
    this.#alarms.delete(key);
    this.#db.run("UPDATE alarms SET cleared_at = ? WHERE id = ?", Date.now(), a.id);
    this.#emit("alarm", { plantId: this.plant.id, alarm: alarmView(this.#db.get("SELECT * FROM alarms WHERE id = ?", a.id)) });
  }

  acknowledge(ids, username) {
    const now = Date.now();
    const rows = ids
      ? ids.map((id) => this.#db.get("SELECT * FROM alarms WHERE id = ? AND plant_id = ?", Number(id), this.plant.id)).filter(Boolean)
      : this.#db.all("SELECT * FROM alarms WHERE plant_id = ? AND acked_at IS NULL", this.plant.id);
    for (const a of rows.filter((r) => !r.acked_at)) {
      this.#db.run("UPDATE alarms SET acked_at = ?, acked_by = ? WHERE id = ?", now, username, a.id);
      const row = this.#db.get("SELECT * FROM alarms WHERE id = ?", a.id);
      const key = `${row.node_id ?? ""}|${row.code}`;
      if (this.#alarms.get(key)?.id === row.id) this.#alarms.set(key, row);
      this.#emit("alarm", { plantId: this.plant.id, alarm: alarmView(row) });
    }
    this.#summary();
    return rows.length;
  }

  // ---- əmrlər ------------------------------------------------------------------------------------

  async command(nodeId, action, value, username, ip) {
    const n = this.nodes.find((x) => x.id === nodeId);
    const codes = { valve: VALVE_CODE, pump: PUMP_CODE }[n?.kind];
    if (!codes) throw new ApiError(404, "Bu avadanlıq idarə olunmur.");
    const code = codes[action];
    if (!code) throw new ApiError(400, "Belə əmr yoxdur.");
    const needsValue = action === "goto" || action === "speed";
    if (needsValue && !(value >= 0 && value <= 100)) throw new ApiError(400, "Dəyər 0 ilə 100 arasında olmalıdır.");
    if (this.plc.state !== "online") throw new ApiError(409, `Əmr göndərilmədi. ${this.plc.text}`);
    if (!this.#live.get(nodeId)?.online) throw new ApiError(409, "Bu avadanlıq hələ PLC-yə göndərilməyib.");

    const percent = needsValue ? value : action === "open" ? 100 : action === "start" ? (value ?? 100) : null;
    const { lastInsertRowid: id } = this.#db.run(
      "INSERT INTO commands (plant_id, node_id, tag, username, action, value, status, created_at) VALUES (?,?,?,?,?,?,'sent',?)",
      this.plant.id, nodeId, n.tag, username, action, percent, Date.now(),
    );
    const c = { id, nodeId, kind: n.kind, action, value: percent, status: "sent", sentAt: Date.now(), limit: this.#timeLimit(n) };
    const previous = this.#commands.get(nodeId);
    this.#commands.set(nodeId, c);
    this.#update();
    try {
      await this.#link.command(n.kind, n.slot, code, (percent ?? 0) / 100);
    } catch (e) {
      const reason = e instanceof PlcRefused ? e.message : "PLC ilə əlaqə kəsildi. Əmrin çatıb-çatmadığı məlum deyil.";
      if (this.#commands.get(nodeId) === c) {
        if (previous?.status === "accepted") this.#commands.set(nodeId, previous);
        else this.#commands.delete(nodeId);
      }
      this.#finish(c, "rejected", reason);
      this.#log({ username, category: "command", action, plantId: this.plant.id, description: `${n.tag}: ${label(action, percent)}. Qəbul edilmədi: ${reason}`, ip });
      throw new ApiError(409, reason, { commandId: id });
    }
    if (previous?.status === "accepted") this.#finish(previous, "replaced", "Yeni əmr verildi.");
    c.status = "accepted";
    c.acceptedAt = Date.now();
    this.#db.run("UPDATE commands SET status = 'accepted' WHERE id = ? AND status = 'sent'", id);
    this.#emitCommand(id);
    this.#log({ username, category: "command", action, plantId: this.plant.id, description: `${n.tag}: ${label(action, percent)}`, ip });
    return commandView(this.#db.get("SELECT * FROM commands WHERE id = ?", id));
  }

  #timeLimit(n) {
    return n.kind === "valve" ? (n.props.travel * 1.5 + 8) * 1000 : (n.props.feedback + 8) * 1000;
  }

  #trackCommands() {
    const now = Date.now();
    for (const [id, c] of this.#commands) {
      if (c.status !== "accepted" || now - c.acceptedAt < 300) continue;
      const l = this.#live.get(id);
      if (!l?.online) {
        if (now - c.acceptedAt > c.limit) this.#finish(c, "failed", "Nəticə məlum deyil: PLC ilə əlaqə kəsildi.", true);
        continue;
      }
      const still = l.motion === "none";
      const done = {
        open: l.openLimit, close: l.closedLimit, stop: c.kind === "valve" ? still : !l.running && still,
        goto: still && Math.abs((l.position ?? -1) * 100 - c.value) <= 2, reset: !l.fault,
        start: l.running && still, speed: Math.abs((l.speed ?? 0) * 100 - c.value) <= 3 || !l.running,
      }[c.action];
      if (done) this.#finish(c, "done", null, true);
      else if (l.fault && c.action !== "reset") this.#finish(c, "failed", l.faultText, true);
      else if (l.local) this.#finish(c, "failed", "Avadanlıq yerli rejimə keçirildi.", true);
      else if (l.interlocked && c.action !== "reset") this.#finish(c, "failed", "Bloklama işlədi.", true);
      else if (now - c.acceptedAt > c.limit) this.#finish(c, "failed", "Gözlənilən vaxtda nəticə alınmadı.", true);
    }
  }

  #finish(c, status, reason, drop = false) {
    if (drop) this.#commands.delete(c.nodeId);
    this.#db.run("UPDATE commands SET status = ?, reason = ?, finished_at = ? WHERE id = ?", status, reason, Date.now(), c.id);
    this.#emitCommand(c.id);
  }
  #emitCommand(id) {
    this.#emit("command", { plantId: this.plant.id, command: commandView(this.#db.get("SELECT * FROM commands WHERE id = ?", id)) });
  }

  async systemCommand(action, username, ip) {
    if (this.plc.state !== "online") throw new ApiError(409, `Əmr göndərilmədi. ${this.plc.text}`);
    try {
      await this.#link.systemCommand(action);
    } catch (e) {
      throw new ApiError(409, e instanceof PlcRefused ? e.message : "PLC ilə əlaqə kəsildi.");
    }
    const text = { stopAll: "Bütün hərəkəti dayandırdı", closeAll: "Bütün klapanları bağladı", resetAll: "Bütün nasazlıqları sıfırladı" }[action];
    this.#log({ username, category: "command", action, plantId: this.plant.id, description: text, ip });
  }

  /** Planı PLC-yə göndərir. Uğurlu olsa, bazaya yazılacaq məlumatı qaytarır. */
  async publish() {
    if (!this.#link) throw new ApiError(409, "Əvvəlcə PLC ünvanını yazıb əlaqəni yandırın.");
    const c = compileConfig(this.nodes, this.plant.estop_address);
    c.slots = { valve: {}, pump: {}, sensor: {} };
    for (const n of this.nodes) if (isDevice(n)) c.slots[n.kind][n.slot] = n.id;
    const revision = this.plant.revision >= 65535 ? 1 : this.plant.revision + 1;
    this.#republishing = true;
    try {
      await this.#link.publish(c, revision);
    } catch (e) {
      throw new ApiError(409, e instanceof PlcRefused ? e.message : "PLC ilə əlaqə kəsildi. Siyahını yenidən göndərin.");
    } finally {
      // Yolda olan sorğu hələ köhnə (boş) siyahını göstərə bilər: bərpa dərhal işə düşməsin.
      setTimeout(() => (this.#republishing = false), 3000).unref();
    }
    return { revision, published: JSON.stringify(c) };
  }

  // ---- tarixçə -----------------------------------------------------------------------------------

  #sample(n, value, step) {
    const now = Date.now(), last = this.#lastSample.get(n.id);
    const changed = !last || (value === null) !== (last.value === null) || Math.abs(value - last.value) >= step;
    if (last && !(changed && now - last.at >= 1000) && now - last.at < 60000) return;
    // Uzun müddət dəyişməyib, sonra dəyişibsə, qrafikdə maili xətt yox, dirsək görünsün.
    if (last && changed && now - last.at > 1500) this.#samples.push([this.plant.id, n.id, now - 1, last.value]);
    this.#lastSample.set(n.id, { at: now, value });
    this.#samples.push([this.plant.id, n.id, now, value]);
  }

  #flush() {
    if (!this.#samples.length) return;
    const rows = this.#samples;
    this.#samples = [];
    try {
      this.#db.tx(() => {
        for (const r of rows) this.#db.run("INSERT OR REPLACE INTO samples VALUES (?,?,?,?)", ...r);
      });
    } catch (e) {
      console.error("tarixçə yazılmadı:", e.message);
    }
  }
}

const label = (action, v) => (v === null || action === "open" ? ACTION_TEXT[action] : `${ACTION_TEXT[action]} ${v}%`);

function highestSlots(published) {
  const top = (k) => Math.max(0, ...Object.keys(published.slots?.[k] ?? {}).map(Number));
  return { valve: top("valve"), pump: top("pump"), sensor: top("sensor") };
}

export const alarmView = (a) => ({
  id: a.id, plantId: a.plant_id, nodeId: a.node_id, tag: a.tag, code: a.code, severity: a.severity, message: a.message,
  raisedAt: a.raised_at, clearedAt: a.cleared_at, ackedAt: a.acked_at, ackedBy: a.acked_by,
});
export const commandView = (c) => ({
  id: c.id, plantId: c.plant_id, nodeId: c.node_id, tag: c.tag, username: c.username, action: c.action, value: c.value,
  status: c.status, reason: c.reason, createdAt: c.created_at, finishedAt: c.finished_at,
});
