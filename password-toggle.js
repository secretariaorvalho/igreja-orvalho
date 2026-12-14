(() => {
"use strict";
const eye='<svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7-10-7-10-7Z"/><circle cx="12" cy="12" r="3"/></svg>';
const off='<svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m3 3 18 18M10.5 5.1C17.7 4 22 12 22 12a20 20 0 0 1-3.2 4M6.3 6.3C3.5 8.7 2 12 2 12s3.5 7 10 7a10 10 0 0 0 4.2-.9"/></svg>';
for(const input of document.querySelectorAll('input[type="password"]')){
 const wrap=document.createElement('span');wrap.className='password-wrap';input.before(wrap);wrap.append(input);
 const button=document.createElement('button');button.type='button';button.className='password-toggle';button.setAttribute('aria-controls',input.id);wrap.append(button);
 function mask(show=false){input.type=show?'text':'password';button.innerHTML=show?off:eye;button.setAttribute('aria-label',show?'Ocultar senha':'Mostrar senha');button.setAttribute('aria-pressed',String(show));}
 mask();button.addEventListener('click',()=>{const start=input.selectionStart,end=input.selectionEnd;mask(input.type==='password');input.focus();if(start!==null&&end!==null)input.setSelectionRange(start,end);});
 input.form?.addEventListener('submit',()=>mask());input.form?.addEventListener('reset',()=>mask());window.addEventListener('pagehide',()=>mask());document.addEventListener('visibilitychange',()=>{if(document.hidden)mask();});
}
})();