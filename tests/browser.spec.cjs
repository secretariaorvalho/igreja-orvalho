const {test,expect,devices}=require('@playwright/test');
const {spawn}=require('node:child_process');
let server;
test.beforeAll(async()=>{server=spawn('python3',['-m','http.server','8765','--bind','127.0.0.1'],{stdio:'ignore'});for(let i=0;i<50;i++){try{if((await fetch('http://127.0.0.1:8765/portal.html')).ok)return;}catch{}await new Promise(r=>setTimeout(r,100));}throw Error('server unavailable');});
test.afterAll(()=>server?.kill());
for(const [name,opts] of [['desktop',{viewport:{width:1280,height:800}}],['mobile',{...devices['iPhone 13']}]]){
 test(name+' personal screens fail closed when client unavailable',async({browser})=>{const context=await browser.newContext({...opts,serviceWorkers:'block'});await context.route('https://**/*',r=>r.fulfill({status:200,contentType:'application/javascript',body:''}));const page=await context.newPage();for(const path of ['area-membro.html','area-legendario.html']){await page.goto('http://127.0.0.1:8765/'+path);await expect(page.locator('[data-personal-status]')).toContainText('Serviço indisponível');for(const button of await page.locator('[data-read]').all())await expect(button).toBeDisabled();}await context.close();});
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

 test('area navigation preserves destinations and active area',async({browser})=>{const context=await browser.newContext({serviceWorkers:'block'});await context.route('https://**/*',r=>r.fulfill({status:200,contentType:'application/javascript',body:''}));const page=await context.newPage();for(const [file,label] of [['index.html','Gestão'],['area-membro.html','Membros'],['area-legendario.html','Legendários']]){await page.goto('http://127.0.0.1:8765/'+file);const nav=page.locator('.ibo-area-switch');await expect(nav).toHaveCount(1);await expect(nav.locator('[aria-current=page]')).toHaveText(label);await expect(nav.locator('a')).toHaveCount(3);for(const [name,href] of [['Membros','./area-membro.html'],['Gestão','./index.html'],['Legendários','./area-legendario.html']])await expect(nav.locator('a').filter({hasText:name})).toHaveAttribute('href',href);}await context.close();});
