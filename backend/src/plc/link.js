import { EventEmitter } from "node:events";
import ModbusRTU from "modbus-serial";
import {
  CONFIG_RESULT_TEXT, HR, MAGIC, MAP_VERSION, RESULT_TEXT, SYSTEM_CODE,
  decodePump, decodeSensor, decodeSystem, decodeValve,
} from "./registers.js";

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const nextSeq = (last) => (last >= 65535 ? 1 : last + 1);

/** PLC-nin əmri qəbul etməməsi. İstifadəçiyə olduğu kimi göstərilir. */
export class PlcRefused extends Error {}

/**
 * Bir PLC ilə əlaqə: oxuma dövrü, ürək döyüntüsü, əmrlər, konfiqurasiya.
 *   "state"  ({online, reason, system, valves, pumps, sensors}) hər uğurlu dövrdə və əlaqə itəndə
 */
export class PlcLink extends EventEmitter {
  #client = null;
  #queue = Promise.resolve();
  #closed = false;
  #beat = 0;
  #beatAt = 0;
  #plcBeat = { value: -1, at: 0 };
  #busy = new Map(); // "valve:3" -> gözləyən əmrin vədi
  used = { valve: 0, pump: 0, sensor: 0 };
  state = { online: false, connecting: true, reason: "PLC-yə qoşulur…", system: null, valves: [], pumps: [], sensors: [] };

  constructor({ host, port, unit, pollMs }) {
    super();
    Object.assign(this, { host, port, unit, pollMs });
  }

  start() {
    this.#loop();
    return this;
  }

  async stop() {
    this.#closed = true;
    await this.#drop();
  }

