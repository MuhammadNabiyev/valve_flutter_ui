const COLORS = { normal: "#8B999B", unknown: "#94A2A3", open: "#6CCB9F", running: "#6CCB9F", closed: "#8B999B", stopped: "#8B999B", moving: "#86C5EA", warning: "#F0A340", fault: "#F4716C", offline: "#94A2A3", local: "#C3AEDD", interlocked: "#D9A27A" };
const MEDIA = { water: ["#4E93AE", "#A5D8E6"], steam: ["#8E9B9D", "#D3DBDB"], oil: ["#A2824A", "#DDBE83"], gas: ["#86A05C", "#C3D89A"], chemical: ["#B07A86", "#E2B4BD"] };
const words = { unknown: "Nam\u0259lum", open: "A\xE7\u0131q", closed: "Ba\u011Fl\u0131", running: "\u0130\u015Fl\u0259yir", stopped: "Dayan\u0131b", moving: "A\xE7\u0131l\u0131r", warning: "X\u0259b\u0259rdarl\u0131q", fault: "Nasazl\u0131q", offline: "\u018Flaq\u0259 yoxdur", local: "Yerli idar\u0259", interlocked: "Kilidl\u0259nib" };
const paths = { unknown: '<path d="M8 11v.1M6 5a2 2 0 1 1 3 1.7c-1 .6-1 1-1 1.8"/><circle cx="8" cy="8" r="6"/>', open: '<circle cx="8" cy="8" r="4.5"/>', running: '<path d="m5 3 8 5-8 5Z"/>', closed: '<path fill="currentColor" stroke="none" d="M4 4h8v8H4z"/>', stopped: '<path fill="currentColor" stroke="none" d="M4 4h8v8H4z"/>', moving: '<path d="m3 7 5-4 5 4M3 12l5-4 5 4"/>', closing: '<path d="m3 4 5 4 5-4M3 9l5 4 5-4"/>', fault: '<path d="M5 1.5h6l3.5 3.5v6L11 14.5H5L1.5 11V5Z"/><path d="M8 4.5v4M8 11v.2"/>', warning: '<path d="M8 1.5 15 14H1Z M8 6v3M8 11v.2"/>', offline: '<path stroke-dasharray="2 2" d="M2 2h12v12H2z"/><path d="m5 10 2-2m2-2 2-2M5 5l6 6"/>', local: '<path d="M5 8V3a1 1 0 0 1 2 0v4-5a1 1 0 0 1 2 0v5-4a1 1 0 0 1 2 0v5-2a1 1 0 0 1 2 0v4c0 6-7 6-9 3L2 9a1 1 0 0 1 2-1l1 2"/>', interlocked: '<rect x="3" y="7" width="10" height="7" rx="1"/><path d="M5 7V4a3 3 0 0 1 6 0v3M8 10v1.5"/>' };
const clamp = (x, a = 0, b = 1) => Number.isFinite(x) ? Math.max(a, Math.min(b, x)) : a;
function state(n, l) {
  if (!l) return "unknown";
  if (l.online === false) return "offline";
  for (const k of ["fault", "interlocked", "local", "warning"]) if (l[k]) return k;
  if (l.motion && l.motion !== "none") return "moving";
  if (n.kind === "pump") return l.running === true ? "running" : l.running === false ? "stopped" : "unknown";
  if (n.kind === "valve") return l.position == null ? "unknown" : l.position > 0.995 ? "open" : l.position < 5e-3 ? "closed" : "open";
  if (["sensor", "tank"].includes(n.kind) && Number.isFinite(l.value)) return "normal";
  return "unknown";
}
function value(n, l) {
  const s = state(n, l);
  if (!l || s === "offline") return s === "offline" ? words[s] : "\u2014";
  if (n.kind === "sensor" || n.kind === "tank") return l.valueText ?? (l.value == null ? "\u2014" : Math.round(clamp(l.value) * 100) + "%");
  if (["fault", "interlocked", "local", "warning"].includes(s)) return words[s];
  if (n.kind === "pump") return `${words[s]}${l.running && l.speed != null ? " " + Math.round(clamp(l.speed) * 100) + "%" : ""}`;
  if (n.kind === "valve") return `${s === "moving" ? (l.motion === "closing" ? "Ba\u011Flan\u0131r" : "A\xE7\u0131l\u0131r") + " " : ""}${l.position == null ? "\u2014" : Math.round(clamp(l.position) * 100) + "%"}`;
  return words[s];
}
function icon(s, l) {
  if (s === "moving" && l?.motion === "closing") return `<svg viewBox="0 0 16 16" style="color:${COLORS[s]}" aria-hidden="true">${paths.closing}</svg>`;
  return `<svg viewBox="0 0 16 16" style="color:${COLORS[s]}" aria-hidden="true">${s === "normal" ? '<circle cx="8" cy="8" r="4.5"/>' : paths[s] ?? paths.unknown}</svg>`;
}
export {
  COLORS,
  MEDIA,
  clamp,
  icon,
  state,
  value
};
