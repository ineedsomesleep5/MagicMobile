import SwiftUI
import UIKit
// Only in this copy: walks the tour by itself in a phone-sized Mac window and writes a picture of every step.
@MainActor enum MacTour {
    static let env = ProcessInfo.processInfo.environment
    static var out: String { env["MAC_OUT"] ?? NSTemporaryDirectory() }
    static var size: CGSize { let p = (env["MAC_SIZE"] ?? "440x956").split(separator: "x").compactMap { Double($0) }; return CGSize(width: p[0], height: p[1]) }
    /// `MAC_INSETS=20,0`: the top and bottom of a phone without a notch.
    static var insets: UIEdgeInsets {
        if let own = env["MAC_INSETS"]?.split(separator: ",").compactMap({ Double($0) }), own.count == 2 { return UIEdgeInsets(top: own[0], left: 0, bottom: own[1], right: 0) }
        return size.width > size.height ? UIEdgeInsets(top: 0, left: 62, bottom: 21, right: 62) : UIEdgeInsets(top: 62, left: 0, bottom: 34, right: 0)
    }
    static func log(_ s: String) { FileHandle.standardError.write(Data((s + "\n").utf8)) }
    static func start() {
        guard env["MAC_OUT"] != nil else { return }
        NotificationCenter.default.addObserver(forName: UIScene.willConnectNotification, object: nil, queue: .main) { note in
            guard let scene = note.object as? UIWindowScene else { return }
            MainActor.assumeIsolated {
                scene.sizeRestrictions?.minimumSize = size; scene.sizeRestrictions?.maximumSize = size
                scene.titlebar?.titleVisibility = .hidden; scene.titlebar?.toolbar = nil
            }
        }
        Task { @MainActor in
            for _ in 0..<400 where window == nil { try? await Task.sleep(for: .milliseconds(5)) }
            fit()
            try? await Task.sleep(for: .seconds(1.5))
            let waits = (env["MAC_WAITS"] ?? "").split(separator: ",").compactMap { Double($0) }, names = (env["MAC_NAMES"] ?? "").split(separator: ",").map(String.init)
            for index in names.indices {
                if index > 0 { NotificationCenter.default.post(name: LookTourSignal.local, object: nil) }
                fit()
                let wait = index < waits.count ? waits[index] : 3
                // A burst for what moves: MAC_BURST=8 pictures over the wait.
                if let burst = env["MAC_BURST"].flatMap(Int.init), burst > 1 {
                    for n in 0..<burst { try? await Task.sleep(for: .seconds(wait / Double(burst))); shoot("\(names[index])-\(n)") }
                } else { try? await Task.sleep(for: .seconds(wait)); shoot(names[index]) }
            }
            exit(0)
        }
    }
    static var window: UIWindow? { UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first { !$0.isHidden && $0.rootViewController != nil } }
    static func fit() {
        guard let root = window?.rootViewController else { return }
        let have = window!.safeAreaInsets
        func set(_ c: UIViewController) { c.additionalSafeAreaInsets = UIEdgeInsets(top: max(0, insets.top - have.top), left: insets.left, bottom: insets.bottom, right: insets.right) }
        set(root)
    }
    static func shoot(_ name: String) {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first, let first = window else { return log("no window for \(name)") }
        let format = UIGraphicsImageRendererFormat(); format.scale = CGFloat(Double(env["MAC_SCALE"] ?? "1.5") ?? 1.5); format.opaque = true
        let image = UIGraphicsImageRenderer(bounds: first.bounds, format: format).image { _ in
            for w in scene.windows where !w.isHidden {
                w.drawHierarchy(in: w.bounds, afterScreenUpdates: true)
            }
        }
        try? image.jpegData(compressionQuality: 0.86)?.write(to: URL(fileURLWithPath: out + "/" + name + ".jpg"))
        log("\(name) \(first.bounds.size) frame \(first.frame) root \(first.rootViewController?.view.frame ?? .zero) inset \(first.safeAreaInsets.top)/\(first.rootViewController?.view.safeAreaInsets.top ?? -1)")
    }
}
