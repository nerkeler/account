const button=document.querySelector('#fill');
button.addEventListener('click', async()=>{
  button.disabled=true; document.querySelector('#status').textContent='请在 Mac 应用中确认本次填充。';
  try { const result=await chrome.runtime.sendMessage({type:'fill'}); document.querySelector('#status').textContent=result.error || result.message; }
  catch { document.querySelector('#status').textContent='无法连接扩展后台，请重新打开后重试。'; }
  finally { button.disabled=false; }
});
