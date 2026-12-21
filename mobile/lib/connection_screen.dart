import 'dart:async';

import 'package:material_ui/material_ui.dart';

class ConnectionScreen extends StatefulWidget {
  const ConnectionScreen({super.key, required this.check});
  final Future<bool> Function() check;

  @override
  State<ConnectionScreen> createState() => _ConnectionScreenState();
}

class _ConnectionScreenState extends State<ConnectionScreen> {
  bool? ready;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    bool result;
    try {
      result = await widget.check().timeout(const Duration(seconds: 10));
    } on Exception {
      result = false;
    }
    if (mounted) setState(() => ready = result);
  }

  void _retry() {
    if (ready != false) return;
    setState(() => ready = null);
    _run();
  }

  @override
  Widget build(BuildContext context) {
    final (message, icon, accent) = switch (ready) {
      null => (
        'Bağlantı kontrol ediliyor…',
        Icons.sync_rounded,
        const Color(0xff1752a3),
      ),
      true => (
        'Bağlantı hazır',
        Icons.check_circle_outline_rounded,
        const Color(0xff006753),
      ),
      false => (
        'Bağlantı doğrulanamadı',
        Icons.cloud_off_outlined,
        const Color(0xffa73316),
      ),
    };
    return Scaffold(
      backgroundColor: const Color(0xfff5f7fa),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Araç Karnesi',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                    color: Color(0xff43536b),
                  ),
                ),
                const SizedBox(height: 32),
                CircleAvatar(
                  radius: 42,
                  backgroundColor: accent.withValues(alpha: .09),
                  child: Icon(icon, color: accent, size: 44),
                ),
                const SizedBox(height: 24),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Color(0xff14263c),
                    ),
                  ),
                ),
                if (ready == false) ...[
                  const SizedBox(height: 28),
                  FilledButton.icon(
                    style:
                        FilledButton.styleFrom(
                          backgroundColor: const Color(0xff153e63),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(176, 52),
                        ).copyWith(
                          side: WidgetStateProperty.resolveWith(
                            (states) => states.contains(WidgetState.focused)
                                ? const BorderSide(
                                    color: Color(0xffefb340),
                                    width: 4,
                                  )
                                : BorderSide.none,
                          ),
                        ),
                    onPressed: _retry,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Tekrar dene'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
