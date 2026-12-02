import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
import {createHash} from "node:crypto";
const source=readFileSync("script.js","utf8");
const line=prefix=>source.split("\n").find(s=>s.startsWith(prefix));
const {sections,navGroups}=new Function(line("const sections=")+"\n"+line("const navGroups=")+"\nreturn {sections,navGroups}")();
assert.ok(sections.appeals&&sections.official);
assert.equal(navGroups.flatMap(g=>g[1]).filter(x=>x==="appeals").length,1);
assert.equal(navGroups.flatMap(g=>g[1]).filter(x=>x==="official").length,1);
const calls=[],content={replaceChildren(){},append(){}};
const load=new Function("$","notice","request","data","renderRestrictionAppeals","renderOfficialComposer","calls","let epoch=0,view='appeals',search='',filter='',offset=25;"+line("async function load(){")+"\nreturn {load,go(v){view=v}}")(()=>content,()=>{},async(path,body)=>{calls.push({path,body});return []},async()=>{throw Error("unexpected generic request")},()=>calls.push("appeals"),()=>calls.push("official"),calls);
await load.load();load.go("official");await load.load();
assert.deepEqual(calls,[{path:"/rest/v1/rpc/restriction_appeal_list",body:{p_offset:25}},"appeals","official"]);
for(const path of ["style.css","script.js"]){
 const bytes=readFileSync(path),hash=createHash("sha1").update("blob "+bytes.length+"\0").update(bytes).digest("hex");
 assert.ok(readFileSync("index.html","utf8").includes(path+"?rev="+hash),"revision mismatch "+path);
}
const css=readFileSync("style.css","utf8");assert.ok(css.includes(".appeal-review-form")&&css.includes(".official-compose-form"));
console.log("VATRA ADMIN: combined navigation, route separation and revision integrity passed; no network.");
