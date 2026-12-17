import {cp,readFile,writeFile,readdir,rm} from 'node:fs/promises';
import {join} from 'node:path';
const out='dist-somosibo';
await rm(out,{recursive:true,force:true});
await cp('dist',out,{recursive:true});
const read=name=>readFile(join(out,name),'utf8');
const write=(name,content)=>writeFile(join(out,name),content);
// Separate artifact: the original origin and all installed clients stay live.
for(const name of await readdir(out)){
 if(!/\.(html|js|mjs)$/.test(name))continue;
 let text=await read(name);
 text=text.replaceAll('./index.html','./gestao.html');
 await write(name,text);
}
await write('gestao.html',await read('index.html'));
await write('index.html',await read('portal.html'));
await write('membros.html',await read('area-membro.html'));
await write('legendarios.html',await read('area-legendario.html'));
await write('cadastro.html',await read('cadastro-ibo.html'));
let redirects=await read('_redirects');
redirects=redirects.replaceAll('/cadastro-ibo 302','/cadastro 302');
await write('_redirects',redirects);
const manifest=JSON.parse(await read('manifest.webmanifest'));manifest.start_url='./';await write('manifest.webmanifest',JSON.stringify(manifest,null,2));
for(const [route,marker] of [['index.html','id="portal-login"'],['membros.html','data-ibo-personal'],['gestao.html','id="app-container"'],['legendarios.html','data-ibo-personal'],['cadastro.html','Vincular cadastro existente'],['membro.html','ibo_submit_online_member']]){
 if(!(await read(route)).includes(marker))throw Error('Invalid public route '+route);
}
console.log('Parallel SomosIBO build complete');
