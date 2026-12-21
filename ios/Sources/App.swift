import SwiftUI
import ActivityKit
import Security
import AVFoundation

@main
struct HypeVoice: App {
    @StateObject private var voice = Voice.shared
    var body: some Scene {
        WindowGroup { Home().environmentObject(voice) }
    }
}

struct Home: View {
    @EnvironmentObject var voice: Voice
    @AppStorage("host") var host = "voice.hypego.dev"
    @Environment(\.scenePhase) var phase
    @State var permission = AVAudioSession.sharedInstance().recordPermission
    @State var saved = ""
    @State var draft = ""
    func refresh() {
        permission = AVAudioSession.sharedInstance().recordPermission
        saved = DeviceKey.read(host)
        if #available(iOS 17.0, *) {
            voice.panelActive = !Activity<GamePanel>.activities.isEmpty
            voice.refreshPanel()
        }
    }
    func microphone() {
        if permission == .undetermined {
            AVAudioSession.sharedInstance().requestRecordPermission { _ in DispatchQueue.main.async {refresh()} }
        } else if let url=URL(string:UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }
    @AppStorage("compact") var compact = false
    @State var code = ""
    @State var help = false
    @State var alignment: Alignment = .bottomTrailing
    @GestureState var drag: CGSize = .zero

    var body: some View {
        NavigationStack {
            ZStack(alignment: alignment) {
                List {
                    Section {
                        HStack(spacing:14) {
                            Image(systemName:"waveform").font(.title2.bold()).foregroundStyle(.white)
                                .frame(width:52,height:52).background(.blue,in:RoundedRectangle(cornerRadius:16))
                            VStack(alignment:.leading,spacing:4) {
                                Text("HypeVoice  ·  \(Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "")").font(.headline)
                                Text(host).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        Label(voice.status,systemImage:"circle.fill")
                            .font(.subheadline).foregroundStyle(voice.online ? Color.green:Color.secondary)
                    }
                    if #available(iOS 17.0, *) {
                        Section {
                            Button {
                                Task { await voice.togglePanel() }
                            } label: {
                                Label(voice.panelActive ? "Скрыть игровую панель":"Показать игровую панель",
                                      systemImage:"rectangle.topthird.inset.filled")
                            }
                            if let error=voice.panelError { Text(error).font(.footnote).foregroundStyle(.red) }
                        } header: { Text("Управление в игре") } footer: {
                            Text(saved.isEmpty ? "Сначала привяжите игрока через /voice. Для подключения из игры удерживайте Dynamic Island." : "В Minecraft удерживайте Dynamic Island и нажмите «Подключиться». В iOS 18 также можно добавить HypeVoice в Пункт управления.")
                        }
                    }
                    Section("Разрешения") {
                        Button(action:microphone) {
                            HStack {
                                Image(systemName:"mic.fill").frame(width:36,height:36).background(.teal.opacity(0.13),in:RoundedRectangle(cornerRadius:10))
                                Text("Микрофон").foregroundStyle(.primary)
                                Spacer()
                                Text(permission == .granted ? "Разрешён" : "Настроить")
                                Image(systemName:permission == .granted ? "checkmark":"chevron.right")
                            }.font(.subheadline).foregroundStyle(permission == .granted ? Color.teal:Color.blue)
                        }
                        Label("Игровая панель",systemImage:"phone.fill").font(.subheadline)
                    }
                    Section("Игрок") {
                        VStack(alignment:.leading,spacing:6) {
                            Text(voice.name ?? (saved.isEmpty ? UIDevice.current.model : UserDefaults.standard.string(forKey:"nick:"+host) ?? "Игрок")).bold()
                            Text(saved.isEmpty ? "Получите код командой /voice в игре." : "Войдите на сервер и нажмите «Подключиться».")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        if !voice.busy && saved.isEmpty {
                            TextField("5 цифр из /voice",text:$code).keyboardType(.numberPad).textContentType(.oneTimeCode)
                                .onChange(of:code) { value in code=String(value.filter { $0.isASCII && $0.isNumber }.prefix(5)) }
                        }
                    }
                    if !voice.busy {
                        Button {
                            voice.join(host,saved.isEmpty ? code:"resume:"+saved)
                            code=""
                        } label: {
                            Text(saved.isEmpty ? "Привязать и подключиться":"Подключиться")
                                .fontWeight(.semibold).frame(maxWidth:.infinity)
                        }.disabled(saved.isEmpty && code.count != 5)
                    } else {
                        Section("Рядом · 32 блока") {
                            if voice.people.isEmpty { Text("Пока никого рядом").foregroundStyle(.secondary) }
                            ForEach(voice.people, id: \.self) { name in Label(name, systemImage:"person.fill") }
                        }
                        Button("Отключиться", role:.destructive) { voice.leave() }
                    }
                }
                .scrollDismissesKeyboard(.interactively)
                if voice.online {
                    HStack(spacing: 0) {
                        if !compact {
                            Image(systemName:"circle.grid.2x3.fill").foregroundStyle(.secondary).frame(width:28)
                            Button { voice.mute() } label: {
                                Image(systemName:voice.muted ? "mic.slash.fill":"mic.fill")
                                    .foregroundStyle(voice.muted ? Color.red : Color.primary)
                            }.accessibilityLabel("Микрофон")
                            Button { voice.silent.toggle() } label: {
                                Image(systemName:voice.silent ? "speaker.slash.fill":"speaker.wave.2.fill")
                                    .foregroundStyle(voice.silent ? Color.red : Color.primary)
                            }.accessibilityLabel("Звук")
                        }
                        Button { withAnimation(.snappyCompat) { compact.toggle() } } label: {
                            Image(systemName:compact ? (voice.muted ? "mic.slash.fill":"waveform") : "chevron.right")
                                .foregroundStyle(compact && voice.muted ? Color.red : Color.blue)
                        }.accessibilityLabel(compact ? "Развернуть":"Свернуть")
                    }
                    .buttonStyle(PillButton()).padding(3).background(.ultraThinMaterial,in:Capsule())
                    .shadow(color:.black.opacity(0.13),radius:9,y:3).padding(14).offset(drag)
                    .simultaneousGesture(DragGesture(minimumDistance:10,coordinateSpace:.named("surface"))
                        .updating($drag) { v,s,_ in s=v.translation }
                        .onEnded { v in
                            let left = v.translation.width < -25 || (abs(v.translation.width)<25 && alignment.horizontal == .leading)
                            let top = v.translation.height < -25 || (abs(v.translation.height)<25 && alignment.vertical == .top)
                            withAnimation(.snappyCompat) { alignment = Alignment(horizontal:left ? .leading:.trailing,vertical:top ? .top:.bottom) }
                        })
                }
            }.coordinateSpace(name:"surface")
            .navigationTitle("Голосовой чат")
            .onAppear { if host.isEmpty {host="voice.hypego.dev"};refresh() }
            .onChange(of:phase) { state in
                refresh()
                if state == .background {voice.keepHandshakeAlive()}
            }
            .onChange(of:voice.busy) { _ in refresh() }
            .onChange(of:voice.name) { _ in refresh() }
            .toolbar { Button { draft=host;help=true } label: { Image(systemName:"gearshape") }.disabled(voice.busy) }
            .sheet(isPresented:$help) {
                VoiceSettings(address:$draft, player:saved.isEmpty ? nil : UserDefaults.standard.string(forKey:"nick:"+host) ?? "Игрок") { value in
                    if value != host { code="" }
                    host=value
                    refresh()
                } forget: {
                    DeviceKey.clear(host)
                    UserDefaults.standard.removeObject(forKey:"nick:"+host)
                    refresh()
                }
                .presentationDetents([.height(475), .large])
                .presentationDragIndicator(.visible)
            }
            #if DEBUG
            .onAppear {
                if #available(iOS 17.0, *), ProcessInfo.processInfo.arguments.contains("-testGamePanel") {
                    Task { if Activity<GamePanel>.activities.isEmpty { await voice.togglePanel() } }
                }
                if ProcessInfo.processInfo.arguments.contains("-showVoiceSettings") {
                    draft=host
                    help=true
                }
            }
            #endif
        }
    }
}

private struct VoiceSettings: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var address: String
    let player: String?
    let save: (String) -> Void
    let forget: () -> Void
    @State private var confirmForget = false
    @FocusState private var editing: Bool
    private let standard = "voice.hypego.dev"

    private var domain: String {
        address.lowercased().trimmingCharacters(in:.whitespacesAndNewlines)
            .replacingOccurrences(of:"^https://",with:"",options:.regularExpression)
            .trimmingCharacters(in:CharacterSet(charactersIn:"/"))
    }

    private var valid: Bool {
        let parts = domain.split(separator:":",omittingEmptySubsequences:false)
        guard parts.count == 1 || (parts.count == 2 && (UInt16(parts[1]) ?? 0) > 0),
              let host = parts.first, host.count <= 253 else { return false }
        return host.split(separator:".",omittingEmptySubsequences:false).allSatisfy {
            !$0.isEmpty && $0.count <= 63 && !$0.hasPrefix("-") && !$0.hasSuffix("-") &&
            $0.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        }
    }

    private func tip(_ icon:String, _ color:Color, _ title:String, _ detail:String) -> some View {
        HStack(spacing:12) {
            Image(systemName:icon).font(.system(size:16,weight:.semibold))
                .foregroundStyle(color).frame(width:34,height:34)
                .background(color.opacity(0.13),in:RoundedRectangle(cornerRadius:10))
            VStack(alignment:.leading,spacing:4) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
        }.padding(.vertical,4)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing:12) {
                        Image(systemName:"globe").foregroundStyle(.blue)
                        TextField("Адрес сервера",text:$address)
                            .keyboardType(.URL).textInputAutocapitalization(.never)
                            .autocorrectionDisabled().focused($editing)
                            .submitLabel(.done).onSubmit { editing=false }
                        if editing && !address.isEmpty {
                            Button { address="" } label: {
                                Image(systemName:"xmark.circle.fill").foregroundStyle(.secondary)
                            }.buttonStyle(.borderless).accessibilityLabel("Очистить адрес")
                        }
                    }.padding(.vertical,4)
                    if domain != standard {
                        Button("Вернуть адрес HypeGO") { address=standard }
                    }
                } header: { Text("Голосовой сервер") } footer: {
                    if !valid {
                        Text("Введите домен без пути, например voice.hypego.dev").foregroundStyle(.red)
                    }
                }
                if let player {
                    Section("Привязанный игрок") {
                        HStack {
                            Label(player,systemImage:"person.circle.fill")
                            Spacer()
                            Button("Забыть",role:.destructive) { confirmForget=true }.buttonStyle(.borderless)
                        }
                    }
                }
                Section("Подсказки") {
                    tip("link",.blue,"Первое подключение","В чате Minecraft введите /voice. Код действует две минуты.")
                    tip("phone.fill",.green,"Во время игры","Управляйте микрофоном через игровую панель.")
                    tip("rectangle.compress.vertical",.indigo,"Панель в приложении","Перетащите её к краю экрана или сверните стрелкой.")
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Настройки").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button("Готово") { save(domain); dismiss() }.disabled(!valid)
                }
            }
            .alert("Забыть игрока?",isPresented:$confirmForget) {
                Button("Забыть",role:.destructive) { forget() }
                Button("Отмена",role:.cancel) {}
            } message: { Text("Для следующего входа понадобится новый код /voice.") }
        }
    }
}

