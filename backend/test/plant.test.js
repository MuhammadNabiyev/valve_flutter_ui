/** Bütün zəncir: server -> Modbus TCP -> real SCL proqramı -> simulyasiya olunan klapanlar və geri. */
import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { io } from "socket.io-client";
import { sleep, startPlc, startServer, until } from "./helpers.js";

const PLC_PORT = 15502;
let s, plc, admin, operator, viewer, plant, socket;
const live = {}, commands = [], alarms = [];

const command = (node, action, value, token = operator) =>
  s.call("POST", `/plants/${plant.id}/devices/${node}/command`, { action, value }, token);
const finished = (id) => until(() => commands.find((c) => c.id === id && c.finishedAt), `əmr ${id} bitsin`, 40000);

before(async () => {
  s = await startServer(); // əvvəl server: simulyator başlamasa da after() onu bağlaya bilsin
  plc = await startPlc(PLC_PORT, 15521);
  admin = await s.admin();
  operator = await s.member(admin, "novbe", "superuser");
  viewer = await s.member(admin, "baxan", "user");
});
after(async () => {
  socket?.close();
  await s?.stop();
  await plc?.stop();
});

test("nümunə zavod yaranır, ünvanlar və yuvalar özü verilir", async () => {
  const r = await s.call("POST", "/plants/demo", null, admin);
  assert.equal(r.status, 201, r.message);
  plant = r.plant;
  assert.equal(plant.valves, 20);
  const io = plant.nodes.filter((n) => n.props.io).flatMap((n) => Object.entries(n.props.io).map(([k, a]) => [k.slice(0, 2), a]));
  for (const area of ["di", "do", "ai", "aq"]) {
    const used = io.filter(([k, a]) => k === area && a !== 65535).map(([, a]) => a);
    assert.equal(new Set(used).size, used.length, `${area} ünvanları təkrarlanmır`);
  }
  assert.ok(!io.some(([k, a]) => k === "di" && a === 0), "I0.0 qəza stopuna aiddir");
});

test("PLC tapılır, siyahı göndərilir, bütün avadanlıq canlı olur", async () => {
  const probe = await s.call("POST", "/plc/test", { host: "127.0.0.1", port: PLC_PORT }, admin);
  assert.equal(probe.result.ok, true, probe.result.message);
  await s.call("PUT", `/plants/${plant.id}/plc`, { host: "127.0.0.1", port: PLC_PORT, enabled: true }, admin);

  socket = io(s.base, { auth: { token: operator }, transports: ["websocket"] });
  socket.on("live", (m) => Object.assign(live, m.devices));
  socket.on("command", (m) => commands.push(m.command));
  socket.on("alarm", (m) => alarms.push(m.alarm));
  await new Promise((r) => socket.emit("watch", plant.id, (a) => r(Object.assign(live, a.live.devices))));

  assert.equal((await command("kv101", "open")).status, 409, "siyahı göndərilməmiş əmr getmir");
  const r = await until(async () => {
    const x = await s.call("POST", `/plants/${plant.id}/plc/publish`, null, admin);
    return x.success && x;
  }, "siyahı qəbul olunsun");
  assert.equal(r.plant.unpublished, false);
  await until(() => live.kv101?.online && live.kv101.ready && live["lt101"]?.online, "canlı məlumat");
  const st = await plc.state();
  assert.equal(st.valves.length, 20);
  assert.equal(st.valves[0].tag, "KV-101", "adlar PLC-yə çatıb");
  assert.deepEqual(st.warnings, []);
});

test("izləyici əmr verə bilmir, operator verir; klapan doğrudan açılır", async () => {
  assert.equal((await command("kv101", "open", null, viewer)).status, 403);
  const r = await command("kv101", "open");
  assert.equal(r.status, 200, r.message);
  assert.equal(r.command.status, "accepted");
  await until(() => live.kv101.motion === "opening" && live.kv101.position > 0.1, "hərəkət");
  const mid = (await plc.state()).valves[0];
  assert.equal(mid.outOpen, true);
  assert.equal((await finished(r.command.id)).status, "done");
  const end = (await plc.state()).valves[0];
  assert.ok(end.position > 0.99, `son açar: ${end.position}`);
  assert.equal(end.outOpen, false, "son açarda mühərrik dayanır");
});

