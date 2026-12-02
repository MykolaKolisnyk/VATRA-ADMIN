import assert from "node:assert/strict";
import {readFileSync} from "node:fs";

async function runAppealTests(source,assert){
 const start=source.indexOf("function renderRestrictionAppeals(rows){");
 assert(start>=0,"appeal renderer exists");
 const content={children:[],append(...children){this.children.push(...children)}};
 const make=(tag,cls,text="")=>({tag,cls,textContent:String(text),children:[],listeners:{},value:"",disabled:false,append(...items){this.children.push(...items)},setAttribute(){},addEventListener(k,f){this.listeners[k]=f}});
 const button=(text,fn,cls="")=>{const b=make("button",cls,text);b.listeners.click=fn;return b};
 let calls=[],result={ok:true},loadCount=0;
 const request=async (path,body)=>{calls.push({path,body});return result};
 const load=async()=>{loadCount++};
 const pill=(v,label)=>make("span","pill",label);
 const go=(...args)=>calls.push({go:args});
 const context=new Function("$","el","btn","pill","go","request","load",`let epoch=1,offset=0,role="owner",view="appeals",writing=false,boundSession={};\n`+source.slice(start)+"\nreturn {render:renderRestrictionAppeals,leave(){epoch++;view='users'}}")(()=>content,make,button,pill,go,request,load);
 const ticket={id:"11111111-1111-4111-8111-111111111111",member_id:42,status:"pending",statement:"<img src=x onerror=alert(1)>",blocked_at:"2026-11-30T12:00:00Z",blocked_until:"2026-12-07T12:00:00Z",created_at:"2026-11-30T12:30:00Z"};
 const all=(node)=>[node,...node.children.flatMap(all)];
 const find=cls=>all(content).find(n=>String(n.cls).split(" ").includes(cls));
 const render=(rows)=>{content.children=[];context.render(rows)};
 render([ticket]);
 assert(find("appeal-text").textContent===ticket.statement,"statement is literal text");
 assert(!all(content).some(n=>n.tag==="img"),"no untrusted markup");
 const form=find("appeal-review-form"),input=find("appeal-response-input"),select=find("appeal-decision");
 const submit=()=>form.listeners.submit({preventDefault(){}});
 await submit();assert(calls.length===0,"empty response cannot submit");
 input.value="Рішення переглянуто.";select.value="resolved";result={ok:false};
 await submit();assert(calls.length===1&&loadCount===0,"duplicate/rejected review must not report success");
 result={ok:true,id:"wrong-ticket",status:"resolved"};await submit();assert(calls.length===2&&loadCount===0,"mismatched ticket must not report success");
 result={ok:true,id:ticket.id,status:"rejected"};await submit();assert(calls.length===3&&loadCount===0,"mismatched status must not report success");
 result={ok:true,id:ticket.id,status:"resolved"};await submit();assert(calls.length===4&&loadCount===1,"confirmed review refreshes");
 assert(calls[3].path==="/rest/v1/rpc/restriction_appeal_review","dedicated review RPC");
 assert(calls[3].body.p_id===ticket.id&&calls[3].body.p_status==="resolved","review bound to correct ticket");
 render([{...ticket,status:"rejected",response:"Відповідь адміністрації"}]);
 assert(!find("appeal-review-form"),"closed ticket cannot be reviewed again");
 assert(all(content).some(n=>n.textContent==="Відповідь адміністрації"),"response shown");
 render([ticket]);const stale=find("appeal-review-form");find("appeal-response-input").value="Текст";find("appeal-decision").value="resolved";context.leave();
 await stale.listeners.submit({preventDefault(){}});assert(calls.length===4,"stale view cannot submit");
}

await runAppealTests(readFileSync("script.js","utf8"),assert.ok);
console.log("VATRA Admin: appeal rendering, review confirmation, duplicate response and stale view passed");
