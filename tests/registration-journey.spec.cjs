// Testes de navegador com cliente Supabase simulado: validam a lógica do site (formulários,
// redirecionamentos, preservação de dados). NÃO substituem o teste real de autenticação em homologação.
const {test,expect}=require('@playwright/test');
const {spawn}=require('node:child_process');
const BASE='http://127.0.0.1:8766/';
let server;

const MOCK=`(()=>{
 const cfg=window.__cfg||{};const calls=[];window.__calls=calls;const listeners=[];
 window.__fire=e=>listeners.forEach(f=>f(e,null));
 const state=()=>cfg.state;
 const client={
  auth:{
   getUser:async()=>({data:{user:cfg.user||null},error:null}),
   signUp:async a=>{calls.push(['signUp',a.email]);if(cfg.signUpError)return{data:{},error:{code:cfg.signUpError}};cfg.user={id:'new-user',email:a.email};return{data:{session:{}},error:null};},
   signInWithPassword:async a=>{calls.push(['signIn',a.email]);if(cfg.loginError)return{data:{},error:{code:cfg.loginError}};cfg.user={id:'old-user',email:a.email};return{data:{session:{}},error:null};},
   signOut:async()=>{cfg.user=null;return{error:null};},
   onAuthStateChange:cb=>{listeners.push(cb);return{data:{subscription:{unsubscribe(){}}}};}
  },
  rpc:async(name,args)=>{
   calls.push(['rpc',name,args]);
   if(cfg.rpcError===name)return{data:null,error:{message:'x'}};
   switch(name){
    case'ibo_registration_state':return{data:state(),error:null};
    case'ibo_set_registration_journey':state().journey=args.p_journey;return{data:true,error:null};
    case'ibo_submit_member_link':state().member_pending=true;state().state='pending';return{data:true,error:null};
    case'ibo_my_legend_profile_request':return{data:cfg.legendRequest||null,error:null};
    case'ibo_my_legend_period':return{data:[],error:null};
    case'ibo_my_legend_personal':return{data:{},error:null};
    case'ibo_save_legend_profile_request':cfg.legendRequest=args.p;state().legend_pending=true;state().state='pending';return{data:true,error:null};
    default:return{data:null,error:null};
   }
  },
  from:()=>({select:()=>({eq:()=>({maybeSingle:async()=>({data:null,error:null})})})})
 };
 window.supabase={createClient:()=>client};
})();`;

const incomplete=(extra={})=>({state:'incomplete',tier:'common',blocked:false,journey:null,member_linked:false,member_pending:false,legend_approved:false,legend_pending:false,legacy_role:'pendente',...extra});

async function open(browser,file,cfg){
 const context=await browser.newContext({serviceWorkers:'block'});
 await context.route('https://**/*',r=>r.fulfill({status:200,contentType:'application/javascript',body:r.request().url().includes('supabase-js')?MOCK:''}));
 await context.addInitScript(c=>{window.__cfg=c;},cfg);
 const page=await context.newPage();const errors=[];page.on('pageerror',e=>errors.push(e.message));
 await page.goto(BASE+file);
 return {context,page,errors,calls:()=>page.evaluate(()=>window.__calls)};
}

test.beforeAll(async()=>{server=spawn('python3',['-m','http.server','8766','--bind','127.0.0.1'],{stdio:'ignore'});for(let i=0;i<50;i++){try{if((await fetch(BASE+'portal.html')).ok)return;}catch{}await new Promise(r=>setTimeout(r,100));}throw Error('server');});
test.afterAll(()=>server?.kill());

test('member: conta recém-criada abre o formulário na hora e não cria solicitação antes do envio',async({browser})=>{
 const {context,page,errors,calls}=await open(browser,'solicitar-acesso.html',{user:null,state:incomplete()});
 await expect(page.locator('#signup')).toBeVisible();
 await page.locator('#signup [name=email]').fill('novo@example.invalid');
 await page.locator('#signup-password').fill('senha-segura-1');
 await page.locator('#signup-confirmation').fill('senha-segura-1');
 await page.locator('#signup [type=submit]').click();
 await expect(page.locator('#request')).toBeVisible();
 await expect(page.locator('#signup')).toBeHidden();
 const before=await calls();
 expect(before.map(c=>c[0]==='rpc'?c[1]:c[0])).toEqual(expect.arrayContaining(['signUp','ibo_registration_state','ibo_set_registration_journey']));
 expect(before.some(c=>c[1]==='ibo_submit_member_link')).toBe(false);
 await page.locator('#request [name=name]').fill('Maria da Silva');
 await page.locator('#request [name=birth]').fill('1990-05-10');
 await page.locator('#request [name=phone]').fill('31999998888');
 await page.locator('#request [type=submit]').click();
 await expect(page.locator('#status')).toContainText('aguardando aprovação');
 await expect(page.locator('#request')).toBeHidden();
 const submits=(await calls()).filter(c=>c[1]==='ibo_submit_member_link');
 expect(submits).toHaveLength(1);
 expect(submits[0][2]).toEqual({p_name:'Maria da Silva',p_birth:'1990-05-10',p_phone:'31999998888'});
 expect(errors).toEqual([]);await context.close();
});

