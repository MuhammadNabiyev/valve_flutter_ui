/** Registr xəritəsi. İnsan üçün izahı: plc/REGISTER_MAP.md. PLC kodu ilə birlikdə dəyişir. */

export const NOT_WIRED = 65535;
export const LIMITS = { valve: 64, pump: 32, sensor: 64 };

export const HR = {
  magic: 0, version: 1, heartbeat: 2, status: 3, configAck: 8, configResult: 9, revision: 10, systemAck: 14,
  serverBeat: 20, systemCommand: 21, systemSeq: 22, configSeq: 24, configHeader: 25,
  valveStatus: 100, pumpStatus: 700, sensorStatus: 1000,
  valveCommand: 2000, pumpCommand: 2300,
  config: 3000, valveConfig: 3000, pumpConfig: 3800, sensorConfig: 4200, configEnd: 4456,
  valveName: 5000, pumpName: 5400, sensorName: 5600,
};
export const MAGIC = 0x5643;
export const MAP_VERSION = 1;

export const VALVE_CODE = { open: 1, close: 2, goto: 3, stop: 4, reset: 5 };
export const PUMP_CODE = { start: 1, stop: 2, speed: 3, reset: 5 };
export const SYSTEM_CODE = { resetAll: 1, stopAll: 2, closeAll: 3 };

export const RESULT_TEXT = {
  2: "Avadanlıq yerli rejimdədir. Seçici açarı \"uzaqdan\" vəziyyətinə keçirin.",
  3: "Qəza stopu basılıb.",
  4: "Nasazlıq var. Səbəbi aradan qaldırıb sıfırlayın.",
  5: "Bu avadanlıq belə əmri dəstəkləmir.",
  6: "Nasosun şərt klapanı bağlıdır. Əvvəlcə klapanı açın.",
};

export const FAULTS = {
  valve: {
    1: ["travel", "Klapan vaxtında son vəziyyətə çatmadı. İlişib və ya son açar işləmir."],
    2: ["limits", "Açıq və bağlı son açarları eyni vaxtda işləyir. Son açarları yoxlayın."],
    3: ["motor", "Mühərrik mühafizəsi işləyib. İstilik relesini yoxlayın."],
    4: ["position", "Mövqe ötürücüsündən siqnal gəlmir. Naqili yoxlayın."],
  },
  pump: {
    3: ["motor", "Nasosun mühərrik mühafizəsi işləyib. İstilik relesini yoxlayın."],
    5: ["contactor", "Nasos işə düşmədi: kontaktordan əks əlaqə gəlmədi."],
    6: ["feedback", "Nasos işləyərkən dayandı: əks əlaqə itdi."],
  },
};

export const CONFIG_RESULT_TEXT = {
  2: "PLC siyahını qəbul etmədi, çünki klapan hərəkət edir və ya nasos işləyir. Hamısını dayandırıb yenidən göndərin.",
  3: "PLC siyahını qəbul etmədi: avadanlıq sayı həddən artıqdır.",
  4: "PLC siyahını qəbul etmədi: məlumat yolda pozulub. Yenidən göndərin.",
};

const bit = (w, n) => ((w >> n) & 1) === 1;

export function decodeSystem(r) {
  return {
    magic: r[HR.magic], version: r[HR.version], heartbeat: r[HR.heartbeat],
    estop: bit(r[HR.status], 1), serverSeen: bit(r[HR.status], 2),
    configAck: r[HR.configAck], configResult: r[HR.configResult], revision: r[HR.revision], systemAck: r[HR.systemAck],
  };
}

export function decodeValve(r) {
  const s = r[0];
  const opening = bit(s, 2), closing = bit(s, 3), measured = bit(s, 8);
  const openLimit = bit(s, 0), closedLimit = bit(s, 1);
  const known = measured || openLimit || closedLimit || opening || closing || (r[1] > 0 && r[2] !== 4);
  return {
    configured: bit(s, 9),
    position: known ? r[1] / 1000 : null,
    estimated: known && !measured && !openLimit && !closedLimit,
    openLimit, closedLimit,
    motion: opening ? "opening" : closing ? "closing" : "none",
    fault: r[2], local: bit(s, 5), interlocked: bit(s, 6), ready: bit(s, 7),
    target: r[5] / 1000, lastTravel: r[6] / 10, cycles: r[7], ack: r[3], result: r[4],
  };
}

export function decodePump(r) {
  const s = r[0];
  return {
    configured: bit(s, 9), running: bit(s, 0),
    motion: bit(s, 1) ? "opening" : bit(s, 2) ? "closing" : "none",
    speed: r[1] / 1000, speedSet: r[5] / 1000,
    fault: r[2], local: bit(s, 5), interlocked: bit(s, 6), ready: bit(s, 7),
    hours: r[6], starts: r[7], ack: r[3], result: r[4],
  };
}

/** 4-20 mA: 0..27648. Siqnal etibarsızdırsa null. */
export function decodeSensor(r) {
  const raw = r[0] > 32767 ? r[0] - 65536 : r[0];
  return { configured: bit(r[1], 1), ratio: bit(r[1], 0) ? Math.min(1, Math.max(0, raw / 27648)) : null };
}

export function encodeName(text) {
  // Hərfin ortasından kəsilməsin deyə simvol-simvol qısaldılır.
  let s = text;
  while (Buffer.byteLength(s) > 12) s = [...s].slice(0, -1).join("");
  const b = Buffer.alloc(12);
  b.write(s, "utf8");
  return [0, 2, 4, 6, 8, 10].map((i) => b.readUInt16BE(i));
}

export const formatDigital = (area, a) => (a === NOT_WIRED ? "—" : `${area}${a >> 3}.${a & 7}`);
export const formatAnalog = (area, a) => (a === NOT_WIRED ? "—" : `${area}W${a}`);
