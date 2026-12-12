import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../theme/app_palette.dart';
import '../theme/theme.dart';
import 'remote_action_focus.dart';
import 'tv_focus_engine.dart';

const List<String> _letterRows = <String>[
  '1234567890',
  'qwertyuiop',
  "asdfghjkl'",
  'zxcvbnm,.-',
];

const List<String> _symbolRows = <String>[
  '!@#\$%^&*()',
  '+=/\\|~`°£€',
  ':;"?<>[]{}',
  'éèáàöüñçåø',
];

/// Presents the sheet. While [open], only the sheet's keys are walkable;
/// Back is handled by [onDone] so the remote's Back closes the sheet
/// exactly like the Done key.
class BpKeyboardSheet extends StatefulWidget {
  const BpKeyboardSheet({
    super.key,
    required this.open,
    required this.onChar,
    required this.onBackspace,
    required this.onClear,
    required this.onDone,
  });

  final bool open;
  final ValueChanged<String> onChar;
  final VoidCallback onBackspace;
  final VoidCallback onClear;
  final VoidCallback onDone;

  @override
  State<BpKeyboardSheet> createState() => _BpKeyboardSheetState();
}

class _BpKeyboardSheetState extends State<BpKeyboardSheet> {
  final FocusNode _firstKeyNode = FocusNode();
  bool _symbols = false;

  /// data-bp-dialog identity: every key of this sheet shares it so the
  /// engine narrows the focus pool to the keyboard while it is open.
  static const Object _sheetId = 'bp-keyboard';

  @override
  void dispose() {
    if (TvFocusEngine.instance.activeSheet == _sheetId) {
      TvFocusEngine.instance.activeSheet = null;
    }
    _firstKeyNode.dispose();
    super.dispose();
  }

