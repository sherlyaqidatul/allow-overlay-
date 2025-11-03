// import 'dart:async';
// import 'package:flutter_background_service/flutter_background_service.dart';
// import 'package:flutter_overlay_window/flutter_overlay_window.dart';

// Future<void> initializeService() async {
//   final service = FlutterBackgroundService();

//   await service.configure(
//     androidConfiguration: AndroidConfiguration(
//       onStart: onStart,
//       isForegroundMode: true,
//       autoStart: true,
//     ),
//     iosConfiguration: IosConfiguration(),
//   );

//   await service.startService();
// }

// @pragma('vm:entry-point')
// void onStart(ServiceInstance service) {
//   print('Background Service started');

//   FlutterOverlayWindow.overlayListener.listen((data) async {
//     print('Data dari overlay: $data');

//     if (data is Map && data['action'] == 'close_now') {
//       await _closeTargetApp();
//     } else if (data is Map && data['action'] == 'snooze') {
//       final minutes = data['minutes'] ?? 5;
//       Future.delayed(Duration(minutes: minutes), () async {
//         await _closeTargetApp();
//       });
//     }
//   });

//   service.on('custom-event').listen((event) {
//     print('Event dari UI utama: $event');
//   });
// }

// Future<void> _closeTargetApp() async {
//   print('Menutup aplikasi target...');
// }
