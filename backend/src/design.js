/** Zavodun planı: yoxlama, PLC yuvaları, giriş/çıxış ünvanlarının avtomatik verilməsi, PLC siyahısının yığılması. */
import { z } from "zod";
import { ApiError } from "./http.js";
import { HR, LIMITS, NOT_WIRED, encodeName, formatAnalog, formatDigital } from "./plc/registers.js";

const coordinate = z.number({ error: "Koordinat səhvdir." }).min(-100000).max(100000);
const address = z.number().int().min(0).max(NOT_WIRED);

/** Siqnalların növü və ünvan sahəsi. Sıra PLC konfiqurasiyasındakı ilə eynidir. */
export const IO = {
  valve: { diOpen: "DI", diClosed: "DI", diHealthy: "DI", diRemote: "DI", doOpen: "DO", doClose: "DO", aiPosition: "AI" },
  pump: { diRunning: "DI", diHealthy: "DI", diRemote: "DI", doRun: "DO", aqSpeed: "AO", aiSpeed: "AI" },
  sensor: { aiValue: "AI" },
};
const ioSchema = (kind) => z.object(Object.fromEntries(Object.keys(IO[kind]).map((k) => [k, address.optional()]))).optional();

const propsOf = {
  valve: z.looseObject({
    mode: z.enum(["onoff", "modulating"]).default("modulating"),
    travel: z.number({ error: "Gediş müddətini yazın." }).min(1, "Gediş müddəti ən azı 1 saniyə olmalıdır.").max(600).default(30),
    failSafe: z.enum(["hold", "close", "open"]).default("hold"),
    deadband: z.number().min(0.2).max(10).default(1),
    io: ioSchema("valve"),
  }),
  pump: z.looseObject({
    drive: z.enum(["direct", "vfd"]).default("direct"),
    feedback: z.number().min(0.5).max(60).default(3),
    failSafe: z.enum(["run", "stop"]).default("stop"),
    permitId: z.string().nullish(),
    io: ioSchema("pump"),
  }),
  sensor: z.looseObject({
    min: z.number().default(0),
    max: z.number().default(10),
    unit: z.string().max(12).default("bar"),
    decimals: z.number().int().min(0).max(3).default(1),
    low: z.number().nullish(),
    high: z.number().nullish(),
    io: ioSchema("sensor"),
  }),
};

const node = z.object({
  id: z.string().min(1).max(40),
  kind: z.enum(["valve", "pump", "tank", "sensor", "junction", "terminal", "filter", "exchanger", "zone", "label"]),
  x: coordinate, y: coordinate,
  turns: z.number().int().min(0).max(3).default(0),
  w: z.number().min(20).max(20000).nullish(), h: z.number().min(20).max(20000).nullish(),
  tag: z.string().trim().max(24, "Kod 24 simvoldan uzun ola bilməz.").default(""),
  title: z.string().trim().max(80, "Ad 80 simvoldan uzun ola bilməz.").default(""),
  props: z.record(z.string(), z.unknown()).default({}),
});
const edge = z.object({
  id: z.string().min(1).max(40),
  from: z.tuple([z.string(), z.string()]), to: z.tuple([z.string(), z.string()]),
  points: z.array(z.tuple([coordinate, coordinate])).max(60).default([]),
  medium: z.enum(["water", "steam", "oil", "gas", "chemical"]).default("water"),
  width: z.number().min(0.5).max(3).default(1),
});

export const designSchema = z.object({
  version: z.number().int(),
  nodes: z.array(node).max(1000, "Planda 1000-dən çox element ola bilməz."),
  edges: z.array(edge).max(2000),
  boundary: z.array(z.tuple([coordinate, coordinate])).max(200).default([]),
});

const KIND_NAME = { valve: "klapan", pump: "nasos", sensor: "ötürücü" };
export const isDevice = (n) => n.kind in LIMITS;