  async #drop() {
    const c = this.#client;
    this.#client = null;
    if (c) await new Promise((r) => { c.close(r); setTimeout(r, 300); });
  }

  /** Modbus müraciətləri bir-bir gedir: PLC-nin MB_SERVER bloku bir bağlantıya xidmət edir. */
  #io(fn) {
    const job = this.#queue.then(() => {
      if (!this.#client) throw new Error("PLC ilə əlaqə yoxdur");
      return fn(this.#client);
    });
    this.#queue = job.catch(() => {});
    return job;
  }
  read = (a, n) => this.#io(async (c) => (await c.readHoldingRegisters(a, n)).data);
  write = (a, values) => this.#io((c) => c.writeRegisters(a, values));

  async #readMany(a, n) {
    const out = [];
    for (let i = 0; i < n; i += 120) out.push(...(await this.read(a + i, Math.min(120, n - i))));
    return out;
  }

  #offline(reason) {
    this.state = { ...this.state, online: false, reason };
    this.emit("state", this.state);
  }

  async #loop() {
    let wait = 1000;
    while (!this.#closed) {
      try {
        const c = new ModbusRTU();
        // Soket xətası həm də oxumanı uğursuz edir, orada emal olunur.
        c.on("error", () => {});
        c.setTimeout(1500);
        await c.connectTCP(this.host, { port: this.port, timeout: 3000 });
        c.setID(this.unit);
        this.#client = c;
        this.#plcBeat = { value: -1, at: Date.now() };
        wait = 1000;
        while (!this.#closed) {
          const t = Date.now();
          await this.#cycle();
          await sleep(Math.max(10, this.pollMs - (Date.now() - t)));
        }
      } catch (e) {
        if (this.#closed) return;
        this.#offline(describe(e, this));
      }
      await this.#drop();
      if (!this.#closed) await sleep(wait);
      wait = Math.min(wait * 1.6, 5000);
    }
  }

  async #cycle() {
    const system = decodeSystem(await this.read(0, 31));
    if (system.magic !== MAGIC) throw new Error("no-program");
    if (system.version !== MAP_VERSION) throw new Error("wrong-version");

    const now = Date.now();
    if (now - this.#beatAt >= 1000) {
      this.#beat = (this.#beat + 1) % 65536;
      await this.write(HR.serverBeat, [this.#beat]);
      this.#beatAt = now;
    }
    if (system.heartbeat !== this.#plcBeat.value) this.#plcBeat = { value: system.heartbeat, at: now };
    else if (now - this.#plcBeat.at > 5000) return this.#offline("PLC STOP vəziyyətindədir: proqram icra olunmur.");

    const slice = (regs, n, size, decode) => Array.from({ length: n }, (_, i) => decode(regs.slice(i * size, i * size + size)));
    const { valve, pump, sensor } = this.used;
    const v = valve ? await this.#readMany(HR.valveStatus, valve * 8) : [];
    const p = pump ? await this.#readMany(HR.pumpStatus, pump * 8) : [];
    const s = sensor ? await this.#readMany(HR.sensorStatus, sensor * 2) : [];
    this.state = {
      online: true, reason: null, system,
      valves: slice(v, valve, 8, decodeValve), pumps: slice(p, pump, 8, decodePump), sensors: slice(s, sensor, 2, decodeSensor),
    };
    this.emit("state", this.state);
  }

  /** Əmri yazır və PLC-nin cavabını gözləyir. Qəbul edilməyibsə PlcRefused. */
  command(kind, slot, code, value = 0) {
    const key = `${kind}:${slot}`;
    const job = (this.#busy.get(key) ?? Promise.resolve()).catch(() => {}).then(() => this.#command(kind, slot, code, value));
    this.#busy.set(key, job);
    job.catch(() => {}).finally(() => this.#busy.get(key) === job && this.#busy.delete(key));
    return job;
  }

  async #command(kind, slot, code, value) {
    if (!this.state.online) throw new PlcRefused("PLC ilə əlaqə yoxdur. Əmr göndərilmədi.");
    const status = (kind === "valve" ? HR.valveStatus : HR.pumpStatus) + (slot - 1) * 8;
    const target = (kind === "valve" ? HR.valveCommand : HR.pumpCommand) + (slot - 1) * 4;
    const seq = nextSeq((await this.read(status + 3, 1))[0]);
    await this.write(target, [Math.round(value * 1000), code, seq]);
    const until = Date.now() + 2000;
    while (Date.now() < until) {
      const [ack, result] = await this.read(status + 3, 2);
      if (ack === seq) {
        if (result === 1) return;
        throw new PlcRefused(RESULT_TEXT[result] ?? `PLC əmri qəbul etmədi (${result}).`);
      }
      await sleep(40);
    }
    throw new PlcRefused("PLC 2 saniyə ərzində cavab vermədi.");
  }

  async systemCommand(action) {
    if (!this.state.online) throw new PlcRefused("PLC ilə əlaqə yoxdur. Əmr göndərilmədi.");
    const seq = nextSeq((await this.read(HR.systemAck, 1))[0]);
    await this.write(HR.systemCommand, [SYSTEM_CODE[action], seq]);
    const until = Date.now() + 2000;
    while (Date.now() < until) {
      if ((await this.read(HR.systemAck, 1))[0] === seq) return;
      await sleep(40);
    }
    throw new PlcRefused("PLC 2 saniyə ərzində cavab vermədi.");
  }

  /** Avadanlıq siyahısını yazır. Yeni revizya nömrəsini qaytarır. */
  async publish(c, revision) {
    if (!this.state.online) throw new PlcRefused("PLC ilə əlaqə yoxdur. Siyahı göndərilmədi.");
    const put = async (base, values) => {
      for (let i = 0; i < values.length; i += 120) await this.write(base + i, values.slice(i, i + 120));
    };
    await put(HR.config, c.regs);
    await put(HR.valveName, c.names.valve);
    await put(HR.pumpName, c.names.pump);
    await put(HR.sensorName, c.names.sensor);
    await this.write(HR.configHeader, [revision, c.count.valve, c.count.pump, c.count.sensor, c.checksum, c.estop]);
    const seq = nextSeq((await this.read(HR.configAck, 1))[0]);
    await this.write(HR.configSeq, [seq]);
    const until = Date.now() + 3000;
    while (Date.now() < until) {
      const [ack, result] = await this.read(HR.configAck, 2);
      if (ack === seq) {
        if (result === 1) return revision;
        throw new PlcRefused(CONFIG_RESULT_TEXT[result] ?? `PLC siyahını qəbul etmədi (${result}).`);
      }
      await sleep(50);
    }
    throw new PlcRefused("PLC 3 saniyə ərzində cavab vermədi.");
  }
}

function describe(e, { host, port }) {
  const text = `${e?.code ?? ""} ${e?.errno ?? ""} ${e?.message ?? e}`;
  if (text.includes("no-program")) return "Bu PLC-də ValveControl proqramı yoxdur. plc/src qovluğundakı proqramı yükləyin.";
  if (text.includes("wrong-version")) return "PLC proqramının versiyası serverə uyğun deyil. PLC proqramını yeniləyin.";
  if (/ECONNREFUSED/.test(text)) return `${host}:${port} cavab verir, amma Modbus TCP bağlıdır.`;
  if (/EHOSTUNREACH|ENETUNREACH|ETIMEDOUT|ENOTFOUND|Timed out|timeout/i.test(text)) return `${host}:${port} ünvanından cavab gəlmir.`;
  return "PLC ilə əlaqə kəsildi, yenidən qoşulur.";
}

/** Saxlamadan əvvəl ünvanı yoxlamaq üçün. */
export async function probe({ host, port, unit }) {
  const c = new ModbusRTU();
  c.on("error", () => {});
  c.setTimeout(1500);
  try {
    await c.connectTCP(host, { port, timeout: 2500 });
    c.setID(unit);
    const s = decodeSystem((await c.readHoldingRegisters(0, 31)).data);
    if (s.magic !== MAGIC) return { ok: false, message: describe(new Error("no-program"), { host, port }) };
    if (s.version !== MAP_VERSION) return { ok: false, message: describe(new Error("wrong-version"), { host, port }) };
    return { ok: true, message: s.revision ? `PLC tapıldı. İşləyən siyahı: ${s.revision}.` : "PLC tapıldı. Hələ avadanlıq siyahısı yoxdur." };
  } catch (e) {
    return { ok: false, message: describe(e, { host, port }) };
  } finally {
    c.close(() => {});
  }
}
