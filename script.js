'use strict';
// Налаштування: тільки publishable або anon key, ніколи service_role.
const config = Object.freeze({url:'https://cxrcycxrlkufozomsxcs.supabase.co',key:'sb_publishable_oKypZDxi8PP1oxSylfh5wQ_H6HxeM-i'});
const $=id=>document.getElementById(id), el=(tag,cls,text)=>{const a=document.createElement(tag);if(cls)a.className=cls;if(text!==undefined)a.textContent=String(text);return a}, btn=(label,fn,cls)=>{const b=el('button',cls,label);b.type='button';b.addEventListener('click',fn);return b};
const labels={active:'Активний',blocked:'Заблокований',deleted:'Видалений',open:'Відкрита',resolved:'Розглянута',dismissed:'Відхилена',visible:'Видимий',archived:'Архівний',hidden:'Прихований',possible_spam:'Можливий спам',pending:'Очікує',approved:'Схвалено',rejected:'Відхилено',expired:'Завершена',owner:'Власник',moderator:'Модератор',analyst:'Аналітик',report:'Скарга',appeal:'Апеляція'};
const sections={dashboard:['Огляд','▦'],users:['Користувачі','♙'],reports:['Скарги на профілі','⚑'],posts:['Публікації','▤'],comments:['Коментарі','☷'],communities:['Спільноти','◉'],stories:['Історії','◌'],market:['Маркетплейс','▣'],cases:['Скарги й апеляції','◇'],staff:['Команда','♧'],audit:['Журнал дій','≡'],settings:['Налаштування','⚙']};
const columns={users:[['name','Ім’я'],['id','VATRA ID'],['status','Статус'],['verified','Верифікація'],['created_at','Реєстрація'],['blocked_until','До дати']],reports:[['id','ID скарги'],['target','VATRA ID'],['category','Категорія'],['reason','Причина'],['details','Подробиці'],['photo_path','Фото (шлях)'],['status','Статус'],['created_at','Дата'],['resolution','Рішення']],posts:[['id','ID допису'],['target','Автор'],['body','Текст'],['status','Статус'],['created_at','Дата']],comments:[['id','ID'],['target','Автор'],['body','Коментар'],['status','Статус'],['created_at','Дата']],communities:[['name','Назва'],['id','Club ID'],['category','Категорія'],['description','Опис'],['created_at','Створено']],stories:[['id','ID'],['target','Автор'],['body','Текст'],['status','Статус'],['created_at','Дата'],['expires_at','Діє до']],market:[['title','Оголошення'],['id','ID'],['target','Продавець'],['price','Ціна'],['currency','Валюта'],['status','Модерація'],['reason','Причина'],['created_at','Дата']],cases:[['id','ID звернення'],['listing_id','ID оголошення'],['target','Продавець'],['kind','Тип'],['reason','Причина'],['status','Статус'],['resolution','Рішення'],['created_at','Дата']],staff:[['name','Ім’я'],['target','VATRA ID'],['id','Auth UUID'],['role','Роль'],['created_at','Додано']],audit:[['id','№'],['actor','Адміністратор'],['action','Дія'],['target','Об’єкт'],['reason','Причина'],['created_at','Дата']]};
const filters={users:['active','blocked','verified'],reports:['open','resolved'],posts:['visible','archived'],comments:['visible','possible_spam','hidden'],stories:['active','expired'],market:['pending','approved','rejected'],cases:['open','resolved','dismissed']};
let role='',token='',boundSession=null,view='dashboard',offset=0,search='',filter='',epoch=0,action=null,writing=false,sessionTimer=null;
const fmt=n=>new Intl.NumberFormat('uk-UA').format(n??0), now=()=>new Date().toISOString();
function notice(s='',err=false){$('notice').textContent=s;$('notice').className=err?'error':''}
function publicKey(){if(location.protocol!=='https:')throw Error('Відкрийте панель через HTTPS.');const k=config.key;if(!/^sb_publishable_[A-Za-z0-9_-]+$/.test(k))throw Error('Публічний ключ Supabase не налаштовано.');return k}
function storedSession(){
 try{
  const key='sb-'+new URL(config.url).hostname.split('.')[0]+'-auth-token';
  const session=JSON.parse(localStorage.getItem(key)||'null');
  if(typeof session?.access_token!=='string')return null;
  const raw=session.access_token.split('.')[1].replace(/-/g,'+').replace(/_/g,'/');
  const claims=JSON.parse(atob(raw.padEnd(Math.ceil(raw.length/4)*4,'=')));
  if(!claims.sub||!claims.session_id||!Number.isFinite(claims.exp)||claims.exp*1000<=Date.now()+5000)return null;
  return {token:session.access_token,uid:claims.sub,sid:claims.session_id};
 }catch{return null}
}
function currentToken(){
 const s=storedSession();
 if(!s||!boundSession||s.uid!==boundSession.uid||s.sid!==boundSession.sid)throw Error('Сесія VATRA завершилася або змінився акаунт. Увійдіть у VATRA знову.');
 token=s.token;return token;
}
async function request(path,body){
 const r=await fetch(config.url+path,{method:'POST',headers:{apikey:publicKey(),'Content-Type':'application/json',Authorization:'Bearer '+currentToken()},body:JSON.stringify(body),cache:'no-store',referrerPolicy:'no-referrer',signal:AbortSignal.timeout(20000)});
 let data;try{data=await r.json()}catch{data=null}
 if(!r.ok){
  const e=Error(data?.code==='PGRST202'||r.status===404?'Серверні функції VATRA Admin ще не встановлені.':r.status===401||r.status===403?'Доступ не підтверджено. Перевірте акаунт VATRA та налаштування адміністратора.':data?.message||'Помилка сервера '+r.status);
  e.status=r.status;throw e
 }
 return data;
}
const rpc=(name,args={})=>request('/rest/v1/rpc/admin_'+name,args);
function reset(){
 epoch++;role='';token='';boundSession=null;clearTimeout(sessionTimer);
 $('login').hidden=false;$('shell').hidden=true;$('content').replaceChildren();$('nav').replaceChildren();
 $('accessKey').value='';if($('actionDialog').open)$('actionDialog').close();action=null;notice();paintSession()
}
function paintSession(){
 const s=storedSession();$('sessionStatus').textContent=s?'Сесію VATRA знайдено. Введіть адміністративний ключ.':'Спочатку увійдіть у свій акаунт VATRA, потім поверніться сюди.';
 $('loginForm').hidden=!s;$('vatraLogin').hidden=!!s;
}
$('loginForm').onsubmit=async e=>{
 e.preventDefault();const b=e.submitter;if(b.disabled)return;b.disabled=true;$('loginError').textContent='';
 try{
  boundSession=storedSession();if(!boundSession)throw Error('Спочатку увійдіть у VATRA.');
  const key=$('accessKey').value;$('accessKey').value='';
  const result=await rpc('unlock',{p_key:key});
  if(!result?.ok)throw Error(result?.code==='locked'?'Забагато спроб. Повторіть через 10 хвилин.':result?.code==='key_not_configured'?'Адміністративний ключ ще не налаштовано в Supabase.':'Невірний ключ доступу.');
  const confirmed=await rpc('read',{p_section:'session'});
  if(!['owner','moderator','analyst'].includes(confirmed?.role))throw Error('Доступ заборонено.');
  start(confirmed.role);
  sessionTimer=setTimeout(()=>{reset();$('loginError').textContent='Час адміністративної сесії минув. Введіть ключ знову.'},Math.min(1800,Math.max(1,Number(result.expires_in)||1800))*1000);
 }catch(err){reset();$('loginError').textContent=err.message}finally{b.disabled=false;$('accessKey').value=''}
};
async function logout(){
 let failure=false;try{if(boundSession)await rpc('lock')}catch{failure=true}finally{reset();$('loginError').textContent=failure?'Панель закрито локально. Серверну сесію не вдалося відкликати; вона закінчиться автоматично.':''}
}
$('logout').onclick=logout;
window.addEventListener('storage',()=>{if(boundSession){const s=storedSession();if(!s||s.uid!==boundSession.uid||s.sid!==boundSession.sid){reset();$('loginError').textContent='Акаунт VATRA змінився.'}}else paintSession()});
window.addEventListener('focus',()=>{if(!role)paintSession()});
function start(r){role=r;$('login').hidden=true;$('shell').hidden=false;$('role').textContent=labels[role]+' · захищена сесія';$('mode').textContent='РЕАЛЬНІ ДАНІ';$('mode').className='';const nav=$('nav');nav.replaceChildren();for(const [k,[label,icon]] of Object.entries(sections)){if(role==='analyst'&&k!=='dashboard'||role!=='owner'&&k==='staff'||role!=='owner'&&k==='settings')continue;const b=btn('',()=>go(k));b.dataset.view=k;b.append(el('span','navicon',icon),el('span','',label));nav.append(b)}go('dashboard')}
paintSession();
function go(k,q='',f=''){if(!sections[k]||!role||role==='analyst'&&k!=='dashboard')return;view=k;search=q;filter=f;offset=0;$('sidebar').classList.remove('open');$('title').textContent=sections[k][0];for(const b of $('nav').children)b.classList.toggle('active',b.dataset.view===k);load()}
$('menu').onclick=()=>$('sidebar').classList.toggle('open');$('refresh').onclick=()=>load();
async function data(section,query='',f='',o=0){return rpc('read',{p_section:section,p_search:query,p_filter:f,p_offset:o})}
async function load(){const tick=++epoch,section=view;notice('Завантаження…');$('content').replaceChildren();try{const d=await data(section==='settings'?'dashboard':section,search,filter,offset);if(tick!==epoch)return;notice();if(section==='dashboard')renderDashboard(d);else if(section==='settings')renderSettings(d);else renderTable(d)}catch(err){if(tick!==epoch)return;notice('Не вдалося завантажити дані: '+err.message,true);$('content').append(btn('Повторити',load))}}
function renderDashboard(d){const content=$('content');const k=el('div','kpis');for(const [key,label,hint] of [['users','Усі користувачі','Зареєстровані акаунти'],['new_users','Нові за 7 днів','Реєстрації'],['blocked','Заблоковані','Чинні блокування'],['verified','Верифіковані','Активні галочки'],['posts','Публікації','Не в архіві'],['communities','Спільноти','Усі спільноти'],['stories','Активні історії','Ще не завершені'],['albums','Фотоальбоми','Усі альбоми']]){const destinations={users:['users',''],new_users:['users',''],blocked:['users','blocked'],verified:['users','verified'],posts:['posts',''],communities:['communities',''],stories:['stories','active']};const dest=destinations[key];const a=dest&&role!=='analyst'?btn('',()=>go(dest[0],'',dest[1]),'metric metric-link'):el('div','metric');a.append(el('div','label',label),el('div','value',fmt(d[key])),el('div','hint',hint));k.append(a)}content.append(k);const bottom=el('div','dashboard-bottom'),graph=el('div','panel');graph.append(el('h2','','Нові реєстрації · 14 днів'),el('p','muted','Кількість акаунтів за датою створення'));const chart=el('div','chart');const max=Math.max(1,...(d.growth||[]).map(x=>Number(x.count)));for(const x of d.growth||[]){const w=el('div','barwrap'),b=el('div','bar');b.style.height=Math.max(1,Number(x.count)/max*82)+'%';w.title=x.day+': '+x.count;w.append(el('small','',x.count),b,el('small','',x.day.slice(-2)));chart.append(w)}graph.append(chart);const q=el('div','panel');q.append(el('h2','','Черга модерації'));for(const [key,label,section] of [['reports','Скарги на профілі','reports'],['market_pending','Оголошення на перевірку','market'],['market_cases','Звернення й апеляції','cases']]){const a=el('div','queue');a.append(el('span','',label),el('strong','',fmt(d[key])));if(role!=='analyst')a.append(btn('Відкрити',()=>go(section,'',section==='market'?'pending':'open')));q.append(a)}const line=el('div','queue');line.append(el('span','','Технічний режим'),pill(d.maintenance?'active':'visible',d.maintenance?'Увімкнено':'Вимкнено'));q.append(line);bottom.append(graph,q);content.append(bottom)}
function pill(v,text){const cls=['active','approved','visible','owner'].includes(v)?'good':['blocked','deleted','rejected','hidden'].includes(v)?'bad':['open','pending','possible_spam'].includes(v)?'warn':'';return el('span','pill '+cls,text||labels[v]||v||'—')}
function formatValue(k,v){if(k==='verified')return v?el('span','verified','✓ Верифіковано'):el('span','muted','Немає');if(k==='status'||k==='role'||k==='kind')return pill(v);if(v===null||v===undefined||v==='')return el('span','muted','—');if(k.endsWith('_at')||k==='blocked_until'){const d=new Date(v);return el('span','',isNaN(d)?v:d.toLocaleString('uk-UA'))}return el('span','',v)}
function rowActions(k,r){const a=[];const add=(l,act,value='',opts=null,danger=false)=>a.push(btn(l,()=>openAction(l,act,r.id,value,opts,r.name||r.title||r.id),danger?'danger':''));if(k==='users'&&!r.staff&&r.status!=='deleted'){if(role==='owner'){if(r.status==='blocked')add('Розблокувати','unban');else add('Заблокувати','ban','7',[['1','1 день'],['7','7 днів'],['30','30 днів'],['365','1 рік'],['permanent','100 років (довгостроково)']],true);add('Додати в команду','staff_set','moderator',[['moderator','Модератор'],['analyst','Аналітик']])}add(r.verified?'Зняти галочку':'Видати галочку',r.verified?'unverify':'verify')}
if(k==='reports'||k==='cases'){if(/^[1-9][0-9]{0,18}$/.test(String(r.target)))a.push(btn('До користувача',()=>go('users',String(r.target))));}if(k==='reports'&&r.status==='open'){add('Прийняти','report_resolve','accepted');add('Відхилити','report_resolve','dismissed',null,true)}if(k==='posts')add(r.status==='archived'?'Відновити':'В архів',r.status==='archived'?'post_restore':'post_archive','',null,r.status!=='archived');if(k==='comments'){if(r.status!=='hidden')add('Приховати','comment_moderate','hidden',null,true);if(r.status!=='visible')add('Показати','comment_moderate','visible');if(r.status!=='possible_spam')add('Спам','comment_moderate','possible_spam')}if(k==='market'){if(r.status!=='approved')add('Схвалити','market_moderate','approved');if(r.status!=='rejected')add('Відхилити','market_moderate','rejected',null,true);if(r.status!=='pending')add('На перевірку','market_moderate','pending')}if(k==='cases'&&r.status==='open'){add('Вирішити','case_resolve','resolved');add('Відхилити','case_resolve','dismissed',null,true)}if(k==='staff'&&r.role!=='owner')add('Відкликати доступ','staff_remove','',null,true);return a}
function profileLink(id){
 if(!/^[1-9][0-9]{0,18}$/.test(String(id)))return null;
 const a=el('a','profile-link','Відкрити профіль ↗');a.href='https://mykolakolisnyk.github.io/VATRA/id'+id;a.target='_blank';a.rel='noopener noreferrer';return a;
}
function renderUserCards(rows){
 const grid=el('div','user-grid');
 for(const r of rows.slice(0,50)){
  const card=el('article','user-card'),top=el('div','user-head'),avatar=el('span','user-avatar',Array.from(String(r.name||'?').trim())[0]?.toUpperCase()||'?');
  avatar.setAttribute('aria-hidden','true');
  const info=el('div','user-info'),name=el('h3','',r.name||'Без імені');
  if(r.verified){const check=el('span','user-check',' ✓');check.title='Верифікований акаунт';name.append(check)}
  info.append(name,el('p','muted','ID '+r.id));top.append(avatar,info,pill(r.status));card.append(top);
  const facts=el('dl','user-facts');
  for(const [k,l] of [['created_at','Реєстрація'],['blocked_until','Блокування до']]){
   if(k==='blocked_until'&&r.status!=='blocked')continue;
   const dd=el('dd');dd.append(formatValue(k,r[k]));facts.append(el('dt','',l),dd)
  }
  if(r.staff)facts.append(el('dt','','Доступ'),el('dd','','Адміністрація'));
  card.append(facts);
  const controls=el('div','user-controls'),link=profileLink(r.id);
  if(link)controls.append(link);
  controls.append(...rowActions('users',r));card.append(controls);grid.append(card)
 }
 return grid;
}
function renderTable(d){const content=$('content');const descriptions={reports:'Розгляд скарг на профілі та фото. Прийняття скарги фіксує рішення; блокування користувача виконується окремо.',posts:'Лише публічні дописи. Архівація оборотна.',comments:'Коментарі до публічних особистих дописів.',communities:'Каталог спільнот (перегляд).',stories:'Публічні історії (перегляд).',market:'Перевірка оголошень та журнал модерації.',staff:'Доступ до адміністративного застосунку. Власника не можна відкликати з панелі.',audit:'Журнал зафіксованих адміністративних змін.'};if(descriptions[view])content.append(el('p','section-note',descriptions[view]));const toolbar=el('form','toolbar'),input=el('input');input.placeholder=view==='users'?'Ім’я або точний VATRA ID':'Пошук за ID, назвою або текстом';input.setAttribute('aria-label','Пошук');input.value=search;const select=el('select');select.setAttribute('aria-label','Фільтр');for(const f of [' ',...(filters[view]||[])]){const o=el('option','',f===' '?'Усі записи':f==='verified'?'Верифіковані':labels[f]||f);o.value=f===' '?'':f;select.append(o)}select.value=filter;const submit=el('button','primary','Пошук');submit.type='submit';toolbar.append(input);if(filters[view])toolbar.append(select);toolbar.append(submit,btn('Скинути',()=>{search=filter='';offset=0;load()}));toolbar.onsubmit=e=>{e.preventDefault();search=input.value.trim();filter=select.value;offset=0;load()};select.onchange=()=>{search=input.value.trim();filter=select.value;offset=0;load()};content.append(toolbar);const rows=Array.isArray(d)?d:[];if(view==='users'&&rows.length)content.append(renderUserCards(rows));const tbl=el('div','table-box');const table=el('table'),head=el('thead'),tr=el('tr');for(const [,name] of columns[view])tr.append(el('th','',name));tr.append(el('th','','Дії'));head.append(tr);const body=el('tbody');for(const row of rows.slice(0,50)){const tr=el('tr');for(const [key] of columns[view]){const td=el('td', ['body','details','reason','resolution','description'].includes(key)?'long':key==='id'||key==='actor'?'id':'');td.append(formatValue(key,row[key]));tr.append(td)}const td=el('td','actions');const actions=rowActions(view,row);if(actions.length)td.append(...actions);else td.append(el('span','muted','—'));tr.append(td);body.append(tr)}table.append(head,body);if(!rows.length)tbl.append(el('div','empty','Записів не знайдено'));else tbl.append(table);if(view!=='users'||!rows.length)content.append(tbl);const pager=el('div','pager'),controls=el('div');const prev=btn('← Назад',()=>{offset=Math.max(0,offset-50);load()}),next=btn('Далі →',()=>{offset+=50;load()});prev.disabled=offset===0;next.disabled=rows.length<=50;controls.append(prev,next);pager.append(el('span','muted',rows.length?`${offset+1}–${offset+Math.min(50,rows.length)}`:'0 записів'),controls);content.append(pager)}
function renderSettings(d){const c=el('div','settings'),p=el('div','panel');p.append(el('h2','','Технічний режим'),el('p','muted','Змінює наявний прапорець site_maintenance у VATRA. Це може обмежити доступ до основного сайту.'),pill(d.maintenance?'active':'visible',d.maintenance?'Увімкнено':'Вимкнено'),el('p','',''),btn(d.maintenance?'Вимкнути технічний режим':'Увімкнути технічний режим',()=>openAction('Технічний режим','maintenance','1',String(!d.maintenance),null,'Уся платформа'),'danger'));const p2=el('div','panel');p2.append(el('h2','','Безпека'),el('p','muted','Доступ через чинну сесію VATRA та окремий ключ. Сервер перевіряє роль і строк розблокування. Дії записуються в журнал.'));c.append(p,p2);$('content').append(c)}
function openAction(label,act,id,value,opts,name){if(!role||writing)return;action={act,id,value};$('actionTitle').textContent=label;$('actionTarget').textContent='Об’єкт: '+name;$('reason').value='';$('actionError').textContent='';$('valueLabel').hidden=!opts;$('actionValue').replaceChildren();if(opts)for(const [v,l] of opts){const o=el('option','',l);o.value=v;$('actionValue').append(o)}$('actionValue').value=value;$('actionDialog').showModal()}
function closeAction(){if(!writing){$('actionDialog').close();action=null}}$('closeDialog').onclick=closeAction;$('cancelAction').onclick=closeAction;$('actionDialog').addEventListener('cancel',e=>{if(writing)e.preventDefault();else action=null});$('actionForm').onsubmit=async e=>{e.preventDefault();if(writing||!action)return;const a={...action},why=$('reason').value.trim();if(why.length<3){$('actionError').textContent='Вкажіть причину (мінімум 3 символи).';return}if(!$('valueLabel').hidden)a.value=$('actionValue').value;writing=true;$('confirmAction').disabled=true;try{const session=boundSession;const result=await rpc('mutate',{p_action:a.act,p_target:a.id,p_value:a.value,p_reason:why});if(!role||session!==boundSession)return;if(result?.ok!==true)throw Error('Сервер не підтвердив виконання дії.');$('actionDialog').close();action=null;await load();if(role&&session===boundSession)notice('Дію виконано та записано в журнал.')}catch(err){$('actionError').textContent=err.message}finally{writing=false;$('confirmAction').disabled=false}};
