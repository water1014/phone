import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'app_side_drawer.dart';

abstract final class GlobalSideMenuController {
  static final ValueNotifier<bool> isOpen = ValueNotifier<bool>(false);
  static ValueChanged<String>? navigate;

  static void open() => isOpen.value = true;
  static void close() => isOpen.value = false;
}

class GlobalSideMenuHost extends StatefulWidget {
  const GlobalSideMenuHost({super.key, required this.child});
  final Widget child;

  @override
  State<GlobalSideMenuHost> createState() => _GlobalSideMenuHostState();
}

class _GlobalSideMenuHostState extends State<GlobalSideMenuHost> {
  int? _activePointer;
  Offset? _pointerStart;
  bool _sideSwipeHandled = false;

  void _onPointerDown(PointerDownEvent event) {
    if (_activePointer != null || event.kind == PointerDeviceKind.mouse) return;
    _activePointer = event.pointer;
    _pointerStart = event.position;
    _sideSwipeHandled = false;
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (event.pointer != _activePointer ||
        _pointerStart == null ||
        _sideSwipeHandled ||
        GlobalSideMenuController.isOpen.value) {
      return;
    }

    final delta = event.position - _pointerStart!;
    // Observe raw pointer movement without joining the gesture arena. This lets
    // a left swipe open the menu above lists, chat, the composer and other views.
    if (delta.dx <= -58 && delta.dx.abs() > delta.dy.abs() * 1.15) {
      _sideSwipeHandled = true;
      GlobalSideMenuController.open();
    }
  }

  void _resetPointer(PointerEvent event) {
    if (event.pointer != _activePointer) return;
    _activePointer = null;
    _pointerStart = null;
    _sideSwipeHandled = false;
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: _resetPointer,
      onPointerCancel: _resetPointer,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          ValueListenableBuilder<bool>(
            valueListenable: GlobalSideMenuController.isOpen,
            builder: (context, open, _) => IgnorePointer(
              ignoring: !open,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: GestureDetector(
                      onTap: GlobalSideMenuController.close,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        color: Colors.black.withValues(alpha: open ? .28 : 0),
                      ),
                    ),
                  ),
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    left: open ? 0 : -320,
                    top: 0,
                    bottom: 0,
                    width: 304,
                    child: Overlay(
                      initialEntries: [
                        OverlayEntry(
                          builder: (overlayContext) => AppSideDrawer(
                            active: 'home',
                            onClose: GlobalSideMenuController.close,
                            onNavigate: GlobalSideMenuController.navigate,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
