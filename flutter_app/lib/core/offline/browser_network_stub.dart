import 'browser_network_bridge.dart';

BrowserNetworkBridge createBrowserNetworkBridge() => _StubBrowserBridge();

class _StubBrowserBridge implements BrowserNetworkBridge {
  @override
  bool get isBrowserOnline => true;

  @override
  void listenConnectivityChanges(void Function(bool online) onChanged) {}
}
