'use strict';
// Налаштування: тільки publishable або anon key, ніколи service_role.
const config = Object.freeze({url:'https://cxrcycxrlkufozomsxcs.supabase.co',key:'sb_publishable_oKypZDxi8PP1oxSylfh5wQ_H6HxeM-i'});
const $=id=>document.getElementById(id), el=(tag,cls,text)=>{const a=document.createElement(tag);a.className=[cls||'',...String(cls||'').split(/\s+/).filter(x=>/^[a-z][a-z0-9-]*$/.test(x)&&!x.startsWith('ui-admin-')).map(x=>'ui-admin-'+x+'-001'),'ui-admin-'+tag+'-001'].filter(Boolean).join(' ');if(text!==undefined)a.textContent=String(text);return a}, btn=(label,fn,cls)=>{const b=el('button',cls,label);b.type='button';b.addEventListener('click',fn);return b};
const labels={active:'Без обмежень',blocked:'Заблокований',deleted:'Видалений',open:'Відкрита',resolved:'Розглянута',dismissed:'Відхилена',visible:'Видимий',archived:'Архівний',hidden:'Прихований',possible_spam:'Можливий спам',pending:'Очікує',approved:'Схвалено',rejected:'Відхилено',expired:'Завершена',owner:'Власник',moderator:'Модератор',analyst:'Аналітик',report:'Скарга',appeal:'Апеляція'};
const sections={dashboard:['Огляд','dashboard'],users:['Користувачі','users'],verification:['Верифікація','shield'],reports:['Скарги','flag'],appeals:['Оскарження блокувань','shield'],official:['Сповіщення','message'],posts:['Контент','file'],comments:['Коментарі','message'],market:['Маркетплейс','bag'],cases:['Звернення','inbox'],audit:['Журнал дій','list'],settings:['Технічний режим','settings']};
const tabs={posts:[['posts','Дописи'],['comments','Коментарі']]};
const parentView=k=>k==='cases'?'reports':k==='comments'?'posts':k;
const defaultFilter=k=>['market','verification'].includes(k)?'pending':'';
const navGroups=[['',['dashboard','users','verification','reports','appeals','official','posts','market','audit','settings']]];
const iconPaths={
 dashboard:'M3 3h7v7H3z M14 3h7v7h-7z M3 14h7v7H3z M14 14h7v7h-7z',
 users:'M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2 M9 11a4 4 0 1 0 0-8 4 4 0 0 0 0 8 M22 21v-2a4 4 0 0 0-3-3.87 M16 3.13a4 4 0 0 1 0 7.75',
 group:'M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2 M9 11a4 4 0 1 0 0-8 4 4 0 0 0 0 8 M22 21v-2a4 4 0 0 0-3-3.87 M16 3.13a4 4 0 0 1 0 7.75',
 flag:'M4 22V3 M4 3c6-5 10 5 16 0v12c-6 5-10-5-16 0',
 file:'M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z M14 2v6h6 M8 13h8 M8 17h8',
 message:'M21 11.5a8.5 8.5 0 0 1-8.5 8.5 9 9 0 0 1-3.5-.7L3 21l1.7-6a8.5 8.5 0 1 1 16.3-3.5z M8 10h8 M8 14h5',
 play:'M12 22a10 10 0 1 0 0-20 10 10 0 0 0 0 20z M10 8l6 4-6 4z',
 bag:'M4 8h16l1 13H3z M8 9V6a4 4 0 0 1 8 0v3',
 inbox:'M3 4h18v16H3z M3 13h5l2 3h4l2-3h5',
 shield:'M12 22s8-4 8-11V5l-8-3-8 3v6c0 7 8 11 8 11z M9 12l2 2 4-4',
 list:'M8 6h13 M8 12h13 M8 18h13 M3 6h.1 M3 12h.1 M3 18h.1',
 settings:'M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8z M12 2v3 M12 19v3 M2 12h3 M19 12h3 M5 5l2 2 M17 17l2 2 M19 5l-2 2 M7 17l-2 2',
 check:'M4 12l5 5L20 6',clock:'M12 22a10 10 0 1 0 0-20 10 10 0 0 0 0 20z M12 6v6l4 2',
 photo:'M3 3h18v18H3z M3 17l5-5 4 4 3-3 6 6 M16 8h.1',
 arrow:'M5 12h14 M13 6l6 6-6 6',lock:'M5 10h14v11H5z M8 10V7a4 4 0 0 1 8 0v3',
 refresh:'M20 11a8 8 0 1 0-2 6 M20 4v7h-7',menu:'M4 6h16 M4 12h16 M4 18h16',
 eye:'M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6z',
 eyeoff:'M3 3l18 18 M10.5 5.2A10 10 0 0 1 12 5c6.4 0 10 7 10 7a14 14 0 0 1-3 3.8 M6 6a15 15 0 0 0-4 6s3.6 7 10 7a10 10 0 0 0 4-.8'
};
function icon(name,cls=''){const ns='http://www.w3.org/2000/svg',svg=document.createElementNS(ns,'svg'),p=document.createElementNS(ns,'path');for(const [k,v] of Object.entries({viewBox:'0 0 24 24',fill:'none',stroke:'currentColor','stroke-width':'1.7','stroke-linecap':'round','stroke-linejoin':'round','aria-hidden':'true',class:'ui-icon ui-admin-icon-001 '+cls}))svg.setAttribute(k,v);p.setAttribute('class','ui-admin-icon-path-001');p.setAttribute('d',iconPaths[name]||iconPaths.file);svg.append(p);return svg;}
const columns={"verification":[["name","Користувач"],["id","VATRA ID"],["statement","Заявка"],["status","Статус"],["submitted_at","Подано"]],"users":[["name","Користувач"],["id","VATRA ID"],["status","Стан акаунта"],["created_at","Реєстрація"]],"reports":[["target","VATRA ID"],["reason","Причина"],["details","Подробиці"],["photo_path","Фото (шлях)"],["status","Статус"],["created_at","Дата"],["resolution","Рішення"]],"posts":[["id","ID допису"],["target","Автор"],["body","Текст"],["status","Статус"],["created_at","Дата"]],"comments":[["id","ID"],["target","Автор"],["body","Коментар"],["status","Статус"],["created_at","Дата"]],"market":[["title","Оголошення"],["id","ID"],["target","Продавець"],["price","Ціна"],["currency","Валюта"],["status","Модерація"],["reason","Причина"],["created_at","Дата"]],"cases":[["id","ID звернення"],["listing_id","ID оголошення"],["target","Продавець"],["kind","Тип"],["reason","Причина"],["status","Статус"],["resolution","Рішення"],["created_at","Дата"]],"audit":[["action","Дія"],["target","Об’єкт"],["reason","Причина"],["created_at","Дата"]]};
const filters={"verification":["pending","approved","rejected"],"users":["active","blocked","verified"],"reports":["open","resolved"],"posts":["visible","archived"],"comments":["visible","possible_spam","hidden"],"market":["pending","approved","rejected"],"cases":["open","resolved","dismissed"]};
let officialDraft=null,officialSending=null,officialUnsent=null;
let role='',token='',boundSession=null,view='dashboard',offset=0,search='',filter='',epoch=0,action=null,writing=false,sessionTimer=null;
const fmt=n=>new Intl.NumberFormat('uk-UA').format(n??0), now=()=>new Date().toISOString();
function notice(s='',err=false){$('notice').textContent=s;$('notice').className='ui-admin-notice-001'+(err?' error':'')}
function publicKey(){if(location.protocol!=='https:')throw Error('Відкрийте панель через HTTPS.');const k=config.key;if(!/^sb_publishable_[A-Za-z0-9_-]+$/.test(k))throw Error('Публічний ключ Supabase не налаштовано.');return k}
// Independent admin Auth login; never read or change the social network's localStorage.
const adminEmail='admin@vatra.example';
const captchaSiteKey="0x4AAAAAAF3zmwtnC60B4gUQ";
let captchaLoader=null;
function loadCaptcha(){
 if(window.turnstile?.render&&window.turnstile?.execute)return Promise.resolve();
 if(captchaLoader)return captchaLoader;
 captchaLoader=new Promise((resolve,reject)=>{
  const script=document.createElement('script');
  const fail=()=>{clearTimeout(timer);script.remove();reject(Error('Не вдалося завантажити перевірку Cloudflare.'))};
  const timer=setTimeout(fail,20000);
  script.src='https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit';script.async=true;
  script.onload=()=>{if(!window.turnstile?.render||!window.turnstile?.execute){fail();return}clearTimeout(timer);resolve()};
  script.onerror=fail;document.head.append(script)
 }).catch(e=>{captchaLoader=null;throw e});
 return captchaLoader
}
async function captchaToken(){
 const box=$('captchaBox'),mount=$('captchaWidget');box.hidden=false;
 let widget=null,timer=null;
 try{
  await loadCaptcha();
  return await new Promise((resolve,reject)=>{
   const fail=()=>reject(Error('Перевірку безпеки не завершено. Повторіть спробу.'));
   timer=setTimeout(fail,120000);
   widget=window.turnstile.render(mount,{sitekey:captchaSiteKey,theme:'light',language:'uk',size:'flexible',execution:'execute',appearance:'interaction-only','response-field':false,callback:t=>t?resolve(t):fail(),'error-callback':()=>{fail();return true},'expired-callback':fail,'timeout-callback':fail});
   if(widget===null||widget===undefined){fail();return}window.turnstile.execute(widget)
  })
 }finally{clearTimeout(timer);if(widget!==null&&widget!==undefined)try{window.turnstile?.remove(widget)}catch{}mount.replaceChildren();box.hidden=true}
}
async function request(path,body,auth=true){
 const headers={apikey:publicKey(),'Content-Type':'application/json'};
 if(auth){if(!token)throw Error('Введіть ключ доступу.');headers.Authorization='Bearer '+token}
 const r=await fetch(config.url+path,{method:'POST',headers,body:JSON.stringify(body),cache:'no-store',referrerPolicy:'no-referrer',signal:AbortSignal.timeout(20000)});
 let data;try{data=await r.json()}catch{data=null}
 if(!r.ok){
  const detail=data?.message||data?.msg||data?.error_description||'Помилка сервера '+r.status;
  const e=Error(data?.code==='PGRST202'||r.status===404?'Серверні функції VATRA Admin ще не встановлені.':/invalid login credentials/i.test(detail)?'Ключ невірний або адміністративний доступ ще не налаштовано.':r.status===401||r.status===403?'Адміністративний доступ не підтверджено.':detail);
  e.status=r.status;throw e
 }
 return data
}
const rpc=(name,args={})=>request('/rest/v1/rpc/admin_'+name,args);
function reset(){
 epoch++;role='';token='';boundSession=null;officialDraft=null;officialSending=null;officialUnsent=null;clearTimeout(sessionTimer);
 $('login').hidden=false;$('shell').hidden=true;$('content').replaceChildren();$('nav').replaceChildren();
 $('accessKey').value='';$('accessKey').type='password';$('toggleKey').replaceChildren(icon('eye'));$('toggleKey').setAttribute('aria-label','Показати ключ');$('toggleKey').setAttribute('aria-pressed','false');
 if($('actionDialog').open)$('actionDialog').close();action=null;notice()
}
async function revokeAdmin(){
 if(!token)return true;
 let locked=false,signedOut=false;
 try{locked=await rpc('lock')===true}catch{}
 try{await request('/auth/v1/logout?scope=local',{});signedOut=true}catch{}
 return locked||signedOut;
}
$('loginForm').onsubmit=async e=>{
 e.preventDefault();const b=e.submitter;if(b.disabled)return;b.disabled=true;b.textContent='Перевірка ключа…';$('loginError').textContent='';
 try{
  publicKey();const key=$('accessKey').value;$('accessKey').value='';
  const captcha=await captchaToken();
  const session=await request('/auth/v1/token?grant_type=password',{email:adminEmail,password:key,gotrue_meta_security:{captcha_token:captcha}},false);
  if(typeof session?.access_token!=='string')throw Error('Не вдалося підтвердити ключ.');
  token=session.access_token;boundSession={};
  const result=await rpc('unlock',{p_key:''});
  if(!result?.ok)throw Error(result?.code==='locked'?'Забагато спроб. Повторіть через 10 хвилин.':result?.code==='key_not_configured'?'Адміністративний доступ ще не налаштовано.':result?.code==='fresh_password_required'?'Повторіть вхід за ключем.':'Ключ не підтверджено.');
  const confirmed=await rpc('read',{p_section:'session'});
  if(confirmed?.role!=='owner')throw Error('Доступ заборонено.');
  start(confirmed.role);
  const ttl=Math.min(1800,Number(result.expires_in)||1800,Number(session.expires_in)||1800);
  sessionTimer=setTimeout(()=>{reset();$('loginError').textContent='Термін доступу завершився. Введіть ключ повторно.'},Math.max(1,ttl-5)*1000)
 }catch(err){await revokeAdmin();reset();$('loginError').textContent=err.message}finally{b.disabled=false;b.textContent='Відкрити панель';$('accessKey').value=''}
};
async function logout(){const b=$('logout');if(b.disabled)return;b.disabled=true;try{const ok=await revokeAdmin();reset();if(!ok)$('loginError').textContent='Панель закрито. Сервер не підтвердив відкликання доступу; він завершиться автоматично.'}finally{b.disabled=false}}
$('logout').onclick=logout;
function start(r){role=r;$('login').hidden=true;$('shell').hidden=false;const nav=$('nav');nav.replaceChildren();for(const [,keys] of navGroups){for(const k of keys){const [label,i]=sections[k],b=btn('',()=>go(k));b.dataset.view=k;b.append(icon(i),el('span','nav-text',label));nav.append(b)}}go('dashboard')}
function go(k,q='',f=defaultFilter(k)){if(!sections[k]||role!=='owner')return;view=k==='cases'?'reports':k;search=q;filter=f;offset=0;$('sidebar').classList.remove('open');$('title').textContent=sections[parentView(k)][0];for(const b of $('nav').querySelectorAll('button[data-view]')){const active=b.dataset.view===parentView(k);b.classList.toggle('active',active);if(active)b.setAttribute('aria-current','page');else b.removeAttribute('aria-current')}closeMenu();load()}
function closeMenu(){$('sidebar').classList.remove('open');$('menu').setAttribute('aria-expanded','false');$('navBackdrop').hidden=true}
$('menu').onclick=()=>{if($('sidebar').classList.contains('open'))closeMenu();else{$('sidebar').classList.add('open');$('navBackdrop').hidden=false;$('menu').setAttribute('aria-expanded','true')}};
$('navBackdrop').onclick=closeMenu;document.addEventListener('keydown',e=>{if(e.key==='Escape')closeMenu()});
$('refresh').onclick=()=>load();
$('toggleKey').onclick=()=>{const field=$('accessKey'),visible=field.type==='password';field.type=visible?'text':'password';$('toggleKey').replaceChildren(icon(visible?'eyeoff':'eye'));$('toggleKey').setAttribute('aria-label',visible?'Приховати ключ':'Показати ключ');$('toggleKey').setAttribute('aria-pressed',String(visible))};
for(const [id,i] of [['menu','menu'],['refresh','refresh'],['logout','lock'],['toggleKey','eye']])$(id).prepend(icon(i));
async function data(section,query='',f='',o=0){return rpc('read',{p_section:section,p_search:query,p_filter:f,p_offset:o})}
async function load(){const tick=++epoch,section=view;notice('Завантаження…');$('content').replaceChildren();if(section==='official'){notice();renderOfficialComposer();return}try{const d=section==='appeals'?await request('/rest/v1/rpc/restriction_appeal_list',{p_offset:offset}):await data(section==='settings'?'dashboard':section,search,filter,offset);if(tick!==epoch)return;notice();if(section==='dashboard')renderDashboard(d);else if(section==='settings')renderSettings(d);else if(section==='reports')renderReports(d);else if(section==='appeals')renderRestrictionAppeals(d);else if(section==='posts'||section==='comments')renderContent(d,section);else renderTable(d)}catch(err){if(tick!==epoch)return;notice('Не вдалося завантажити дані: '+err.message,true);$('content').append(btn('Повторити',load))}}
function maintenanceControl(d){
 const p=el('div','maintenance-strip'),left=el('div','maintenance-state'),dot=el('span','status-dot '+(d.maintenance?'warning':'online'));
 left.append(dot,el('strong','ui-admin-strong-part-001',d.maintenance?'Технічні роботи':'Сайт працює'));
 const b=btn(d.maintenance?'Вимкнути':'Увімкнути технічний режим',()=>openAction(d.maintenance?'Вимкнути технічний режим':'Увімкнути технічний режим','maintenance','1',String(!d.maintenance),null,'Уся платформа'),d.maintenance?'primary':'');
 p.append(left,b);return p;
}
function renderDashboard(d){
 const content=$('content');content.append(maintenanceControl(d));
 const k=el('div','kpis');
 for(const [key,label,section,f,i] of [['users','Користувачі','users','','users'],['new_users','Нові за 7 днів',null,'','clock'],['blocked','Заблоковані','users','blocked','lock'],['verified','Верифіковані','users','verified','shield']]){
  const a=section?btn('',()=>go(section,'',f),'metric metric-link'):el('div','metric'),head=el('div','metric-head');head.append(icon(i),el('span','label',label));a.append(head,el('div','value',d[key]==null?'—':fmt(d[key])));k.append(a);
 }
 content.append(k);
 d.all_reports=d.reports==null||d.market_cases==null?null:Number(d.reports)+Number(d.market_cases);const bottom=el('div','dashboard-bottom'),q=el('div','panel');q.append(el('h2','','Потребує уваги'));
 for(const [key,label,section,f] of [['verification_pending','Заявки на верифікацію','verification','pending'],['all_reports','Скарги та звернення','reports',''],['market_pending','Оголошення на перевірку','market','pending']]){
  const a=btn('',()=>go(section,'',f),'queue-link');a.append(el('span','ui-admin-span-part-002',label),el('strong','queue-count'+(Number(d[key])>0?' has-items':''),d[key]==null?'—':fmt(d[key])),icon('arrow'));q.append(a);
 }
 const graph=el('div','panel');graph.append(el('h2','','Реєстрації за 14 днів'));const chart=el('div','chart'),max=Math.max(1,...(d.growth||[]).map(x=>Number(x.count)||0));
 for(const x of d.growth||[]){const w=el('div','barwrap'),b=el('div','bar');b.style.height=(Number(x.count)>0?Math.max(2,Number(x.count)/max*75):0)+'%';w.title=x.day+': '+x.count;w.append(el('small','ui-admin-small-part-003',x.count),b,el('small','ui-admin-small-part-004',String(x.day).slice(-2)));chart.append(w)}graph.append(chart);bottom.append(q,graph);content.append(bottom)
}
function pill(v,text){const cls=['active','approved','visible','owner'].includes(v)?'good':['blocked','deleted','rejected','hidden'].includes(v)?'bad':['open','pending','possible_spam'].includes(v)?'warn':'';return el('span','pill '+cls,text||labels[v]||v||'—')}
function formatValue(k,v){if(k==='verified')return v?el('span','verified','✓ Верифіковано'):el('span','muted','Немає');if(k==='status'||k==='role'||k==='kind')return pill(v);if(k==='action')return el('span','ui-admin-span-part-005',({ban:'Блокування',unban:'Розблокування',verify:'Верифікація',unverify:'Зняття верифікації',report_resolve:'Розгляд скарги',post_archive:'Архівація допису',post_restore:'Відновлення допису',comment_moderate:'Модерація коментаря',market_moderate:'Модерація оголошення',case_resolve:'Розгляд звернення',restriction_appeal_review:'Розгляд оскарження блокування',official_notification:'Офіційне сповіщення',maintenance:'Технічний режим',verification_approve:'Схвалення верифікації',verification_reject:'Відхилення верифікації',admin_unlock:'Вхід до панелі',audit_clear:'Очищення журналу',staff_set:'Надання доступу',staff_remove:'Відкликання доступу'})[v]||v||'—');if(v===null||v===undefined||v==='')return el('span','muted','—');if(k.endsWith('_at')||k==='blocked_until'){const d=new Date(v);return el('span','ui-admin-span-part-006',isNaN(d)?v:d.toLocaleString('uk-UA'))}return el('span','ui-admin-span-part-007',v)}
function rowActions(k,r){const a=[];const add=(l,act,value='',opts=null,danger=false)=>a.push(btn(l,()=>openAction(l,act,r.id,value,opts,r.name||r.title||r.id),danger?'danger':''));if(k==='verification'&&r.status==='pending'){add('Верифікувати','verification_approve',r.request_id);add('Відхилити','verification_reject',r.request_id,null,true)}if(k==='users'&&!r.staff&&r.status!=='deleted'){if(role==='owner'){if(r.status==='blocked')add('Розблокувати','unban');else add('Заблокувати','ban','7',[['1','1 день'],['7','7 днів'],['30','30 днів'],['365','1 рік'],['permanent','Довгостроково (100 років)']],true);}add(r.verified?'Скасувати верифікацію':'Верифікувати',r.verified?'unverify':'verify')}
if(k==='reports'||k==='cases'){if(/^[1-9][0-9]{0,18}$/.test(String(r.target)))a.push(btn('До користувача',()=>go('users',String(r.target))));}if(k==='reports'&&r.status==='open'){add('Прийняти','report_resolve','accepted');add('Відхилити','report_resolve','dismissed',null,true)}if(k==='posts')add(r.status==='archived'?'Відновити':'В архів',r.status==='archived'?'post_restore':'post_archive','',null,r.status!=='archived');if(k==='comments'){if(r.status!=='hidden')add('Приховати','comment_moderate','hidden',null,true);if(r.status!=='visible')add('Показати','comment_moderate','visible');if(r.status!=='possible_spam')add('Спам','comment_moderate','possible_spam')}if(k==='market'){if(r.status!=='approved')add('Схвалити','market_moderate','approved');if(r.status!=='rejected')add('Відхилити','market_moderate','rejected',null,true);if(r.status!=='pending')add('На перевірку','market_moderate','pending')}if(k==='cases'&&r.status==='open'){add('Вирішити','case_resolve','resolved');add('Відхилити','case_resolve','dismissed',null,true)}return a}
function profileLink(id){
 if(!/^[1-9][0-9]{0,18}$/.test(String(id)))return null;
 const a=el('a','profile-link','Відкрити профіль ↗');a.href='https://mykolakolisnyk.github.io/VATRA/id'+id;a.target='_blank';a.rel='noopener noreferrer';return a;
}
function avatarUrl(id,path){
 const key=String(id);
 if(!/^[1-9][0-9]{0,18}$/.test(key)||typeof path!=='string'||!path.startsWith(key+'/avatar/'))return null;
 if(!/^[A-Za-z0-9_-]+\.(jpg|jpeg|png|webp)$/i.test(path.slice(key.length+8)))return null;
 return config.url+'/storage/v1/object/public/avatars/'+path;
}
function userCell(r){
 const wrap=el('div','user-row'),avatar=el('span','user-avatar',Array.from(String(r.first_name||r.name||'?').trim())[0]?.toUpperCase()||'?'),info=el('div','user-info');
 const full=[r.first_name,r.last_name].filter(Boolean).join(' ')||r.name||'Без імені';
 const link=profileLink(r.id),name=link||el('span','ui-admin-span-part-008');name.textContent=full;name.className='user-name ui-admin-user-name-001';
 info.append(name);if(r.showId&&r.id!=null)info.append(el('small','muted','ID '+r.id));if(r.name&&r.name!==full)info.append(el('small','muted',r.name));if(r.staff)info.append(el('small','muted','Службовий акаунт'));
 const url=avatarUrl(r.id,r.avatar_path);
 if(url){const image=el('img','user-avatar-photo');image.alt='';image.loading='lazy';image.decoding='async';image.referrerPolicy='no-referrer';image.addEventListener('error',()=>image.remove(),{once:true});image.src=url;avatar.append(image)}
 wrap.append(avatar,info);return wrap;
}
function renderTabs(){
 const list=tabs[parentView(view)];if(!list)return;
 const bar=el('div','section-tabs');for(const [key,label] of list){const b=btn(label,()=>go(key),key===view?'selected':'');b.setAttribute('aria-pressed',String(key===view));bar.append(b)}$('content').append(bar);
}
function renderTable(d){
 const content=$('content');renderTabs();if(view==='audit'){const tools=el('div','audit-toolbar');tools.append(btn('Очистити журнал',()=>openAction('Очистити журнал дій?','audit_clear','all','confirm',null,'Попередні записи буде видалено. Запис про очищення залишиться.'),'danger'));content.append(tools)}
 const toolbar=el('form','toolbar'),input=el('input','ui-admin-input-part-009');input.type='search';input.placeholder=view==='users'?'Ім’я, прізвище або VATRA ID':'Пошук';input.setAttribute('aria-label','Пошук');input.value=search;
 const select=el('select','ui-admin-select-part-010');select.setAttribute('aria-label','Фільтр');for(const f of ['',...(filters[view]||[])]){const o=el('option','ui-admin-option-part-011',!f?'Усі':f==='verified'?'Верифіковані':labels[f]||f);o.value=f;select.append(o)}select.value=filter;
 const submit=el('button','primary','Знайти');submit.type='submit';toolbar.append(input);if(filters[view])toolbar.append(select);toolbar.append(submit);
 if(search||filter)toolbar.append(btn('Скинути',()=>{search=filter='';offset=0;load()}));
 toolbar.onsubmit=e=>{e.preventDefault();search=input.value.trim();filter=select.value;offset=0;load()};select.onchange=()=>{search=input.value.trim();filter=select.value;offset=0;load()};content.append(toolbar);
 const rows=Array.isArray(d)?d:[],tbl=el('div','table-box'+(view==='users'?' users-table':''));
 const cols=columns[view],showActions=['users','verification','reports','posts','comments','market','cases'].includes(view);
 if(!rows.length){tbl.append(el('div','empty',filter==='open'||filter==='pending'?'Немає записів, що потребують розгляду.':'Нічого не знайдено.'));content.append(tbl);if(offset>0)content.append(btn('Попередня сторінка',()=>{offset=Math.max(0,offset-50);load()}));return}
 const table=el('table','ui-admin-table-part-012'),head=el('thead','ui-admin-thead-part-013'),header=el('tr','ui-admin-tr-part-014');for(const [,name] of cols)header.append(el('th','ui-admin-th-part-015',name));if(showActions)header.append(el('th','ui-admin-th-part-016','Дії'));head.append(header);const body=el('tbody','ui-admin-tbody-part-017');
 for(const row of rows.slice(0,50)){
  const tr=el('tr','ui-admin-tr-part-018');for(const [key] of cols){const td=el('td',['body','details','reason','resolution','description','statement'].includes(key)?'long':key==='id'||key==='actor'?'id':'');td.append(['users','verification'].includes(view)&&key==='name'?userCell(view==='verification'?{...row,status:'',verified:row.status==='approved'}:row):view==='users'&&key==='status'?accountStateCell(row):formatValue(key,row[key]));tr.append(td)}
  if(showActions){const td=el('td','actions'),actions=rowActions(view,row);if(actions.length){const wrap=el('div','row-actions');wrap.append(...actions);td.append(wrap)}else td.append(el('span','muted','—'));tr.append(td)}body.append(tr)
 }
 table.append(head,body);tbl.append(table);content.append(tbl);
 const pager=el('div','pager');pager.append(el('span','muted',`Показано ${offset+1}–${offset+Math.min(50,rows.length)}`));if(offset||rows.length>50){const controls=el('div','ui-admin-div-part-019'),prev=btn('Назад',()=>{offset=Math.max(0,offset-50);load()}),next=btn('Далі',()=>{offset+=50;load()});prev.disabled=offset===0;next.disabled=rows.length<=50;controls.append(prev,next);pager.append(controls)}content.append(pager)
}
function reportPerson(id,name,avatarPath){
 return userCell({id,name:name||((id!=null)?'Користувач ID '+id:'Користувач недоступний'),avatar_path:avatarPath,showId:true});
}
function reportPhoto(id,path,alt){
 const url=avatarUrl(id,path);if(!url)return el('p','muted','Фотографія недоступна.');
 const wrap=el('div','report-photo'),img=el('img','report-image');img.alt=alt;img.loading='lazy';img.decoding='async';img.referrerPolicy='no-referrer';img.addEventListener('error',()=>wrap.replaceChildren(el('p','muted','Фотографія недоступна або видалена.')),{once:true});img.src=url;
 const link=el('a','report-image-link','Відкрити фотографію ↗');link.href=url;link.target='_blank';link.rel='noopener noreferrer';wrap.append(img,link);return wrap;
}
function reportEvidenceDescriptor(r){
 const id=String(r.target),path=r.photo_path,bucket=r.evidence_bucket;
 const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
 if(!/^[1-9][0-9]{0,18}$/.test(id)||typeof path!=='string'||r.category!=='specific_photo')return null;
 const p=path.split('/'),filename=p[p.length-1],dot=filename.lastIndexOf('.');
 if(dot<0||!uuid.test(filename.slice(0,dot))||!['jpg','jpeg','png','webp'].includes(filename.slice(dot+1)))return null;
 if(bucket==='post-images'&&uuid.test(String(r.post_id))&&!r.album_id&&!r.album_photo_id&&p.length===3&&p[0]===id&&p[1]==='posts'&&filename.slice(dot+1)!=='jpeg')return {bucket,path,kind:'image'};
 if(bucket==='album-photos'&&!r.post_id&&uuid.test(String(r.album_id))&&uuid.test(String(r.album_photo_id))&&p.length===4&&p[0]===id&&p[1]==='albums'&&p[2]===r.album_id)return {bucket,path,kind:'image'};
 return null;
}
function privateReportPhoto(r){
 const m=reportEvidenceDescriptor(r);
 if(!m)return el('p','muted','Фотографія недоступна або некоректне посилання.');
 const wrap=el('div','report-photo'),session=boundSession,tick=epoch;
 const current=()=>role==='owner'&&boundSession===session&&epoch===tick&&wrap.isConnected;
 const failure=()=>{if(current())wrap.replaceChildren(el('p','muted','Фотографію видалено або доступ до неї недоступний.'),btn('Повторити',loadPhoto))};
 async function loadPhoto(){
  if(!current())return;wrap.replaceChildren(el('p','muted','Завантаження фотографії…'));
  try{
   const url=await signedMediaUrl(m);if(!current())return;
   const img=el('img','report-image');img.alt='Фото, на яке подано скаргу';img.decoding='async';img.referrerPolicy='no-referrer';img.addEventListener('error',failure,{once:true});img.src=url;
   const open=btn('Відкрити оригінал',async()=>{if(!current())return;try{const fresh=await signedMediaUrl(m);if(!current())return;const a=el('a','report-image-link','Відкрити оригінал');a.href=fresh;a.target='_blank';a.rel='noopener noreferrer';open.replaceWith(a);a.focus()}catch{failure()}});
   wrap.replaceChildren(img,open);
  }catch{failure()}
 }
 wrap.append(el('p','muted','Завантаження фотографії…'));
 if(typeof IntersectionObserver==='function'){const observer=new IntersectionObserver(entries=>{if(entries.some(e=>e.isIntersecting)){observer.disconnect();loadPhoto()}},{rootMargin:'150px'});observer.observe(wrap)}else queueMicrotask(loadPhoto);
 return wrap;
}
function renderReports(d){
 const content=$('content'),toolbar=el('form','toolbar'),input=el('input','report-search');input.type='search';input.placeholder='Ім’я, VATRA ID або причина скарги';input.setAttribute('aria-label','Пошук скарг');input.value=search;
 const submit=el('button','primary','Знайти');submit.type='submit';toolbar.append(input,submit);
 if(search)toolbar.append(btn('Скинути',()=>{search='';filter='';offset=0;load()}));
 toolbar.onsubmit=e=>{e.preventDefault();search=input.value.trim();filter='';offset=0;load()};content.append(toolbar);
 const rows=Array.isArray(d)?d:[],stream=el('div','report-stream');
 if(!rows.length)stream.append(el('div','empty','Скарг не знайдено.'));
 for(const r of rows.slice(0,50)){
  const market=r.source==='marketplace',source=market?'cases':'reports',photo=!market&&(r.category==='specific_photo'||Boolean(r.photo_path)),post=!market&&r.category==='specific_post',album=!market&&r.category==='specific_album';
  const type=market?(r.category==='appeal'?'Апеляція щодо оголошення':'Скарга на оголошення'):photo?(r.post_id?'Скарга на фото допису':r.album_photo_id?'Скарга на фото альбому':'Скарга на фотографію профілю'):album?'Скарга на альбом':post?'Скарга на допис':'Скарга на профіль';
  const card=el('article','report-card'),head=el('div','report-card-head'),heading=el('div','report-heading');
  heading.append(el('h2','report-title',type),formatValue('created_at',r.created_at));head.append(heading,pill(r.status));card.append(head);
  const people=el('div','report-people'),reporter=el('div','report-party'),target=el('div','report-party');reporter.append(el('span','report-label','Хто подав'),reportPerson(r.reporter,r.reporter_name,r.reporter_avatar_path));target.append(el('span','report-label',market?'Продавець':'На кого поскаржилися'),reportPerson(r.target,r.target_name,r.target_avatar_path));people.append(reporter,target);card.append(people);
  const evidence=el('div','report-evidence');evidence.append(el('h3','report-label','Матеріал скарги'));
  if(photo){if(r.post_id||r.album_id||r.album_photo_id)evidence.append(privateReportPhoto(r));else evidence.append(reportPhoto(r.target,r.photo_path,'Фотографія, на яку подано скаргу'));if(r.album_title)evidence.append(el('strong','report-material-title',r.album_title));if(r.photo_caption)evidence.append(el('p','report-copy',r.photo_caption));}
  else if(album){evidence.append(el('strong','report-material-title',r.album_title||'Альбом недоступний'));if(r.album_description)evidence.append(el('p','report-copy',r.album_description));if(r.album_id)evidence.append(el('small','muted','ID альбому: '+r.album_id));}
  else if(market){evidence.append(el('strong','report-material-title',r.title||'Оголошення недоступне'));if(r.description)evidence.append(el('p','report-copy',r.description));if(r.listing_id)evidence.append(el('small','muted','ID оголошення: '+r.listing_id))}
  else if(post)evidence.append(el('p','muted','Запис не містить ідентифікатора конкретного допису. Не показуємо інший допис замість оригіналу.'));
  const reason=el('div','report-reason');reason.append(el('h3','report-label','Причина скарги'),el('p','report-copy',r.reason||'Причину не вказано'));if(r.details){reason.append(el('h3','report-label','Додатковий опис'),el('p','report-copy',r.details))}const main=el('div','report-main');main.append(reason);if(photo||post||market||album)main.append(evidence);card.append(main);
  if(r.resolution){const resolution=el('div','report-resolution');resolution.append(el('h3','report-label','Рішення адміністрації'),el('p','report-copy',String(r.resolution).replace(/^accepted:\s*/,'').replace(/^dismissed:\s*/,'')));card.append(resolution)}
  const foot=el('div','report-actions');if(r.status==='open'){const label=type+' · '+(r.target_name||r.target||r.id);foot.append(btn(market?'Вирішити':'Прийняти',()=>openAction(market?'Вирішити звернення':'Прийняти скаргу',market?'case_resolve':'report_resolve',r.id,market?'resolved':'accepted',null,label),'primary'),btn('Відхилити',()=>openAction('Відхилити',market?'case_resolve':'report_resolve',r.id,'dismissed',null,label),'danger'))}
  if(/^[1-9][0-9]{0,18}$/.test(String(r.target)))foot.append(btn('До користувача',()=>go('users',String(r.target))));
  if(foot.childElementCount)card.append(foot);stream.append(card)
 }
 content.append(stream);
 if(offset||rows.length>50){const pager=el('div','pager'),controls=el('div','report-page-controls'),prev=btn('Назад',()=>{offset=Math.max(0,offset-50);load()}),next=btn('Далі',()=>{offset+=50;load()});prev.disabled=offset===0;next.disabled=rows.length<=50;controls.append(prev,next);pager.append(el('span','muted',rows.length?'Показано '+(offset+1)+'–'+(offset+Math.min(50,rows.length)):'Немає записів на цій сторінці'),controls);content.append(pager)}
}
function accountStateCell(r){
 const box=el('div','account-state');box.append(pill(r.status));
 if(r.status!=='blocked')return box;
 const info=el('dl','restriction-details');
 const add=(label,value)=>{info.append(el('dt','muted',label),el('dd','restriction-value',value))};
 add('Заблоковано',r.blocked_at?new Date(r.blocked_at).toLocaleString('uk-UA'):'Дата невідома');
 add('До',r.blocked_until?new Date(r.blocked_until).toLocaleString('uk-UA'):'Безстроково');
 if(r.blocked_at&&r.blocked_until){const days=Math.round((Date.parse(r.blocked_until)-Date.parse(r.blocked_at))/86400000);if(days>0)add('Термін',days>=36500?'100 років':days+' дн.')}
 add('Причина',r.block_reason||'Не зазначена раніше');add('Опис',r.block_description||'Не зазначений раніше');
 box.append(info);return box;
}
function mediaDescriptor(r,item,section){
 const id=String(r.target),kind=item?.media_kind,path=item?.media_path;
 if(!/^[1-9][0-9]{0,18}$/.test(id)||!['image','video'].includes(kind)||typeof path!=='string')return null;
 const parts=path.split('/'),folder=section==='comments'?'comments':r.is_clip?'clips':'posts';
 if(parts.length!==3||parts[0]!==id||parts[1]!==folder||!/^[A-Za-z0-9_-]+\.(jpg|jpeg|png|webp|gif|mp4|webm)$/i.test(parts[2]))return null;
 if(kind==='image'&&!/\.(jpg|jpeg|png|webp|gif)$/i.test(path)||kind==='video'&&!/\.(mp4|webm)$/i.test(path))return null;
 return {kind,path,bucket:kind==='image'?'post-images':r.is_clip?'clips':'videos'};
}
async function signedMediaUrl(m){
 const data=await request('/storage/v1/object/sign/'+m.bucket+'/'+m.path.split('/').map(encodeURIComponent).join('/'),{expiresIn:120});
 const raw=data?.signedURL||data?.signedUrl;if(typeof raw!=='string')throw Error('Файл недоступний');
 const url=new URL(raw.startsWith('/object/sign/')?'/storage/v1'+raw:raw,config.url);
 if(url.origin!==config.url||!url.pathname.startsWith('/storage/v1/object/sign/'+m.bucket+'/')||!url.searchParams.has('token'))throw Error('Невірна адреса файлу');
 return url.href;
}
function contentMedia(r,section){
 const items=Array.isArray(r.media_items)&&r.media_items.length?r.media_items:r.media_path?[{media_kind:r.media_kind,media_path:r.media_path}]:[];
 if(!items.length)return null;
 const gallery=el('div','content-media-grid'),seen=new Set(),session=boundSession,tick=epoch;
 for(const item of items.slice(0,20)){
  const m=mediaDescriptor(r,item,section);if(!m||seen.has(m.path))continue;seen.add(m.path);
  const tile=el('div','content-media-tile');tile.append(el('span','muted','Завантаження…'));gallery.append(tile);
  const current=()=>Boolean(role&&boundSession===session&&epoch===tick&&tile.isConnected);
  const showError=()=>{if(current())tile.replaceChildren(el('span','muted','Медіа недоступне'),btn('Повторити',loadFile))};
  async function loadFile(){if(!current())return;tile.replaceChildren(el('span','muted','Завантаження…'));
   try{const url=await signedMediaUrl(m);if(!current())return;
    const media=el(m.kind==='image'?'img':'video','content-media-element');
    if(m.kind==='image'){media.alt='Фото з публікації';media.decoding='async';media.referrerPolicy='no-referrer'}else{media.controls=true;media.preload='metadata';media.playsInline=true}
    media.addEventListener('error',showError,{once:true});media.src=url;
    const open=btn('Відкрити оригінал',async()=>{if(!current())return;try{const fresh=await signedMediaUrl(m);if(!current())return;const link=el('a','content-media-link','Відкрити оригінал');link.href=fresh;link.target='_blank';link.rel='noopener noreferrer';open.replaceWith(link);link.focus()}catch{showError()}});
    tile.replaceChildren(media,open);
   }catch{showError()}
  }
  if(typeof IntersectionObserver==='function'){const observer=new IntersectionObserver(entries=>{if(entries.some(e=>e.isIntersecting)){observer.disconnect();loadFile()}},{rootMargin:'200px'});observer.observe(tile)}else queueMicrotask(loadFile);
 }
 if(!seen.size)gallery.append(el('p','muted','Вкладення не підтримується або недоступне.'));
 return gallery;
}
function renderContent(d,section){
 const content=$('content');renderTabs();const toolbar=el('form','toolbar'),input=el('input','content-search'),select=el('select','content-filter');
 input.type='search';input.placeholder='Автор, VATRA ID або текст';input.setAttribute('aria-label','Пошук контенту');input.value=search;
 select.setAttribute('aria-label','Стан контенту');for(const f of ['',...filters[section]]){const option=el('option','content-filter-option',f?labels[f]||f:'Усі');option.value=f;select.append(option)}select.value=filter;
 const submit=el('button','primary','Знайти');submit.type='submit';toolbar.append(input,select,submit);if(search||filter)toolbar.append(btn('Скинути',()=>{search=filter='';offset=0;load()}));
 const apply=()=>{search=input.value.trim();filter=select.value;offset=0;load()};toolbar.onsubmit=e=>{e.preventDefault();apply()};select.onchange=apply;content.append(toolbar);
 const rows=Array.isArray(d)?d:[],stream=el('div','content-stream');if(!rows.length)stream.append(el('div','empty','Контент не знайдено.'));
 for(const r of rows.slice(0,50)){
  const card=el('article','content-card'),head=el('div','content-card-head'),who=el('div','content-author'),meta=el('div','content-meta');
  who.append(reportPerson(r.target,r.author_name,r.author_avatar_path));meta.append(formatValue('created_at',r.created_at),pill(r.status));head.append(who,meta);card.append(head);
  if(r.body)card.append(el('p','content-body',r.body));
  const gallery=contentMedia(r,section);if(gallery)card.append(gallery);
  if(r.poll)card.append(el('p','muted','Опитування'));
  if(r.shared_post_id)card.append(el('p','muted','Поширена публікація'));
  if(!r.body&&!gallery&&!r.poll&&!r.shared_post_id)card.append(el('p','muted','Текст і доступні вкладення відсутні.'));
  const foot=el('div','content-card-actions');foot.append(...rowActions(section,{...r,name:(section==='posts'?'Допис':'Коментар')+' · '+(r.author_name||'ID '+r.target)}));
  if(/^[1-9][0-9]{0,18}$/.test(String(r.target)))foot.append(btn('До користувача',()=>go('users',String(r.target))));
  const detail=el('details','content-technical'),summary=el('summary','muted','Технічний ID');detail.append(summary,el('small','muted',r.id));foot.append(detail);card.append(foot);stream.append(card)
 }
 content.append(stream);
 if(offset||rows.length>50){const pager=el('div','pager'),controls=el('div','report-page-controls'),prev=btn('Назад',()=>{offset=Math.max(0,offset-50);load()}),next=btn('Далі',()=>{offset+=50;load()});prev.disabled=offset===0;next.disabled=rows.length<=50;controls.append(prev,next);pager.append(el('span','muted',rows.length?'Показано '+(offset+1)+'–'+(offset+Math.min(50,rows.length)):'Немає записів на цій сторінці'),controls);content.append(pager)}
}
function renderSettings(d){$('content').append(maintenanceControl(d))}
function openAction(label,act,id,value,opts,name){if(!role||writing)return;action={act,id,value};$('actionTitle').textContent=label;$('actionTarget').textContent=act==='maintenance'?(value==='true'?'VATRA тимчасово стане недоступною для користувачів.':'VATRA знову стане доступною для користувачів.'):name;$('actionError').textContent='';$('banFields').hidden=act!=='ban';$('banReason').required=act==='ban';$('banDescription').required=act==='ban';$('banReason').value='';$('banDescription').value='';$('valueLabel').hidden=!opts;$('actionValue').replaceChildren();if(opts)for(const [v,l] of opts){const o=el('option','ui-admin-option-part-020',l);o.value=v;$('actionValue').append(o)}$('actionValue').value=value;$('actionDialog').showModal()}
function closeAction(){if(!writing){$('actionDialog').close();action=null}}$('closeDialog').onclick=closeAction;$('cancelAction').onclick=closeAction;$('actionDialog').addEventListener('cancel',e=>{if(writing)e.preventDefault();else action=null});$('actionForm').onsubmit=async e=>{e.preventDefault();if(writing||!action)return;const a={...action};if(!$('valueLabel').hidden)a.value=$('actionValue').value;let reason='';if(a.act==='ban'){const category=$('banReason').value.trim(),description=$('banDescription').value.trim();if(category.length<3||description.length<3){$('actionError').textContent='Вкажіть причину та опис блокування.';return}reason=category+'\n'+description}writing=true;$('confirmAction').disabled=true;$('confirmAction').textContent='Збереження…';try{const session=boundSession;const result=await rpc('mutate',{p_action:a.act,p_target:a.id,p_value:a.value,p_reason:reason});if(!role||session!==boundSession)return;if(result?.ok!==true)throw Error('Сервер не підтвердив виконання дії.');if(a.act==='maintenance'||a.act==='verify'||a.act==='unverify'||a.act==='verification_approve'){try{localStorage.setItem(a.act==='maintenance'?'vatra-maintenance-refresh':'vatra-verification-refresh',String(Date.now()))}catch{}}$('actionDialog').close();action=null;await load();if(role&&session===boundSession)notice('Збережено.')}catch(err){$('actionError').textContent=err.message}finally{writing=false;$('confirmAction').disabled=false;$('confirmAction').textContent='Підтвердити'}};

