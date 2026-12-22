import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'browser_network_bridge.dart';

BrowserNetworkBridge createBrowserNetworkBridge() => _WebBrowserBridge();

class _WebBrowserBridge implements BrowserNetworkBridge {
  @override
  bool get isBrowserOnline => web.window.navigator.onLine;

  @override
  void listenConnectivityChanges(void Function(bool online) onChanged) {
    web.window.addEventListener(
      'online',
      ((web.Event _) => onChanged(true)).toJS,
    );
    web.window.addEventListener(
      'offline',
      ((web.Event _) => onChanged(false)).toJS,
    );
  }
}