/** Göndərilən planı yoxlayır, boş yuvaları və ünvanları doldurur. `existing`: bazadakı {id, kind, slot}. */
export function prepareDesign(design, existing, estop) {
  const ids = new Set();
  for (const n of design.nodes) {
    if (ids.has(n.id)) throw new ApiError(400, `"${n.tag || n.id}" iki dəfə göndərilib.`);
    ids.add(n.id);
  }
  for (const e of design.edges) {
    if (!ids.has(e.from[0]) || !ids.has(e.to[0])) throw new ApiError(400, "Borunun ucu olmayan avadanlığa bağlıdır.");
  }

  const tags = new Map();
  for (const n of design.nodes.filter(isDevice)) {
    if (!n.tag) throw new ApiError(400, `Hər ${KIND_NAME[n.kind]} üçün kod yazılmalıdır (məsələn KV-101).`, { nodeId: n.id, field: "tag" });
    const key = n.tag.toLowerCase();
    if (tags.has(key)) throw new ApiError(400, `"${n.tag}" kodu iki avadanlıqda var.`, { nodeId: n.id, field: "tag" });
    tags.set(key, n.id);
    const r = propsOf[n.kind].safeParse(n.props);
    if (!r.success) {
      const i = r.error.issues[0];
      throw new ApiError(400, `${n.tag}: ${i.message}`, { nodeId: n.id, field: i.path.join(".") });
    }
    n.props = r.data;
    if (n.kind === "sensor" && n.props.max <= n.props.min) {
      throw new ApiError(400, `${n.tag}: ölçü aralığının sonu əvvəlindən böyük olmalıdır.`, { nodeId: n.id, field: "max" });
    }
    if (n.kind === "pump" && n.props.permitId) {
      const v = design.nodes.find((x) => x.id === n.props.permitId);
      if (v?.kind !== "valve") n.props.permitId = null;
    }
  }

  // Yuvalar: avadanlıq yuvasını heç vaxt dəyişmir, yeni gələn ən kiçik boş yuvanı alır.
  const slots = { valve: new Map(), pump: new Map(), sensor: new Map() };
  const known = new Map(existing.filter((e) => e.slot).map((e) => [e.id, e]));
  const devices = design.nodes.filter(isDevice);
  for (const n of devices) {
    const k = known.get(n.id);
    if (k?.kind === n.kind) slots[n.kind].set(k.slot, n);
  }
  for (const n of devices) {
    const k = known.get(n.id);
    if (k?.kind === n.kind) {
      n.slot = k.slot;
      continue;
    }
    let s = 1;
    while (slots[n.kind].has(s)) s++;
    if (s > LIMITS[n.kind]) {
      throw new ApiError(400, `Bir PLC ən çox ${LIMITS[n.kind]} ${KIND_NAME[n.kind]} idarə edə bilər.`, { nodeId: n.id });
    }
    slots[n.kind].set(s, n);
    n.slot = s;
  }
  assignIo(devices, estop);
  return design;
}

/** Bu siqnallar olmadan avadanlıq işləyə bilməz, "qoşulmayıb" seçilə bilməz. */
const REQUIRED = new Set(["doOpen", "doClose", "aiPosition", "doRun", "aqSpeed", "aiValue"]);

