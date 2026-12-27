chrome.runtime.onMessage.addListener((message,sender,respond)=>{
  if(message.type!=='fill' || sender.id!==chrome.runtime.id || sender.tab) return;
  (async()=>{
    const [tab]=await chrome.tabs.query({active:true,currentWindow:true});
    if(!tab?.id || !tab.url?.startsWith('https://')) throw Error('只支持 HTTPS 网页。');
    const pageURL=new URL(tab.url); const nonce=crypto.randomUUID();
    const result=await chrome.runtime.sendNativeMessage('com.nerkeler.account_native',{url:pageURL.origin,nonce,time:Date.now()/1000});
    if(result.error) throw Error(result.error);
    if(result.nonce!==nonce || result.url!==pageURL.origin || typeof result.password!=='string' || typeof result.username!=='string') throw Error('填充响应验证失败。');
    const current=await chrome.tabs.get(tab.id);
    if(current.url!==tab.url || current.active===false) throw Error('页面已跳转，请重新发起填充。');
    const execution=await chrome.scripting.executeScript({target:{tabId:tab.id,allFrames:false},func:(expected,user,password)=>{
      if(location.href!==expected || location.protocol!=='https:') return {error:'页面已变化。'};
      const visible=e=>{
        if(e.disabled || e.readOnly || !e.getClientRects().length) return false;
        const rect=e.getBoundingClientRect();
        if(rect.bottom<=0 || rect.right<=0 || rect.top>=innerHeight || rect.left>=innerWidth) return false;
        for(let node=e;node instanceof Element;node=node.parentElement){const style=getComputedStyle(node);if(style.visibility==='hidden' || style.display==='none' || Number(style.opacity)===0)return false;}
        return true;
      };
      const inputs=[...document.querySelectorAll('input')].filter(visible);
      const passwords=inputs.filter(e=>e.type==='password' && e.autocomplete!=='new-password');
      if(passwords.length>1) return {error:'存在多个密码框，请先聚焦明确的登录表单。'};
      const pwd=passwords[0]; const scope=pwd?.form;
      const candidates=inputs.filter(e=>(!scope || e.form===scope) && (e.autocomplete==='username' || e.type==='email' || (e.type==='text' && /user|email|login|account/i.test(e.name+' '+e.id))));
      const username=candidates.find(e=>e.autocomplete==='username') || (candidates.length===1?candidates[0]:null);
      if(!pwd && !username) return {error:'未找到可识别的登录输入框。跨域框架暂不支持。'};
      const setter=Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set;
      const set=(element,value)=>{ element.focus(); setter.call(element,value); element.dispatchEvent(new Event('input',{bubbles:true})); element.dispatchEvent(new Event('change',{bubbles:true})); };
      if(username) set(username,user);
      if(pwd && location.href===expected && pwd.isConnected && visible(pwd)) set(pwd,password);
      return {message:pwd?'已填充，未提交表单。':'已填账号。进入下一步后再次点击填充。'};
    },args:[tab.url,result.username,result.password]});
    result.password=''; result.username='';
    respond(execution[0]?.result || {error:'无法访问该页面。'});
  })().catch(error=>respond({error:error.message || '填充失败，请检查本机连接。'}));
  return true;
});