test('member: retorno com cadastro incompleto volta ao formulário e mantém o que foi digitado',async({browser})=>{
 const {context,page,errors}=await open(browser,'solicitar-acesso.html',{user:{id:'u1',email:'a@example.invalid'},state:incomplete({journey:'membro'})});
 await expect(page.locator('#request')).toBeVisible();
 await expect(page.locator('#status')).toContainText('Preencha seus dados');
 await page.locator('#request [name=name]').fill('Texto digitado');
 await page.evaluate(()=>window.__fire('SIGNED_IN'));
 await page.evaluate(()=>window.dispatchEvent(new Event('pageshow')));
 await expect(page.locator('#request')).toBeVisible();
 await expect(page.locator('#request [name=name]')).toHaveValue('Texto digitado');
 expect(errors).toEqual([]);await context.close();
});

test('member: aguardando aprovação e aprovado não mostram formulário',async({browser})=>{
 for(const [extra,text] of [[{state:'pending',member_pending:true,journey:'membro'},'aguardando aprovação'],[{state:'approved',member_linked:true,journey:'membro'},'já está aprovado']]){
  const {context,page}=await open(browser,'solicitar-acesso.html',{user:{id:'u1',email:'a@example.invalid'},state:incomplete(extra)});
  await expect(page.locator('#status')).toContainText(text);
  await expect(page.locator('#request')).toBeHidden();await expect(page.locator('#signup')).toBeHidden();
  await context.close();
 }
});

test('member: e-mail já cadastrado leva ao login sem criar outra conta',async({browser})=>{
 const {context,page,calls}=await open(browser,'solicitar-acesso.html',{user:null,state:incomplete({journey:'membro'}),signUpError:'user_already_exists'});
 await page.locator('#signup [name=email]').fill('velho@example.invalid');
 await page.locator('#signup-password').fill('senha-segura-1');
 await page.locator('#signup-confirmation').fill('senha-segura-1');
 await page.locator('#signup [type=submit]').click();
 await expect(page.locator('#login')).toBeVisible();
 await expect(page.locator('#login [name=login_email]')).toHaveValue('velho@example.invalid');
 await expect(page.locator('#status')).toContainText('já possui uma conta');
 await page.locator('#login [name=login_password]').fill('senha-antiga-1');
 await page.locator('#login [type=submit]').click();
 await expect(page.locator('#request')).toBeVisible();
 expect((await calls()).filter(c=>c[0]==='signUp')).toHaveLength(1);
 await context.close();
});

test('member: falha ao consultar o cadastro não libera formulário',async({browser})=>{
 const {context,page}=await open(browser,'solicitar-acesso.html',{user:{id:'u1',email:'a@example.invalid'},state:incomplete(),rpcError:'ibo_registration_state'});
 await expect(page.locator('#status')).toContainText('Não foi possível consultar');
 await expect(page.locator('#request')).toBeHidden();
 await context.close();
});

test('member: conta bloqueada não vê formulário',async({browser})=>{
 const {context,page}=await open(browser,'solicitar-acesso.html',{user:{id:'u1',email:'a@example.invalid'},state:incomplete({state:'blocked',blocked:true})});
 await expect(page.locator('#status')).toContainText('indisponível');
 await expect(page.locator('#request')).toBeHidden();
 await context.close();
});

