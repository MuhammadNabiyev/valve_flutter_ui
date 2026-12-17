import { createSocket } from "node:dgram";

/**
 * Proqram zavodun şəbəkəsində serveri özü tapsın deyə: UDP 4001-ə "valvecontrol?" gələndə ad və port qaytarılır.
 * Port tutulubsa və ya şəbəkə icazə vermirsə, server yenə işləyir, ünvan əl ilə yazılır.
 */
export function startDiscovery({ port, version, listenPort = 4001, host = "0.0.0.0" }) {
  const socket = createSocket({ type: "udp4", reuseAddr: true });
  const answer = JSON.stringify({ name: "ValveControl", version, port });
  socket.on("message", (m, from) => {
    if (m.toString() === "valvecontrol?") socket.send(answer, from.port, from.address, () => {});
  });
  socket.on("error", (e) => {
    console.warn(`Şəbəkədə avtomatik tapılma söndürülüb: ${e.message}`);
    socket.close();
  });
  socket.bind(listenPort, host);
  return { stop: () => { try { socket.close(); } catch { /* artıq bağlanıb */ } } };
}
