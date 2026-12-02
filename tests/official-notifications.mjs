import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
import {webcrypto,randomUUID} from "node:crypto";
const src=readFileSync("script.js","utf8");
const start=src.indexOf("function renderOfficialComposer(){");
assert.ok(start>=0);
const mk=(tag,cls,text="")=>({tag,cls,textContent:text,children:[],listeners:{},value:"",checked:false,disabled:false,append(...items){this.children.push(...items)},setAttribute(){},addEventListener(k,f){this.listeners[k]=f}});
const root=mk("div","root"),calls=[];let result={ok:false},pending=null,onCall=null,storageFails=false,digestWait=null;const notices=[],store=new Map();
const sessionStorage={getItem(k){if(storageFails)throw Error("storage unavailable");return store.get(k)??null},setItem(k,v){if(storageFails)throw Error("storage unavailable");store.set(k,v)},removeItem(k){if(storageFails)throw Error("storage unavailable");store.delete(k)}};
const api=new Function("$","el","request","fmt","crypto","notice","sessionStorage","let epoch=1,role='owner',view='official',officialDraft=null,officialSending=null,officialUnsent=null,boundSession={};function load(){epoch++;$(\'content\').children=[];renderOfficialComposer();}"+src.slice(start)+"\nreturn {render:renderOfficialComposer,leave(){epoch++;view='users'},refresh(){load()},enter(){view='official';load()},reload(){officialDraft=null;officialSending=null;officialUnsent=null;boundSession={};view='official';load()}}")(()=>root,mk,async(path,body)=>{calls.push({path,body});onCall?.();return pending?await pending:result},String,{randomUUID,subtle:{async digest(...args){if(digestWait)await digestWait;return webcrypto.subtle.digest(...args)}}},msg=>notices.push(msg),sessionStorage);
api.render();
const all=n=>[n,...n.children.flatMap(all)],find=cls=>all(root).find(n=>n.cls.split(" ").includes(cls));
const title=find("official-title"),body=find("official-body"),confirm=find("official-check"),form=find("official-compose-form");
const submit=()=>form.listeners.submit({preventDefault(){}});
assert.equal(find("official-brand").src,"logo/logo_app-icon.webp");
title.value="Новина";body.value="<img onerror=alert(1)>";body.listeners.input();
assert.equal(find("official-preview-copy").textContent,body.value);
await submit();assert.equal(calls.length,0,"no broadcast without confirmation");
confirm.checked=true;title.value="Оновлена новина";title.listeners.input();
assert.equal(confirm.checked,false,"Editing the title invalidates mass-send confirmation");
await submit();assert.equal(calls.length,0);
confirm.checked=true;body.value="Оновлений текст";body.listeners.input();
assert.equal(confirm.checked,false,"Editing the body invalidates mass-send confirmation");
await submit();assert.equal(calls.length,0);
confirm.checked=true;await submit();assert.equal(calls.length,1);
result={ok:true,recipients:2};await submit();assert.equal(calls.length,2);assert.deepEqual(calls[0],calls[1],"Retry must reuse same UUID");
assert.equal(title.value,"");assert.equal(body.value,"");assert.equal(confirm.checked,false);
title.value="New";body.value="New";confirm.checked=true;api.leave();await submit();assert.equal(calls.length,2);
console.log("VATRA admin official composer: branded preview, confirmation, idempotent retry, stale view protection.");

api.enter();
const freshTitle=find("official-title"),freshBody=find("official-body"),freshConfirm=find("official-check"),freshForm=find("official-compose-form");
freshTitle.value="Second";freshBody.value="Another message";freshConfirm.checked=true;
let settle;pending=new Promise(resolve=>{settle=resolve});
const started=new Promise(resolve=>{onCall=resolve});
const inFlight=freshForm.listeners.submit({preventDefault(){}});
await started;onCall=null;
assert.equal(calls.length,3);
api.refresh();
assert.equal(find("official-title").disabled,true);
find("official-check").checked=true;
await find("official-compose-form").listeners.submit({preventDefault(){}});
assert.equal(calls.length,3,"Refresh must not create another broadcast");
settle({ok:true,recipients:2});await inFlight;pending=null;
assert.equal(find("official-title").value,"");
assert.equal(find("official-title").disabled,false);
assert.ok(notices.at(-1).includes("2"));
console.log("VATRA admin: in-flight refresh cannot resend or restore an already dispatched draft.");

