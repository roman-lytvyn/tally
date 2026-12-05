import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {

}

/// On its side an iPhone keeps equal margins left and right, although the
/// notch or Dynamic Island is on one side only. This narrows the safe area
/// Flutter is given: the free side keeps just clear of the rounded corners.
class MainViewController: FlutterViewController {
  /// The margin left on the side without a cutout.
  private static let freeSide: CGFloat = 8

  /// How much the margin on the cutout side is narrowed; it still clears it.
  private static let cutoutSideTrim: CGFloat = 8

  override func viewDidLoad() {
    super.viewDidLoad()
    UIDevice.current.beginGeneratingDeviceOrientationNotifications()
    NotificationCenter.default.addObserver(
      self, selector: #selector(deviceTurned), name: UIDevice.orientationDidChangeNotification, object: nil)
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    fitSideMargins()
  }

  override func viewSafeAreaInsetsDidChange() {
    super.viewSafeAreaInsetsDidChange()
    fitSideMargins()
  }

  /// Turning from one landscape to the other changes neither the size nor the
  /// system margins, so it is looked at once the interface has turned.
  @objc private func deviceTurned() {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.fitSideMargins() }
  }

  private func fitSideMargins() {
    guard let window = view.window, let scene = window.windowScene else { return }
    let system = window.safeAreaInsets
    let free = { (margin: CGFloat) in -max(margin - Self.freeSide, 0) }
    let cutout = { (margin: CGFloat) in -min(margin, Self.cutoutSideTrim) }
    var change = UIEdgeInsets.zero
    switch scene.interfaceOrientation {
    case .landscapeRight:  // the top of the phone is on the left
      change.left = cutout(system.left)
      change.right = free(system.right)
    case .landscapeLeft:
      change.left = free(system.left)
      change.right = cutout(system.right)
    default:
      break
    }
    if additionalSafeAreaInsets != change { additionalSafeAreaInsets = change }
  }
}
