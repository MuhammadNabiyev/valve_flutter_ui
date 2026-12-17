import bcrypt from "bcryptjs";
import { randomInt } from "node:crypto";
import jwt from "jsonwebtoken";
import { z } from "zod";
import { ApiError, parse } from "./http.js";

export const ROLES = ["user", "superuser", "admin"];
const roleLabel = { user: "İzləyici", superuser: "Operator", admin: "Admin" };

const username = z
  .string({ error: "İstifadəçi adını yazın." })
  .trim()
  .min(3, "İstifadəçi adı ən azı 3 simvol olmalıdır.")
  .max(40, "İstifadəçi adı 40 simvoldan uzun ola bilməz.");
const role = z.enum(ROLES, { error: "Rol yalnız user, superuser və ya admin ola bilər." });

const temporaryPassword = () => Array.from({ length: 12 }, () => randomInt(10)).join("");
// Mövcud olmayan istifadəçi üçün də eyni vaxt sərf olunsun deyə.
const dummyHash = bcrypt.hashSync("x", 10);

export class Auth {
  constructor(db, config, log) {
    this.db = db;
    this.config = config;
    this.log = log;
    if (!db.get("SELECT 1 FROM users LIMIT 1")) {
      db.run(
        `INSERT INTO users (username, password_hash, role, must_change_password, created_at, created_by)
         VALUES ('admin', ?, 'admin', 1, ?, 'system')`,
        bcrypt.hashSync("admin", 10),
        Date.now(),
      );
      console.log("İlk admin yaradıldı: admin / admin. İlk girişdə şifrə dəyişdirilməlidir.");
    }
  }

  view(u) {
    return {
      id: u.id,
      username: u.username,
      role: u.role,
      mustChangePassword: !!u.must_change_password,
      active: !!u.active,
      createdAt: u.created_at,
      createdBy: u.created_by,
      lastLoginAt: u.last_login_at,
    };
  }