function renderOfficialComposer(){
 const pageEpoch=epoch,session=boundSession,content=$('content'),card=el('section','content-card official-compose');
 const receiptKey='vatra-admin:official-dispatch:v1';
 const readPending=()=>{
  const raw=sessionStorage.getItem(receiptKey);if(raw===null)return null;
  const p=JSON.parse(raw);
  if(!p||typeof p.id!=='string'||!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(p.id)||typeof p.digest!=='string'||!/^[0-9a-f]{64}$/.test(p.digest))throw Error('Некоректний запис розсилки.');
  return p;
 };
 const fingerprint=async(t,b)=>Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(JSON.stringify([t,b])))),x=>x.toString(16).padStart(2,'0')).join('');
 const sameReceipt=(a,b)=>!!a&&!!b&&a.id===b.id&&a.digest===b.digest;
 card.append(el('h2','','Офіційне сповіщення VATRA'),el('p','official-section-copy','Повідомлення надійде до розділу сповіщень усіх зареєстрованих користувачів із підтвердженою поштою.'));
 const form=el('form','official-compose-form'),title=el('input','official-title'),body=el('textarea','official-body');
 title.id='official-title';title.required=true;title.maxLength=120;title.placeholder='Наприклад: Оновлення VATRA';body.id='official-body';body.required=true;body.maxLength=2000;body.rows=6;body.placeholder='Текст сповіщення';
 const visibleDraft=officialDraft||officialSending||officialUnsent;
 if(visibleDraft){title.value=visibleDraft.title;body.value=visibleDraft.body}
 const tl=el('label','','Заголовок');tl.htmlFor=title.id;const bl=el('label','','Повідомлення');bl.htmlFor=body.id;
 const preview=el('div','official-preview'),head=el('strong','','VATRA'),pt=el('strong','official-preview-title'),pb=el('p','official-preview-copy');
 const logo=el('img','official-brand');logo.src='logo/logo_app-icon.webp';logo.alt='VATRA';logo.width=42;logo.height=42;preview.append(logo,head,pt,pb);
 const restore=el('button','official-restore','Відновити текст непідтвердженої розсилки');restore.type='button';restore.hidden=true;
 const count=el('small','muted');const update=()=>{pt.textContent=title.value||'Заголовок';pb.textContent=body.value||'Текст сповіщення';count.textContent=body.value.length+' / 2000';restore.hidden=!officialDraft||(title.value===officialDraft.title&&body.value===officialDraft.body);};
 update();
 const submit=el('button','primary','Надіслати всім');submit.type='submit';
 const confirmBox=el('div','official-confirm'),confirm=el('input','official-check');confirm.type='checkbox';confirm.id='official-confirm';confirm.required=true;
 const edited=()=>{confirm.checked=false;update();if(session&&session===boundSession&&epoch===pageEpoch&&role==='owner'&&view==='official'&&!officialSending&&!officialDraft)officialUnsent={title:title.value,body:body.value};};
 title.addEventListener('input',edited);body.addEventListener('input',edited);
 restore.addEventListener('click',()=>{if(!session||session!==boundSession||epoch!==pageEpoch||role!=='owner'||view!=='official'||officialSending||!officialDraft)return;title.value=officialDraft.title;body.value=officialDraft.body;confirm.checked=false;update();status.textContent='Текст відновлено. Підтвердьте повторну спробу.';});
 const cl=el('label','','Підтверджую розсилку всім користувачам');cl.htmlFor=confirm.id;confirmBox.append(confirm,cl);
 const status=el('p','official-feedback');status.setAttribute('role','status');
 if(officialSending){submit.disabled=title.disabled=body.disabled=confirm.disabled=true;status.textContent='Надсилання…'}
 else try{if(readPending())status.textContent='Є непідтверджена розсилка. Введіть той самий заголовок і текст та підтвердьте повторну спробу.'}
 catch(_){status.textContent='Не вдалося перевірити запис попередньої розсилки. Надсилання недоступне.'}
 form.append(tl,title,bl,body,count,el('h3','','Попередній перегляд'),preview,restore,confirmBox,submit,status);card.append(form);content.append(card);
 form.addEventListener('submit',async e=>{
  e.preventDefault();if(officialSending||!session||session!==boundSession||epoch!==pageEpoch||role!=='owner'||view!=='official'||!confirm.checked)return;
  const t=title.value.trim(),b=body.value.trim();if(!t||!b||t.length>120||b.length>2000){status.textContent='Перевірте заголовок і текст.';return}
  if(officialDraft&&(officialDraft.title!==t||officialDraft.body!==b)){status.textContent='Попередня розсилка ще не підтверджена. Повторіть її з незмінним текстом.';return}
  const attempt={title:t,body:b};if(!officialDraft)officialUnsent=attempt;officialSending=attempt;submit.disabled=title.disabled=body.disabled=confirm.disabled=restore.disabled=true;status.textContent='Перевірка…';
  let outcome='';
  try{
   const digest=await fingerprint(t,b);
   if(session!==boundSession||officialSending!==attempt)return;
   if(epoch!==pageEpoch||view!=='official'||role!=='owner'){outcome='Розсилку не надіслано. Підтвердьте її повторно.';return}
   let receipt;
   try{
    const saved=readPending();
    if(saved&&saved.digest!==digest){outcome='Попередня розсилка ще не підтверджена. Введіть її точний заголовок і текст.';if(epoch===pageEpoch&&view==='official')status.textContent=outcome;return}
    receipt=saved||{id:officialDraft?.id||crypto.randomUUID(),digest};
    if(officialDraft&&receipt.id!==officialDraft.id)throw Error('Dispatch identity changed');
    sessionStorage.setItem(receiptKey,JSON.stringify(receipt));
    if(!sameReceipt(readPending(),receipt))throw Error('Dispatch record unavailable');
   }catch(_){outcome='Не вдалося зберегти запис розсилки. Запит не надіслано.';if(epoch===pageEpoch&&view==='official')status.textContent=outcome;return}
   officialDraft={id:receipt.id,title:t,body:b};officialUnsent=null;status.textContent='Надсилання…';
   const result=await request('/rest/v1/rpc/send_official_notification',{p_id:receipt.id,p_title:t,p_body:b});
   const recipients=result?.recipients;
   if(result?.ok!==true||typeof recipients!=='number'||!Number.isSafeInteger(recipients)||recipients<0)throw Error('Результат не підтверджено');
   if(session!==boundSession||officialSending!==attempt)return;
   if(!sameReceipt(readPending(),receipt))throw Error('Dispatch record changed');
   sessionStorage.removeItem(receiptKey);
   if(readPending()!==null)throw Error('Dispatch record not cleared');
   officialDraft=null;officialUnsent=null;outcome='Сповіщення створено для '+fmt(result.recipients)+' користувачів.';
   if(epoch===pageEpoch&&view==='official'){title.value=body.value='';confirm.checked=false;update();status.textContent=outcome}
  }catch(_){outcome='Сервер не підтвердив результат. Повторіть із тим самим текстом — повторна відправка використовує той самий ідентифікатор.';if(session===boundSession&&epoch===pageEpoch&&view==='official')status.textContent=outcome}
  finally{if(session===boundSession&&officialSending===attempt){officialSending=null;submit.disabled=title.disabled=body.disabled=confirm.disabled=restore.disabled=false;update();if(epoch!==pageEpoch&&view==='official'&&role==='owner'){await load();if(session===boundSession&&view==='official')notice(outcome)}}}
 });
}

