import {server} from './shot.mjs';
const srv=await server(Number(process.env.PLANT3D_PORT)||8783);
console.log(`Plant3D demo: ${srv.url}?demo`);
for(const signal of ['SIGINT','SIGTERM'])process.on(signal,async()=>{await srv.close();process.exit(0)});