test("istənilən faizə gedir", async () => {
  const r = await command("kv101", "goto", 35);
  assert.equal((await finished(r.command.id)).status, "done");
  assert.ok(Math.abs((await plc.state()).valves[0].position - 0.35) < 0.02);
  assert.equal((await command("kv301", "goto", 50)).message.includes("dəstəkləmir"), true, "sadə klapan faiz qəbul etmir");
  assert.equal((await command("kv101", "goto", 150)).status, 400);
});

test("ilişən klapan nasazlıq və həyəcan verir, sıfırlanandan sonra işləyir", async () => {
  await plc.set("/valve/2?jammed=true");
  const r = await command("kv102", "open");
  const c = await finished(r.command.id);
  assert.equal(c.status, "failed");
  assert.match(c.reason, /İlişib/);
  const a = await until(() => alarms.find((x) => x.nodeId === "kv102" && x.code === "fault.travel"), "həyəcan");
  assert.equal((await command("kv102", "open")).status, 409);
  await plc.set("/valve/2?jammed=false");
  assert.equal((await command("kv102", "reset")).status, 200);
  await until(() => alarms.find((x) => x.id === a.id && x.clearedAt), "həyəcanın sönməsi");
  const open = (await s.call("GET", `/plants/${plant.id}/alarms?scope=open`, null, viewer)).alarms;
  assert.ok(open.some((x) => x.id === a.id), "təsdiqlənməmiş həyəcan siyahıda qalır");
  assert.equal((await s.call("POST", `/plants/${plant.id}/alarms/ack`, { ids: [a.id] }, operator)).acknowledged, 1);
});

test("nasos yalnız klapanı açıq olanda işə düşür", async () => {
  const no = await command("p101", "start", 60);
  assert.equal(no.status, 409);
  assert.match(no.message, /şərt klapanı/);
  const v = await command("kv103", "open");
  await finished(v.command.id);
  const p = await command("p101", "start", 60);
  assert.equal(p.status, 200, p.message);
  await until(() => live.p101.running && Math.abs(live.p101.speed - 0.6) < 0.02, "nasosun sürəti");
  await command("p101", "stop");
  await until(() => !live.p101.running, "nasosun dayanması");
});

test("yerli rejim və qəza stopu əmri aydın səbəblə rədd edir", async () => {
  await plc.set("/valve/1?remote=false");
  await until(() => live.kv101.local, "yerli rejim");
  assert.match((await command("kv101", "open")).message, /yerli rejim/i);
  await plc.set("/valve/1?remote=true");
  await plc.set("/plc?estop=true");
  await until(() => alarms.some((x) => x.code === "plc.estop"), "qəza stopu həyəcanı");
  assert.match((await command("kv104", "open")).message, /Qəza stopu/);
  await plc.set("/plc?estop=false");
  await until(() => !live.kv101.interlocked, "qəza stopunun açılması");
});

test("ötürücü həddi keçəndə xəbərdarlıq gəlir, naqil qırılanda dəyər sıfır göstərilmir", async () => {
  const n = plant.nodes.find((x) => x.id === "pt101");
  await plc.set(`/sensor/${n.slot}?level=0.95`);
  await until(() => live.pt101.warning && live.pt101.reading > 9, "yuxarı hədd");
  await plc.set(`/sensor/${n.slot}?level=0.5&wireBroken=true`);
  await until(() => live.pt101.fault && live.pt101.value === null && live.pt101.valueText === "—", "siqnal itməsi");
  await plc.set(`/sensor/${n.slot}?wireBroken=false`);
});

