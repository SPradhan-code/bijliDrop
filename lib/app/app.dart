import 'package:material_ui/material_ui.dart';

import '../domain/pairing.dart';
import 'theme.dart';

/// Root widget for BijliDrop with system/light/dark theme switching.
class BijliDropApp extends StatefulWidget {
  const BijliDropApp({super.key});

  @override
  State<BijliDropApp> createState() => _BijliDropAppState();
}

class _BijliDropAppState extends State<BijliDropApp> {
  ThemeMode _themeMode = ThemeMode.system;

  void _cycleThemeMode() {
    setState(() {
      _themeMode = switch (_themeMode) {
        ThemeMode.system => ThemeMode.light,
        ThemeMode.light => ThemeMode.dark,
        ThemeMode.dark => ThemeMode.system,
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BijliDrop',
      debugShowCheckedModeBanner: false,
      theme: BijliTheme.light(),
      darkTheme: BijliTheme.dark(),
      themeMode: _themeMode,
      home: _HomeShell(
        themeMode: _themeMode,
        onToggleTheme: _cycleThemeMode,
      ),
    );
  }
}

class _HomeShell extends StatefulWidget {
  const _HomeShell({
    required this.themeMode,
    required this.onToggleTheme,
  });

  final ThemeMode themeMode;
  final VoidCallback onToggleTheme;

  @override
  State<_HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<_HomeShell> {
  final PairingCodeGenerator _codeGenerator = PairingCodeGenerator();
  late String _pairingCode;
  late DateTime _expiresAt;

  @override
  void initState() {
    super.initState();
    _regenerateCode();
  }

  void _regenerateCode() {
    setState(() {
      _pairingCode = _codeGenerator.generate();
      _expiresAt = DateTime.now().add(PairingSession.defaultTtl);
    });
  }

  IconData _themeIcon() {
    return switch (widget.themeMode) {
      ThemeMode.system => Icons.brightness_auto,
      ThemeMode.light => Icons.light_mode,
      ThemeMode.dark => Icons.dark_mode,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spacedCode = '${_pairingCode.substring(0, 3)} ${_pairingCode.substring(3)}';
    final expiryText =
        '${_expiresAt.hour.toString().padLeft(2, '0')}:${_expiresAt.minute.toString().padLeft(2, '0')}';

    return Scaffold(
      appBar: AppBar(
        title: const Text('BijliDrop'),
        actions: [
          IconButton(
            key: const Key('theme_toggle_button'),
            tooltip: 'Switch theme (${widget.themeMode.name})',
            onPressed: widget.onToggleTheme,
            icon: Icon(_themeIcon()),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        Text(
                          'Pairing code',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        SelectableText(
                          spacedCode,
                          key: const Key('pairing_code_text'),
                          style: theme.textTheme.displaySmall?.copyWith(
                            letterSpacing: 4,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Expires at $expiryText • E2E encrypted (X25519 + ChaCha20-Poly1305)',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 16),
                        FilledButton.tonalIcon(
                          key: const Key('regenerate_code_button'),
                          onPressed: _regenerateCode,
                          icon: const Icon(Icons.refresh),
                          label: const Text('New code'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'A pairing code authenticates the session; nearby transfers require a supported local wireless medium (Wi-Fi LAN, hotspot, or platform direct link).',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
