// Trusted FCM dispatcher. Never return or log registration tokens or credentials.
const PROJECT = "kroziq";
const GOOGLE_TOKEN_URL = "https://oauth2.googleapis.com/token";
const FCM_URL = "https://fcm.googleapis.com/v1/projects/kroziq/messages:send";
const encoder = new TextEncoder();
const allowedKinds = new Set(["turn", "invite", "friend", "result", "fields"]);
type Job = { id: number; lease: string; token: string; binding: string; kind: string; notification_id: number };
type Outcome = "sent" | "retry" | "unregistered" | "discarded";

function b64url(bytes: Uint8Array): string {
  return btoa(String.fromCharCode(...bytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
function encodeJson(value: unknown): string { return b64url(encoder.encode(JSON.stringify(value))); }
async function equalSecret(a: string, b: string): Promise<boolean> {
  if (!a || b.length < 32 || a.length > 256) return false;
  const [x,y] = await Promise.all([crypto.subtle.digest("SHA-256", encoder.encode(a)),crypto.subtle.digest("SHA-256",encoder.encode(b))]);
  const p=new Uint8Array(x),q=new Uint8Array(y);
  let diff=0;
  for(let i=0;i<p.length;i++) diff|=p[i]^q[i];
  return diff===0;
}
function response(body: unknown, status=200): Response {
  return Response.json(body,{status,headers:{"Cache-Control":"no-store"}});
}
async function accessToken(): Promise<string> {
  const raw = Deno.env.get("KROZIQ_FCM_SERVICE_ACCOUNT");
  if (!raw) throw new Error("FCM_NOT_CONFIGURED");
  const sa = JSON.parse(raw);
  if (sa.type !== "service_account" || sa.project_id !== PROJECT ||
      typeof sa.client_email !== "string" || !sa.client_email.endsWith(".iam.gserviceaccount.com") ||
      typeof sa.private_key !== "string") throw new Error("INVALID_FCM_CONFIG");
  const keyText=sa.private_key.replace(/-----BEGIN PRIVATE KEY-----|-----END PRIVATE KEY-----|\s/g,"");
  const key=await crypto.subtle.importKey("pkcs8", Uint8Array.from(atob(keyText),c=>c.charCodeAt(0)),{name:"RSASSA-PKCS1-v1_5",hash:"SHA-256"},false,["sign"]);
  const now=Math.floor(Date.now()/1000);
  const unsigned=encodeJson({alg:"RS256",typ:"JWT"})+"."+encodeJson({iss:sa.client_email,scope:"https://www.googleapis.com/auth/firebase.messaging",aud:GOOGLE_TOKEN_URL,iat:now,exp:now+3600});
  const sig=await crypto.subtle.sign("RSASSA-PKCS1-v1_5",key,encoder.encode(unsigned));
  const r=await fetch(GOOGLE_TOKEN_URL,{method:"POST",headers:{"Content-Type":"application/x-www-form-urlencoded"},body:new URLSearchParams({grant_type:"urn:ietf:params:oauth:grant-type:jwt-bearer",assertion:unsigned+"."+b64url(new Uint8Array(sig))}),signal:AbortSignal.timeout(10000),redirect:"error"});
  if (!r.ok) throw new Error("GOOGLE_AUTH_FAILED");
  const data=await r.json();
  if(typeof data.access_token!=="string" || !data.access_token) throw new Error("GOOGLE_AUTH_FAILED");
  return data.access_token;
}
async function rpc(name: string, args: unknown): Promise<unknown> {
  const base=Deno.env.get("SUPABASE_URL");
  const key=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if(!base || !key) throw new Error("DATABASE_NOT_CONFIGURED");
  const r=await fetch(base+"/rest/v1/rpc/"+name,{method:"POST",headers:{apikey:key,Authorization:"Bearer "+key,"Content-Type":"application/json"},body:JSON.stringify(args),signal:AbortSignal.timeout(8000),redirect:"error"});
  if(!r.ok) throw new Error("DATABASE_RPC_FAILED");
  return await r.json();
}
function validJob(j: Job): boolean {
  return Number.isSafeInteger(j.id)&&Number.isSafeInteger(j.notification_id)&&j.notification_id>0&&
    typeof j.token==="string"&&j.token.length>=20&&j.token.length<=4096&&
    typeof j.binding==="string"&&/^[a-f0-9-]{36}$/i.test(j.binding)&&allowedKinds.has(j.kind);
}
async function deliver(j: Job, token: string): Promise<Outcome> {
  if(!validJob(j)) return "discarded";
  try {
    const r=await fetch(FCM_URL,{method:"POST",headers:{Authorization:"Bearer "+token,"Content-Type":"application/json"},body:JSON.stringify({message:{
      token:j.token,
      data:{binding:j.binding,kind:j.kind,notification_id:String(j.notification_id)},
      android:{priority:"high",ttl:j.kind==="turn"?"60s":"3600s"}
    }}),signal:AbortSignal.timeout(10000),redirect:"error"});
    if(r.ok){await r.body?.cancel();return "sent";}
    const info=await r.json().catch(()=>({}));
    const code=Array.isArray(info?.error?.details)?info.error.details.find((x:Record<string,unknown>)=>x["@type"]==="type.googleapis.com/google.firebase.fcm.v1.FcmError")?.errorCode:null;
    if(code==="UNREGISTERED") return "unregistered";
    if(code==="INVALID_ARGUMENT" || code==="SENDER_ID_MISMATCH") return "discarded";
    return "retry";
  } catch { return "retry"; }
}

Deno.serve(async (req: Request) => {
  if(req.method!=="POST") return response({error:"METHOD_NOT_ALLOWED"},405);
  const secret=Deno.env.get("KROZIQ_PUSH_DISPATCH_SECRET")||"";
  if(!await equalSecret(req.headers.get("x-kroziq-dispatch-secret")||"",secret)) return response({error:"UNAUTHORIZED"},401);
  try {
    // Authenticate with Google before claiming jobs; failures leave the queue untouched.
    const token=await accessToken();
    const jobs=await rpc("kroziq_claim_push",{batch_size:5});
    if(!Array.isArray(jobs)) throw new Error("INVALID_QUEUE");
    const outcomes=await Promise.all((jobs as Job[]).map(async j=>{
      const outcome=await deliver(j,token);
      try {
        const saved=await rpc("kroziq_finish_push",{job_id:j.id,lease_id:j.lease,outcome});
        return saved===true?outcome:"lease_lost";
      }catch{return "lease_lost";}
    }));
    return response({ok:true,claimed:jobs.length,sent:outcomes.filter(x=>x==="sent").length,retry:outcomes.filter(x=>x==="retry").length,discarded:outcomes.filter(x=>x==="discarded"||x==="unregistered").length,lease_lost:outcomes.filter(x=>x==="lease_lost").length});
  }catch{
    // Intentionally do not include provider response bodies or exception details.
    return response({error:"DISPATCH_UNAVAILABLE"},503);
  }
});
