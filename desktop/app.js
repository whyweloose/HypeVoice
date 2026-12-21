const $ = s => document.querySelector(s)
const tabs = [...document.querySelectorAll('nav button')]
let page = 0, touch, session, saved
function profile(){
  $('#code').hidden=!!saved
  $('#code').required=!saved
  $('form label').textContent=saved ? saved.name : 'Привязка игрока'
  $('form p').hidden=!!saved
  $('#account').hidden=!saved
  $('#player').textContent=saved?.name||''
  $('#forget').disabled=!!session
}
$('#forget').onclick=async()=>{if(!session){await desktop.forget(); saved=null; profile();show(0)}}
$('form button').disabled=true
desktop.read().then(value=>{saved=value;profile();redraw()})
function show(i) {
  page = Math.max(0, Math.min(2,i))
  tabs.forEach((tab,k) => {
    tab.classList.toggle('active',k===page)
    document.querySelectorAll('section')[k].hidden = k!==page
  })
}
tabs.forEach((tab,i) => tab.onclick = () => show(i))
$('main').ontouchstart = e => touch = e.target.closest('input,select') ? null : e.touches[0]
$('main').ontouchend = e => {
  if (!touch) return
  const dx = touch.clientX-e.changedTouches[0].clientX
  if (Math.abs(dx)>65 && Math.abs(dx)>Math.abs(touch.clientY-e.changedTouches[0].clientY)*2) show(page+Math.sign(dx))
}
$('#help').onclick = () => $('dialog').showModal()
$('dialog button').onclick = () => $('dialog').close()
function settings() {
  const theme = $('#theme').value
  document.documentElement.style.colorScheme = theme==='normal' ? 'light dark' : theme
  $('output').textContent = $('#volume').value+'%'
  localStorage.voice = JSON.stringify([theme,$('#volume').value,$('#muted').checked])
  if (session?.gain) session.gain.gain.value = session.silent ? 0 : $('#volume').value/100
}
if (localStorage.voice) {
  const [theme,level,mute] = JSON.parse(localStorage.voice)
  $('#theme').value = theme
  $('#volume').value = level
  $('#muted').checked = mute
}
document.querySelectorAll('article input,select').forEach(el => el.oninput = settings)
settings()
function redraw(near={}) {
  profile()
  const online = !!session?.name
  $('#status').textContent = online ? (session.waiting ? 'Вернитесь в Minecraft' : 'В эфире') : session ? 'Подключение…' : 'Не подключено'
  $('#status').classList.toggle('live',online)
  $('form').hidden = online
  $('form button').disabled = !!session
  $('#controls').hidden = !online
  $('#nick').textContent = session?.name || ''
  $('#people').replaceChildren()
  for (const name of Object.values(near)) {
    const row = document.createElement('div')
    row.textContent = name
    $('#people').append(row)
  }
  if (!$('#people').children.length) $('#people').textContent = online ? 'Пока никого рядом' : 'Сначала подключитесь к эфиру'
}
function buttons() {
  $('#mic').textContent = session.track.enabled ? 'Выключить микрофон' : 'Включить микрофон'
  $('#sound').textContent = session.silent ? 'Включить звук' : 'Выключить звук'
  settings()
}
function end(s,message='') {
  if (session!==s) return
  session = null
  clearTimeout(s.timer)
  s.ws?.close()
  s.track?.stop()
  s.ctx?.close()
  $('#error').textContent = message
  redraw()
}
$('#mic').onclick = () => { session.track.enabled = !session.track.enabled; buttons() }
$('#sound').onclick = () => { session.silent = !session.silent; buttons() }
$('#leave').onclick = () => end(session)
window.onpagehide = () => { if (session) end(session) }
$('form').onsubmit = async e => {
  e.preventDefault()
  if (session) return
  const s = session = {}
  $('#error').textContent = ''
  redraw()
  try {
    if (!window.isSecureContext) throw Error()
    if(!await desktop.microphone() || session!==s)throw Error()
    const ctx = s.ctx = new AudioContext()
    await ctx.resume()
    const stream = await navigator.mediaDevices.getUserMedia({audio:{channelCount:1,echoCancellation:true,noiseSuppression:true}})
    s.track = stream.getAudioTracks()[0]
    if (session!==s) return s.track.stop()
    s.track.enabled = !$('#muted').checked
    s.track.onended = () => end(s,'Микрофон отключён. Подключитесь заново.')
    await ctx.audioWorklet.addModule('/audio.js')
    if (session!==s) return
    const node = new AudioWorkletNode(ctx,'voice',{outputChannelCount:[1]})
    s.gain = ctx.createGain()
    ctx.createMediaStreamSource(stream).connect(node).connect(s.gain).connect(ctx.destination)
    buttons()
    const ws = s.ws = new WebSocket('wss://voice.hypego.dev/voice')
    ws.binaryType = 'arraybuffer'
    s.timer = setTimeout(()=>end(s,'Сервис не отвечает.'),10000)
    ws.onopen = () => ws.send(saved?'resume:'+saved.token:$('#code').value)
    ws.onclose = e => {
      if(session!==s)return
      if(e.code===4004){saved=null;desktop.forget()}
      end(s,e.code===4005?'Войдите на сервер и завершите другие сеансы.':e.code===4004?'Привяжите игрока заново через /voice.':e.code===4001?'Игрок вышел с сервера.':e.code===4006 ? 'Подождите минуту.' : e.code===4007 ? 'Код уже использован.' : e.code===4003 ? 'Код неверный или истёк.' : 'Связь прервана. Попробуйте ещё раз.')}
    node.port.onmessage = ({data}) => {
      if (s.name && !s.waiting && s.track.enabled && ws.readyState===1 && ws.bufferedAmount<15360) ws.send(data)
    }
    ws.onmessage = ({data}) => {
      if (session!==s) return
      if (typeof data==='string') {
        clearTimeout(s.timer)
        const state = JSON.parse(data)
        s.waiting = state.waiting
        s.name = state.name
        if(state.token){
          saved={token:state.token,name:state.name}
          desktop.save(saved).catch(()=>false).then(ok=>{
            if(!ok && session===s)$('#error').textContent='Привязка доступна до закрытия приложения.'
          })
        }
        $('#code').value = ''
        redraw(state.near)
      } else {
        const id = new TextDecoder().decode(new Uint8Array(data,1,36))
        node.port.postMessage({id,gain:new Uint8Array(data)[0]/255,samples:new Int16Array(data.slice(37))})
      }
    }
  } catch {
    end(s,'Проверьте HTTPS, доступ к микрофону и поддержку Web Audio.')
  }
}
redraw()
