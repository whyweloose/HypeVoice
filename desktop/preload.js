const {contextBridge,ipcRenderer}=require('electron')
contextBridge.exposeInMainWorld('desktop',{
  microphone:()=>ipcRenderer.invoke('voice','mic'),
  read:()=>ipcRenderer.invoke('voice','read'),
  save:data=>ipcRenderer.invoke('voice','save',data),
  forget:()=>ipcRenderer.invoke('voice','forget')
})
