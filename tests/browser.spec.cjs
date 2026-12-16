const {test,expect,devices}=require('@playwright/test');
const {spawn}=require('node:child_process');
let server;
const authenticatedMock = "window.supabase={createClient:()=>({auth:{getUser:async()=>({data:{user:{id:'test-user',email:'test@example.invalid'}}}),getSession:async()=>({data:{session:{user:{id:'test-user',email:'test@example.invalid'}}}}),onAuthStateChange:()=>({data:{subscription:{unsubscribe(){}}}})},rpc:async(name)=>({data:name==='ibo_my_access_tier'?'admin':name==='ibo_my_legend_personal'?{}:[],error:null}),from:()=>({select:()=>({eq:()=>({maybeSingle:async()=>({data:{papel:'admin'},error:null})})})})})}";

test.beforeAll(async()=>{server=spawn('python3',['-m','http.server','8765','--bind','127.0.0.1'],{stdio:'ignore'});for(let i=0;i<50;i++){try{if((await fetch('http://127.0.0.1:8765/portal.html')).ok)return;}catch{}await new Promise(r=>setTimeout(r,100));}throw Error('server unavailable');});
test.afterAll(()=>server?.kill());
for(const [name,opts] of [['desktop',{viewport:{width:1280,height:800}}],['mobile',{...devices['iPhone 13']}]]){
 test(name+' personal screens fail closed when client unavailable',async({browser})=>{const context=await browser.newContext({...opts,serviceWorkers:'block'});await context.route('https://**/*',r=>r.fulfill({status:200,contentType:'application/javascript',body:''}));const page=await context.newPage();for(const path of ['area-membro.html','area-legendario.html']){await page.goto('http://127.0.0.1:8765/'+path);await expect(page).toHaveURL(/portal\.html$/);await expect(page.locator('[data-ibo-personal]')).toHaveCount(0);}await context.close();});
}
test('admin rehearsal approval requires general',async({page})=>{await page.goto('http://127.0.0.1:8765/admin-requests-preview.html');await page.locator('[name=target]').selectOption('common');await page.locator('[name=reason]').fill('Teste sintético');await page.locator('#request button').click();await expect(page.locator('#requests')).toContainText('Pendente');await expect(page.getByRole('button',{name:'Aprovar',exact:true})).toHaveCount(0);await page.locator('#actor').selectOption('general');await page.locator('#requests textarea').fill('Aprovado no teste');await page.getByRole('button',{name:'Aprovar',exact:true}).click();await expect(page.locator('#requests')).toContainText('Aprovada');});

test('registration password visibility and matching confirmation',async({browser})=>{const context=await browser.newContext({serviceWorkers:'block'});await context.route('https://**/*',r=>r.fulfill({status:200,contentType:'application/javascript',body:"window.supabase={createClient:()=>({auth:{getUser:async()=>({data:{user:null}}),onAuthStateChange:()=>({})}})}"}));const page=await context.newPage();await page.goto('http://127.0.0.1:8765/solicitar-acesso.html');await expect(page.locator('#signup')).toBeVisible();await page.locator('#signup-password').fill('SenhaTeste123!');await page.locator('#signup-password + button').click();await expect(page.locator('#signup-password')).toHaveAttribute('type','text');await page.locator('#signup-password + button').click();await expect(page.locator('#signup-password')).toHaveAttribute('type','password');await page.locator('[name=email]').fill('simulado@example.invalid');await page.locator('#signup-confirmation').fill('OutraSenha123!');await page.locator('#signup button[type=submit]').click();await expect(page.locator('#status')).toContainText('As senhas não coincidem');await context.close();});
for(const file of ['legend-management.html','member-link-management.html','content-management.html']) {
 for(const mode of ['unavailable','signed-out']) test(file+' denies access '+mode,async({browser})=>{
 const context=await browser.newContext({serviceWorkers:'block'});
 await context.route('https://**/*',r=>r.fulfill({status:200,contentType:'application/javascript',body:mode==='unavailable'?'':"window.supabase={createClient:()=>({auth:{getUser:async()=>({data:{user:null}}),onAuthStateChange:()=>({})}})}"}));
 const page=await context.newPage();const errors=[];page.on('pageerror',e=>errors.push(e.message));
 await page.goto('http://127.0.0.1:8765/'+file);
 await expect(page.locator('#management')).toHaveCount(1);
 await expect(page.locator('#management')).toBeHidden();
 await expect(page.locator('#status')).toContainText(/Acesso/);
 expect(errors).toEqual([]);
 await context.close();
 });
}

 test('area navigation preserves destinations and active area',async({browser})=>{const context=await browser.newContext({serviceWorkers:'block'});await context.route('https://**/*',r=>r.fulfill({status:200,contentType:'application/javascript',body:authenticatedMock}));const page=await context.newPage();for(const [file,label] of [['area-membro.html','Membros'],['area-legendario.html','Legendários']]){await page.goto('http://127.0.0.1:8765/'+file);const nav=page.locator('.ibo-area-switch');await expect(nav).toHaveCount(1);await expect(nav.locator('[aria-current=page]')).toHaveText(label);await expect(nav.locator('a')).toHaveCount(3);for(const [name,href] of [['Membros','./area-membro.html'],['Gestão','./index.html'],['Legendários','./area-legendario.html']])await expect(nav.locator('a').filter({hasText:name})).toHaveAttribute('href',href);}await context.close();});

