import 'dart:io';

/// Temporary debug channel (removed after verification).
void mdblog(String line) {
  try {
    File('/sdcard/Android/data/com.example.nexthub/files/mdbdbg.log')
        .writeAsStringSync('$line\n', mode: FileMode.append);
  } catch (_) {}
}

void nexLog(String message) {
  try {
    File('/sdcard/Android/data/com.example.nexthub/files/nexmini.log')
        .writeAsStringSync(
          '${DateTime.now().toIso8601String()} $message\n',
          mode: FileMode.append,
        );
  } catch (_) {}
}
