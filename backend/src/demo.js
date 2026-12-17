/** Nümunə zavod: su hazırlama stansiyası, 20 klapan, 5 nasos, 6 ötürücü. Ölçülər uydurmadır. */
export function demoPlant() {
  const nodes = [], edges = [];
  const add = (id, kind, x, y, tag = "", title = "", props = {}, size) => {
    nodes.push({ id, kind, x, y, tag, title, props, ...(size && { w: size[0], h: size[1] }) });
    return id;
  };
  let n = 0;
  const pipe = (from, to, medium = "water", width = 1, points = []) =>
    edges.push({ id: `b${++n}`, from: from.split("."), to: to.split("."), medium, width, points });

  const zone = (id, title, l, t, r, b) => add(id, "zone", (l + r) / 2, (t + b) / 2, "", title, {}, [r - l, b - t]);
  zone("z1", "Xam su qəbulu", 40, 40, 910, 600);
  zone("z2", "Filtrasiya", 980, 40, 1730, 660);
  zone("z3", "Reagent təsərrüfatı", 40, 645, 580, 1000);
  zone("z4", "Təmiz su və paylama", 670, 730, 1730, 1220);

  const valve = (id, x, y, tag, title, props = {}) =>
    add(id, "valve", x, y, tag, title, { style: "gate", mode: "modulating", travel: 12, failSafe: "hold", ...props });
  const pump = (id, x, y, tag, title, permitId, drive = "vfd") =>
    add(id, "pump", x, y, tag, title, { drive, permitId, failSafe: "stop" });
  const sensor = (id, x, y, tag, title, props) => add(id, "sensor", x, y, tag, title, props);
  const tee = (id, x, y) => add(id, "junction", x, y);

  // Yuxarı sıra, soldan sağa: qəbul, birinci qaldırıcı nasoslar, filtrlər
  add("in1", "terminal", 80, 280, "", "Çaydan", { role: "source" });
  add("in2", "terminal", 80, 480, "", "Artezian quyusu", { role: "source" });
  valve("kv101", 190, 280, "KV-101", "Çay suyu girişi", { failSafe: "close" });
  valve("kv102", 190, 480, "KV-102", "Quyu suyu girişi", { failSafe: "close" });
  add("tk101", "tank", 360, 380, "TK-101", "Xam su çəni", { sensorId: "lt101" }, [160, 280]);
  sensor("lt101", 360, 160, "LT-101", "Xam su səviyyəsi", { letters: "LT", min: 0, max: 100, unit: "%", decimals: 0, low: 15, high: 92 });
  for (const [row, y] of [[0, 280], [1, 480]]) {
    valve(`kv10${3 + row}`, 530, y, `KV-10${3 + row}`, `Nasos ${row + 1} sorma`, { style: "butterfly" });
    pump(`p10${1 + row}`, 665, y, `P-10${1 + row}`, `Birinci qaldırıcı ${row + 1}`, `kv10${3 + row}`);
    valve(`kv10${5 + row}`, 800, y, `KV-10${5 + row}`, `Nasos ${row + 1} basqı`, { style: "butterfly" });
  }
  tee("j1", 890, 380);
  tee("j2", 950, 380);
  tee("j3", 1010, 380);
  sensor("pt101", 950, 105, "PT-101", "Basqı təzyiqi", { letters: "PT", min: 0, max: 10, unit: "bar", low: 1, high: 8.5 });

  [200, 380, 560].forEach((y, i) => {
    valve(`kv20${i * 2 + 1}`, 1130, y, `KV-20${i * 2 + 1}`, `Filtr ${i + 1} giriş`, { style: "globe" });
    add(`f20${i + 1}`, "filter", 1260, y, `F-20${i + 1}`, `Filtr ${i + 1}`);
    valve(`kv20${i * 2 + 2}`, 1390, y, `KV-20${i * 2 + 2}`, `Filtr ${i + 1} çıxış`, { style: "globe" });
  });
  tee("j4", 1490, 380);
  tee("j5", 1540, 380);
  sensor("ft201", 1540, 105, "FT-201", "Filtrdən sonra sərf", { letters: "FT", min: 0, max: 400, unit: "m³/saat", decimals: 0 });

  // Aşağı sıra: solda reagent, sağda təmiz su
  add("tk301", "tank", 120, 860, "TK-301", "Reagent çəni", { sensorId: "lt301" }, [120, 160]);
  sensor("lt301", 120, 737, "LT-301", "Reagent səviyyəsi", { letters: "LT", min: 0, max: 100, unit: "%", decimals: 0, low: 20 });
  valve("kv301", 260, 860, "KV-301", "Reagent sorma", { style: "ball", mode: "onoff", travel: 6, failSafe: "close" });
  pump("p301", 385, 860, "P-301", "Dozator", "kv301", "direct");
  valve("kv302", 510, 860, "KV-302", "Reagent verilməsi", { style: "ball", mode: "onoff", travel: 6, failSafe: "close" });

  add("tk201", "tank", 780, 1000, "TK-201", "Təmiz su çəni", { sensorId: "lt201" }, [160, 280]);
  sensor("lt201", 780, 810, "LT-201", "Təmiz su səviyyəsi", { letters: "LT", min: 0, max: 100, unit: "%", decimals: 0, low: 15, high: 95 });
  for (const [row, y] of [[0, 900], [1, 1100]]) {
    valve(`kv40${1 + row}`, 960, y, `KV-40${1 + row}`, `Nasos ${row + 3} sorma`, { style: "butterfly" });
    pump(`p20${1 + row}`, 1095, y, `P-20${1 + row}`, `İkinci qaldırıcı ${row + 1}`, `kv40${1 + row}`);
    valve(`kv40${3 + row}`, 1230, y, `KV-40${3 + row}`, `Nasos ${row + 3} basqı`, { style: "butterfly" });
    valve(`kv40${5 + row}`, 1540, y, `KV-40${5 + row}`, row ? "Sənaye xətti" : "Şəhər xətti", { failSafe: "hold" });
    add(`out${1 + row}`, "terminal", 1655, y, "", row ? "Sənaye" : "Şəhər", { role: "sink" });
  }
  tee("j6", 1320, 1000);
  tee("j7", 1380, 1000);
  tee("j8", 1440, 1000);
  sensor("pt201", 1380, 785, "PT-201", "Şəbəkə təzyiqi", { letters: "PT", min: 0, max: 10, unit: "bar", low: 2, high: 8 });

  pipe("in1.p", "kv101.in"); pipe("kv101.out", "tk101.lt");
  pipe("in2.p", "kv102.in"); pipe("kv102.out", "tk101.lb");
  pipe("lt101.p", "tk101.t");
  pipe("tk101.rt", "kv103.in"); pipe("kv103.out", "p101.in"); pipe("p101.out", "kv105.in"); pipe("kv105.out", "j1.t");
  pipe("tk101.rb", "kv104.in"); pipe("kv104.out", "p102.in"); pipe("p102.out", "kv106.in"); pipe("kv106.out", "j1.b");
  pipe("j1.r", "j2.l", "water", 1.3); pipe("j2.r", "j3.l", "water", 1.3); pipe("pt101.p", "j2.t");
  [["t", 1], ["r", 2], ["b", 3]].forEach(([port, i]) => {
    pipe(`j3.${port}`, `kv20${i * 2 - 1}.in`); pipe(`kv20${i * 2 - 1}.out`, `f20${i}.in`);
    pipe(`f20${i}.out`, `kv20${i * 2}.in`); pipe(`kv20${i * 2}.out`, `j4.${{ t: "t", r: "l", b: "b" }[port]}`);
  });
  pipe("j4.r", "j5.l", "water", 1.3); pipe("ft201.p", "j5.t");
  pipe("j5.b", "tk201.l", "water", 1.3, [[1540, 695], [635, 695], [635, 1000]]);
  pipe("lt301.p", "tk301.t", "chemical"); pipe("tk301.r", "kv301.in", "chemical"); pipe("kv301.out", "p301.in", "chemical");
  pipe("p301.out", "kv302.in", "chemical");
  pipe("kv302.out", "j2.b", "chemical", 1, [[605, 860], [605, 630], [950, 630]]);
  pipe("lt201.p", "tk201.t");
  pipe("tk201.rt", "kv401.in"); pipe("kv401.out", "p201.in"); pipe("p201.out", "kv403.in"); pipe("kv403.out", "j6.t");
  pipe("tk201.rb", "kv402.in"); pipe("kv402.out", "p202.in"); pipe("p202.out", "kv404.in"); pipe("kv404.out", "j6.b");
  pipe("j6.r", "j7.l", "water", 1.3); pipe("j7.r", "j8.l", "water", 1.3); pipe("pt201.p", "j7.t");
  pipe("j8.t", "kv405.in"); pipe("kv405.out", "out1.p"); pipe("j8.b", "kv406.in"); pipe("kv406.out", "out2.p");

  const boundary = [[0, 0], [1770, 0], [1770, 1260], [630, 1260], [630, 1040], [0, 1040]];
  return {
    plant: {
      name: "Nümunə: su hazırlama stansiyası", address: "Sumqayıt", view: "plan",
      anchor: { lat: 40.60632, lng: 49.6171, metersPerUnit: 0.1, rotation: 0 }, boundary,
    },
    design: { nodes, edges, boundary },
  };
}