test('member dashboard has six modules and communication center without duplicates',async({browser})=>{const context=await browser.newContext({viewport:{width:390,height:844},serviceWorkers:'block'});await context.route('https://**/*',r=>r.fulfill({status:200,contentType:'application/javascript',body:authenticatedMock}));const page=await context.newPage();const errors=[];page.on('pageerror',e=>errors.push(e.message));await page.goto('http://127.0.0.1:8765/area-membro.html');await expect(page.locator('[data-ibo-personal]')).toBeVisible();await expect(page.locator('.member-module')).toHaveCount(6);await expect(page.locator('[data-read]')).toHaveCount(8);await expect(page.locator('.member-dashboard [data-read="discipleship"]')).toHaveCount(1);await page.locator('[data-read="discipleship"]').click();await expect(page.locator('#member-result-title')).toHaveText('Discipulado');await page.locator('[data-read="member"]').click();await expect(page.locator('#member-result-title')).toHaveText('Meu perfil');await expect(page.locator('[data-output] h3').filter({hasText:'Discipulado'})).toHaveCount(0);await expect(page.getByRole('heading',{name:'Consultas pessoais'})).toHaveCount(0);await expect(page.locator('#member-communication')).toBeHidden();await page.locator('#member-bell').click();await expect(page.locator('#member-communication')).toBeVisible();await expect(page.locator('#member-bell')).toHaveAttribute('aria-expanded','true');await page.locator('#member-bell').click();await expect(page.locator('#member-communication')).toBeHidden();expect(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth)).toBe(true);expect(errors).toEqual([]);await context.close();});

test('legend dashboard uses cards, complete readings and communication center',async({browser})=>{const context=await browser.newContext({viewport:{width:390,height:844},serviceWorkers:'block'});await context.route('https://**/*',r=>r.fulfill({status:200,contentType:'application/javascript',body:authenticatedMock}));const page=await context.newPage();const errors=[];page.on('pageerror',e=>errors.push(e.message));await page.goto('http://127.0.0.1:8765/area-legendario.html');await expect(page.locator('[data-ibo-personal]')).toBeVisible();await expect(page.locator('.legend-dashboard .member-module')).toHaveCount(6);await expect(page.locator('.legend-dashboard [data-read="devotionals"]')).toBeVisible();await expect(page.locator('.legend-reading-grid details')).toHaveCount(2);await expect(page.getByRole('button',{name:'Mais',exact:true})).toHaveCount(0);await expect(page.locator('#legend-communication')).toBeHidden();await page.locator('#legend-bell').click();await expect(page.locator('#legend-communication')).toBeVisible();await page.locator('#legend-bell').click();await expect(page.locator('#legend-communication')).toBeHidden();await page.locator('#legend-knots summary').click();await expect(page.locator('#legend-knots article')).toBeVisible();await expect(page.locator('#legend-knots li')).toHaveCount(24);await page.locator('.legend-reading-grid details').first().locator('summary').click();await expect(page.locator('.legend-reading-grid details').first().locator('article p')).toHaveCount(6);expect(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth)).toBe(true);expect(errors).toEqual([]);await context.close();});


