import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app/app.dart';
import 'core/config/app_settings_controller.dart';
import 'core/offline/offline_sync_service.dart';
import 'modules/nursery_map/nursery_layout_controller.dart';
import 'modules/smart_camera/services/web_camera_registrant.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ensureWebCameraPluginRegistered();
  await Future.wait([
    initializeDateFormatting('es', null),
    AppSettingsController.instance.init(),
    NurseryLayoutController.instance.init(),
  ]);
  await OfflineSyncService.instance.init();
  runApp(const AgroVisionApp());
}