/** Ünvanı verilməmiş siqnallara boş yer tapır, eyni ünvanın iki dəfə işlənməsinə icazə vermir. */
function assignIo(devices, estop) {
  const used = { DI: new Map(), DO: new Map(), AI: new Map(), AO: new Map() };
  const label = { DI: (a) => formatDigital("I", a), DO: (a) => formatDigital("Q", a), AI: (a) => formatAnalog("I", a), AO: (a) => formatAnalog("Q", a) };
  if (estop !== NOT_WIRED) used.DI.set(estop, { tag: "Qəza stopu", id: null });

  for (const n of devices) {
    n.props.io ??= {};
    for (const [name, area] of Object.entries(IO[n.kind])) {
      const a = n.props.io[name];
      if (a === undefined || a === NOT_WIRED) continue;
      const max = area === "DI" || area === "DO" ? 255 * 8 + 7 : 2046;
      if (a > max || ((area === "AI" || area === "AO") && (a < 256 || a % 2))) {
        throw new ApiError(400, `${n.tag}: ${label[area](a)} ünvanı yararsızdır.`, { nodeId: n.id, field: `io.${name}` });
      }
      const other = used[area].get(a);
      if (other) {
        throw new ApiError(400, `${label[area](a)} ünvanı həm ${other.tag}, həm ${n.tag} üçün yazılıb.`, { nodeId: n.id, field: `io.${name}` });
      }
      used[area].set(a, n);
    }
  }

  // Bir avadanlığın siqnalları modulda yan-yana dursun: DI dörd-dörd, DO iki-iki verilir.
  const free = (area, size) => {
    for (let a = area === "AI" || area === "AO" ? 256 : area === "DI" ? 8 : 0; ; a += size) {
      const step = area === "AI" || area === "AO" ? 2 : 1;
      let ok = true;
      for (let k = 0; k < size; k += step) if (used[area].has(a + k)) ok = false;
      if (ok) return a;
    }
  };
  for (const n of devices) {
    const io = n.props.io;
    const needs = (name) => {
      if (n.kind === "valve" && name === "aiPosition") return n.props.mode === "modulating";
      if (n.kind === "pump" && (name === "aqSpeed" || name === "aiSpeed")) return n.props.drive === "vfd";
      return true;
    };
    for (const [area, size] of [["DI", 4], ["DO", n.kind === "valve" ? 2 : 1], ["AI", 2], ["AO", 2]]) {
      const names = Object.keys(IO[n.kind]).filter((k) => IO[n.kind][k] === area);
      const missing = names.filter((k) => needs(k) && (io[k] === undefined || (io[k] === NOT_WIRED && REQUIRED.has(k))));
      for (const k of names) if (!needs(k)) io[k] = NOT_WIRED;
      if (!missing.length) continue;
      const whole = missing.length === names.length && size > 1 && area[0] === "D";
      const base = whole ? free(area, size) : 0;
      missing.forEach((k) => {
        const a = whole ? base + names.indexOf(k) : free(area, area[0] === "D" ? 1 : 2);
        io[k] = a;
        used[area].set(a, n);
      });
    }
  }
}

/** PLC-yə yazılacaq registrlər. `nodes`: {kind, slot, tag, id, props}. */
export function compileConfig(nodes, estop) {
  const regs = new Array(HR.configEnd - HR.config).fill(0);
  const names = { valve: new Array(64 * 6).fill(0), pump: new Array(32 * 6).fill(0), sensor: new Array(64 * 6).fill(0) };
  const count = { valve: 0, pump: 0, sensor: 0 };
  const slotOf = new Map(nodes.map((n) => [n.id, n.slot]));
  const put = (base, stride, slot, row) => row.forEach((v, i) => (regs[base - HR.config + (slot - 1) * stride + i] = v));
  const wired = (v) => v ?? NOT_WIRED;

  for (const { kind, slot, tag, props: p } of nodes) {
    if (!(kind in LIMITS) || !slot) continue;
    const io = p.io;
    count[kind]++;
    encodeName(tag).forEach((v, i) => (names[kind][(slot - 1) * 6 + i] = v));
    if (kind === "valve") {
      put(HR.valveConfig, 12, slot, [
        p.mode === "modulating" ? 2 : 1,
        wired(io.diOpen), wired(io.diClosed), wired(io.diHealthy), wired(io.diRemote),
        wired(io.doOpen), wired(io.doClose), wired(io.aiPosition),
        Math.round(p.travel * 10), { hold: 0, close: 1, open: 2 }[p.failSafe], Math.round(p.deadband * 10),
      ]);
    } else if (kind === "pump") {
      put(HR.pumpConfig, 12, slot, [
        p.drive === "vfd" ? 2 : 1,
        wired(io.diRunning), wired(io.diHealthy), wired(io.diRemote),
        wired(io.doRun), wired(io.aqSpeed), wired(io.aiSpeed),
        Math.round(p.feedback * 10), p.failSafe === "stop" ? 1 : 0, (p.permitId && slotOf.get(p.permitId)) || 0,
      ]);
    } else {
      put(HR.sensorConfig, 4, slot, [1, wired(io.aiValue)]);
    }
  }
  const checksum = regs.reduce((a, b) => a + b, 0) % 65536;
  return { regs, names, count, checksum, estop };
}

/** İki siyahının eyni olub-olmadığını müqayisə etmək üçün. */
export const fingerprint = (c) => JSON.stringify([c.regs, c.names, c.estop]);
