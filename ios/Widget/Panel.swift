import ActivityKit
import AppIntents
import WidgetKit
import SwiftUI

@main
struct VoiceWidgets: WidgetBundle {
    var body: some Widget {
        VoiceActivity()
        if #available(iOS 18.0, *) { VoiceControl() }
    }
}

@available(iOS 18.0, *)
struct VoiceControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind:"com.hypego.voicechat.connect") {
            ControlWidgetButton(action:ConnectVoice()) {
                Label("Подключиться",systemImage:"waveform.circle.fill")
            }.tint(.blue)
        }
        .displayName("HypeVoice")
        .description("Подключиться к игровому чату с сохранённой привязкой.")
    }
}

struct Actions: View {
    let state: GamePanel.ContentState
    var body: some View {
        HStack(spacing:10) {
            if state.busy {
                if state.online {
                    Button(intent:MuteVoice()) {
                        Label(state.muted ? "Включить" : "Микрофон",systemImage:state.muted ? "mic.slash.fill":"mic.fill")
                            .frame(maxWidth:.infinity)
                    }.tint(state.muted ? .orange:.blue)
                }
                Button(intent:LeaveVoice()) {
                    Label("Выйти",systemImage:"phone.down.fill").frame(maxWidth:.infinity)
                }.tint(.red)
            } else if #available(iOS 18.0, *) {
                Button(intent:ConnectVoice()) {
                    Label("Подключиться",systemImage:"waveform").frame(maxWidth:.infinity)
                }.tint(.blue)
            } else {
                Button(intent:ConnectInApp()) {
                    Label("Подключиться в приложении",systemImage:"waveform").frame(maxWidth:.infinity)
                }.tint(.blue)
            }
        }.buttonStyle(.borderedProminent).controlSize(.regular).font(.subheadline.bold())
    }
}

struct VoiceActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for:GamePanel.self) { context in
            VStack(alignment:.leading,spacing:10) {
                Label("HypeVoice",systemImage:"waveform").font(.headline)
                Text(context.state.message).font(.subheadline).foregroundStyle(.secondary)
                Actions(state:context.state)
            }.padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("HypeVoice",systemImage:"waveform").font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(.cyan)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Image(systemName:context.state.online ? "checkmark.circle.fill":"gamecontroller.fill")
                        .foregroundStyle(context.state.online ? .green:.gray)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing:9) {
                        Text(context.state.message).font(.footnote).lineLimit(2)
                        Actions(state:context.state)
                    }.padding(.horizontal,4)
                }
            } compactLeading: {
                Image(systemName:"waveform").foregroundStyle(.cyan)
            } compactTrailing: {
                Image(systemName:context.state.online ? (context.state.muted ? "mic.slash.fill":"mic.fill"):"gamecontroller.fill")
                    .foregroundStyle(context.state.online ? .green:.cyan)
            } minimal: {
                Image(systemName:"waveform").foregroundStyle(.cyan)
            }
        }
    }
}
