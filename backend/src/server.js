import { existsSync } from "node:fs";
import { createServer as createHttp } from "node:http";
import { DatabaseSync } from "node:sqlite";
import express from "express";
import { Server as IOServer } from "socket.io";
import { z } from "zod";
import { Auth, adminOnly, operators } from "./auth.js";
import { Db } from "./db.js";
import { demoPlant } from "./demo.js";
import { ApiError, errorHandler, parse } from "./http.js";
import { Plants } from "./plants.js";
import { probe } from "./plc/link.js";

export const VERSION = "1.0.0";

export function createServer(config) {
  const db = new Db(config.databaseFile);
  const app = express();
  const http = createHttp(app);
  const io = new IOServer(http, { serveClient: false, maxHttpBufferSize: 1e5 });

  const log = ({ username, category, action, description, plantId = null, ip = null }) =>
    db.run("INSERT INTO events (at, username, category, action, description, plant_id, ip) VALUES (?,?,?,?,?,?,?)", Date.now(), username, category, action, description, plantId, ip);

  const emit = (event, payload, everyone = false) => io.to(everyone ? "all" : `plant:${payload.plantId}`).emit(event, payload);
  const auth = new Auth(db, config, log);
  const plants = new Plants(db, { emit, log, pollMs: config.pollMs });

  const ip = (req) => (req.socket.remoteAddress ?? "").replace(/^::ffff:/, "");
  const ok = (res, data = {}) => res.json({ success: true, ...data });

  app.disable("x-powered-by");
  app.use(express.json({ limit: "2mb" }));

  // ---- giriş ---------------------------------------------------------------------------------------
  const api = express.Router();
  api.get("/health", (_req, res) => ok(res, { name: "ValveControl", version: VERSION, time: Date.now() }));
  api.post("/auth/login", async (req, res) => ok(res, await auth.login(req.body, ip(req))));
  api.post("/auth/refresh", (req, res) => ok(res, auth.refresh(req.body)));

  api.use(auth.required);
  const dropSockets = (userId) => io.in(`user:${userId}`).disconnectSockets(true);

  api.post("/auth/change-password", async (req, res) => ok(res, await auth.changePassword(req.user, req.body, ip(req))));
  api.post("/auth/logout", (req, res) => {
    log({ username: req.user.username, category: "auth", action: "logout", description: "Sistemdən çıxdı", ip: ip(req) });
    ok(res);
  });
  api.post("/auth/check-username", adminOnly, (req, res) => ok(res, { available: auth.isAvailable(req.body) }));
  api.post("/auth/register", adminOnly, async (req, res) => res.status(201).json({ success: true, ...(await auth.register(req.user, req.body, ip(req))) }));

  api.get("/users", adminOnly, (_req, res) => ok(res, { users: auth.list() }));
  api.patch("/users/:id", adminOnly, (req, res) => {
    const user = auth.update(req.user, req.params.id, req.body, ip(req));
    dropSockets(user.id);
    ok(res, { user });
  });
  api.post("/users/:id/reset-password", adminOnly, async (req, res) => {
    const r = await auth.resetPassword(req.user, req.params.id, ip(req));
    dropSockets(r.user.id);
    ok(res, r);
  });
  api.delete("/users/:id", adminOnly, (req, res) => {
    auth.remove(req.user, req.params.id, ip(req));
    dropSockets(req.params.id);
    ok(res);
  });

  // ---- zavodlar ------------------------------------------------------------------------------------
  api.get("/plants", (_req, res) => ok(res, { plants: plants.list() }));
  api.post("/plants", operators, (req, res) => res.status(201).json({ success: true, plant: plants.create(req.user, req.body, ip(req)) }));
  api.post("/plants/demo", adminOnly, (req, res) => {
    const { plant, design } = demoPlant();
    const p = plants.create(req.user, plant, ip(req));
    res.status(201).json({ success: true, plant: plants.saveDesign(req.user, p.id, { ...design, version: p.version }, ip(req)) });
  });
  api.get("/plants/:id", (req, res) => ok(res, { plant: plants.details(req.params.id) }));
  api.patch("/plants/:id", operators, (req, res) => ok(res, { plant: plants.update(req.user, req.params.id, req.body, ip(req)) }));
  api.delete("/plants/:id", adminOnly, async (req, res) => {
    await plants.remove(req.user, req.params.id, ip(req));
    ok(res);
  });
  api.put("/plants/:id/design", operators, (req, res) => ok(res, { plant: plants.saveDesign(req.user, req.params.id, req.body, ip(req)) }));

  api.put("/plants/:id/plc", adminOnly, (req, res) => ok(res, { plant: plants.savePlc(req.user, req.params.id, req.body, ip(req)) }));
  api.post("/plants/:id/plc/publish", adminOnly, async (req, res) => ok(res, { plant: await plants.publish(req.user, req.params.id, ip(req)) }));
  api.post("/plc/test", adminOnly, async (req, res) => {
    const d = parse(z.object({ host: z.string().trim().min(1, "PLC ünvanını yazın.").regex(/^[A-Za-z0-9.-]+$/, "PLC ünvanı səhvdir."), port: z.number().int().min(1).max(65535), unit: z.number().int().min(0).max(255).default(1) }), req.body);
    ok(res, { result: await probe(d) });
  });

  // ---- idarəetmə -----------------------------------------------------------------------------------
  api.post("/plants/:id/devices/:node/command", operators, async (req, res) => {
    const { action, value } = parse(z.object({ action: z.string(), value: z.number().nullish() }), req.body);
    ok(res, { command: await plants.runtime(req.params.id).command(req.params.node, action, value ?? null, req.user.username, ip(req)) });
  });
  api.post("/plants/:id/command", operators, async (req, res) => {
    const { action } = parse(z.object({ action: z.enum(["stopAll", "closeAll", "resetAll"], { error: "Belə əmr yoxdur." }) }), req.body);
    await plants.runtime(req.params.id).systemCommand(action, req.user.username, ip(req));
    ok(res);
  });
  api.get("/plants/:id/commands", (req, res) => ok(res, { commands: plants.commands(req.params.id, req.query) }));
  api.get("/plants/:id/history/:node", (req, res) => ok(res, plants.history(req.params.id, req.params.node, req.query)));
  api.get("/plants/:id/alarms", (req, res) => ok(res, { alarms: plants.alarms(req.params.id, req.query) }));
  api.post("/plants/:id/alarms/ack", operators, (req, res) => {
    const { ids } = parse(z.object({ ids: z.array(z.number().int()).max(500).nullish() }), req.body);
    ok(res, { acknowledged: plants.runtime(req.params.id).acknowledge(ids ?? null, req.user.username) });
  });

  // ---- jurnal --------------------------------------------------------------------------------------
  api.get("/events", adminOnly, (req, res) => {
    const { category, q, before } = req.query;
    const where = ["id < ?"], args = [Number(before) || Number.MAX_SAFE_INTEGER];
    if (category) where.push("category = ?"), args.push(String(category));
    if (q) where.push("(username LIKE ? OR description LIKE ?)"), args.push(`%${q}%`, `%${q}%`);
    const rows = db.all(`SELECT * FROM events WHERE ${where.join(" AND ")} ORDER BY id DESC LIMIT 100`, ...args);
    ok(res, { events: rows.map(({ plant_id: plantId, ...e }) => ({ ...e, plantId })) });
  });

  // ---- xəritə --------------------------------------------------------------------------------------
  const map = existsSync(config.mapFile) ? new DatabaseSync(config.mapFile, { readOnly: true }) : null;
  const tile = map?.prepare("SELECT tile_data d FROM tiles WHERE zoom_level = ? AND tile_column = ? AND tile_row = ?");
  api.get("/map", (_req, res) => {
    const meta = map ? Object.fromEntries(map.prepare("SELECT name, value FROM metadata WHERE name IN ('bounds','maxzoom')").all().map((r) => [r.name, r.value])) : {};
    ok(res, { available: !!map, bounds: meta.bounds?.split(",").map(Number) ?? null, maxZoom: Number(meta.maxzoom ?? 14) });
  });
  // Xəritə açıq məlumatdır (OpenStreetMap), ona görə token tələb etmir.
  app.get("/tiles/:z/:x/:y", (req, res) => {
    const [z, x, y] = [req.params.z, req.params.x, req.params.y.replace(/\.pbf$/, "")].map(Number);
    if (![z, x, y].every(Number.isInteger) || z < 0 || z > 22) throw new ApiError(400, "Xəritə ünvanı səhvdir.");
    const r = tile?.get(z, x, 2 ** z - 1 - y);
    if (!r) return res.status(204).end();
    res.set({ "Content-Type": "application/x-protobuf", "Content-Encoding": "gzip", "Cache-Control": "public, max-age=604800" });
    res.end(Buffer.from(r.d));
  });

  api.use((_req, _res) => {
    throw new ApiError(404, "Belə ünvan yoxdur.");
  });
  app.use("/api", api);
  app.use(errorHandler);

  // ---- canlı kanal ---------------------------------------------------------------------------------
  io.use((socket, next) => {
    const u = auth.verify(socket.handshake.auth?.token ?? "");
    if (!u || u.must_change_password) return next(new Error("unauthorized"));
    socket.data.userId = u.id;
    next();
  });
  io.on("connection", (socket) => {
    socket.join(["all", `user:${socket.data.userId}`]);
    socket.on("watch", (plantId, reply) => {
      if (typeof reply !== "function") return;
      for (const room of socket.rooms) if (room.startsWith("plant:")) socket.leave(room);
      try {
        const snapshot = plants.runtime(plantId).snapshot();
        socket.join(`plant:${Number(plantId)}`);
        reply({ success: true, live: snapshot });
      } catch {
        reply({ success: false, message: "Zavod tapılmadı." });
      }
    });
  });

  const purge = () => db.run("DELETE FROM samples WHERE at < ?", Date.now() - config.historyDays * 86400_000);
  purge();
  const purgeTimer = setInterval(purge, 6 * 3600_000);

  return {
    db, plants, http,
    listen: (port = config.port) => new Promise((resolve, reject) => {
      http.once("error", reject);
      http.listen(port, config.host, () => resolve(http.address().port));
    }),
    async close() {
      clearInterval(purgeTimer);
      await plants.stop();
      await io.close();
      map?.close();
      db.close();
    },
  };
}
