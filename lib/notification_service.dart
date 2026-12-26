import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const int _notificationId = 1001;
  static const String _channelId = 'study_timer_channel';
  static const String _channelName = '학습 타이머';

  Future<void> init() async {
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);

    await _plugin.initialize(settings: initSettings);

    _plugin
        .resolvePlatformSpecificImplementation;
            AndroidFlutterLocalNotificationsPlugin()
        .requestNotificationsPermission();
  }

  /// [elapsedSeconds]는 지금까지 경과된 시간(초)이다.
  Future<void> showRunning({
    required String title,
    required int elapsedSeconds,
  }) async {
    final formattedTime = _formatDuration(elapsedSeconds);

    final androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: '학습 타이머가 실행 중일 때 표시되는 알림',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      ongoing: true,
      autoCancel: false,
      onlyAlertOnce: true,
      icon: '@mipmap/ic_launcher',
      styleInformation: BigTextStyleInformation(
        formattedTime,
        contentTitle: '$title 진행 중',
        htmlFormatBigText: false,
      ),
    );

    final details = NotificationDetails(android: androidDetails);

    await _plugin.show(
      id: _notificationId,
      title: '$title 진행 중',
      body: formattedTime,
      notificationDetails: details,
    );
  }

  String _formatDuration(int totalSeconds) {
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  Future<void> cancel() async {
    await _plugin.cancel(id: _notificationId);
  }
}