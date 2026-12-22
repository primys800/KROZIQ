import { verify, createPublicKey } from "node:crypto";
import { Buffer } from "node:buffer";

// Google-signed Rewarded SSV callbacks. No player-accessible grant credentials.
const UNIT="2020916149";
const FULL_UNIT="ca-app-pub-5571607488818557/2020916149";
const KEY_URL="https://www.gstatic.com/admob/reward/verifier-keys.json";
const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
let cache: {until:number; keys:Map<string,string>}={until:0,keys:new Map()};
const reply=(status:number,message:string)=>new Response(message,{status,headers:{"Content-Type":"text/plain; charset=utf-8","Cache-Control":"no-store"}});
async function keyFor(id:string) {
  if(Date.now()>=cache.until || !cache.keys.has(id)){
    const r=await fetch(KEY_URL,{signal:AbortSignal.timeout(5000)});
    if(!r.ok) throw new Error("key service");
    const data=await r.json();
    const keys=new Map<string,string>();
    for(const k of data.keys??[]) if(typeof k.pem==="string") keys.set(String(k.keyId),k.pem);
    cache={until:Date.now()+3600000,keys};
  }
  return cache.keys.get(id);
}
Deno.serve(async(req)=>{
  if(req.method!=="GET") return reply(405,"GET only");
  const raw=new URL(req.url).search.slice(1);
  if(!raw) return reply(200,"KROZIQ SSV ready; no reward");
  if(raw.length>8192) return reply(400,"Invalid callback");
  // Preserve the original signed bytes and require signature/key_id as the final two fields.
  const match=raw.match(/^(.+)&signature=([A-Za-z0-9_-]+(?:%3[Dd]){0,2}={0,2})&key_id=([0-9]{1,12})$/);
  if(!match) return reply(400,"Invalid callback");
  const [,signed,sig,keyId]=match;
  const params=new URLSearchParams(signed);
  const seen=new Set<string>();
  for(const [k] of params) {
    if(seen.has(k)||k==="signature"||k==="key_id") return reply(400,"Invalid callback");
    seen.add(k);
  }
  try {
    const pem=await keyFor(keyId);
    if(!pem || !verify("sha256",Buffer.from(signed,"utf8"),createPublicKey(pem),Buffer.from(decodeURIComponent(sig),"base64url"))) return reply(403,"Invalid signature");
    const nonce=params.get("custom_data")??"";
    // AdMob console verification is explicitly non-crediting, even for a signed test.
    if(nonce==="kroziq_verify") return reply(200,"Verified setup; no reward");
    if(![UNIT,FULL_UNIT].includes(params.get("ad_unit")??"") || params.get("reward_amount")!=="1" || params.get("reward_item")!=="kro_reward" || !UUID.test(nonce)) return reply(400,"Invalid reward");
    const tx=params.get("transaction_id")??"";
    if(!/^[a-zA-Z0-9_-]{1,256}$/.test(tx)) return reply(400,"Invalid transaction");
    const url=Deno.env.get("SUPABASE_URL");
    const secret=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if(!url||!secret) return reply(503,"Verifier unavailable");
    const r=await fetch(url+"/rest/v1/rpc/kroziq_accept_admob",{
      method:"POST",headers:{"apikey":secret,"Authorization":"Bearer "+secret,"Content-Type":"application/json"},
      body:JSON.stringify({session_id:nonce,transaction_id:tx}),signal:AbortSignal.timeout(5000)
    });
    if(!r.ok) return reply(r.status>=500?503:409,"Reward not accepted");
    return reply(200,"OK");
  } catch {
    return reply(503,"Verification unavailable");
  }
});
