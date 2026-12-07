import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
    private let channelName = "com.onmatics/privacy"

    // Fail closed until Dart reports the real state.
    private var lockEnabled = true
    private var shieldView: UIView?

    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        GeneratedPluginRegistrant.register(with: self)

        if let registrar = self.registrar(forPlugin: "OnmaticsPrivacy") {
            let channel = FlutterMethodChannel(
                name: channelName,
                binaryMessenger: registrar.messenger()
            )
            channel.setMethodCallHandler { [weak self] call, result in
                switch call.method {
                case "configure":
                    let args = call.arguments as? [String: Any]
                    self?.lockEnabled = (args?["lockEnabled"] as? Bool) ?? true
                    result(nil)
                case "excludeFromBackup":
                    guard let args = call.arguments as? [String: Any],
                          let path = args["path"] as? String else {
                        result(FlutterError(code: "bad_args", message: "Missing path", details: nil))
                        return
                    }
                    var url = URL(fileURLWithPath: path)
                    do {
                        var values = URLResourceValues()
                        values.isExcludedFromBackup = true
                        try url.setResourceValues(values)
                        result(nil)
                    } catch {
                        result(FlutterError(code: "exclude_failed", message: "Could not exclude path from backup", details: nil))
                    }
                default:
                    result(FlutterMethodNotImplemented)
                }
            }
        }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appWillResignActive),
            name: UIApplication.willResignActiveNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appDidBecomeActive),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )

        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }

    // Cover the UI before iOS takes the app-switcher snapshot.
    @objc private func appWillResignActive() {
        guard lockEnabled, shieldView == nil, let window = activeWindow() else { return }
        let cover = UIView(frame: window.bounds)
        cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        cover.backgroundColor = UIColor.systemBackground

        let icon = UIImageView(image: UIImage(systemName: "lock.fill"))
        icon.tintColor = UIColor.secondaryLabel
        icon.contentMode = .scaleAspectFit
        icon.frame = CGRect(x: 0, y: 0, width: 56, height: 56)
        icon.center = CGPoint(x: cover.bounds.midX, y: cover.bounds.midY)
        icon.autoresizingMask = [.flexibleTopMargin, .flexibleBottomMargin, .flexibleLeftMargin, .flexibleRightMargin]
        cover.addSubview(icon)

        window.addSubview(cover)
        shieldView = cover
    }

    @objc private func appDidBecomeActive() {
        shieldView?.removeFromSuperview()
        shieldView = nil
    }

    private func activeWindow() -> UIWindow? {
        return UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
    }
}
