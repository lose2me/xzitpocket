import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    if let url = connectionOptions.urlContexts.first?.url {
      _ = ScheduleServices.shared.handle(url)
    }
    if let target = connectionOptions.notificationResponse?.notification.request.content.userInfo[
      "target"] as? String
    {
      ScheduleServices.shared.open(target)
    }
  }

  override func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) {
    if let url = contexts.first?.url, ScheduleServices.shared.handle(url) { return }
    super.scene(scene, openURLContexts: contexts)
  }
}