// Malformed acknowledgements must preserve the draft and dispatch UUID.
api.refresh();
const retryTitle=find("official-title"),retryBody=find("official-body"),retryCheck=find("official-check"),retryForm=find("official-compose-form");
retryTitle.value="Third";retryBody.value="Uncertain acknowledgement";retryCheck.checked=true;
const retry=()=>retryForm.listeners.submit({preventDefault(){}});
const first=calls.length;
for(const recipients of [null,false,true,"",[],{},"2",-1,1.5,Number.MAX_SAFE_INTEGER+1]){
 result={ok:true,recipients};await retry();
 assert.equal(retryTitle.value,"Third","Invalid acknowledgement must not clear the draft");
 assert.deepEqual(calls.at(-1),calls[first],"Uncertain response must preserve dispatch ID and payload");
}
result={ok:true};await retry();assert.equal(retryTitle.value,"Third");
result={ok:true,recipients:0};await retry();assert.deepEqual(calls.at(-1),calls[first]);
assert.equal(retryTitle.value,"","A confirmed zero-recipient dispatch is valid");
console.log("VATRA admin: malformed recipient counts retain the original dispatch for retry.");

// Reload the same tab: only the UUID and digest survive; the text must be re-entered.
api.refresh();
find("official-title").value="Reload title";find("official-body").value="Reload body";find("official-check").checked=true;
result={ok:false};await find("official-compose-form").listeners.submit({preventDefault(){}});
const original=calls.at(-1),stored=JSON.parse([...store.values()][0]);
assert.deepEqual(Object.keys(stored).sort(),["digest","id"]);assert.equal(stored.id,original.body.p_id);
assert.ok(/^[a-f0-9]{64}$/.test(stored.digest));assert.ok(!JSON.stringify(stored).includes("Reload"));
api.reload();assert.equal(find("official-title").value,"");assert.equal(find("official-check").checked,false);
const before=calls.length;
find("official-title").value="Different";find("official-body").value="Reload body";find("official-check").checked=true;
await find("official-compose-form").listeners.submit({preventDefault(){}});assert.equal(calls.length,before);
find("official-title").value="Reload title";result={ok:true,recipients:2};
await find("official-compose-form").listeners.submit({preventDefault(){}});
assert.deepEqual(calls.at(-1),original);assert.equal(store.size,0);
find("official-title").value="Storage test";find("official-body").value="Do not send";find("official-check").checked=true;
storageFails=true;const previous=calls.length;
await find("official-compose-form").listeners.submit({preventDefault(){}});assert.equal(calls.length,previous);
storageFails=false;store.set("vatra-admin:official-dispatch:v1","corrupt");
await find("official-compose-form").listeners.submit({preventDefault(){}});assert.equal(calls.length,previous);
console.log("VATRA admin: same-tab reload reuses dispatch UUID; malformed or unavailable storage fails closed.");

// A navigation during asynchronous fingerprinting must not initiate a mass dispatch.
store.clear();api.refresh();
find("official-title").value="Do not send";find("official-body").value="Leave before dispatch";find("official-check").checked=true;
let finishDigest;digestWait=new Promise(resolve=>{finishDigest=resolve});
const countBefore=calls.length;
const abandoned=find("official-compose-form").listeners.submit({preventDefault(){}});
api.leave();finishDigest();await abandoned;digestWait=null;
assert.equal(calls.length,countBefore,"Leaving before request dispatch must not send");assert.equal(store.size,0,"No pending receipt for unsent request");
api.enter();assert.equal(find("official-check").checked,false);
console.log("VATRA admin: editing invalidates confirmation; navigation before dispatch requires a new confirmation.");

api.refresh();
find("official-title").value="Unsent title";find("official-title").listeners.input();
find("official-body").value="Unsent message";find("official-body").listeners.input();
find("official-check").checked=true;
const beforeUnsent=calls.length;
api.leave();api.enter();
assert.equal(find("official-title").value,"Unsent title");assert.equal(find("official-body").value,"Unsent message");
assert.equal(find("official-check").checked,false,"Navigation must never restore broadcast consent");
assert.equal(calls.length,beforeUnsent);assert.equal(store.size,0,"Unsent text remains in memory only");
api.reload();assert.equal(find("official-title").value,"");assert.equal(find("official-body").value,"");
console.log("VATRA admin: unsent text retained on navigation, confirmation and session reset remain independent.");
