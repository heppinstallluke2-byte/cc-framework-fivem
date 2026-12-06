const chat=document.getElementById('chat');
const chatMessages=document.getElementById('chatMessages');
const chatInput=document.getElementById('chatInput');
const chatInputWrap=document.getElementById('chatInputWrap');
const chatHints=document.getElementById('chatHints');
let fadeTimer;

async function nui(name,data={}) {
  try {
    return await fetch('https://'+GetParentResourceName()+'/'+name, {
      method:'POST',
      headers:{'Content-Type':'application/json; charset=UTF-8'},
      body:JSON.stringify(data)
    });
  } catch {
    return null;
  }
}

function revealChat(fadeMs=8500) {
  chat.classList.add('chat-visible');
  clearTimeout(fadeTimer);
  fadeTimer=setTimeout(()=>{
    if(!chat.classList.contains('chat-open')) chat.classList.remove('chat-visible');
  },Math.max(1500,Number(fadeMs)||8500));
}

function appendMessage(message,fadeMs) {
  if(!message||typeof message!=='object') return;
  const type=['ic','ooc','me','do'].includes(message.type)?message.type:'ic';
  const row=document.createElement('div');
  row.className='chat-message '+type;
  const tag=document.createElement('span');
  tag.className='chat-tag';
  tag.textContent=type==='ooc'?'OOC':type==='me'?'ME':type==='do'?'DO':'IC';
  const body=document.createElement('span');
  body.className='chat-body';
  const name=document.createElement('span');
  name.className='chat-name';
  name.textContent=String(message.name||'Citizen');
  body.append(name);
  if(message.citizenId) {
    const id=document.createElement('span');
    id.className='chat-citizen';
    id.textContent='#'+String(message.citizenId);
    body.append(id);
  }
  body.append(document.createTextNode(type==='ic'?': '+String(message.text||''):' '+String(message.text||'')));
  row.append(tag,body);
  chatMessages.append(row);
  while(chatMessages.children.length>35) chatMessages.firstElementChild.remove();
  revealChat(fadeMs);
}

function submitChat() {
  const message=chatInput.value.trim();
  chatInput.value='';
  nui('chatSubmit',{message});
}

window.addEventListener('message',event=>{
  const data=event.data||{};
  if(data.action==='chatOpen') {
    chat.classList.add('chat-open','chat-visible');
    chatInputWrap.classList.remove('hidden');
    chatHints.classList.remove('hidden');
    clearTimeout(fadeTimer);
    setTimeout(()=>chatInput.focus(),0);
  } else if(data.action==='chatClose') {
    chat.classList.remove('chat-open');
    chatInputWrap.classList.add('hidden');
    chatHints.classList.add('hidden');
    if(chatMessages.children.length) revealChat();
    else chat.classList.remove('chat-visible');
  } else if(data.action==='chatMessage') {
    appendMessage(data.data,data.fadeMs);
  }
});

chatInput.addEventListener('keydown',event=>{
  if(event.key==='Enter') {
    event.preventDefault();
    submitChat();
  } else if(event.key==='Escape') {
    event.preventDefault();
    nui('chatClose');
  }
});