import SceneKit
import SwiftUI

/// A 3D scene with nothing behind it. SwiftUI's own SceneView always paints a white square.
struct ClearScene {
    let scene: SCNScene
    let camera: SCNNode

    private func make() -> SCNView {
        let view = SCNView()
        view.scene = scene
        view.pointOfView = camera
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.allowsCameraControl = false
        #if canImport(UIKit)
        view.isOpaque = false
        view.isUserInteractionEnabled = false
        #endif
        return view
    }
    private func update(_ view: SCNView) {
        if view.scene !== scene { view.scene = scene }
        if view.pointOfView !== camera { view.pointOfView = camera }
    }
}

#if canImport(UIKit)
extension ClearScene: UIViewRepresentable {
    func makeUIView(context: Context) -> SCNView { make() }
    func updateUIView(_ view: SCNView, context: Context) { update(view) }
}
#else
extension ClearScene: NSViewRepresentable {
    func makeNSView(context: Context) -> SCNView { make() }
    func updateNSView(_ view: SCNView, context: Context) { update(view) }
}
#endif
