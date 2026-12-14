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
const release=process.env.GITHUB_SHA || '0000000';
if(!/^[a-f0-9]{7,64}$/.test(release))throw Error('Invalid release');
await writeFile(join(out,'release.js'),'/* IBO release: '+release+' */\n');
console.log('Static build created:',(await readdir(out)).length,'files');
