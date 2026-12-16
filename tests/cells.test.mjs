import {test} from "node:test";
import assert from "node:assert/strict";
import {readFileSync,readdirSync} from "node:fs";
import vm from "node:vm";
const read=f=>readFileSync(new URL("../"+f,import.meta.url),"utf8");
const html=read("index.html"),design=read("db/design-cell-requests.sql"),rollback=read("db/rollback-cell-requests.sql");
const method=name=>{const i=html.indexOf(`async ${name}(`)>=0?html.indexOf(`async ${name}(`):html.indexOf(`            ${name}(`);assert.ok(i>=0,name);const j=html.indexOf("\n            },",i);return html.slice(i,j)};

test("scripts inline do index.html continuam válidos",()=>{
 const scripts=[...html.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m=>m[1]).filter(s=>s.trim());
 assert.ok(scripts.length>0);
 for(const code of scripts) assert.doesNotThrow(()=>new vm.Script(code));
});

test("nenhum cliente escreve direto em celulas",()=>{
 const files=readdirSync(new URL("../",import.meta.url)).filter(f=>/\.(html|mjs|js)$/.test(f));
 for(const f of files){
  const src=read(f);
  assert.doesNotMatch(src,/from\(\s*['"]celulas['"]\s*\)[^;]{0,120}\.(insert|update|delete|upsert)\(/,`${f} escreve direto em celulas`);
 }
});

test("salvar e excluir usam as RPCs administrativas, sem sucesso presumido",()=>{
 const salvar=method("salvarCelula"),excluir=method("excluirCelula");
 assert.match(salvar,/ibo_admin_save_cell/);
 assert.match(salvar,/ibo_submit_cell_request/);
 assert.match(excluir,/ibo_cell_delete_preview/);
 assert.match(excluir,/ibo_admin_delete_cell/);
 assert.match(excluir,/!r\s*\|\|\s*!r\.id/);
 assert.doesNotMatch(salvar+excluir,/sem permissao/);
});

test("líder nunca envia líder ou vice-líder; só administrador envia",()=>{
 const salvar=method("salvarCelula");
 const base=salvar.slice(salvar.indexOf("const dados"),salvar.indexOf("};",salvar.indexOf("const dados")));
 assert.doesNotMatch(base,/lider_id|vice_lider_id/);
 assert.match(salvar,/if \(admin\) \{ dados\.lider_id[^}]*dados\.vice_lider_id/);
});

test("can() usa a hierarquia real para ce e cd",()=>{
 const can=method("can");
 assert.match(can,/codigo === 'ce' \|\| codigo === 'cd'\) return this\.ehAdminCelulas\(\)/);
 assert.match(html,/ehAdminCelulas\(\) \{ return \['general', 'admin'\]\.includes\(this\.perfil\?\.tier\); \}/);
 assert.doesNotMatch(html,/data-perm="c[ed]"/);
});

test("apenas administradores veem excluir e decidem pedidos",()=>{
 assert.match(method("abrirCelula"),/btn-excluir-celula'\)\.hidden = !admin/);
 assert.match(method("decidirPedidoCelula"),/if \(!this\.ehAdminCelulas\(\)\) return/);
 assert.match(method("excluirCelula"),/!this\.ehAdminCelulas\(\)\) return/);
});

test("SQL de aplicação: sem autorização legada nas escritas, search_path fixo e grants só para authenticated",()=>{
 assert.doesNotMatch(design,/tem_permissao\('c[ed]'\)/);
 const defs=[...design.matchAll(/create or replace function ([\w.]+\([^)]*\))[\s\S]*?\$\$;?/g)];
 assert.ok(defs.length>=15);
 for(const d of defs) assert.match(d[0],/set search_path=''/,d[1]);
 for(const d of defs.filter(x=>/security definer/.test(x[0]))) assert.match(d[0],/set search_path=''/);
 const grants=[...design.matchAll(/grant execute on function[\s\S]*?;/g)].map(m=>m[0]);
 assert.ok(grants.length>=1);
 for(const g of grants){assert.match(g,/to authenticated;$/);assert.doesNotMatch(g,/\bto\b[^;]*\b(anon|public)\b/)}
 assert.match(design,/revoke all on function[\s\S]*?from public,anon,authenticated;/);
 assert.match(design,/revoke insert,update,delete on public\.celulas from anon,authenticated/);
 assert.match(design,/enable row level security/);
});

test("SQL de aplicação: concorrência, duplicidade e campos permitidos",()=>{
 assert.match(design,/c\.atualizado_em is distinct from p_expected/);
 assert.match(design,/c\.atualizado_em is distinct from r\.base_updated_at/);
 assert.match(design,/create unique index if not exists cell_requests_one_pending_edit/);
 assert.match(design,/array\['nome','endereco','dia','horario','anfitriao_id'\]/);
 assert.match(design,/get diagnostics n=row_count;\s*if n<>1 then raise exception/);
 assert.match(design,/status in \('pendente','aprovado','rejeitado'\)/);
});

test("reversão não derruba tabelas com histórico",()=>{
 assert.doesNotMatch(rollback,/^drop table/m);
 assert.match(rollback,/count\(\*\) from ibo_next\.cell_edit_requests\)=0/);
 assert.match(rollback,/count\(\*\) from ibo_next\.cell_deletions\)=0/);
 for(const p of ["apaga","cria","edita","le"]) assert.match(rollback,new RegExp(`create policy "celulas: ${p}"`));
});

test("Central conta pedidos de células pendentes só para administradores",()=>{
 const i=html.indexOf("jobs.push(['Pedidos de células'");
 assert.ok(i>0);
 assert.match(html.slice(i-20,i),/if\(admin\)/);
 assert.match(html.slice(i,i+300),/ibo_list_cell_requests[\s\S]*status==='pendente'/);
});
