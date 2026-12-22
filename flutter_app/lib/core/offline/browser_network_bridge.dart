import 'browser_network_stub.dart'
    if (dart.library.js_interop) 'browser_network_web.dart';

abstract class BrowserNetworkBridge {
  static BrowserNetworkBridge get instance => createBrowserNetworkBridge();

  bool get isBrowserOnline;
  void listenConnectivityChanges(void Function(bool online) onChanged);
}
