import 'dart:math' as math;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart';

import '../theme/app_theme.dart';

const Size _kDefaultRestoredWindowSize = Size(1120, 680);
const Size _kMinimumDesktopWindowSize = Size(840, 540);

final ValueNotifier<bool> windowMaximizedNotifier = ValueNotifier<bool>(true);
bool _windowListenerAttached = false;
bool _normalizingRestoredBounds = false;

class _AtomusicatorWindowListener with WindowListener {
  @override
  void onWindowMaximize() {
    windowMaximizedNotifier.value = true;
  }

  @override
  void onWindowUnmaximize() {
    windowMaximizedNotifier.value = false;
    _ensureSafeRestoredBounds();
  }

  @override
  void onWindowEnterFullScreen() {
    windowMaximizedNotifier.value = true;
  }

  @override
  void onWindowLeaveFullScreen() {
    windowMaximizedNotifier.value = false;
    _ensureSafeRestoredBounds();
  }
}

final _windowListener = _AtomusicatorWindowListener();

Future<void> _ensureSafeRestoredBounds() async {
  if (_normalizingRestoredBounds) return;
  _normalizingRestoredBounds = true;
  try {
    if (await windowManager.isMaximized() ||
        await windowManager.isFullScreen()) {
      return;
    }
    final bounds = await windowManager.getBounds();
    final view = WidgetsBinding.instance.platformDispatcher.implicitView;
    final display = view?.display;
    final logicalDisplay =
        display != null && display.devicePixelRatio > 0
            ? display.size / display.devicePixelRatio
            : const Size(1366, 768);
    // Reserve generous margin so taskbar and top-right window controls stay 100% visible.
    final maxSafeWidth = math.max(
      _kMinimumDesktopWindowSize.width,
      logicalDisplay.width - 72,
    );
    final maxSafeHeight = math.max(
      _kMinimumDesktopWindowSize.height,
      logicalDisplay.height - 96,
    );
    final targetWidth = math.min(_kDefaultRestoredWindowSize.width, maxSafeWidth);
    final targetHeight = math.min(
      _kDefaultRestoredWindowSize.height,
      maxSafeHeight,
    );

    final outOfBounds =
        bounds.width > maxSafeWidth + 4 ||
        bounds.height > maxSafeHeight + 4 ||
        bounds.top < 0 ||
        bounds.left < 0 ||
        bounds.right > logicalDisplay.width + 8;

    if (outOfBounds) {
      await windowManager.setSize(Size(targetWidth, targetHeight));
      await windowManager.center();
    }
  } finally {
    _normalizingRestoredBounds = false;
  }
}

Future<void> configureDesktopWindow() async {
  await windowManager.ensureInitialized();
  if (!_windowListenerAttached) {
    windowManager.addListener(_windowListener);
    _windowListenerAttached = true;
  }
  await windowManager.waitUntilReadyToShow(
    const WindowOptions(
      size: _kDefaultRestoredWindowSize,
      minimumSize: _kMinimumDesktopWindowSize,
      center: true,
      title: 'Atomusicator',
      titleBarStyle: TitleBarStyle.hidden,
      windowButtonVisibility: false,
      backgroundColor: AppColors.canvas,
    ),
    () async {
      await windowManager.maximize();
      windowMaximizedNotifier.value = true;
      await windowManager.show();
      await windowManager.focus();
    },
  );
}

Widget dragToMove(Widget child) => DragToMoveArea(child: child);

Future<void> minimizeWindow() => windowManager.minimize();

Future<void> toggleMaximizeWindow() async {
  if (await windowManager.isFullScreen()) {
    await windowManager.setFullScreen(false);
  }
  if (await windowManager.isMaximized()) {
    await windowManager.unmaximize();
    windowMaximizedNotifier.value = false;
    await _ensureSafeRestoredBounds();
  } else {
    await windowManager.maximize();
    windowMaximizedNotifier.value = true;
  }
}

Future<void> closeWindow() => windowManager.close();

Widget fileDrop({
  required Widget child,
  required VoidCallback onEntered,
  required VoidCallback onExited,
  required void Function(List<String> paths) onDone,
}) {
  return DropTarget(
    onDragEntered: (_) => onEntered(),
    onDragExited: (_) => onExited(),
    onDragDone:
        (details) => onDone([
          for (final file in details.files)
            if (file.path.isNotEmpty) file.path,
        ]),
    child: child,
  );
}
