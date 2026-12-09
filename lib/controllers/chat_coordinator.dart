import 'package:flutter/foundation.dart';

import '../models/models.dart';

/// Penghubung layar Riwayat <-> Chat.
/// Singleton kecil supaya pemilihan sesi bisa mengirim sinyal ke ChatScreen.
class ChatCoordinator extends ChangeNotifier {
  static final ChatCoordinator instance = ChatCoordinator();

  Session? active;
  int rev = 0;

  void open(Session s) {
    active = s;
    rev++;
    notifyListeners();
  }

  void fresh() {
    active = null;
    rev++;
    notifyListeners();
  }
}
