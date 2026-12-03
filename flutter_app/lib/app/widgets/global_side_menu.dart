import 'package:flutter/material.dart';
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
  bool _gestureTriggered = false;

  void _handleLongPressMove(LongPressMoveUpdateDetails details) {
    if (_gestureTriggered) return;
    final delta = details.offsetFromOrigin;
    if (delta.dx < -46 && delta.dx.abs() > delta.dy.abs()) {
      _gestureTriggered = true;
      GlobalSideMenuController.open();
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onLongPressStart: (_) => _gestureTriggered = false,
      onLongPressMoveUpdate: _handleLongPressMove,
      onLongPressEnd: (_) => _gestureTriggered = false,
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
