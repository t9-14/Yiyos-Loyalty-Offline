'use strict';
const el=id=>document.getElementById(id);
const prefix='YIYO-PILOT:';
const idFactory=()=>Array.from(crypto.getRandomValues(new Uint8Array(6)),x=>x.toString(16).padStart(2,'0')).join('').toUpperCase();
const ledger=SukiOffline.createLedger({getItem:k=>localStorage.getItem(k),setItem:(k,v)=>localStorage.setItem(k,v)},idFactory);
let active=null, stream=null, generation=0;
const say=s=>{el('status').textContent=s};
const showFailure=e=>say(e instanceof DOMException?'Couldn’t save or open the record on this device. No stamp confirmed.':e.message);
function show(card){
  const code=qrcode(0,'M');code.addData(prefix+card.id);code.make();
  el('qr').src=code.createDataURL(6,24);
  el('cardId').textContent=card.id;
  const n=card.stamps;
  el('balance').textContent=n+' '+(n===1?'stamp':'stamps');
  el('balanceNote').textContent=n>5?'First five shown · Full count above · Saved on this phone only':'Saved on this phone only · Test card';
  const cup='<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 7h13v6a5 5 0 0 1-5 5H9a5 5 0 0 1-5-5zM17 8h2a2 2 0 0 1 0 4h-2M3 21h16M9 3h3"/></svg>';
  el('stampLine').innerHTML=Array.from({length:5},(_,i)=>i<n?'<span class="stamp-dot filled">'+cup+'</span>':'<span class="stamp-dot">'+(i+1)+'</span>').join('');
  el('card').hidden=false;active=card.id;
}
function stop(){
  generation++;if(stream){stream.getTracks().forEach(t=>t.stop());stream=null;}
  el('video').srcObject=null;el('video').hidden=true;el('stop').hidden=true;el('scan').disabled=false;
}
function find(value,camera){
  const v=String(value).trim().toUpperCase();
  if(camera&&!v.startsWith(prefix))return false;
  const id=v.startsWith(prefix)?v.slice(prefix.length):v;
  try{
    const card=ledger.find(id);
    if(!card){say('Card not found on this cashier phone. No stamp added.');return false;}
    stop();show(card);el('order').value='';say('Card found. Scanning did not add a stamp.');return true;
  }catch(e){showFailure(e);return false;}
}
el('issue').onclick=()=>{try{stop();const id=ledger.issue();show(ledger.find(id));el('order').value='';say('Test card saved. Let the customer photograph its QR.');}catch(e){showFailure(e)}};
el('lookup').onsubmit=e=>{e.preventDefault();stop();el('card').hidden=true;active=null;find(el('code').value,false)};
el('paid').onsubmit=e=>{e.preventDefault();try{ledger.stamp(active,el('order').value.trim());show(ledger.find(active));el('order').value='';say('Stamp saved on this phone.');}catch(err){showFailure(err)}};
el('stop').onclick=()=>{stop();say('Camera stopped. Enter the card code if needed.')};
el('scan').onclick=async()=>{
  if(!navigator.mediaDevices?.getUserMedia||!window.jsQR){say('Camera unavailable. Open this link in your phone browser or enter the code.');return;}
  stop();active=null;el('card').hidden=true;const id=generation,v=el('video');
  el('scan').disabled=true;el('stop').hidden=false;say('Allow camera access, then point at the saved loyalty QR.');
  try{
    const s=await navigator.mediaDevices.getUserMedia({audio:false,video:{facingMode:{ideal:'environment'}}});
    if(id!==generation){s.getTracks().forEach(t=>t.stop());return;}
    stream=s;v.srcObject=s;v.hidden=false;await v.play();
    const c=document.createElement('canvas'),ctx=c.getContext('2d',{willReadFrequently:true});
    const loop=()=>{
      if(id!==generation)return;
      if(v.readyState>=2&&v.videoWidth>0){
        const scale=Math.min(1,800/Math.max(v.videoWidth,v.videoHeight)),w=Math.round(v.videoWidth*scale),h=Math.round(v.videoHeight*scale);
        if(c.width!==w||c.height!==h){c.width=w;c.height=h;}
        ctx.drawImage(v,0,0,w,h);
        const code=jsQR(ctx.getImageData(0,0,w,h).data,w,h);
        if(code&&find(code.data,true))return;
      }
      setTimeout(loop,140);
    };loop();
  }catch(e){if(id!==generation)return;stop();say('Couldn’t open the camera. Check permission or enter the card code.');}
};
window.addEventListener('pagehide',stop);
document.addEventListener('visibilitychange',()=>{if(document.hidden)stop()});
function ready(){el('offlineStatus').textContent='Offline files ready. Save this page to your home screen, then try airplane mode.'}
if('serviceWorker' in navigator){
  navigator.serviceWorker.addEventListener('controllerchange',()=>{if(navigator.serviceWorker.controller)ready()});
  navigator.serviceWorker.register('/loyalty-sw.js').then(()=>navigator.serviceWorker.ready).then(()=>{if(navigator.serviceWorker.controller)ready()}).catch(()=>{el('offlineStatus').textContent='Offline setup didn’t finish. Reopen this page online in your phone browser.'});
}else{el('offlineStatus').textContent='This browser can’t save the app for an offline launch.';}
