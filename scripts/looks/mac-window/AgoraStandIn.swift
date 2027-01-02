import Foundation
// The voice library has no Mac build: same names, no sound.
final class AgoraRtcEngineConfig { var appId: String?; enum P { case communication }; enum S { case chatRoom }; var channelProfile = P.communication; var audioScenario = S.chatRoom }
final class AgoraRtcChannelMediaOptions { enum R { case broadcaster }; var clientRoleType = R.broadcaster; var publishMicrophoneTrack = false; var autoSubscribeAudio = false }
struct AgoraUserInfo { var userAccount: String? }
struct AgoraRtcAudioVolumeInfo { var uid: UInt = 0; var volume: UInt = 0 }
enum AgoraUserOfflineReason { case quit }
enum AgoraAudioRemoteState { case stopped }
enum AgoraAudioRemoteReason { case remoteMuted, remoteUnmuted, other }
protocol AgoraRtcEngineDelegate: AnyObject {}
final class AgoraRtcEngineKit {
    enum Profile { case speechStandard }
    static func sharedEngine(with: AgoraRtcEngineConfig, delegate: AgoraRtcEngineDelegate?) -> AgoraRtcEngineKit { AgoraRtcEngineKit() }
    static func destroy() {}
    @discardableResult func disableVideo() -> Int32 { 0 }
    @discardableResult func enableAudio() -> Int32 { 0 }
    @discardableResult func setAudioProfile(_ p: Profile) -> Int32 { 0 }
    @discardableResult func setDefaultAudioRouteToSpeakerphone(_ on: Bool) -> Int32 { 0 }
    @discardableResult func enableAudioVolumeIndication(_ i: Int, smooth: Int, reportVad: Bool) -> Int32 { 0 }
    @discardableResult func muteLocalAudioStream(_ m: Bool) -> Int32 { 0 }
    @discardableResult func muteRemoteAudioStream(_ u: UInt, mute: Bool) -> Int32 { 0 }
    func joinChannel(byToken: String?, channelId: String, userAccount: String, mediaOptions: AgoraRtcChannelMediaOptions) -> Int32 { -1 }
    @discardableResult func leaveChannel(_ done: (() -> Void)?) -> Int32 { 0 }
    func renewToken(_ t: String) -> Int32 { 0 }
    func getUserInfo(byUid: UInt, withError: UnsafeMutableRawPointer?) -> AgoraUserInfo? { nil }
}
