/**
 * Zavoda aparılan qovluğu yığır: dist/ValveControl
 *
 *   node tools/release.mjs            hər şey
 *   node tools/release.mjs --no-map   xəritə faylı olmadan (155 MB az)
 *
 * Nəticədə heç nə quraşdırmaq lazım deyil: Node və Visual C++ faylları içindədir.
 */
import { execFileSync, spawnSync } from "node:child_process";
import { cpSync, existsSync, mkdirSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const out = join(root, "dist", "ValveControl");
const withMap = !process.argv.includes("--no-map");
const step = (t) => console.log(`\n— ${t}`);
const run = (cmd, args, cwd) => {
  const r = spawnSync(cmd, args, { cwd, shell: true, stdio: ["ignore", "ignore", "inherit"] });
  if (r.status !== 0) throw new Error(`${cmd} ${args.join(" ")} alınmadı (${r.status})`);
};

/** Təzə Windows-da olmaya bilən Visual C++ faylları proqramın yanına qoyulur. */
function runtime(to) {
  const base = "C:/Program Files/Microsoft Visual Studio/2022";
  for (const edition of existsSync(base) ? readdirSync(base) : []) {
    const msvc = join(base, edition, "VC/Redist/MSVC");
    for (const v of existsSync(msvc) ? readdirSync(msvc) : []) {
      const crt = join(msvc, v, "x64/Microsoft.VC143.CRT");
      if (!existsSync(crt)) continue;
      for (const f of ["msvcp140.dll", "vcruntime140.dll", "vcruntime140_1.dll"]) cpSync(join(crt, f), join(to, f));
      return;
    }
  }
  console.warn("  Visual C++ faylları tapılmadı: müştərinin kompüterində VC++ Redistributable lazım olacaq");
}

rmSync(out, { recursive: true, force: true });
mkdirSync(out, { recursive: true });

step("Operator proqramı");
run("flutter", ["build", "windows", "--release"], root);
cpSync(join(root, "build/windows/x64/runner/Release"), join(out, "Proqram"), { recursive: true });
runtime(join(out, "Proqram"));

step("PLC simulyatoru");
run("flutter", ["build", "windows", "--release"], join(root, "simulator"));
cpSync(join(root, "simulator/build/windows/x64/runner/Release"), join(out, "Simulyator"), { recursive: true });
runtime(join(out, "Simulyator"));

step("Server");
const server = join(out, "Server");
mkdirSync(join(server, "data"), { recursive: true });
cpSync(join(root, "backend/src"), join(server, "src"), { recursive: true });
for (const f of ["package.json", "package-lock.json"]) cpSync(join(root, "backend", f), join(server, f));
run("npm", ["ci", "--omit=dev", "--ignore-scripts", "--no-audit", "--no-fund"], server);
cpSync(process.execPath, join(server, "node.exe"));
// Baza, açarlar və işçi məlumat heç vaxt paketə düşmür, yalnız xəritə.
const map = join(root, "backend/data/map.mbtiles");
if (withMap && existsSync(map)) cpSync(map, join(server, "data/map.mbtiles"));

step("PLC proqramı");
cpSync(join(root, "plc/src"), join(out, "PLC/src"), { recursive: true });
for (const f of ["README.md", "REGISTER_MAP.md"]) cpSync(join(root, "plc", f), join(out, "PLC", f));

// cmd.exe köhnə kodlaşdırma ilə oxuyur: fayllarda yalnız latın hərfləri.
const cmd = (name, lines) => writeFileSync(join(out, name), ["@echo off", ...lines, ""].join("\r\n"));
const node = "node.exe --disable-warning=ExperimentalWarning src\\index.js";
cmd("1 - Server.cmd", ["title ValveControl Server", 'cd /d "%~dp0Server"', node, "pause"]);
cmd("2 - ValveControl.cmd", ['start "" "%~dp0Proqram\\ValveControl.exe"']);
cmd("3 - PLC simulyatoru.cmd", ['start "" "%~dp0Simulyator\\ValveControl-Simulator.exe"']);
cmd("Server - Windows ile birlikde basla (admin).cmd", [
  "net session >nul 2>&1 || (echo Bu fayli sag duyme ile \"Run as administrator\" acin. & pause & exit /b 1)",
  `schtasks /create /f /tn "ValveControl Server" /sc onstart /ru SYSTEM /rl highest /tr "cmd /c cd /d \\"%~dp0Server\\" && ${node}"`,
  'netsh advfirewall firewall delete rule name="ValveControl Server" >nul 2>&1',
  'netsh advfirewall firewall add rule name="ValveControl Server" dir=in action=allow protocol=TCP localport=4000 profile=private,domain',
  'netsh advfirewall firewall add rule name="ValveControl Server" dir=in action=allow protocol=UDP localport=4001 profile=private,domain',
  'schtasks /run /tn "ValveControl Server"',
  "echo Server isleyir ve kompyuter yananda ozu acilacaq.",
  "pause",
]);
writeFileSync(
  join(out, "OXU.txt"),
  "\ufeff" +
    [
      "ValveControl",
      "",
      "1. Zavodun server kompüterində \"1 - Server\" faylını açın. Hər dəfə özü açılsın deyə",
      "   \"Server - Windows ile birlikde basla (admin)\" faylını administrator kimi bir dəfə işə salın.",
      "2. Operatorların kompüterinə \"Proqram\" qovluğunu köçürün və ValveControl.exe açın.",
      "   Server şəbəkədə özü tapılır. İlk giriş: admin / admin, sonra öz şifrənizi qoyursunuz.",
      "3. PLC hələ yoxdursa, \"3 - PLC simulyatoru\" açın. Proqramda PLC ünvanı kimi bu kompüterin IP-sini yazın.",
      "4. Real PLC üçün PLC\\README.md faylına baxın.",
      "",
      "3D görünüş Microsoft Edge WebView2 ilə işləyir. Windows 11-də və yenilənmiş Windows 10-da var.",
      "Ehtiyat nüsxə: Server\\data qovluğunu köçürmək kifayətdir.",
      "",
    ].join("\r\n"),
);
const size = execFileSync("powershell", ["-NoProfile", "-Command", `[math]::Round((Get-ChildItem -Recurse -File '${out}' | Measure-Object Length -Sum).Sum/1MB)`]).toString().trim();
console.log(`\nHazırdır: ${out} (${size} MB)`);