  #tokens(u) {
    const claims = { sub: String(u.id), v: u.token_version };
    const { tokenSecret, accessMinutes, refreshDays } = this.config;
    return {
      accessToken: jwt.sign({ ...claims, t: "access" }, tokenSecret, { expiresIn: accessMinutes * 60 }),
      refreshToken: jwt.sign({ ...claims, t: "refresh" }, tokenSecret, { expiresIn: refreshDays * 86400 }),
    };
  }

  /** Token etibarlı deyilsə null. Şifrə dəyişəndə və ya istifadəçi bağlananda köhnə tokenlər işləmir. */
  verify(token, type = "access") {
    try {
      const c = jwt.verify(token, this.config.tokenSecret, { algorithms: ["HS256"] });
      if (c.t !== type) return null;
      const u = this.db.get("SELECT * FROM users WHERE id = ?", Number(c.sub));
      return u && u.active && u.token_version === c.v ? u : null;
    } catch {
      return null;
    }
  }

  // ---- giriş -------------------------------------------------------------------------------------

  async login(body, ip) {
    const { username: name, password } = parse(
      z.object({
        username: z.string({ error: "İstifadəçi adını yazın." }).trim().min(1, "İstifadəçi adını yazın."),
        password: z.string({ error: "Şifrəni yazın." }).min(1, "Şifrəni yazın."),
      }),
      body,
    );
    // Eyni kompüterdən işləyən digər növbə operatoru bloklanmasın deyə ad da açara daxildir.
    const source = `${ip}|${name.toLowerCase()}`;
    const now = Date.now();
    const tried = this.db.get("SELECT * FROM login_attempts WHERE source = ?", source);
    if (tried?.lock_until > now) {
      const min = Math.ceil((tried.lock_until - now) / 60000);
      throw new ApiError(423, `Çox sayda uğursuz cəhd. ${min} dəqiqə sonra yenidən cəhd edin.`, {
        lockUntil: tried.lock_until,
      });
    }
    const u = this.db.get("SELECT * FROM users WHERE username = ?", name);
    const ok = await bcrypt.compare(password, u?.password_hash ?? dummyHash);
    if (!u || !ok || !u.active) {
      const n = (tried?.lock_until ? 0 : (tried?.attempts ?? 0)) + 1;
      const locked = n >= this.config.loginAttempts;
      this.db.run(
        `INSERT INTO login_attempts (source, attempts, lock_until) VALUES (?, ?, ?)
         ON CONFLICT(source) DO UPDATE SET attempts = excluded.attempts, lock_until = excluded.lock_until`,
        source,
        n,
        locked ? now + this.config.loginLockMinutes * 60000 : null,
      );
      if (locked) {
        this.log({ username: name, category: "auth", action: "locked", description: `"${name}" üçün giriş bloklandı`, ip });
        throw new ApiError(423, `Çox sayda uğursuz cəhd. Giriş ${this.config.loginLockMinutes} dəqiqəlik bağlandı.`);
      }
      throw new ApiError(401, `İstifadəçi adı və ya şifrə səhvdir. Qalan cəhd: ${this.config.loginAttempts - n}.`);
    }
    this.db.run("DELETE FROM login_attempts WHERE source = ?", source);
    this.db.run("UPDATE users SET last_login_at = ? WHERE id = ?", now, u.id);
    this.log({ username: u.username, category: "auth", action: "login", description: "Sistemə daxil oldu", ip });
    return { ...this.#tokens(u), user: this.view(u) };
  }

  refresh(body) {
    const u = this.verify(body?.refreshToken ?? "", "refresh");
    if (!u) throw new ApiError(401, "Sessiya bitib. Yenidən daxil olun.");
    return { ...this.#tokens(u), user: this.view(u) };
  }

  async changePassword(u, body, ip) {
    const { currentPassword, newPassword } = parse(
      z.object({
        currentPassword: z.string({ error: "Cari şifrəni yazın." }),
        newPassword: z.string({ error: "Yeni şifrəni yazın." }).min(8, "Yeni şifrə ən azı 8 simvol olmalıdır.").max(72),
      }),
      body,
    );
    if (!(await bcrypt.compare(currentPassword, u.password_hash))) throw new ApiError(400, "Cari şifrə səhvdir.");
    if (currentPassword === newPassword) throw new ApiError(400, "Yeni şifrə əvvəlkindən fərqli olmalıdır.");
    this.db.run(
      "UPDATE users SET password_hash = ?, must_change_password = 0, token_version = token_version + 1 WHERE id = ?",
      await bcrypt.hash(newPassword, 10),
      u.id,
    );
    this.log({ username: u.username, category: "auth", action: "password", description: "Şifrəsini dəyişdi", ip });
    const fresh = this.db.get("SELECT * FROM users WHERE id = ?", u.id);
    return { ...this.#tokens(fresh), user: this.view(fresh) };
  }

  // ---- istifadəçilər (yalnız admin) --------------------------------------------------------------

  list() {
    return this.db.all("SELECT * FROM users ORDER BY username").map((u) => this.view(u));
  }

  isAvailable(body) {
    const { username: name } = parse(z.object({ username }), body);
    return !this.db.get("SELECT 1 FROM users WHERE username = ?", name);
  }

  async register(admin, body, ip) {
    const data = parse(z.object({ username, role }), body);
    if (this.db.get("SELECT 1 FROM users WHERE username = ?", data.username)) {
      throw new ApiError(409, "Bu istifadəçi adı artıq mövcuddur.", { field: "username" });
    }
    const password = temporaryPassword();
    const { lastInsertRowid } = this.db.run(
      `INSERT INTO users (username, password_hash, role, must_change_password, created_at, created_by)
       VALUES (?, ?, ?, 1, ?, ?)`,
      data.username,
      await bcrypt.hash(password, 10),
      data.role,
      Date.now(),
      admin.username,
    );
    this.log({
      username: admin.username, category: "user", action: "create", ip,
      description: `"${data.username}" istifadəçisini yaratdı, rol: ${roleLabel[data.role]}`,
    });
    return { user: this.view(this.db.get("SELECT * FROM users WHERE id = ?", lastInsertRowid)), temporaryPassword: password };
  }

  #target(id) {
    const u = this.db.get("SELECT * FROM users WHERE id = ?", Number(id));
    if (!u) throw new ApiError(404, "İstifadəçi tapılmadı.");
    return u;
  }

  #keepOneAdmin(u) {
    const others = this.db.get("SELECT COUNT(*) n FROM users WHERE role = 'admin' AND active = 1 AND id <> ?", u.id);
    if (u.role === "admin" && others.n === 0) throw new ApiError(409, "Sistemdə ən azı bir aktiv admin qalmalıdır.");
  }

  update(admin, id, body, ip) {
    const u = this.#target(id);
    const data = parse(z.object({ role: role.optional(), active: z.boolean().optional() }), body);
    const next = { role: data.role ?? u.role, active: data.active ?? !!u.active };
    if (u.role === "admin" && (next.role !== "admin" || !next.active)) this.#keepOneAdmin(u);
    this.db.run(
      "UPDATE users SET role = ?, active = ?, token_version = token_version + ? WHERE id = ?",
      next.role, next.active ? 1 : 0, next.active ? 0 : 1, u.id,
    );
    this.log({
      username: admin.username, category: "user", action: "update", ip,
      description: `"${u.username}": rol: ${roleLabel[next.role]}, ${next.active ? "aktiv" : "bağlı"}`,
    });
    return this.view(this.#target(id));
  }

  async resetPassword(admin, id, ip) {
    const u = this.#target(id);
    const password = temporaryPassword();
    this.db.run(
      "UPDATE users SET password_hash = ?, must_change_password = 1, token_version = token_version + 1 WHERE id = ?",
      await bcrypt.hash(password, 10), u.id,
    );
    this.db.run("DELETE FROM login_attempts WHERE substr(source, instr(source, '|') + 1) = ?", u.username.toLowerCase());
    this.log({
      username: admin.username, category: "user", action: "reset", ip,
      description: `"${u.username}" üçün yeni müvəqqəti şifrə yaratdı`,
    });
    return { user: this.view(this.#target(id)), temporaryPassword: password };
  }

  remove(admin, id, ip) {
    const u = this.#target(id);
    if (u.id === admin.id) throw new ApiError(409, "Öz hesabınızı silə bilməzsiniz.");
    this.#keepOneAdmin(u);
    this.db.run("DELETE FROM users WHERE id = ?", u.id);
    this.log({ username: admin.username, category: "user", action: "delete", description: `"${u.username}" istifadəçisini sildi`, ip });
  }

  // ---- middleware --------------------------------------------------------------------------------

  /** Daxil olmuş istifadəçi. Müvəqqəti şifrə dəyişdirilməyibsə, yalnız şifrə dəyişmək olar. */
  required = (req, _res, next) => {
    const u = this.verify((req.headers.authorization ?? "").replace(/^Bearer /, ""));
    if (!u) throw new ApiError(401, "Sessiya bitib. Yenidən daxil olun.");
    if (u.must_change_password && !req.path.startsWith("/auth/")) {
      throw new ApiError(403, "Əvvəlcə müvəqqəti şifrəni dəyişin.", { code: "must_change_password" });
    }
    req.user = u;
    next();
  };

  static only =
    (...roles) =>
    (req, _res, next) => {
      if (!roles.includes(req.user.role)) throw new ApiError(403, "Bu əməliyyat üçün icazəniz yoxdur.");
      next();
    };
}

export const adminOnly = Auth.only("admin");
export const operators = Auth.only("admin", "superuser");