test("şəbəkə qırılanda vəziyyət köhnəlmiş sayılır, qayıdanda özü bərpa olunur", async () => {
  await plc.set("/plc?network=false");
  await until(() => live.kv101.online === false, "oflayn");
  const r = await command("kv101", "open");
  assert.equal(r.status, 409);
  await plc.set("/plc?network=true");
  await until(() => live.kv101.online, "bərpa", 20000);
});

test("PLC sıfırlananda siyahı saxlanır; hərəkət zamanı yeni siyahı qəbul olunmur", async () => {
  const r = await command("kv104", "open");
  const p = await s.call("POST", `/plants/${plant.id}/plc/publish`, null, admin);
  assert.equal(p.status, 409);
  assert.match(p.message, /hərəkət edir/);
  await finished(r.command.id);
  await plc.set("/plc?restart=true");
  await sleep(500);
  await until(() => live.kv104.online && live.kv104.ready, "PLC-nin qayıtması", 20000);
});

test("planı eyni vaxtda iki nəfər saxlaya bilmir; avadanlığı yalnız admin silir", async () => {
  const d = (await s.call("GET", `/plants/${plant.id}`, null, operator)).plant;
  const body = { version: d.version, nodes: d.nodes, edges: d.edges, boundary: d.boundary };
  const moved = structuredClone(body);
  moved.nodes[5].x += 20;
  assert.equal((await s.call("PUT", `/plants/${plant.id}/design`, moved, operator)).status, 200);
  const stale = await s.call("PUT", `/plants/${plant.id}/design`, body, operator);
  assert.equal(stale.code, "stale");

  const now = (await s.call("GET", `/plants/${plant.id}`, null, operator)).plant;
  const without = { version: now.version, boundary: now.boundary, nodes: now.nodes.filter((n) => n.id !== "kv406"), edges: now.edges.filter((e) => e.from[0] !== "kv406" && e.to[0] !== "kv406") };
  assert.equal((await s.call("PUT", `/plants/${plant.id}/design`, without, operator)).status, 403);

  const bad = structuredClone(now);
  bad.nodes.find((n) => n.id === "kv102").props.io.diOpen = now.nodes.find((n) => n.id === "kv101").props.io.diOpen;
  const r = await s.call("PUT", `/plants/${plant.id}/design`, { version: now.version, nodes: bad.nodes, edges: now.edges, boundary: now.boundary }, operator);
  assert.equal(r.status, 400);
  assert.match(r.message, /I1\.0 ünvanı həm KV-101, həm KV-102/);
});

test("silinmiş klapanın yuvasına gələn yeni klapan köhnənin vəziyyətini göstərmir", async () => {
  const d = (await s.call("GET", `/plants/${plant.id}`, null, admin)).plant;
  const old = d.nodes.find((n) => n.id === "kv406");
  const nodes = d.nodes.map((n) => (n.id === "kv406" ? { ...n, id: "kv900", tag: "KV-900" } : n));
  const edges = JSON.parse(JSON.stringify(d.edges).replaceAll('"kv406"', '"kv900"'));
  const r = await s.call("PUT", `/plants/${plant.id}/design`, { version: d.version, nodes, edges, boundary: d.boundary }, admin);
  assert.equal(r.status, 200, r.message);
  assert.equal(r.plant.nodes.find((n) => n.id === "kv900").slot, old.slot);
  assert.equal(r.plant.unpublished, true);
  await until(() => live.kv900?.unpublished, "göndərilməyib nişanı");
  assert.equal((await command("kv900", "open")).status, 409);
});

test("tarixçə yazılır", async () => {
  await sleep(1200);
  const h = await s.call("GET", `/plants/${plant.id}/history/kv101`, null, viewer);
  assert.ok(h.points.length > 5);
  assert.ok(h.points.some((p) => p.v > 90));
  assert.ok((await s.call("GET", "/events?category=command", null, admin)).events.length > 5);
});
