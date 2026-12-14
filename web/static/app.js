'use strict';
const $=s=>document.getElementById(s);
const out=$('content'), esc=v=>String(v??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const pages=['Visão geral','Máquinas','Kubernetes','Perfis e snapshots','Add-ons','Terminal SSH','Histórico','Configurações','Guia de uso'];
const icons=['M3 3h7v7H3z M14 3h7v7h-7z M3 14h7v7H3z M14 14h7v7h-7z','M3 3h18v7H3z M3 14h18v7H3z M6 7h2 M6 18h2','M12 2 3 7v10l9 5 9-5V7Z M3 7l9 5 9-5M12 12v10','M12 2 2 7l10 5 10-5Z M2 12l10 5 10-5M2 17l10 5 10-5','M4 4h16v16H4z M12 8v8 M8 12h8','M3 5l7 7-7 7M13 19h8','M3 12a9 9 0 1 0 3-7L3 8 M3 3v5h5 M12 7v5l4 2','M3 7h5m4 0h9M3 17h10m4 0h4M8 5h4v4H8zM13 15h4v4h-4z','M4 4h6a3 3 0 0 1 3 3v13a2 2 0 0 0-2-2H4z M20 4h-6a3 3 0 0 0-3 3v13a2 2 0 0 1 2-2h7z'];
document.querySelectorAll('.brand').forEach(e=>e.innerHTML=$('logo').innerHTML+'<span>Kubestronaut <b>LAB</b></span>');
document.querySelector('nav').innerHTML=pages.map((p,i)=>`<button data-page="${i}"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round" stroke-linecap="round"><path d="${icons[i]}"/></svg>${p}</button>`).join('');
let page=0,data,events=[],active='',logged=false,refreshing=false,term,sock,rows=[],kind='Pod',ns='',generation=0;
const button=(label,action,style='',disabled=false)=>`<button class="${style}" data-act="${esc(action)}" ${disabled?'disabled':''}>${esc(label)}</button>`;
const table=(cols,body)=>`<div class="overflow-x-auto"><table><thead><tr>${cols.map(c=>'<th>'+c+'</th>').join('')}</tr></thead><tbody>${body||'<tr><td colspan="8">Nenhum registro.</td></tr>'}</tbody></table></div>`;
const pill=(text,good=true)=>`<span class="pill ${good?'':'off'}"><i class="dot"></i>${esc(text)}</span>`;
const number=n=>Number(n).toLocaleString('pt-BR');
const mib=n=>number(n)+' MiB';
function message(text=''){$('msg').hidden=!text;$('msg').textContent=text}
function stopTerm(){sock?.close();term?.dispose();sock=term=null}
function login(){logged=false;generation++;stopTerm();$('login').hidden=false;$('shell').hidden=true;out.innerHTML='';$('key').focus()}
async function request(path,d={}){
 const r=await fetch('/'+path,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(d)});
 if(r.status===401)login();
 if(!r.ok)throw Error(await r.text());
 return r.json()
}
$('gate').onsubmit=async e=>{e.preventDefault();try{await request('login',{key:$('key').value.trim()});$('key').value='';await init()}catch(e){$('loginError').textContent=e.message}};
$('logout').onclick=async()=>{try{await request('logout')}finally{login()}};
function historyView(limit=80){
 return table(['Horário','Operação','Resultado'],events.slice(0,limit).map(e=>`<tr><td class="small">${esc(e.Time)}</td><td>${esc(e.Action)}</td><td class="${e.Result.startsWith('Falha')?'warn':'good'}">${esc(e.Result)}</td></tr>`).join(''))
}
async function historyPoll(){
 const r=await request('history'),done=active&&!r.active;
 active=r.active;events=r.events||[];
 $('busy').hidden=!active;$('busy').textContent='Em andamento · '+active;
 if(page===6&&logged)render();
 if(done){message(events[0]?.Result.startsWith('Falha')?events[0].Result:'');refresh()}
}
async function init(){
 await historyPoll();logged=true;$('login').hidden=true;$('shell').hidden=false;
 navigate(0)
}
function navigate(i){
 stopTerm();page=i;generation++;message();
 document.querySelectorAll('nav button').forEach((b,j)=>b.classList.toggle('selected',j===page));
 $('heading').textContent=pages[i];render();
 if(i===2||!data)refresh()
}
async function refresh(){
 if(!logged||refreshing)return;
 refreshing=true;$('refresh').disabled=true;
 const prev=generation;
 try{
  const result=await request('status');
  if(!logged)return;
  data=result;
  $('stamp').textContent='Atualizado às '+new Date().toLocaleTimeString('pt-BR');
  $('profile').textContent=data.profile.toUpperCase();
  if(page===2)rows=await request('resources');
  if(page!==5||!term)render();
  if(data.error)message(data.error);else if(!active)message()
 }catch(e){if(logged)message(e.message)}
 finally{refreshing=false;$('refresh').disabled=false;if(prev!==generation&&page===2)refresh()}
}
$('refresh').onclick=refresh;
function metric(title,val,pct,sub,color='#64e5c0'){
 return `<div class="panel"><div class="eyebrow">${title}</div><div class="metric">${val}</div><div class="meter"><i style="width:${Math.max(0,Math.min(100,pct))}%;background:${color}"></i></div><p class="small">${sub}</p></div>`
}
function machines(){
 return '<div class="panel mt-5"><div class="row mb-4"><h2>Máquinas virtuais</h2><span class="small">ks-net · 192.168.160.0/24</span></div>'+table(['Instância','Estado','Kubernetes','RSS QEMU','Ações'],Object.entries(data.vms).map(([name,v])=>{
 const on=v.running,w2=name==='ks-w2',op=w2?(on?'worker2-off':'worker2-on'):(on?'desligar':'ligar');
 return `<tr><td><b>${esc(name)}</b><br><small>${name==='ks-cp'?'Control plane':'Worker'} · .${name==='ks-cp'?10:name==='ks-w1'?11:12}</small></td><td>${pill(on?'Ligada':'Desligada',on)}</td><td>${data.ready.includes(name)?'<span class="good">Ready</span>':'—'}</td><td>${on?mib(v.rss_mib):'—'}</td><td>${button('SSH','ssh:'+name,'',!on)}${button(on?'Desligar':'Ligar',op+':'+name)}</td></tr>`
 }).join(''))+'</div>'
}
function controls(){return `<div class="panel hero row mt-5"><div><h2>Controle do laboratório</h2><p class="mt-1">${data.profile==='cks'?'Cilium':'Calico'} · ${data.pods.length} pods em kube-system</p></div><div class="flex flex-wrap gap-2">${button('Iniciar','start','primary')}${button('Parar','stop')}${button('Validar','verify')}${button('Restaurar','reset','warn')}</div></div>`}
function render(){
 if(!logged)return;
 if(!data&&page!==6&&page!==8){out.innerHTML='<p>Consultando o laboratório…</p>';return}
 if(page===0){
 const h=data.host_mib,[total,used]=data.swap,[raw,,physical]=data.zram;
 out.innerHTML='<div class="gridcards">'+metric('RAM do host',mib(h.used),100*h.used/h.total,mib(h.available)+' disponíveis','#88acf9')+metric('CPU do host',data.cpu+'%',data.cpu,'Uso na última amostra')+metric('Swap',mib(used),100*used/total,'Total de '+mib(total),'#b49bf6')+metric('Nós prontos',data.ready.length+' / 3',data.ready.length*100/3,'Perfil '+data.profile.toUpperCase())+'</div>'+controls()+machines()+
 `<div class="grid gap-4 mt-5 lg:grid-cols-2"><div class="panel"><h2>Memória compartilhada</h2><div class="row mt-4"><p>KSM · economia bruta</p><b>${mib(data.ksm)}</b></div><div class="row mt-3"><p>zram · dados originais</p><b>${mib(raw)}</b></div><div class="row mt-3"><p>zram · memória física</p><b>${mib(physical)}</b></div></div><div class="panel"><h2>Atividade recente</h2>${historyView(2)}</div></div>`;
 }else if(page===1)out.innerHTML=controls()+machines();
 else if(page===2)resources();
 else if(page===3)out.innerHTML='<p class="mb-5">Cada perfil restaura os três snapshots limpos. Salve seus exercícios antes de trocar.</p><div class="gridcards">'+['cka','ckad','cks'].map((p,i)=>`<div class="panel"><div class="row"><h2>${p.toUpperCase()}</h2>${p===data.profile?pill('Ativo'):''}</div><p class="my-4">${['Calico · Administração','Calico · Podman','Cilium · Segurança'][i]}</p><div class="small mb-5">ks-${p}-clean</div>${button(p===data.profile?'Restaurar':'Trocar perfil','perfil:'+p,'',!data.profiles.includes(p))}</div>`).join('')+'</div><div class="panel mt-5">'+table(['VM','Snapshot atual','Disponíveis'],Object.entries(data.snapshots).map(([vm,s])=>`<tr><td>${esc(vm)}</td><td>${esc(data.vms[vm].snapshot)}</td><td>${esc(s.join(', '))}</td></tr>`).join(''))+'</div>';
 else if(page===4)out.innerHTML='<p class="mb-5">Use um add-on pesado por vez. Os controles CKS mostram o último comando registrado pelo lab.</p><div class="gridcards">'+Object.entries(data.addons).map(([n,v])=>`<div class="panel"><h2>${esc(n)}</h2><div class="row mt-5">${pill(v?'Ativo':'Inativo',v)}${button(v?'Desativar':'Ativar',(v?'addon-off:':'addon-on:')+n)}</div></div>`).join('')+'</div>';
 else if(page===5)out.innerHTML='<div class="panel"><div class="row mb-4"><h2 id="connection">Escolha a máquina</h2><div class="flex flex-wrap gap-2">'+Object.entries(data.vms).map(([n,v])=>button(n,'ssh:'+n,'',!v.running)).join('')+button('Desconectar','disconnect')+'</div></div><div id="tty"></div><p class="mt-4">Sessão SSH como student · 80 × 24 · encerrada ao trocar de tela.</p></div>';
 else if(page===6)out.innerHTML='<div class="panel">'+historyView()+'</div>';
 else if(page===8)out.innerHTML=guide();
 else out.innerHTML='<div class="panel"><h2>Preferências locais</h2><label class="block mt-5">Atualizar dados a cada <select id="interval">'+[15,30,60,0].map(n=>`<option value="${n}" ${interval===n?'selected':''}>${n?n+' s':'Manualmente'}</option>`).join('')+'</select></label><p class="mt-5">Acesso somente pelo host · sessão de 8 horas. O terminal encerra após 20 minutos sem entrada.</p><p class="mt-3">Para consultar o serviço, execute no Debian</p><code class="block mt-3">systemctl --user status ks-web</code></div>'
}
const plural={Pod:'Pods',Deployment:'Deployments',Service:'Serviços',Namespace:'Namespaces'};
function resources(){
 const spaces=rows.filter(r=>r[0]==='Namespace').map(r=>r[2]);
 if(!spaces.includes(ns))ns='';
 const list=rows.filter(r=>r[0]===kind&&(!ns||kind==='Namespace'||r[1]===ns));
 out.innerHTML=`<div class="row"><div class="tabs flex flex-wrap gap-2">${Object.entries(plural).map(([k,v])=>button(v,'kind:'+k,k===kind?'selected':'')).join('')}</div><select id="namespace"><option value="">Todos os namespaces</option>${spaces.map(n=>`<option ${ns===n?'selected':''}>${esc(n)}</option>`).join('')}</select></div><div class="panel mt-5"><div class="row mb-4"><h2>${plural[kind]} · ${list.length}</h2><div class="flex gap-2 flex-wrap">${button('Novo namespace','namespace')}${button('Novo deployment','deployment','primary')}</div></div>`+table(['Nome','Namespace','Detalhes','Ações'],list.map(([k,n,m,s,r,d,ip,ports])=>{
 const space=k==='Namespace'?m:n,locked=/^(kube-|ks-|local-path-)/.test(space),suffix=':'+m+':'+space;
 let actions=k==='Pod'?button('Logs','logs'+suffix):'';
 if(!locked&&k==='Deployment')actions+=button('Escalar','scale'+suffix)+button('Expor','service'+suffix);
 if(!locked&&k!=='Pod'&&!(m==='default'&&k==='Namespace')&&!(n==='default'&&m==='kubernetes'))actions+=button('Excluir','delete'+suffix+':'+k.toLowerCase(),'warn');
 return `<tr><td>${esc(m)}</td><td>${esc(k==='Namespace'?'—':n)}</td><td>${esc(k==='Deployment'?(r==='<none>'?0:r)+' / '+d:k==='Service'?ip+' · '+ports:s)}</td><td>${actions||'—'}</td></tr>`
 }).join(''))+'</div>'
}
function connect(vm){
 navigate(5);const t=term=new Terminal({cols:80,rows:24,fontSize:14,theme:{background:'#070e18',foreground:'#d8f8ee'},cursorBlink:true});
 t.open($('tty'));t.focus();
 const ws=sock=new WebSocket('ws://'+location.host+'/terminal?vm='+encodeURIComponent(vm));ws.binaryType='arraybuffer';
 $('connection').textContent=vm;
 ws.onmessage=m=>t.write(new Uint8Array(m.data));
 ws.onclose=()=>{if(ws===sock)t.writeln('\r\nConexão encerrada.')};
 t.onData(m=>{if(ws.readyState===1)ws.send(m)})
}
function ask(d,title){
 const risky=['reset','perfil','worker2-off','delete','addon-off','verify'].includes(d.op);
 if(active){message('Aguarde a operação atual.');return}
 $('title').textContent=title+' '+d.name;
 $('explain').textContent=({perfil:'Desliga as VMs e restaura os três snapshots do perfil escolhido. Alterações no disco de destino serão perdidas. O kubeconfig do host pode precisar de atualização.',reset:'Descarta as alterações posteriores ao snapshot limpo nas três VMs.',stop:'Desliga as VMs do laboratório e interrompe os exercícios.',desligar:'Interrompe as cargas nesta VM. O control plane desligado impede o uso da API.',delete:'Remove o recurso selecionado. Excluir um namespace remove também seu conteúdo.',verify:'Cria recursos temporários. No CKS, a validação ativa e desativa controles de segurança.', 'worker2-off':'Drena o worker, exclui dados temporários, desfaz o join e desliga a VM.', 'addon-off':'Pode remover recursos e dados relacionados ao add-on.', 'addon-on':'Alguns controles reiniciam o servidor da API ou a rede do cluster.'})[d.op]||'Confirme a operação no perfil '+data.profile.toUpperCase()+'.';
 const field=(label,n,value='')=>`<label class="block mb-3">${label}<input class="block w-full mt-1" name="${n}" required autocomplete="off" value="${esc(value)}"></label>`;
 let fields='';
 if(['deployment','namespace'].includes(d.op))fields+=field('Nome','name');
 if(d.op==='deployment')fields+=field('Namespace','ns',ns||'default')+field('Imagem','image','nginx:alpine');
 if(d.op==='service')fields+=field('Porta do serviço e do contêiner','port','80');
 if(d.op==='scale')fields+=field('Réplicas de 0 a 5','count','1');
 if(risky)fields+=field('Digite CONFIRMAR para continuar','confirm');
 $('fields').innerHTML=fields;
 $('prompt').onsubmit=async e=>{
  e.preventDefault();const args={...d,confirm:'CONFIRMAR',...Object.fromEntries(new FormData(e.target))};
  if(args.confirm!=='CONFIRMAR')return;
  $('submit').disabled=true;
  try{await request('action',args);$('dialog').close();message();active='Enviada';await historyPoll()}catch(e){$('dialog').close();message(e.message)}finally{$('submit').disabled=false}
 };
 $('dialog').showModal()
}
$('cancel').onclick=()=>$('dialog').close();$('close').onclick=()=>$('reader').close();
document.onclick=async e=>{
 const b=e.target.closest('button');if(!b)return;
 if(b.dataset.page!==undefined)return navigate(+b.dataset.page);
 if(!b.dataset.act)return;
 const [op,name='',space='',type='']=b.dataset.act.split(':');
 if(op==='kind'){kind=name;return resources()}
 if(op==='ssh')return connect(name);
 if(op==='disconnect')return navigate(5);
 if(op==='logs'){
  $('logTitle').textContent=name;$('log').textContent='Carregando…';$('reader').showModal();
  try{$('log').textContent=await request('logs',{name,ns:space})||'Sem linhas de log.'}catch(e){$('log').textContent=e.message}return
 }
 ask({op,name,ns:space,kind:type},b.textContent)
};
let interval=Number(localStorage.getItem('ks-interval')??30),timer;
function auto(){clearInterval(timer);if(interval)timer=setInterval(()=>{if(logged&&!document.hidden&&page!==5&&page!==6&&!$('dialog').open)refresh()},interval*1000)}
document.onchange=e=>{if(e.target.id==='namespace'){ns=e.target.value;resources()}if(e.target.id==='interval'){interval=+e.target.value;localStorage.setItem('ks-interval',interval);auto()}};
auto();setInterval(()=>{if(logged&&!document.hidden)historyPoll().catch(e=>message(e.message))},4000);
init().catch(()=>login());
function guide(){
 const pre=c=>`<pre class="mt-3">${esc(c)}</pre>`,card=(t,b,w)=>`<div class="panel"${w?' style="grid-column:1/-1"':''}><h2>${t}</h2>${b}</div>`;
 const tb=(h,r)=>`<div class="mt-3" style="overflow:auto">`+table(h,r.map(x=>'<tr>'+x.map(c=>`<td><code>${esc(c)}</code></td>`).join('')+'</tr>').join(''))+'</div>';
 return '<p class="mb-5">Referência rápida. Versão completa em docs/guia-uso.md no repositório.</p><div class="grid gap-4 lg:grid-cols-2">'+
 card('Onde executar cada comando','<p class="mt-2">Os comandos make só funcionam dentro de ~/Kubestronaut. Fora dele aparece "Sem regra para processar o alvo".</p>'+tb(['Host · ~/Kubestronaut','VM ks-cp','Host · qualquer pasta'],[['make status','kubectl get nodes','kubectl get nodes'],['make ssh-cp','k get pods -A','kubectl get pods -A'],['make reset','helm list -A','kubectl top nodes'],['make stop','k top nodes','cat ~/.config/ks-lab/token'],['make start','crictl ps','systemctl --user status ks-web']]),1)+
 card('Começar a estudar','<p class="mt-2">No host:</p>'+pre('cd ~/Kubestronaut\nmake status\nmake ssh-cp')+'<p class="mt-3">Dentro da VM ks-cp (saia com exit):</p>'+pre('k get nodes\nk get pods -A'))+
 card('kubectl no host','<p class="mt-2">v1.37.4 · contexto ks-cks · admin do cluster · ~/.kube/config com permissão 600, fora do repositório.</p>'+pre('kubectl get nodes\nkubectl get pods -A\nkubectl top nodes\nkubectl cluster-info')+'<p class="mt-3">Namespace de estudo:</p>'+pre('kubectl create namespace estudos\nkubectl config set-context --current --namespace=estudos\nkubectl apply -f deployment.yaml\nkubectl edit deployment nginx\nkubectl config set-context --current --namespace=default')+'<p class="mt-3 small">Após trocar de perfil, confira a credencial do host antes de usar o kubectl local.</p>')+
 card('Comandos make testados',pre('make up PROFILE=cka\nmake up PROFILE=ckad\nmake up PROFILE=cks\nmake verify\nmake status FORMAT=json\nmake addons\nmake addon-on NAME=ingress\nmake addon-on NAME=gvisor\nmake addon-on NAME=psa\nmake addon-off NAME=psa\nmake stop\nmake start\nmake ssh-cp'))+
 card('Restaurar o laboratório','<p class="mt-2">Saia da VM e, no host:</p>'+pre('cd ~/Kubestronaut\nmake reset')+'<p class="mt-3 warn">O reset volta ao snapshot limpo e descarta alterações posteriores. Salve seus exercícios antes.</p>')+
 card('Painel web','<p class="mt-2">http://127.0.0.1:8787 · chave em ~/.config/ks-lab/token · inicia no login.</p>'+pre('systemctl --user status ks-web\nsystemctl --user restart ks-web\nsystemctl --user stop ks-web')+'<p class="mt-3">Atualizar o painel:</p>'+pre('cd ~/Kubestronaut\ngit pull\nmake web-install'))+
 card('RAM medida por perfil','<div class="mt-3" style="overflow:auto">'+table(['Perfil','Control plane','Worker 1','RSS QEMU'],[['CKA','1.174 MiB','521 MiB','3.087 MiB'],['CKAD','1.225 MiB','498 MiB','2.570 MiB'],['CKS','1.278 MiB','592 MiB','2.565 MiB']].map(r=>'<tr>'+r.map(c=>`<td>${c}</td>`).join('')+'</tr>').join(''))+'</div><p class="mt-3 small">Orçamento: 4,5 GiB. zram de 3.808 MiB economizou cerca de 1,8 GiB. Swap /dev/sda3 preservada. No CKS, feche abas do navegador.</p>')+
 card('Pendências conhecidas','<ul class="mt-3" style="padding-left:18px;color:var(--faint);list-style:disc"><li>reset, worker2-on, worker2-off e destroy ainda sem teste de ponta a ponta.</li><li>Audit logging, encryption at rest, ImagePolicyWebhook, kube-bench e WireGuard implementados, sem validação individual.</li><li>No painel: restaurações e trocas de perfil não testadas; criação de recursos validada só por simulação.</li></ul>')+
 card('Rotina de simulado (killer.sh)','<ol class="mt-3" style="padding-left:18px;color:var(--faint);list-style:decimal"><li>Conecte no nó da questão (ssh) e use sudo -i quando precisar de root.</li><li>Gere o YAML com --dry-run=client -o yaml e edite no vim.</li><li>Aplique e confira com k get, k describe e k logs.</li><li>Volte com exit antes de mudar de nó.</li><li>Repita a tarefa no lab e rode make reset para recomeçar limpo.</li></ol>')+
 '</div>'
}
