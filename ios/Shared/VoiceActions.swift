import ActivityKit
import AppIntents
import Foundation

@available(iOS 17.0, *)
struct GamePanel: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var message: String
        var busy: Bool
        var muted: Bool
        var online: Bool
    }
}

@available(iOS 18.0, *)
struct ConnectVoice: AudioRecordingIntent, LiveActivityIntent {
    static var title: LocalizedStringResource = "Подключиться к HypeVoice"
    static var openAppWhenRun = false
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @MainActor func perform() async throws -> some IntentResult {
        #if !VOICE_WIDGET
        let voice = Voice.shared
        try await voice.connectFromGame(direct:true)
        #endif
        return .result()
    }
}

@available(iOS 17.0, *)
struct LeaveVoice: LiveActivityIntent {
    static var title: LocalizedStringResource = "Выйти из эфира"
    @MainActor func perform() async throws -> some IntentResult {
        #if !VOICE_WIDGET
        Voice.shared.leave()
        #endif
        return .result()
    }
}

@available(iOS 17.0, *)
struct MuteVoice: LiveActivityIntent {
    static var title: LocalizedStringResource = "Переключить микрофон"
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    @MainActor func perform() async throws -> some IntentResult {
        #if !VOICE_WIDGET
        Voice.shared.mute()
        #endif
        return .result()
    }
}

@available(iOS 17.0, *)
struct ConnectInApp: LiveActivityIntent {
    static var title: LocalizedStringResource = "Подключиться в HypeVoice"
    static var openAppWhenRun = true
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    @MainActor func perform() async throws -> some IntentResult {
        #if !VOICE_WIDGET
        try await Voice.shared.connectFromGame(direct:false)
        #endif
        return .result()
    }
}
