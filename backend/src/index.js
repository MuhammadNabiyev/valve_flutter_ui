import { config } from "./config.js";
import { startDiscovery } from "./discovery.js";
import { createServer, VERSION } from "./server.js";

const server = createServer(config);
let discovery;
try {
  const port = await server.listen();
  discovery = startDiscovery({ port, version: VERSION });
  console.log(`ValveControl server ${VERSION} işləyir: http://localhost:${port}`);
} catch (e) {
  console.error(e.code === "EADDRINUSE" ? `${config.port} portu artıq işlənir. .env faylında PORT dəyişin.` : e);
  process.exit(1);
}

let closing = false;
for (const signal of ["SIGINT", "SIGTERM"]) {
  process.on(signal, async () => {
    if (closing) return;
    closing = true;
    discovery?.stop();
    await server.close();
    process.exit(0);
  });
}