extension Animation {
    static var snappyCompat: Animation { .spring(response:0.28,dampingFraction:0.86) }
}
struct PillButton: ButtonStyle {
    func makeBody(configuration:Configuration) -> some View {
        configuration.label.frame(width:44,height:44).contentShape(Circle()).opacity(configuration.isPressed ? 0.4:1)
    }
}

enum DeviceKey {
    static func query(_ domain:String)->[String:Any] {
        [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"HypeVoice",kSecAttrAccount as String:domain]
    }
    static func clear(_ domain:String) { SecItemDelete(query(domain) as CFDictionary) }
    static func read(_ domain:String)->String {
        var q=query(domain)
        q[kSecReturnData as String]=true
        var item:CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary,&item)==errSecSuccess,let data=item as? Data else{return ""}
        return String(decoding:data,as:UTF8.self)
    }
    static func write(_ value:String,_ domain:String) {
        clear(domain)
        var q=query(domain)
        q[kSecValueData as String]=Data(value.utf8)
        q[kSecAttrAccessible as String]=kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary,nil)
    }
}
struct Roster: Decodable { let name:String; let near:[String:String]; let token:String?; let waiting:Bool?; let codec:String?; let pan:[String:Float]? }

final class Voice: NSObject, ObservableObject {
    static let shared = Voice()
    @Published var panelActive=false
    @Published var panelError:String?
    func refreshPanel() {
        if #available(iOS 17.0, *) {
            Task { @MainActor in
                for panel in Activity<GamePanel>.activities {
                    let state = self.panelState
                    if panel.content.state != state {
                        await panel.update(ActivityContent(state:state,staleDate:nil))
                    }
                }
            }
        }
    }
    @Published var status="Не подключено" { didSet { if oldValue != status {refreshPanel()} } }
    @Published var busy=false { didSet { refreshPanel() } }
    @Published var online=false { didSet { refreshPanel() } }
    @Published var name:String?
    @Published var people=[String]()
    @Published var muted=false { didSet { refreshPanel() } }
    @Published var silent=false { didSet { if online { engine.mainMixerNode.outputVolume = silent ? 0:1 } } }
    private var backgroundTask:UIBackgroundTaskIdentifier = .invalid
    func finishBackgroundTask() {
        if backgroundTask != .invalid {
            UIApplication.shared.endBackgroundTask(backgroundTask)
            backgroundTask = .invalid
        }
    }
    func keepHandshakeAlive() {
        guard busy, !online, backgroundTask == .invalid else {return}
        backgroundTask=UIApplication.shared.beginBackgroundTask(withName:"HypeVoice login") { [weak self] in
            guard let self else{return}
            self.finishBackgroundTask()
        }
    }
    private var directAudio=false
    private var tapInstalled=false
    private var activityWatch: Task<Void,Never>?
    private var interruption: NSObjectProtocol?
    private var waiting=false
    private var domainName=""
    private var call:UUID?
    private var socket:URLSessionWebSocketTask?
    private var engine=AVAudioEngine()
    private var nodes=[String:AVAudioPlayerNode]()
    private var panning=[String:Float]()
    private var pending=[String:Int]()
    private var core:OpaquePointer?
    private var opus=false
    private var sending=0
    private let output=AVAudioFormat(standardFormatWithSampleRate:16000,channels:1)!
    func join(_ address:String,_ code:String) {
        guard !busy else{return}
        let domain=address.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
            .replacingOccurrences(of:"^https://",with:"",options:.regularExpression)
            .trimmingCharacters(in:CharacterSet(charactersIn:"/"))
        guard domain.range(of:"^[a-z0-9.-]+(:[0-9]{1,5})?$",options:.regularExpression) != nil,
              let url=URL(string:"wss://"+domain+"/voice") else {status="Проверьте адрес сервера";return}
        domainName=domain
        busy=true
        status="Подключение…"
        let id=UUID()
        call=id
        AVAudioSession.sharedInstance().requestRecordPermission { allowed in
            DispatchQueue.main.async {
                guard self.call==id else{return}
                guard allowed else{self.stop("Разрешите микрофон в настройках");return}
                var request=URLRequest(url:url)
                request.setValue("opus1",forHTTPHeaderField:"X-HypeVoice-Codec")
                request.setValue("https://"+domain,forHTTPHeaderField:"Origin")
                let ws=URLSession.shared.webSocketTask(with:request)
                self.socket=ws
                ws.resume()
                ws.send(.string(code)) { err in
                    if err != nil { DispatchQueue.main.async { if self.call==id {self.stop("Ошибка подключения")} } }
                }
                self.receive(ws)
                DispatchQueue.main.asyncAfter(deadline:.now()+16) {
                    if self.call==id && !self.online {self.stop("Не удалось запустить аудио")}
                }
            }
        }
    }
    func receive(_ ws:URLSessionWebSocketTask) {
        ws.receive { [weak self] result in
            DispatchQueue.main.async {
                guard let self, self.socket===ws else{return}
                switch result {
                case .failure:
                    if ws.closeCode.rawValue==4001 {
                        self.stop("Сеанс завершён")
                        return
                    }
                    if ws.closeCode.rawValue==4004 { DeviceKey.clear(self.domainName); self.stop("Повторите привязку через /voice");return }
                    if ws.closeCode.rawValue==4005 { self.stop("Войдите в игру и завершите другие сеансы");return }
                    if ws.closeCode.rawValue==4006 {self.stop("Слишком много попыток. Подождите минуту.");return}
                    if ws.closeCode.rawValue==4007 {self.stop("Код уже использован. Получите новый через /voice.");return}
                    self.stop(ws.closeCode.rawValue==4003 ? "Код неверный или истёк. Получите новый через /voice.":"Нет связи. Проверьте адрес сервера.")
                    return
                case .success(.string(let text)):
                    guard let info=try? JSONDecoder().decode(Roster.self,from:Data(text.utf8)) else{self.stop("Ошибка сервера");return}
                    self.opus=info.codec=="opus1"
                    self.waiting=info.waiting ?? false
                    self.status=self.online ? (self.waiting ? "Вернитесь в Minecraft" : "В эфире · 32 блока") : "Запуск аудио…"
                    if let key=info.token {
                        DeviceKey.write(key,self.domainName)
                        UserDefaults.standard.set(info.name,forKey:"nick:"+self.domainName)
                    }
                    self.people=info.near.values.sorted()
                    self.panning=info.pan ?? [:]
                    for (key,node) in self.nodes {node.pan=max(-1,min(1,self.panning[key] ?? 0))}
                    for key in Array(self.nodes.keys) where info.near[key]==nil {
                        if let node=self.nodes.removeValue(forKey:key) {node.stop();self.engine.detach(node)}
                        self.pending[key]=nil
                    }
                    if self.name == nil {
                        self.name=info.name
                        // Start while the manual action is foregrounded. No frames leave
                        // the device until the server confirms the player is in-game.
                        self.startDirectAudio()
                        guard self.socket === ws else {return}
                    }
                case .success(.data(let bytes)): self.play(bytes)
                @unknown default: break
                }
                self.receive(ws)
            }
        }
    }
    private func startDirectAudio() {
        guard call != nil, !online else {return}
        let session=AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord,mode:.voiceChat,
                                    options:[.allowBluetooth,.defaultToSpeaker,.mixWithOthers])
            try session.setActive(true)
            directAudio=true
            interruption=NotificationCenter.default.addObserver(
                forName: AVAudioSession.interruptionNotification, object:session, queue:.main
            ) { [weak self] note in
                guard let self, self.directAudio,
                      (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue else {return}
                self.stop("Аудио прервано. Подключитесь снова.")
            }
            startEngine()
        } catch {
            stop("Аудио iOS \((error as NSError).code) · Откройте HypeVoice")
        }
    }

    private func startEngine() {
        guard let id=call, !online, !tapInstalled else{return}
        _ = engine.mainMixerNode
        let input=engine.inputNode
        do {
            try input.setVoiceProcessingEnabled(true)
            input.isVoiceProcessingAGCEnabled=true
        } catch {
            // Some external audio interfaces do not support Apple voice processing.
            NSLog("HypeVoice voice processing unavailable: %@",error.localizedDescription)
        }
        let format=input.outputFormat(forBus:0)
        guard format.sampleRate>=16000,format.channelCount>0 else{stop("Нет микрофона");return}
        guard let sessionCore=hv_create() else {stop("Ошибка аудиокодека");return}
        core=sessionCore
        let encoder=Encoder(rate:format.sampleRate)
        input.installTap(onBus:0,bufferSize:960,format:format) { [weak self] buffer,_ in
            encoder.consume(buffer) { frame in
                DispatchQueue.main.async {
                    guard let self,self.call==id,self.online,!self.waiting,!self.muted,self.sending<24,let ws=self.socket else{return}
                    guard let core=self.core else{return}
                    var packet=Data(count:640)
                    let n=frame.withUnsafeBytes { input in
                        packet.withUnsafeMutableBytes { out in
                            hv_send(core,input.bindMemory(to:UInt8.self).baseAddress,self.opus ? 1:0,out.bindMemory(to:UInt8.self).baseAddress)
                        }
                    }
                    guard n>0 else{return}
                    packet.count=Int(n)
                    self.sending+=1
                    ws.send(.data(packet)) { error in
                        DispatchQueue.main.async {
                            guard self.call==id else{return}
                            self.sending-=1
                            if error != nil {self.stop("Связь прервана")}
                        }
                    }
                }
            }
        }
        tapInstalled=true
        do {
            try engine.start()
            online=true
            finishBackgroundTask()
            status=waiting ? "Привязка активна · Вернитесь в Minecraft" : "В эфире · 32 блока"
        } catch {stop("Запуск аудио · \((error as NSError).code)")}
    }
    func play(_ packet:Data) {
        guard online,!silent,let core,packet.count<=677 else{return}
        var data=Data(count:677)
        let size=packet.withUnsafeBytes { input in
            data.withUnsafeMutableBytes { out in
                hv_receive(core,input.bindMemory(to:UInt8.self).baseAddress,Int32(packet.count),out.bindMemory(to:UInt8.self).baseAddress)
            }
        }
        guard size==677 else{return}
        guard online,!silent,data.count==677,let key=String(data:data[1..<37],encoding:.utf8),
              pending[key,default:0]<24,let buf=AVAudioPCMBuffer(pcmFormat:output,frameCapacity:320) else{return}
        if nodes[key]==nil {
            let node=AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node,to:engine.mainMixerNode,format:output)
            node.pan=max(-1,min(1,panning[key] ?? 0))
            nodes[key]=node
        }
        guard let node=nodes[key] else{return}
        buf.frameLength=320
        let gain=Float(data[0])/255/32768
        for i in 0..<320 {
            let j=37+i*2
            let sample=Int16(bitPattern:UInt16(data[j]) | UInt16(data[j+1])<<8)
            buf.floatChannelData![0][i]=Float(sample)*gain
        }
        pending[key,default:0]+=1
        // Device output latency (especially Bluetooth) must not consume the network buffer.
        node.scheduleBuffer(buf,completionCallbackType:.dataRendered) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self,self.nodes[key]===node else{return}
                self.pending[key,default:1]-=1
                if self.pending[key]==0 && node.isPlaying {node.pause()}
            }
        }
        if !node.isPlaying && pending[key,default:0]>=6 {node.play()}
    }
    func mute() { if online {muted.toggle()} }
    func leave() {stop("Отключено")}
    func stop(_ message:String) {
        call=nil
        finishBackgroundTask()
        socket?.cancel(with:.normalClosure,reason:nil)
        socket=nil
        activityWatch?.cancel()
        activityWatch=nil
        if let interruption {NotificationCenter.default.removeObserver(interruption)}
        interruption=nil
        if tapInstalled {engine.inputNode.removeTap(onBus:0);tapInstalled=false}
        engine.stop()
        if directAudio {
            try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)
            directAudio=false
        }
        nodes.removeAll()
        panning.removeAll()
        pending.removeAll()
        hv_destroy(core);core=nil;opus=false
        sending=0
        engine=AVAudioEngine()
        online=false
        busy=false
        muted=false
        silent=false
        name=nil
        people=[]
        status=message
    }
}

