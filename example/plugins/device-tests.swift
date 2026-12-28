/// Test hook for the SpotCheck device tests: launch arguments (-ss_email x) as options.
func e2eOptions() -> [String: String] {
  UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain).filter { $0.key.hasPrefix("ss_") }.mapValues { "\($0)" }
}
/// The same options as the launch link that the Android tests use.
func e2eLink() -> URL? {
  let options = e2eOptions()
  guard !options.isEmpty else { return nil }
  let query = options.map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")" }.joined(separator: "&")
  return URL(string: "sse2e:///?\(query)")
}

/// In a device test everything the app prints goes to Documents/ss_e2e.log, which the tests read.
func e2eCaptureLogs() {
  guard !e2eOptions().isEmpty else { return }
  RCTSetLogThreshold(.trace)
  RCTAddLogFunction { _, source, _, _, message in if source == .javaScript { print(message ?? "") } } // console.log lines
  let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("ss_e2e.log").path
  for stream in [stdout, stderr] { freopen(file, "a", stream); setvbuf(stream, nil, _IONBF, 0) }
}

/// The window's size and safe rows in points, for the tests that check where the card is drawn.
func e2eWriteWindow() {
  guard !e2eOptions().isEmpty else { return }
  DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
    guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.windows.first }).first else { return }
    let b = window.bounds, i = window.safeAreaInsets
    let text = "{\"width\":\(b.width),\"height\":\(b.height),\"top\":\(i.top),\"bottom\":\(b.height - i.bottom)}"
    try? text.write(to: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("ss_e2e_window.json"), atomically: true, encoding: .utf8)
  }
}

/// React Native's requests use a session of their own, which needs the offline switch in its configuration.
func e2eInstallOffline() {
  guard !e2eOptions().isEmpty else { return }
  RCTSetCustomNSURLSessionConfigurationProvider {
    let configuration = URLSessionConfiguration.default
    configuration.httpShouldSetCookies = true
    configuration.httpCookieAcceptPolicy = .always
    configuration.httpCookieStorage = .shared
    configuration.protocolClasses = [E2EOffline.self] + (configuration.protocolClasses ?? [])
    return configuration
  }
}

/// Offline for the native requests while Documents/ss_e2e_offline exists: a simulator shares the Mac's network.
final class E2EOffline: URLProtocol {
  override class func canInit(with request: URLRequest) -> Bool {
    FileManager.default.fileExists(atPath: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("ss_e2e_offline").path)
  }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)) }
  override func stopLoading() {}
}
