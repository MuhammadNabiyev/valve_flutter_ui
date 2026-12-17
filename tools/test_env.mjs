/**
 * Test mühiti: boş bazalı server + PLC simulyatoru + proqram.
 *
 *   node tools/test_env.mjs            proqramı özü sürür, hər addımın şəklini test_output/app qovluğuna yazır
 *   node tools/test_env.mjs --serve    yalnız server və PLC-ni qaldırır, proqramı əl ilə açmaq üçün
 *   node tools/test_env.mjs --simulator   PLC simulyatorunun öz pəncərəsini sınayır (test_output/simulator)
 *   node tools/test_env.mjs --3d          3D görünüşü real pəncərədə sınayır (test_output/3d)
 *   node tools/test_env.mjs --text 100    Windows-un mətn ölçüsü başqa olan kompüter (faizlə)
 *   node tools/test_env.mjs --only "ad"   adında bu söz olan testlər
 *
 * Real bazaya və real PLC-yə toxunmur: baza müvəqqəti qovluqdadır, portlar ayrıdır.
 */
import { spawn } from "node:child_process";
import { existsSync, mkdirSync, rmSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { startPlc, startServer } from "../backend/test/helpers.js";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const args = process.argv.slice(2);
const arg = (n) => (args.includes(n) ? args[args.indexOf(n) + 1] : null);
const simulator = args.includes("--simulator"); // PLC bu halda pəncərənin özündədir
const solid = args.includes("--3d");
const shots = join(root, "test_output", simulator ? "simulator" : solid ? "3d" : "app");
const PLC = 15602, CONTROL = 15621;

const mapFile = join(root, "backend/data/map.mbtiles");
console.log("Server və PLC simulyatoru qalxır…");
const [server, plc] = await Promise.all([startServer({ mapFile: existsSync(mapFile) ? mapFile : "none" }), simulator ? null : startPlc(PLC, CONTROL)]);
console.log(`Server  ${server.base}`);
if (plc) console.log(`PLC     127.0.0.1:${PLC}  (nasazlıq vermək üçün http://127.0.0.1:${CONTROL}/state)`);

const stop = async () => {
  await plc?.stop();
  await server.stop();
};

if (args.includes("--serve")) {
  console.log("İlk giriş: admin / admin. Dayandırmaq üçün Ctrl+C.");
  process.on("SIGINT", async () => {
    await stop();
    process.exit(0);
  });
} else {
  if (!arg("--only")) rmSync(shots, { recursive: true, force: true });
  mkdirSync(shots, { recursive: true });
  const defines = { SERVER: server.base, PLC_PORT: PLC, PLC_CONTROL: `http://127.0.0.1:${CONTROL}`, SHOTS: shots.replaceAll("\\", "/"), TEXT_SCALE: arg("--text") ?? 0, TOOLS: join(root, "tools").replaceAll("\\", "/") };
  const cmd = ["test", `integration_test/${simulator ? "simulator" : solid ? "solid" : "app"}_test.dart`, "-d", "windows", ...Object.entries(defines).map(([k, v]) => `--dart-define=${k}=${v}`)];
  if (arg("--only")) cmd.push("--plain-name", `"${arg("--only")}"`);
  const run = spawn("flutter", cmd, { cwd: simulator ? join(root, "simulator") : root, shell: true, stdio: "inherit" });
  const code = await new Promise((r) => run.on("exit", r));
  await stop();
  console.log(code === 0 ? `\nHamısı keçdi. Şəkillər: ${shots}` : `\nTest keçmədi (${code}). Son şəkillər: ${shots}`);
  process.exit(code ?? 1);
}
