const {test,expect,devices}=require('@playwright/test');
const {spawn}=require('node:child_process');
let server;
test.beforeAll(async()=>{server=spawn('python3',['-m','http.server','8765','--bind','127.0.0.1'],{stdio:'ignore'});for(let i=0;i<50;i++){try{if((await fetch('http://127.0.0.1:8765/portal.html')).ok)return;}catch{}await new Promise(r=>setTimeout(r,100));}throw Error('server unavailable');});
test.afterAll(()=>server?.kill());
for(const [name,opts] of [['desktop',{viewport:{width:1280,height:800}}],['mobile',{...devices['iPhone 13']}]]){
 test(name+' personal screens remain disabled',async({browser})=>{const context=await browser.newContext(opts);await context.route('https://**/*',r=>r.abort());const page=await context.newPage();for(const path of ['area-membro.html','area-legendario.html']){await page.goto('http://127.0.0.1:8765/'+path);await expect(page.locator('[data-ibo-personal] [role=status]')).toContainText('desativado');for(const button of await page.locator('[data-read]').all())await expect(button).toBeDisabled();}await context.close();});
}
test('admin rehearsal approval requires general',async({page})=>{await page.goto('http://127.0.0.1:8765/admin-requests-preview.html');await page.locator('[name=target]').selectOption('common');await page.locator('[name=reason]').fill('Teste sintético');await page.locator('#request button').click();await expect(page.locator('#requests')).toContainText('Pendente');await expect(page.getByRole('button',{name:'Aprovar',exact:true})).toHaveCount(0);await page.locator('#actor').selectOption('general');await page.locator('#requests textarea').fill('Aprovado no teste');await page.getByRole('button',{name:'Aprovar',exact:true}).click();await expect(page.locator('#requests')).toContainText('Aprovada');});
