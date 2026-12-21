"""Build portable archives on macOS. Run from the repository root."""
import hashlib, json, os, pathlib, plistlib, subprocess, shutil, tempfile, concurrent.futures
from pathlib import Path
V=json.loads(Path('desktop/package.json').read_text())
electron=V['devDependencies']['electron']
cache=Path(os.environ.get('ELECTRON_CACHE','build')).resolve()
cache.mkdir(parents=True,exist_ok=True)
release=Path('release').resolve()
release.mkdir(exist_ok=True)
checks={
 'darwin-arm64':'4b70082b29acbb746d1a0d4f20290ca7f988f2c07a29a2082b2b3b88bac79b1e',
 'darwin-x64':'5f24b6b10fdc4c40ca1ff4927cc4f7f29a3743f63230a4970d10c282f5b8ab2f',
 'linux-x64':'fac4e412c83c71d4fe78c098aba46486db84e76e7511bce28dfe914ee2c737a3',
 'win32-x64':'995589212d0daceb6e37e828dcc565765c343aba9bf2b7acbc4f912c8b1be3b3'}
def run(*args,**kw):
    subprocess.run(args,check=True,env={**os.environ,'COPYFILE_DISABLE':'1'},**kw)
def build(target):
    runtime=cache/f'electron-v{electron}-{target}.zip'
    if not runtime.exists():
        run('curl','-fLsS','--retry','3',f'https://github.com/electron/electron/releases/download/v{electron}/{runtime.name}','-o',runtime)
    if hashlib.sha256(runtime.read_bytes()).hexdigest()!=checks[target]:
        raise ValueError(runtime)
    name='HypeVoice-'+V['version']+'-'+target.replace('darwin','macOS').replace('win32','Windows').replace('linux','Linux')
    with tempfile.TemporaryDirectory() as tmp:
        folder=Path(tmp)/'HypeVoice'
        run('ditto','-xk',runtime,folder)
        res=folder/'resources'
        if target.startswith('darwin'):
            app=folder/'HypeVoice.app'
            (folder/'Electron.app').rename(app)
            base=app/'Contents'
            res=base/'Resources'
            info=base/'Info.plist'
            fields=plistlib.loads(info.read_bytes())
            fields.update(CFBundleIdentifier='dev.hypego.voice.desktop',CFBundleName='HypeVoice',CFBundleDisplayName='HypeVoice',
                CFBundleVersion=V['version'],CFBundleShortVersionString=V['version'],CFBundleExecutable='HypeVoice',
                NSMicrophoneUsageDescription='Голосовой чат с игроками HypeGO рядом с вами.')
            info.write_bytes(plistlib.dumps(fields))
            (base/'MacOS/Electron').rename(base/'MacOS/HypeVoice')
            icons=Path(tmp)/'app.iconset'
            icons.mkdir()
            for n in (16,32,128,256,512):
                for scale in (1,2):
                    file=icons/('icon_%dx%d%s.png'%(n,n,'@2x' if scale==2 else ''))
                    run('sips','-z',str(n*scale),str(n*scale),'ios/Sources/Assets.xcassets/AppIcon.appiconset/Icon.png','--out',file,stdout=subprocess.DEVNULL)
            run('iconutil','-c','icns',icons,'-o',res/'electron.icns')
        elif target.startswith('win'):
            (folder/'electron.exe').rename(folder/'HypeVoice.exe')
        else:
            (folder/'electron').rename(folder/'HypeVoice')
        (res/'default_app.asar').unlink(missing_ok=True)
        (res/'app').mkdir()
        for file in ('main.js','app.js','audio.js','preload.js','package.json','index.html','style.css','land.png','512.png'):
            shutil.copyfile(Path('desktop')/file,res/'app'/file)
        if target.startswith('darwin'):
            run('codesign','--force','--deep','--sign','-',app)
            run('codesign','--verify','--deep','--strict',app)
        if target.startswith('linux'):
            run('tar','-czf',release/(name+'.tar.gz'),'HypeVoice',cwd=tmp)
        else:
            dest=release/(name+'.zip')
            dest.unlink(missing_ok=True)
            run('zip','-qry','-1',dest,'HypeVoice',cwd=tmp)
        print(name,flush=True)
if __name__=='__main__':
    with concurrent.futures.ThreadPoolExecutor(4) as pool:list(pool.map(build,checks))
