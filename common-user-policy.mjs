// Pure validation for the future criar-usuario handler. No network or secrets.
export function validateCreation(input){
 const role=String(input?.papel??'');
 if(!['secretaria','jornada','lider','pendente'].includes(role))throw Error('A nomeação de administrador exige aprovação.');
 const name=String(input?.nome??'').trim(),email=String(input?.email??'').trim().toLowerCase(),password=String(input?.senha??'');
 if(name.length<2||name.length>120)throw Error('Nome inválido.');
 if(!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)||email.length>200)throw Error('E-mail inválido.');
 if(password.length<8||new TextEncoder().encode(password).length>72)throw Error('Senha inválida.');
 const cell=role==='lider'?Number(input.celula_id):null;
 if(role==='lider'&&(!Number.isSafeInteger(cell)||cell<=0))throw Error('Célula inválida.');
 return {nome:name,email,senha:password,papel:role,celula_id:cell};
}
export async function createCommonUser(input,services){
 // Authorization before any create call, validated against caller JWT and server role.
 if(await services.authorize()!==true)throw Error('Acesso negado.');
 const data=validateCreation(input);
 const id=await services.createPending({email:data.email,password:data.senha});
 try{await services.finalize(id,{nome:data.nome,papel:data.papel,celula_id:data.celula_id});}
 catch{throw Error('Conta pendente; revisão administrativa necessária.');}
 return {ok:true};
}
