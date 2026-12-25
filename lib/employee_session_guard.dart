/// A native biometric prompt, file chooser or notification permission prompt
/// can temporarily pause the Flutter activity. Such an app-initiated system
/// dialog must not sign the employee out or abandon the selected upload.
/// All other hidden/paused transitions lock the UI.
class EmployeeSystemDialogGuard {
  static int _dialogs = 0;
  static bool get active => _dialogs > 0;

  static Future<T> run<T>(Future<T> Function() action) async {
    _dialogs++;
    try {
      return await action();
    } finally {
      _dialogs--;
    }
  }
}
