const {app, BrowserWindow, session, net, protocol, ipcMain, safeStorage, systemPreferences} = require('electron')
const path = require('node:path')
const fs = require('node:fs')
const {pathToFileURL} = require('node:url')
const home = 'hype://voice/index.html'
protocol.registerSchemesAsPrivileged([{scheme:'hype',privileges:{standard:true, secure:true, supportFetchAPI:true, corsEnabled:true}}])
app.setName('HypeVoice')
let win
function openWindow() {
  win = new BrowserWindow({width:1020,height:740,minWidth:810,minHeight:660,
    title:'HypeVoice',icon:path.join(__dirname,'512.png'),autoHideMenuBar:true,
    webPreferences:{sandbox:true,contextIsolation:true,nodeIntegration:false,
      backgroundThrottling:false,preload:path.join(__dirname,'preload.js')}})
  win.webContents.setWindowOpenHandler(()=>({action:'deny'}))
  win.webContents.on('will-navigate',e=>e.preventDefault())
  win.loadURL(home)
}
app.whenReady().then(()=>{
  const files = new Set(['index.html','app.js','style.css','land.png','audio.js','512.png'])
  protocol.handle('hype',req=>{
    const url = new URL(req.url)
    const file=url.pathname.slice(1)
    if(url.host!=='voice'||!files.has(file))return new Response('',{status:404})
    return net.fetch(pathToFileURL(path.join(__dirname,file)).href)
  })
  const ses=session.defaultSession
  const allowed=(wc,permission)=>wc===win?.webContents && wc.getURL()===home && permission==='media'
  ses.setPermissionCheckHandler((wc,p,origin,details)=>allowed(wc,p)&&details.mediaType!=='video')
  ses.setPermissionRequestHandler((wc,p,answer,details)=>answer(allowed(wc,p)&&details.mediaTypes?.every(t=>t==='audio')))
  ses.webRequest.onBeforeSendHeaders({urls:['wss://voice.hypego.dev/voice']},(req,done)=>{
    const headers=req.requestHeaders
    if(req.webContentsId===win?.webContents.id)headers.Origin='https://voice.hypego.dev'
    done({requestHeaders:headers})
  })
  const keyFile=path.join(app.getPath('userData'),'player.bin')
  ipcMain.handle('voice',async(e,op,value)=>{
    if(e.senderFrame?.url!==home || e.sender!==win.webContents)throw Error('Invalid origin')
    if(op==='mic')return process.platform!=='darwin'||systemPreferences.askForMediaAccess('microphone')
    if(op==='forget'){fs.rmSync(keyFile,{force:true});return}
    if(!safeStorage.isEncryptionAvailable() || (process.platform==='linux'&&safeStorage.getSelectedStorageBackend()==='basic_text'))return null
    if(op==='read'){
      try{return JSON.parse(safeStorage.decryptString(fs.readFileSync(keyFile)))}catch{return null}
    }
    if(op==='save'&&typeof value?.name==='string'&&/^[\w-]{43}$/.test(value.token)){
      fs.writeFileSync(keyFile,safeStorage.encryptString(JSON.stringify(value)),{mode:0o600})
      return true
    }
  })
  openWindow()
  app.on('activate',()=>{if(!BrowserWindow.getAllWindows().length)openWindow()})
})
app.on('window-all-closed',()=>app.quit())
