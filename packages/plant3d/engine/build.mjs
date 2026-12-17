import { build } from 'esbuild';
import { mkdir, copyFile, writeFile, readdir, stat } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
const base=path.dirname(fileURLToPath(import.meta.url));
const dest=path.resolve(base,'../assets');
await mkdir(dest,{recursive:true});
for(const name of ['Archivo.ttf','JetBrainsMono.ttf','Archivo-OFL.txt','JetBrainsMono-OFL.txt'])
  await copyFile(path.resolve(base,'../../axin/assets/fonts',name),path.join(dest,name));
for(const name of ['concrete_floor_worn_001_diff_1k.jpg','concrete_floor_worn_001_nor_gl_1k.jpg','concrete_floor_worn_001_rough_1k.jpg','concrete_floor_worn_001_ao_1k.jpg'])
  await copyFile(path.join(base,'vendor',name),path.join(dest,name));
await build({entryPoints:[path.join(base,'src/main.js')],bundle:true,minify:true,format:'esm',target:'chrome120',outfile:path.join(dest,'plant3d.js'),legalComments:'eof'});
await copyFile(path.join(base,'src/style.css'),path.join(dest,'style.css'));
await writeFile(path.join(dest,'index.html'),'<!doctype html><html lang="az"><head><meta charset="UTF-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>ValveControl · Plant3D</title><link rel="stylesheet" href="./style.css"></head><body><main id="plant" aria-label="Zavodun üçölçülü görünüşü" tabindex="0"></main><div id="labels" aria-live="off"></div><div id="empty" hidden>Plan boşdur</div><script type="module" src="./plant3d.js"></script></body></html>');
const files=await readdir(dest);let bytes=0;
for(const file of files)bytes+=(await stat(path.join(dest,file))).size;
console.log(`Built ${files.length} files, ${(bytes/1048576).toFixed(2)} MiB`);
if(bytes>=14_000_000)throw Error('Asset budget exceeded');
