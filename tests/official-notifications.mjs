import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
const src=readFileSync("script.js","utf8");
const start=src.indexOf("function renderOfficialComposer(){");
assert.ok(start>=0);
const mk=(tag,cls,text="")=>({tag,cls,textContent:text,children:[],listeners:{},value:"",checked:false,disabled:false,append(...items){this.children.push(...items)},setAttribute(){},addEventListener(k,f){this.listeners[k]=f}});
const root=mk("div","root"),calls=[];let result={ok:false},pending=null;const notices=[];
const api=new Function("$","el","request","fmt","crypto","notice","let epoch=1,role='owner',view='official',officialDraft=null,officialSending=null,boundSession={};function load(){epoch++;$(\'content\').children=[];renderOfficialComposer();}"+src.slice(start)+"\nreturn {render:renderOfficialComposer,leave(){epoch++;view='users'},refresh(){load()},enter(){view='official';load()}}")(()=>root,mk,async(path,body)=>{calls.push({path,body});return pending?await pending:result},String,{randomUUID:()=>"10000000-0000-4000-8000-000000000001"},msg=>notices.push(msg));
api.render();
const all=n=>[n,...n.children.flatMap(all)],find=cls=>all(root).find(n=>n.cls.split(" ").includes(cls));
const title=find("official-title"),body=find("official-body"),confirm=find("official-check"),form=find("official-compose-form");
const submit=()=>form.listeners.submit({preventDefault(){}});
assert.equal(find("official-brand").src,"logo/logo_app-icon.webp");
title.value="Новина";body.value="<img onerror=alert(1)>";body.listeners.input();
assert.equal(find("official-preview-copy").textContent,body.value);
await submit();assert.equal(calls.length,0,"no broadcast without confirmation");
confirm.checked=true;await submit();assert.equal(calls.length,1);
result={ok:true,recipients:2};await submit();assert.equal(calls.length,2);assert.deepEqual(calls[0],calls[1],"Retry must reuse same UUID");
assert.equal(title.value,"");assert.equal(body.value,"");assert.equal(confirm.checked,false);
title.value="New";body.value="New";confirm.checked=true;api.leave();await submit();assert.equal(calls.length,2);
console.log("VATRA admin official composer: branded preview, confirmation, idempotent retry, stale view protection.");

api.enter();
const freshTitle=find("official-title"),freshBody=find("official-body"),freshConfirm=find("official-check"),freshForm=find("official-compose-form");
freshTitle.value="Second";freshBody.value="Another message";freshConfirm.checked=true;
let settle;pending=new Promise(resolve=>{settle=resolve});
const inFlight=freshForm.listeners.submit({preventDefault(){}});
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
