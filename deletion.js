"use strict";
const base="https://qxrwtbrtfrbytgznfxgk.supabase.co";
// Public publishable client key, not a service credential.
const key="sb_publishable_kvlT6cMcQqICI_B3BgJXtw_6VAGImqk";
const e=id=>document.getElementById(id),login=e("login"),panel=e("panel"),form=e("delete-form"),confirm=e("confirmation"),status=e("request-status");
let token="",busy=false,epoch=0;
function message(s){status.textContent=s;}
function valid(){return ["DELETE","ВИДАЛИТИ"].includes(confirm.value.trim().toUpperCase());}
function sync(){login.querySelector("button").disabled=busy;e("submit-delete").disabled=busy||!token||!valid();e("logout").disabled=busy;}
function clear(){epoch++;token="";panel.hidden=true;login.hidden=false;form.hidden=false;confirm.value="";e("password").value="";e("identity").textContent="";sync();}
async function request(path,body,bearer="",method="POST"){
 const headers={apikey:key,"Content-Type":"application/json"};if(bearer)headers.Authorization="Bearer "+bearer;
 const c=new AbortController(),t=setTimeout(()=>c.abort(),15000);
 try{const r=await fetch(base+path,{method,headers,body:method==="GET"?undefined:JSON.stringify(body),credentials:"omit",cache:"no-store",redirect:"error",signal:c.signal});const data=await r.json().catch(()=>null);if(!r.ok)throw Object.assign(new Error("Request failed"),{status:r.status});return data;}finally{clearTimeout(t);}
}
function pending(data){if(data?.status!=="pending"||typeof data.request_id!=="string")throw Error("Unconfirmed");form.hidden=true;confirm.value="";message("Запит прийнято, акаунт ще не видалено. / Request received; account not yet deleted. ID: "+data.request_id);}
function error(err){if([401,403].includes(err.status)){clear();message("Перевірте дані входу або увійдіть знову. / Check credentials or sign in again.");}else if(err.status===429)message("Забагато запитів. / Too many requests. Try later.");else message("Запит не підтверджено. Повторіть спробу або зверніться до підтримки. / Request not confirmed. Retry or contact support.");}
login.addEventListener("submit",async ev=>{
 ev.preventDefault();if(busy)return;busy=true;const start=epoch;sync();message("Перевіряємо вхід / Signing in…");
 try{const auth=await request("/auth/v1/token?grant_type=password",{email:e("email").value.trim(),password:e("password").value});e("password").value="";if(start!==epoch)return;if(typeof auth?.access_token!=="string")throw Error("No session");token=auth.access_token;const user=await request("/auth/v1/user",{},token,"GET");if(start!==epoch)return;if(!user?.id)throw Error("No user");e("identity").textContent="Акаунт / Account: "+String(user.email||user.id);const data=await request("/rest/v1/rpc/kroziq_deletion_status",{},token);if(start!==epoch)return;login.hidden=true;panel.hidden=false;if(data?.status==="pending")pending(data);else if(data?.status==="none"){form.hidden=false;message("Підтвердьте запит / Confirm your request.");}else throw Error("Unknown status");}
 catch(err){if(start===epoch){clear();error(err);}}finally{e("password").value="";busy=false;sync();}
});
confirm.addEventListener("input",sync);
form.addEventListener("submit",async ev=>{ev.preventDefault();if(busy||!token||!valid())return;busy=true;const start=epoch;sync();try{const data=await request("/rest/v1/rpc/kroziq_request_deletion",{confirmed:true},token);if(start===epoch)pending(data);}catch(err){if(start===epoch)error(err);}finally{busy=false;sync();}});
e("logout").addEventListener("click",async()=>{if(busy)return;busy=true;let old=token;clear();try{if(old)await request("/auth/v1/logout?scope=local",{},old);message("Вебсесію завершено / Signed out.");}catch{message("Локальний токен очищено; серверний вихід не підтверджено. / Local token cleared; server logout not confirmed.");}finally{old="";busy=false;sync();}});
addEventListener("pagehide",()=>{clear();e("email").value="";message("");});
login.hidden=false;sync();