test('legendário: conta nova abre o formulário e retomada preserva o que foi digitado',async({browser})=>{
 const {context,page,errors,calls}=await open(browser,'cadastro-legendario.html',{user:null,state:incomplete()});
 await page.locator('#signup [name=email]').fill('leg@example.invalid');
 await page.locator('#legend-signup-password').fill('senha-segura-1');
 await page.locator('#legend-signup-confirmation').fill('senha-segura-1');
 await page.locator('#signup [type=submit]').click();
 await expect(page.locator('#request')).toBeVisible();
 expect((await calls()).some(c=>c[1]==='ibo_set_registration_journey'&&c[2].p_journey==='legendario')).toBe(true);
 expect((await calls()).some(c=>c[1]==='ibo_save_legend_profile_request')).toBe(false);
 await context.close();
 const second=await open(browser,'cadastro-legendario.html',{user:{id:'u1',email:'a@example.invalid'},state:incomplete({journey:'legendario',legend_pending:true,state:'pending'}),legendRequest:{full_name:'Nome salvo',lgnd_number:'7',phone:'31999998888',postal_code:'30140071'}});
 await expect(second.page.locator('#request')).toBeVisible();
 await expect(second.page.locator('#request [name=full_name]')).toHaveValue('Nome salvo');
 await expect(second.page.locator('#request [name=phone]')).toHaveValue('(31) 99999-8888');
 await expect(second.page.locator('#request [name=postal_code]')).toHaveValue('30140-071');
 await second.page.locator('#request [name=full_name]').fill('Nome digitado');
 await second.page.evaluate(()=>window.dispatchEvent(new Event('pageshow')));
 await expect(second.page.locator('#request [name=full_name]')).toHaveValue('Nome digitado');
 expect(errors).toEqual([]);expect(second.errors).toEqual([]);await second.context.close();
});

test('portal: incompleto é levado ao cadastro uma única vez e pode voltar e sair sem loop',async({browser})=>{
 const {context,page,errors}=await open(browser,'portal.html',{user:{id:'u1',email:'a@example.invalid'},state:incomplete({journey:'legendario'})});
 await page.waitForURL('**/cadastro-legendario.html');
 await page.goto(BASE+'portal.html');
 await expect(page.locator('#portal-continue')).toBeVisible();
 await expect(page.locator('#portal-continue')).toHaveAttribute('href','./cadastro-legendario.html');
 await expect(page.locator('#portal-status')).toContainText('Continue de onde parou');
 await page.waitForTimeout(400);
 expect(page.url()).toBe(BASE+'portal.html');
 await expect(page.locator('#portal-signout')).toBeVisible();
 expect(errors).toEqual([]);await context.close();
});

test('portal: sem jornada vai para a escolha, aguardando e aprovado não redirecionam indevidamente',async({browser})=>{
 let t=await open(browser,'portal.html',{user:{id:'u2',email:'a@example.invalid'},state:incomplete()});
 await t.page.waitForURL('**/cadastre-se.html');await t.context.close();
 t=await open(browser,'portal.html',{user:{id:'u3',email:'a@example.invalid'},state:incomplete({state:'pending',member_pending:true,journey:'membro'})});
 await t.page.waitForURL('**/solicitar-acesso.html');await t.context.close();
 t=await open(browser,'portal.html',{user:{id:'u4',email:'a@example.invalid'},state:incomplete({state:'approved',member_linked:true,journey:'membro'})});
 await expect(t.page.locator('#portal-status')).toContainText('Conta autenticada');
 await t.page.waitForTimeout(300);expect(t.page.url()).toBe(BASE+'portal.html');
 await expect(t.page.locator('#portal-continue')).toBeHidden();await t.context.close();
 t=await open(browser,'portal.html',{user:{id:'u5',email:'a@example.invalid'},state:incomplete({state:'blocked',blocked:true})});
 await expect(t.page.locator('#portal-status')).toContainText('indisponível');
 await expect(t.page.locator('#portal-admin')).toBeHidden();await t.context.close();
});

test('portal: metadado do navegador só escolhe a página e nunca concede acesso',async({browser})=>{
 const t=await open(browser,'portal.html',{user:{id:'u6',email:'a@example.invalid',user_metadata:{registration_journey:'membro',role:'admin'}},state:incomplete()});
 await t.page.waitForURL('**/solicitar-acesso.html');
 await t.page.goto(BASE+'portal.html');
 await expect(t.page.locator('#portal-admin')).toBeHidden();
 await expect(t.page.locator('#portal-admin-locked')).toBeVisible();
 await t.context.close();
});

test('portal: administrador e secretaria legada mantêm o acesso à Gestão',async({browser})=>{
 let t=await open(browser,'portal.html',{user:{id:'u7',email:'a@example.invalid'},state:incomplete({state:'approved',tier:'admin',legacy_role:'admin'})});
 await expect(t.page.locator('#portal-admin')).toBeVisible();await expect(t.page.locator('#portal-status')).toContainText('Administrador');await t.context.close();
 t=await open(browser,'portal.html',{user:{id:'u8',email:'a@example.invalid'},state:incomplete({state:'approved',tier:'common',legacy_role:'secretaria'})});
 await expect(t.page.locator('#portal-admin')).toBeVisible();await t.context.close();
});
