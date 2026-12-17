import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { startServer } from "./helpers.js";

let s;
before(async () => (s = await startServer()));
after(() => s.stop());

test("ilk admin şifrəni dəyişmədən heç nə edə bilmir", async () => {
  const r = await s.call("POST", "/auth/login", { username: "admin", password: "admin" });
  assert.equal(r.user.mustChangePassword, true);
  assert.equal((await s.call("GET", "/plants", null, r.accessToken)).code, "must_change_password");
  const short = await s.call("POST", "/auth/change-password", { currentPassword: "admin", newPassword: "123" }, r.accessToken);
  assert.equal(short.status, 400);
  const ok = await s.call("POST", "/auth/change-password", { currentPassword: "admin", newPassword: "yeni-sifre-1" }, r.accessToken);
  assert.equal(ok.user.mustChangePassword, false);
  assert.equal((await s.call("GET", "/plants", null, r.accessToken)).status, 401, "köhnə token artıq işləmir");
  assert.equal((await s.call("GET", "/plants", null, ok.accessToken)).status, 200);
});

test("admin istifadəçi yaradır, rollar öz hüququndan kənara çıxmır", async () => {
  const admin = await s.login("admin", "yeni-sifre-1");
  const made = await s.call("POST", "/auth/register", { username: "Elvin", role: "user" }, admin);
  assert.match(made.temporaryPassword, /^\d{12}$/);
  assert.equal((await s.call("POST", "/auth/register", { username: "elvin", role: "user" }, admin)).status, 409);
  assert.equal((await s.call("POST", "/auth/register", { username: "x1y", role: "root" }, admin)).status, 400);

  const viewer = await s.member(admin, "baxan", "user");
  const operator = await s.member(admin, "novbe", "superuser");
  for (const [m, p] of [["GET", "/users"], ["GET", "/events"], ["POST", "/auth/register"]]) {
    assert.equal((await s.call(m, p, m === "POST" ? {} : null, viewer)).status, 403, p);
    assert.equal((await s.call(m, p, m === "POST" ? {} : null, operator)).status, 403, p);
  }
  assert.equal((await s.call("POST", "/plants", { name: "Zavod" }, viewer)).status, 403);
  const { plant } = await s.call("POST", "/plants", { name: "Zavod" }, operator);
  assert.ok(plant.id);
  assert.equal((await s.call("DELETE", `/plants/${plant.id}`, null, operator)).status, 403);
  assert.equal((await s.call("DELETE", `/plants/${plant.id}`, null, admin)).status, 200);
});

test("üç uğursuz cəhd girişi bağlayır, başqa istifadəçini yox; admin sıfırlayır", async () => {
  const admin = await s.login("admin", "yeni-sifre-1");
  const codes = [];
  for (let i = 0; i < 3; i++) codes.push((await s.call("POST", "/auth/login", { username: "baxan", password: "səhv" })).status);
  assert.deepEqual(codes, [401, 401, 423]);
  assert.equal((await s.call("POST", "/auth/login", { username: "baxan", password: "uzun-sifre-2" })).status, 423);
  assert.equal((await s.call("POST", "/auth/login", { username: "novbe", password: "uzun-sifre-2" })).status, 200);
  const { users } = await s.call("GET", "/users", null, admin);
  const r = await s.call("POST", `/users/${users.find((u) => u.username === "baxan").id}/reset-password`, null, admin);
  assert.equal((await s.call("POST", "/auth/login", { username: "baxan", password: r.temporaryPassword })).status, 200);
});

test("son admin silinmir və bağlanmır; bağlanan istifadəçi dərhal çıxır", async () => {
  const admin = await s.login("admin", "yeni-sifre-1");
  const { users } = await s.call("GET", "/users", null, admin);
  const id = (n) => users.find((u) => u.username === n).id;
  assert.equal((await s.call("DELETE", `/users/${id("admin")}`, null, admin)).status, 409);
  assert.equal((await s.call("PATCH", `/users/${id("admin")}`, { role: "user" }, admin)).status, 409);
  const t = await s.login("novbe", "uzun-sifre-2");
  await s.call("PATCH", `/users/${id("novbe")}`, { active: false }, admin);
  assert.equal((await s.call("GET", "/plants", null, t)).status, 401);
  assert.equal((await s.call("POST", "/auth/login", { username: "novbe", password: "uzun-sifre-2" })).status, 401);
});

test("refresh token yalnız yeniləmə üçündür", async () => {
  const r = await s.call("POST", "/auth/login", { username: "admin", password: "yeni-sifre-1" });
  assert.equal((await s.call("GET", "/plants", null, r.refreshToken)).status, 401);
  assert.equal((await s.call("POST", "/auth/refresh", { refreshToken: r.accessToken })).status, 401);
  assert.ok((await s.call("POST", "/auth/refresh", { refreshToken: r.refreshToken })).accessToken);
});

test("şəbəkədə axtarışa ad və portla cavab verir, başqa paketlərə susur", async () => {
  const { createSocket } = await import("node:dgram");
  const { startDiscovery } = await import("../src/discovery.js");
  const d = startDiscovery({ port: 4000, version: "1.0.0", listenPort: 14001, host: "127.0.0.1" });
  const c = createSocket("udp4");
  const got = [];
  c.on("message", (m) => got.push(JSON.parse(m.toString())));
  await new Promise((r) => c.bind(0, "127.0.0.1", r));
  c.send("salam", 14001, "127.0.0.1");
  c.send("valvecontrol?", 14001, "127.0.0.1");
  await new Promise((r) => setTimeout(r, 200));
  assert.deepEqual(got, [{ name: "ValveControl", version: "1.0.0", port: 4000 }]);
  c.close();
  d.stop();
});