test('Legendarios ministry leader can use direct registration and role catalog',async({browser})=>{
 const mock="window.supabase={createClient:()=>{const roles=[{id:1,name:'ADM',active:true}];const people=[];let next=10;return{auth:{getUser:async()=>({data:{user:{id:'leader-user',email:'leader@example.invalid'}}}),onAuthStateChange:()=>({data:{subscription:{unsubscribe(){}}}})},rpc:async(name,args)=>{if(name==='ibo_my_access_tier')return{data:'common',error:null};if(name==='ibo_legend_direct_access')return{data:true,error:null};if(name==='ibo_legend_direct_list')return{data:people,error:null};if(name==='ibo_legend_role_list')return{data:roles,error:null};if(name==='ibo_legend_direct_save'){const row={...args.p,id:++next,linked:false};people.push(row);return{data:row.id,error:null};}if(name==='ibo_legend_role_save'){const role={id:++next,name:args.p_name,active:args.p_active};roles.push(role);return{data:role.id,error:null};}return{data:[],error:null};}}}}";
 const context=await browser.newContext({serviceWorkers:'block'});
 await context.route('https://**/*',r=>r.fulfill({status:200,contentType:'application/javascript',body:mock}));
 const page=await context.newPage();const errors=[];page.on('pageerror',e=>errors.push(e.message));
 await page.goto('http://127.0.0.1:8765/legend-management.html');
 await expect(page.locator('#management')).toBeHidden();
 await expect(page.getByRole('heading',{name:'Cadastro direto de Legendários'})).toBeVisible();
 await page.getByRole('button',{name:'Funções',exact:true}).click();
 await expect(page.getByRole('heading',{name:'Funções dos Legendários'})).toBeVisible();
 await page.getByRole('button',{name:'Cadastros',exact:true}).click();
 await page.getByRole('button',{name:'+ Novo Legendário'}).click();
 await page.locator('[name=full_name]').fill('Legendário Teste');
 await page.locator('[name=lgnd_number]').fill('LGND-TEST-001');
 await page.locator('[name=top]').fill('TOP Teste');
 await page.locator('[name=top_date]').fill('2026-01-01');
 await page.locator('[name=top_end_date]').fill('2026-01-02');
 await page.locator('[name=track]').fill('Track Teste');
 await page.locator('[name=city]').fill('Belo Horizonte');
 await page.locator('[name=uf]').fill('MG');
 await page.locator('[name=country]').fill('Brasil');
 await page.getByRole('button',{name:'Salvar cadastro'}).click();
 await expect(page.locator('#status')).toContainText('Cadastro salvo.');
 await expect(page.locator('section.panel').filter({has:page.getByRole('heading',{name:'Cadastro direto de Legendários'})}).locator('article.request')).toContainText('Legendário Teste');
 await page.getByRole('button',{name:'Funções',exact:true}).click();
 await page.getByPlaceholder('Nome da função').fill('Apoio');
 await page.getByRole('button',{name:'Adicionar função'}).click();
 await expect(page.locator('#status')).toContainText('Função salva.');
 await expect(page.locator('#management')).toBeHidden();
 await expect(page.locator('section.panel').filter({has:page.getByRole('heading',{name:'Funções dos Legendários'})})).toContainText('Apoio');
 expect(errors).toEqual([]);
 await context.close();
});


test('Secretaria synthetic session: effective menu permissions on desktop and mobile',async({browser})=>{
 const base={tier:'common',permissions:['mv','mc','me','ma','vv','ve','vt','av','cv','ce','nv','np','ev'],admin:false,merge:false,links:true,legend:false,prayer:{church:false,legend:false},content_church:false,content_legend:false,stats_legend:false};
 for(const scenario of [
 {name:'default',access:base},
 {name:'override',access:{...base,permissions:base.permissions.filter(p=>p!=='mv'),links:false,merge:true,content_church:true,prayer:{church:true,legend:false}}},
 {name:'invalid',access:null}
 ]){
 const context=await browser.newContext({serviceWorkers:'block'});
 const mock='window.supabase={createClient:()=>{const access='+JSON.stringify(scenario.access)+';const user={id:"secretaria-synthetic",email:"secretaria@example.invalid"};const chain=()=>new Proxy({then:(resolve)=>resolve({data:[],count:0,error:null}),maybeSingle:async()=>({data:{papel:"secretaria",nome:"Secretaria Teste",celula_id:null},error:null})},{get:(o,k)=>k in o?o[k]:()=>chain()});return {auth:{getUser:async()=>({data:{user}}),getSession:async()=>({data:{session:{user}}}),onAuthStateChange:()=>({})},rpc:async(name)=>({data:name==="ibo_management_menu_access"?access:[],error:null}),from:()=>chain()}}}';
 await context.route('https://**/*',r=>r.fulfill({status:200,contentType:'application/javascript',body:mock}));
 const page=await context.newPage();await page.goto('http://127.0.0.1:8765/index.html');
 if(!scenario.access){await expect(page.locator('#app-container')).toBeHidden();await expect(page.locator('#tela-pendente')).toBeVisible();await context.close();continue;}
 await expect(page.locator('#app-container')).toBeVisible();
 for(const surface of ['desktop','mobile']){
 const nav=page.locator('[data-nav-surface="'+surface+'"]');
 const hidden=async(sel,value)=>expect(await nav.locator(sel).evaluateAll(nodes=>nodes.map(n=>n.hidden))).toEqual([value]);
 await hidden('[data-nav-group="administracao"]',true);
 await hidden('[data-legend-manage]',true);
 await hidden('[data-stats-legend]',true);
 await hidden('[data-secao="membros"]',scenario.name==='override');
 await hidden('[data-link-review]',scenario.name==='override');
 await hidden('[data-member-merge]',scenario.name!=='override');
 await hidden('[data-nav-group="comunicacao"]',scenario.name!=='override');
 await hidden('[data-prayer-church]',scenario.name!=='override');
 await hidden('[data-prayer-legend]',true);
 await hidden('[data-secao="lixeira"]',true);
 }
 await context.close();
 }
});
