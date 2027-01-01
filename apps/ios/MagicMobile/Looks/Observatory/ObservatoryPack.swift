import SwiftUI

/// The draft's 3D boosters in this world (LookPackStage).
struct ObservatoryPackStage: View {
    let model: LookPackStageModel
    let size: CGSize
    let top: CGFloat

    var body: some View { LookPlainPackStage(model: model, size: size, top: top) }
}
