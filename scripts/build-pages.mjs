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
// Bind the prayer screen and its modules to the deployed version.
const prayerPage=join(out,'prayer-management.html');
let prayerHtml=await readFile(prayerPage,'utf8');
for(const marker of ['id="redistribute-men"','id="redistribute-women"','id="manual-preview"','Alterar vínculo de oração'])if(!prayerHtml.includes(marker))throw Error('Prayer interface missing: '+marker);
prayerHtml=prayerHtml.replace('</head>','<meta name="ibo-release" content="'+release+'"></head>').replace('./prayer-management.mjs','./prayer-management-'+release+'.mjs');
prayerHtml=prayerHtml.replace('<h1>Rede de Oração</h1>','<h1>Rede de Oração</h1><small>Versão do aplicativo: '+release.slice(0,8)+'</small>');
await writeFile(prayerPage,prayerHtml);
const prayerModule=join(out,'prayer-management.mjs');
await copyFile(join(out,'prayer-network.mjs'),join(out,'prayer-network-'+release+'.mjs'));
await writeFile(join(out,'prayer-management-'+release+'.mjs'),(await readFile(prayerModule,'utf8')).replace('./prayer-network.mjs','./prayer-network-'+release+'.mjs'));
// New path avoids previously retained navigation documents.
const prayerRoute='prayer-management-'+release+'.html';
await copyFile(prayerPage,join(out,'prayer-management-v2.html'));
await copyFile(prayerPage,join(out,prayerRoute));
for(const name of await readdir(out)){
 if(!name.endsWith('.html'))continue;
 const file=join(out,name);let html=await readFile(file,'utf8');
 if(!html.includes('name="ibo-release"'))html=html.replace('</head>','<meta name="ibo-release" content="'+release+'"></head>');
 html=html.replace(/\.\/prayer-management\.html\?net=(church|legend)/g,(_,net)=>'./'+prayerRoute+'?net='+net+'&amp;v='+release);
 if(!html.includes('./pwa.js')&&!html.includes('./pwa-'+release+'.js'))html=html.replace('</head>','<script src="./pwa.js" defer></script></head>');
 html=html.replace(/\.\/pwa\.js(?=["'])/g,'./pwa-'+release+'.js');
 await writeFile(file,html);
}
await copyFile(join(out,'pwa.js'),join(out,'pwa-'+release+'.js'));
const workerFile=join(out,'sw.js');
await writeFile(workerFile,(await readFile(workerFile,'utf8')).replaceAll('__IBO_RELEASE__',release));
await writeFile(join(out,'_redirects'),"/cadastre-se /cadastro-ibo 302\n/cadastre-se.html /cadastro-ibo 302\n/prayer-management /prayer-management-__IBO_RELEASE__ 302\n/prayer-management.html /prayer-management-__IBO_RELEASE__ 302\n/prayer-management-v2 /prayer-management-__IBO_RELEASE__ 302\n/prayer-management-v2.html /prayer-management-__IBO_RELEASE__ 302\n".replaceAll('__IBO_RELEASE__',release));
await writeFile(join(out,'release.js'),'/* IBO release: '+release+' */\n');
console.log('Static build created:',(await readdir(out)).length,'files');