function renderRestrictionAppeals(rows){
 if(!Array.isArray(rows))throw Error('Некоректна відповідь сервера.');
 const content=$('content'),pageEpoch=epoch,pageOffset=offset,session=boundSession;
 const current=()=>!!session&&session===boundSession&&epoch===pageEpoch&&view==='appeals'&&role==='owner';
 const explanation=el('p','appeal-section-copy','Тут лише звернення щодо блокування акаунтів. Рішення за зверненням саме по собі не змінює блокування.');
 content.append(explanation);
 if(!rows.length)content.append(el('div','panel','Звернень немає.'));
 for(const r of rows){
  if(!r||typeof r.id!=='string'||!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(r.id)||!['pending','resolved','rejected'].includes(r.status))continue;
  const card=el('article','content-card appeal-card'),head=el('div','content-card-head');
  head.append(el('h2','appeal-title','VATRA ID '+String(r.member_id)),pill(r.status,({pending:'На розгляді',resolved:'Розглянуто',rejected:'Відхилено'})[r.status]));card.append(head);
  const details=el('dl','restriction-details appeal-details');
  for(const [label,key] of [['Подано','created_at'],['Заблоковано','blocked_at'],['Блокування до','blocked_until']]){
   const d=new Date(r[key]);details.append(el('dt','muted',label),el('dd','restriction-value',r[key]&&!isNaN(d)?d.toLocaleString('uk-UA'):'—'));
  }
  card.append(details,el('h3','appeal-subheading','Звернення користувача'),el('p','appeal-text',r.statement||''));
  const controls=el('div','appeal-controls');
  if(/^[1-9][0-9]{0,18}$/.test(String(r.member_id)))controls.append(btn('Переглянути акаунт',()=>{if(current())go('users',String(r.member_id))}));
  card.append(controls);
  if(r.status==='pending'){
   const form=el('form','appeal-review-form'),label=el('label','appeal-response-label','Відповідь адміністрації'),input=el('textarea','appeal-response-input');
   input.id='appeal-response-'+r.id;input.rows=4;input.required=true;input.maxLength=6000;label.htmlFor=input.id;
   const select=el('select','appeal-decision'),selectLabel=el('label','appeal-response-label','Результат розгляду');
   select.id='appeal-decision-'+r.id;selectLabel.htmlFor=select.id;
   for(const [v,t] of [['','Оберіть рішення'],['resolved','Розглянуто'],['rejected','Відхилити оскарження']]){const o=el('option','appeal-option',t);o.value=v;select.append(o)}
   select.required=true;
   const save=el('button','primary appeal-save','Надіслати відповідь');save.type='submit';
   const feedback=el('p','appeal-feedback');feedback.setAttribute('role','status');feedback.setAttribute('aria-live','polite');
   const refresh=btn('Оновити список',()=>{if(current()&&!writing)void load()});refresh.hidden=true;
   form.append(label,input,selectLabel,select,save,feedback,refresh);
   let confirmed=false;
   form.addEventListener('submit',async e=>{
    e.preventDefault();if(confirmed||writing||!current())return;
    const response=input.value.trim(),status=select.value;
    if(!['resolved','rejected'].includes(status)||[...response].length<1||[...response].length>3000){feedback.textContent='Оберіть рішення та введіть відповідь до 3000 символів.';return}
    writing=true;refresh.hidden=true;save.disabled=input.disabled=select.disabled=true;feedback.textContent='Збереження…';
    try{
     const result=await request('/rest/v1/rpc/restriction_appeal_review',{p_id:r.id,p_status:status,p_response:response});
     if(result?.ok!==true||result.id!==r.id||result.status!==status){if(current()){feedback.textContent='Звернення вже розглянуте або недоступне. Оновіть список.';refresh.hidden=false}return}
     confirmed=true;
     if(current())feedback.textContent='Відповідь збережено.';
     if(session===boundSession&&view==='appeals'&&role==='owner')await load();
    }catch(_){if(current())feedback.textContent='Не вдалося зберегти відповідь. Спробуйте ще раз.'}
    finally{writing=false;save.disabled=input.disabled=select.disabled=confirmed}
   });
   card.append(form);
  }else{card.append(el('h3','appeal-subheading','Відповідь адміністрації'),el('p','appeal-text',r.response||'—'))}
  content.append(card);
 }
 const paging=el('div','appeal-controls appeal-pagination');
 if(pageOffset>0)paging.append(btn('Попередня сторінка',()=>{if(current()){offset=Math.max(0,pageOffset-25);load()}}));
 if(rows.length===25)paging.append(btn('Наступна сторінка',()=>{if(current()){offset=pageOffset+25;load()}}));
 if(paging.children.length)content.append(paging);
}
