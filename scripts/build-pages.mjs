// Static Pages artifact. No private schemas, tests, docs, or repo metadata.
import {mkdir,copyFile,readdir,rm,writeFile} from 'node:fs/promises';
import {generateIcons} from './generate-icons.mjs';
import {resolve,join} from 'node:path';
const root=process.cwd(),out=resolve(root,'dist');
await rm(out,{recursive:true,force:true});await mkdir(out,{recursive:true});
const allowed=new Set(['.html','.css','.js','.mjs','.svg','.png','.jpg','.jpeg','.webp','.ico','.webmanifest','.woff','.woff2']);
for(const entry of await readdir(root,{withFileTypes:true})){
 if(!entry.isFile())continue;
 const name=entry.name;
 if(name==='_headers'||name==='_redirects'||allowed.has(name.slice(name.lastIndexOf('.')))){
  if(/preview|rehearsal|test|common-user-policy/i.test(name))continue;
  await copyFile(join(root,name),join(out,name));
 }
}
await generateIcons(out);
// New URLs force installed browsers to discover the corrected droplet artwork.
for(const name of ['apple-touch-icon.png','icon-192.png','icon-512.png','icon.svg']){
 const dot=name.lastIndexOf('.');
 await copyFile(join(out,name),join(out,name.slice(0,dot)+'-gota-v2'+name.slice(dot)));
}
const {readFile}=await import('node:fs/promises');
for(const name of await readdir(out)){
 if(!name.endsWith('.html')&&name!=='manifest.webmanifest'&&name!=='sw.js')continue;
 let content=await readFile(join(out,name),'utf8');
 content=content.replace(/\.\/(apple-touch-icon|icon-192|icon-512|icon)\.(png|svg)/g,'./$1-gota-v2.$2');
 if(name.endsWith('.html')&&content.includes('rel="manifest"')&&!content.includes('rel="apple-touch-icon"'))content=content.replace('</head>','<link rel="apple-touch-icon" href="./apple-touch-icon-gota-v2.png"></head>');
 await writeFile(join(out,name),content);
}
const release=process.env.GITHUB_SHA || '0000000';
if(!/^[a-f0-9]{7,64}$/.test(release))throw Error('Invalid release');
await writeFile(join(out,'release.js'),'/* IBO release: '+release+' */\n');
console.log('Static build created:',(await readdir(out)).length,'files');