  // Land the ring on the first key when the sheet opens, and hand Back to
  // onDone so the remote's Back closes the sheet exactly like Done. Both
  // are registered together so a sheet that opens always has a way out.
  @override
  void initState() {
    super.initState();
    // App-level host mounts the sheet only while a request is open.
    if (widget.open) {
      TvFocusEngine.instance.activeSheet = _sheetId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _firstKeyNode.requestFocus();
          // One frame later the key's target is registered: adopt it so
          // the engine drives the grid even if the focus request lost.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _firstKeyNode.requestFocus();
            TvFocusEngine.instance.adoptNode(_firstKeyNode);
          });
        }
      });
    }
  }

  @override
  void didUpdateWidget(BpKeyboardSheet old) {
    super.didUpdateWidget(old);
    if (widget.open && !old.open) {
      _symbols = false;
      TvFocusEngine.instance.activeSheet = _sheetId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _firstKeyNode.requestFocus();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _firstKeyNode.requestFocus();
            TvFocusEngine.instance.adoptNode(_firstKeyNode);
          });
        }
      });
    } else if (!widget.open && old.open) {
      TvFocusEngine.instance.activeSheet = null;
    }
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey.keyLabel == 'Back') {
      widget.onDone();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _key({
    required String label,
    required VoidCallback onTap,
    required double s,
    int wide = 1,
    Widget? icon,
    FocusNode? focusNode,
    bool autofocus = false,
  }) {
    final palette = appPaletteNotifier.value;
    final h = (MediaQuery.sizeOf(context).height * .054).clamp(44.0, 64.0);
    return BouncyButton(
      onTap: onTap,
      focusNode: focusNode,
      autofocus: autofocus,
      sheet: _sheetId,
      child: Container(
        height: h,
        constraints: BoxConstraints(minWidth: 44 * s),
        alignment: Alignment.center,
        padding: EdgeInsets.symmetric(horizontal: 10 * s),
        decoration: BoxDecoration(
          color: palette.elevated,
          borderRadius: BorderRadius.circular(8 * s),
          border: Border.all(color: palette.edge),
        ),
        child: DefaultTextStyle(
          style: TextStyle(
            fontSize: (MediaQuery.sizeOf(context).height * .0215).clamp(
              14.0,
              25.0,
            ),
            fontWeight: FontWeight.w600,
            color: palette.ink,
          ),
          child: icon ?? Text(label),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = MediaQuery.sizeOf(context).width / 1600;
    final palette = appPaletteNotifier.value;
    final rows = _symbols ? _symbolRows : _letterRows;
    return IgnorePointer(
      ignoring: !widget.open,
      child: ClipRect(
        child: AnimatedSlide(
          offset: widget.open ? Offset.zero : const Offset(0, 1.15),
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          child: Focus(
            onKeyEvent: (node, event) => _handleKey(node, event),
            child: Container(
              padding: EdgeInsets.fromLTRB(72 * s, 16 * s, 72 * s, 52 * s),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    palette.canvas.withValues(alpha: 0),
                    palette.canvas.withValues(alpha: .96),
                    palette.canvas,
                  ],
                  stops: const [0, .62, 1],
                ),
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final row in rows)
                      Padding(
                        padding: EdgeInsets.only(bottom: 6 * s),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          physics: const NeverScrollableScrollPhysics(),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final (ri, c) in row.split('').indexed)
                                Padding(
                                  padding: EdgeInsets.only(right: 6 * s),
                                  child: _key(
                                    label: c,
                                    s: s,
                                    onTap: () => widget.onChar(c),
                                    focusNode: ri == 0 && identical(rows.first, row)
                                        ? _firstKeyNode
                                        : null,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    // Bottom action row: symbols toggle, space, backspace,
                    // clear (Harbor's wide ratios: 2 / 5 / 2 / 2).
                    Padding(
                      padding: EdgeInsets.only(bottom: 6 * s),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: _key(
                              label: _symbols ? 'abc' : '?#+',
                              s: s,
                              onTap: () => setState(() => _symbols = !_symbols),
                            ),
                          ),
                          SizedBox(width: 6 * s),
                          Expanded(
                            flex: 5,
                            child: _key(
                              label: 'Space',
                              s: s,
                              onTap: () => widget.onChar(' '),
                            ),
                          ),
                          SizedBox(width: 6 * s),
                          Expanded(
                            flex: 2,
                            child: _key(
                              label: 'Backspace',
                              s: s,
                              onTap: widget.onBackspace,
                            ),
                          ),
                          SizedBox(width: 6 * s),
                          Expanded(
                            flex: 2,
                            child: _key(
                              label: 'Clear',
                              s: s,
                              onTap: widget.onClear,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Full-width Done row — the only way out with Back.
                    BouncyButton(
                      onTap: widget.onDone,
                      autofocus: false,
                      sheet: _sheetId,
                      child: Container(
                        height: (MediaQuery.sizeOf(context).height * .054)
                            .clamp(44.0, 64.0),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: palette.raised,
                          borderRadius: BorderRadius.circular(8 * s),
                          border: Border.all(color: palette.edge),
                        ),
                        child: Text(
                          'Done',
                          style: TextStyle(
                            fontSize: (MediaQuery.sizeOf(context).height * .0215)
                                .clamp(14.0, 25.0),
                            fontWeight: FontWeight.w800,
                            color: palette.ink,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}


/// Hosts the sheet above everything (MaterialApp.builder), so dialogs and
/// root routes get it too. Mount once.
class BpKeyboardHost extends StatelessWidget {
  const BpKeyboardHost({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Focus(
    // The keyboard sheet is a SIBLING of the shell (app-level host), so the
    // shell Focus's handled-event stop is not on this branch: OK/arrows on
    // sheet keys would still reach Flutter's default Shortcuts (Activate /
    // directional traversal) and fire a SECOND time — every letter typed
    // twice, every D-pad step doubled. Consume here what the hardware
    // pipeline already handled.
    onKeyEvent: (_, event) =>
        identical(event, BpKeyScope.handledKeyEvent)
            ? KeyEventResult.handled
            : KeyEventResult.ignored,
    child: Column(
      children: [
        Expanded(child: child),
      ValueListenableBuilder<BpKeyboardRequest?>(
        valueListenable: TvFocusEngine.instance.keyboardRequest,
        // Closed = unmounted entirely, so the sheet's key targets leave the
        // focus pool and take no layout space.
        builder: (context, request, _) => request == null
            ? const SizedBox.shrink()
            : BpKeyboardSheet(
          open: true,
          onChar: (c) {
            final r = TvFocusEngine.instance.keyboardRequest.value;
            if (r == null) return;
            debugPrint('BP-KBD: char=$c text=${r.controller.text}');
            r.controller.text += c;
            r.onChanged?.call(r.controller.text);
          },
          onBackspace: () {
            final r = TvFocusEngine.instance.keyboardRequest.value;
            if (r == null) return;
            final text = r.controller.text;
            if (text.isEmpty) return;
            r.controller.text = text.substring(0, text.length - 1);
            r.onChanged?.call(r.controller.text);
          },
          onClear: () {
            final r = TvFocusEngine.instance.keyboardRequest.value;
            if (r == null) return;
            r.controller.clear();
            r.onChanged?.call('');
          },
          onDone: closeBpKeyboard,
        ),
      ),
      ],
    ),
  );
}

/// A text field that types through Harbor's keyboard sheet in Big
/// Picture: the wrapper owns focus (the system IME never opens), OK opens
/// the sheet against [controller], Done hands the ring back.
class BpTypedField extends StatefulWidget {
  const BpTypedField({
    super.key,
    this.controller,
    this.onChanged,
    this.decoration,
    this.obscureText = false,
    this.keyboardType,
    this.style,
    this.autofocus = false,
    this.enabled = true,
    this.focusNode,
    this.textInputAction,
    this.onSubmitted,
  });
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final InputDecoration? decoration;
  final bool obscureText;
  final TextInputType? keyboardType;
  final TextStyle? style;
  final bool autofocus;
  final bool enabled;
  final FocusNode? focusNode;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;

  @override
  State<BpTypedField> createState() => BpTypedFieldState();
}

class BpTypedFieldState extends State<BpTypedField> {
  final FocusNode _node = FocusNode();
  final TextEditingController _fallback = TextEditingController();
  bool _bp = false;

  TextEditingController get _effectiveController =>
      widget.controller ?? _fallback;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bp = bpModeActive(context);
  }

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final field = TextField(
      controller: _effectiveController,
      focusNode: _bp ? null : (widget.focusNode ?? _node),
      readOnly: _bp,
      obscureText: widget.obscureText,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      onSubmitted: widget.onSubmitted,
      style: widget.style,
      enabled: widget.enabled,
      onChanged: widget.onChanged,
      decoration: widget.decoration,
    );
    if (!_bp) return field;
    if (!_bp) return field;
    return RemoteActionFocus(
      focusNode: _node,
      autofocus: widget.autofocus,
      onActivate: () => openBpKeyboard(
        BpKeyboardRequest(
          controller: _effectiveController,
          restore: _node,
          onChanged: widget.onChanged,
        ),
      ),
      child: field,
    );
  }
}

// --- Shell ------------------------------------------------------------------

/// Catch-all remote key scope. The focus chain is unreliable on TV shells
/// (pushed routes, dialogs and autofocus races leave the primary focus
/// outside the shell), so — like RemoteFocusSlider — this taps the global
/// HardwareKeyboard pipeline, which sees every key before focus dispatch.
class BpKeyScope extends StatefulWidget {
  /// The event our hardware-pipeline handler consumed last. Flutter ALSO
  /// dispatches the same KeyEvent through the focus chain (its default
  /// Shortcuts map arrows to DirectionalFocusIntent), which moved the ring
  /// a SECOND time — one press, two steps. The shell's Focus node returns
  /// handled when it sees this instance, so the default traversal never
  /// sees the key.
  static KeyEvent? handledKeyEvent;

  const BpKeyScope({super.key, required this.onKeyEvent, required this.child});

  final KeyEventResult Function(KeyEvent event) onKeyEvent;
  final Widget child;

  @override
  State<BpKeyScope> createState() => _BpKeyScopeState();
}

// Route push/pop focus choreography (Harbor/Nuvio): a pushed route lands
// the ring on its first control so the remote works the moment it opens;
// a pop restores the pre-push ring (the shell's own re-seed covers the
// fallback). Registered once.
bool _bpRouteFocusHooked = false;
void hookBpRouteFocus() {
  if (_bpRouteFocusHooked) return;
  _bpRouteFocusHooked = true;
  bpRouteDepthNotifier.addListener(() {
    final depth = bpRouteDepthNotifier.value;
    if (depth > 0) {
      // Retries ride over the push transition: the ModalScope grabs focus
      // mid-flight and the new page's targets register during it.
      for (final delay in const [
        Duration(milliseconds: 150),
        Duration(milliseconds: 420),
        Duration(milliseconds: 760),
        Duration(milliseconds: 1400),
        Duration(milliseconds: 2400),
      ]) {
        unawaited(
          Future<void>.delayed(delay, () {
            if (bpRouteDepthNotifier.value != depth) return;
            TvFocusEngine.instance.focusRouteTopmost();
          }),
        );
      }
    } else {
      unawaited(
        Future<void>.delayed(const Duration(milliseconds: 140), () {
          if (bpRouteDepthNotifier.value != 0) return;
          final t = TvFocusEngine.instance.currentTarget.value;
          final node = (t != null && t.mounted) ? t.node : null;
          if (node != null) {
            node!.requestFocus();
          }
        }),
      );
    }
  });
}

class _BpKeyScopeState extends State<BpKeyScope> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handle);
    hookBpRouteFocus();
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handle);
    super.dispose();
  }

  bool _handle(KeyEvent event) {
    if (!mounted) return false;
    // System dialogs (permission prompts, lock screens) have the app paused:
    // hands off so the platform handles its own keys.
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return false;
    }
    final result = widget.onKeyEvent(event);
    if (result == KeyEventResult.handled) {
      BpKeyScope.handledKeyEvent = event;
    }
    return result == KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
