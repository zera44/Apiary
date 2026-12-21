import 'dart:async';
import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

/// Чи живий зараз застосунок (його головний рушій) у цьому процесі.
///
/// На Android фонові завдання (Workmanager) працюють у тому самому процесі й
/// ділять із застосунком одне з'єднання з базою. Поки застосунок відкритий, ті
/// самі завдання робить він сам (синхронізація, резервна копія, черга
/// ШІ-помічника, відповіді розробника), тож фонові пропускають свій запуск:
/// інакше зупинене системою посеред запису фонове завдання заблокувало б базу
/// застосунку (див. `AppDatabase.openDefault`).
///
/// Перевірка - живою відповіддю, а не лише іменем: ім'я лишається й після
/// того, як рушій застосунку закрито, а відповісти вже нікому.
abstract final class AppAlive {
  static const _name = 'vulyk.app.alive';
  static ReceivePort? _port;

  /// Застосунок запущено: відповідати на перевірки.
  static void register() {
    _port?.close();
    final port = ReceivePort();
    _port = port;
    IsolateNameServer.removePortNameMapping(_name);
    IsolateNameServer.registerPortWithName(port.sendPort, _name);
    port.listen((msg) {
      if (msg is SendPort) msg.send(true);
    });
  }

  /// Для тестів: застосунок «закрито».
  static void unregister() {
    IsolateNameServer.removePortNameMapping(_name);
    _port?.close();
    _port = null;
  }

  /// Чи відповідає застосунок за [wait].
  static Future<bool> ping({Duration wait = const Duration(seconds: 2)}) async {
    final app = IsolateNameServer.lookupPortByName(_name);
    if (app == null) return false;
    final reply = ReceivePort();
    try {
      app.send(reply.sendPort);
      return await reply.first.timeout(wait) == true;
    } catch (_) {
      return false;
    } finally {
      reply.close();
    }
  }
}