// Reduce the hardware sample rate to 16 kHz, keeping the fractional phase between taps.
final class Encoder {
    let rate:Double
    var phase=0.0
    var sum:Float=0
    var count:Float=0
    var frame=Data()
    init(rate:Double){self.rate=rate}
    func consume(_ input:AVAudioPCMBuffer,send:(Data)->Void) {
        guard let samples=input.floatChannelData?[0] else{return}
        for i in 0..<Int(input.frameLength) {
            sum+=samples[i]
            count+=1
            phase+=16000
            if phase>=rate {
                phase-=rate
                let value=UInt16(bitPattern:Int16(max(-32768,min(32767,sum/count*32767))))
                frame.append(UInt8(truncatingIfNeeded:value))
                frame.append(UInt8(value>>8))
                sum=0
                count=0
                if frame.count==640 {send(frame);frame=Data()}
            }
        }
    }
}

@available(iOS 17.0, *)
extension Voice {
    var panelState: GamePanel.ContentState {
        .init(message:busy ? status : (status == "Не подключено" || status == "Отключено" ? "Войдите на сервер Minecraft" : status),
              busy:busy, muted:muted, online:online)
    }

    @MainActor func togglePanel() async {
        let panels = Activity<GamePanel>.activities
        if !panels.isEmpty {
            if activityWatch != nil {leave()}
            for panel in panels { await panel.end(nil,dismissalPolicy:.immediate) }
            panelActive=false
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            panelError="Разрешите «Эфир активности» для HypeVoice в настройках iPhone."
            return
        }
        do {
            _ = try Activity<GamePanel>.request(attributes:GamePanel(),
                content:ActivityContent(state:panelState,staleDate:nil),pushType:nil)
            panelActive=true
            panelError=nil
        } catch { panelError="Не удалось показать панель. Проверьте настройки Live Activities." }
    }

