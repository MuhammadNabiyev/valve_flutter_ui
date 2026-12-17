/** İstifadəçiyə göstərilən xəta. Qalan bütün xətalar "server xətası" kimi gizlədilir. */
export class ApiError extends Error {
  constructor(status, message, extra = {}) {
    super(message);
    this.status = status;
    this.extra = extra;
  }
}

/** Zod sxemi ilə yoxlanmış gövdə. */
export function parse(schema, value) {
  const r = schema.safeParse(value ?? {});
  if (r.success) return r.data;
  const first = r.error.issues[0];
  throw new ApiError(400, first.message, { field: first.path.join(".") });
}

export function errorHandler(err, req, res, _next) {
  if (err instanceof ApiError) {
    return res.status(err.status).json({ success: false, message: err.message, ...err.extra });
  }
  if (err?.type === "entity.parse.failed") {
    return res.status(400).json({ success: false, message: "Sorğunun formatı səhvdir." });
  }
  if (err?.type === "entity.too.large") {
    return res.status(413).json({ success: false, message: "Göndərilən məlumat həddən artıq böyükdür." });
  }
  console.error(`${req.method} ${req.path}`, err);
  res.status(500).json({ success: false, message: "Serverdə xəta baş verdi. Bir az sonra yenidən cəhd edin." });
}