    @MainActor func connectFromGame(direct:Bool) async throws {
        if busy { return }
        let host=UserDefaults.standard.string(forKey:"host") ?? "voice.hypego.dev"
        let key=DeviceKey.read(host)
        guard !key.isEmpty else {
            status="Откройте HypeVoice и привяжите игрока через /voice"
            throw GameError(message:status)
        }
        guard AVAudioSession.sharedInstance().recordPermission == .granted else {
            status="Разрешите микрофон в HypeVoice"
            throw GameError(message:status)
        }
        if direct {
            if Activity<GamePanel>.activities.isEmpty { await togglePanel() }
            guard let panel=Activity<GamePanel>.activities.first(where: { $0.activityState == .active || $0.activityState == .stale }) else {
                status="В HypeVoice нажмите «Показать игровую панель»"
                throw GameError(message:status)
            }
            guard !busy else {return}
            activityWatch=Task { @MainActor [weak self] in
                for await state in panel.activityStateUpdates {
                    guard !Task.isCancelled else {return}
                    if state == .ended || state == .dismissed {
                        if self?.directAudio == true {self?.stop("Игровая панель закрыта")}
                        return
                    }
                }
            }
        }
        join(host,"resume:"+key)
        let requestedCall=call
        // Keep the user-initiated action alive through the relay handshake and audio activation.
        for _ in 0..<260 {
            if call != requestedCall {throw GameError(message:status)}
            if online { return }
            if !busy { throw GameError(message:status) }
            try await Task.sleep(nanoseconds:100_000_000)
        }
        if call == requestedCall && !online { stop("Войдите на сервер Minecraft и повторите");throw GameError(message:status) }
    }
}

struct GameError: LocalizedError {
    let message:String
    var errorDescription:String? {message}
}
