import 'dart:async';
import 'dart:typed_data';

import 'package:atomusicator/core/di/desktop_studio_state.dart';
import 'package:atomusicator/core/di/native_engine_provider.dart';
import 'package:atomusicator/core/di/studio_controller.dart';
import 'package:atomusicator/core/theme/app_theme.dart';
import 'package:atomusicator/src/features/workbench/audio_workbench.dart';
import 'package:atomusicator/src/features/workbench/studio_panels.dart';
import 'package:atomusicator/src/rust_bridge/api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_studio.dart';

class _DelayedMixerGateway extends FakeStudio {
  Completer<void>? masterGate;
  Completer<void>? trackGate;

  @override
  UiSessionDto get session => UiSessionDto(
    id: 'responsive-five',
    directory: '/session',
    name: 'Canción de Prueba Responsive.flac',
    pitchSemitones: 0,
    tracks: [
      for (final kind in stemNames.keys)
        UiStemTrackDto(
          stemType: kind,
          filePath: '/$kind.wav',
          sampleRate: 44100,
          channels: 2,
          durationSeconds: 215,
          peaks: Float32List.fromList(
            List.generate(400, (i) => i.isEven ? -0.35 : 0.55),
          ),
        ),
    ],
  );

  @override
  Future<void> master(double gain) async {
    if (masterGate != null) await masterGate!.future;
    return super.master(gain);
  }

  @override
  Future<void> track(String stem, MixTrackState state) async {
    if (trackGate != null) await trackGate!.future;
    return super.track(stem, state);
  }
}

void main() {
  test(
    'MeterBallistics has instant attack, smooth exponential decay, and auto-settles',
    () {
      final ballistics = MeterBallistics();
      // Instant attack: rises immediately on the same frame without delay.
      ballistics.ingest(0.5);
      final expected = peakToMeterNormalized(0.5);
      expect(ballistics.level, closeTo(expected, 1e-6));
      expect(ballistics.peakHold, closeTo(expected, 1e-6));

      // Signal drops to silence: decays smoothly over multiple 60 FPS frames.
      final needsDecay = ballistics.ingest(0.0);
      expect(needsDecay, isTrue);

      final beforeStep = ballistics.level;
      ballistics.step(1 / 60);
      expect(ballistics.level, lessThan(beforeStep));
      expect(ballistics.level, greaterThan(0.0));
      // Peak hold stays pinned briefly during hold window.
      expect(ballistics.peakHold, closeTo(expected, 1e-6));

      // After enough frames, meter settles cleanly to 0 so ticker stops.
      var running = true;
      for (var i = 0; i < 180 && running; i++) {
        running = ballistics.step(1 / 60);
      }
      expect(running, isFalse);
      expect(ballistics.level, 0.0);
      expect(ballistics.peakHold, 0.0);
      ballistics.dispose();
    },
  );

  test(
    'StudioController updates master and track faders optimistically with coalescing',
    () async {
      final gateway = _DelayedMixerGateway();
      final container = ProviderContainer(
        overrides: [
          studioGatewayProvider.overrideWithValue(gateway),
          nativeEngineStatusProvider.overrideWith(
            (ref) async => const NativeEngineStatus(
              engineVersion: 'test',
              applicationVersion: 'test',
              supportedStems: [],
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(studioProvider.notifier);
      await controller.open('/session');

      gateway.masterGate = Completer<void>();
      final firstMaster = controller.setMaster(0.4);
      // State updates synchronously before gateway completes!
      expect(container.read(studioProvider).master, 0.4);
      // Coalesce rapid drag events while first call is in flight.
      controller.setMaster(0.7);
      controller.setMaster(1.25);
      expect(container.read(studioProvider).master, 1.25);

      gateway.masterGate!.complete();
      gateway.masterGate = null;
      await firstMaster;
      expect(
        gateway.calls.where((c) => c.startsWith('master:')).toList(),
        ['master:0.4', 'master:1.25'],
      );
    },
  );

  testWidgets(
    'Desktop window controls remain visible and all views stay responsive from 840x540 to 2560x1440',
    (tester) async {
      final gateway = _DelayedMixerGateway();
      final container = ProviderContainer(
        overrides: [
          studioGatewayProvider.overrideWithValue(gateway),
          nativeEngineStatusProvider.overrideWith(
            (ref) async => const NativeEngineStatus(
              engineVersion: 'test',
              applicationVersion: 'test',
              supportedStems: [],
            ),
          ),
        ],
      );
      await container.read(studioProvider.notifier).open('/session');

      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(theme: AppTheme.dark, home: const AudioWorkbench()),
        ),
      );
      await tester.pump();

      const viewports = [
        Size(840, 540), // Minimum safe restored desktop window
        Size(1120, 680), // Default restored desktop window
        Size(1440, 900), // Laptop wide
        Size(1920, 1080), // Fullscreen 1080p
        Size(2560, 1440), // Fullscreen 1440p
      ];

      for (final size in viewports) {
        tester.view.physicalSize = size;
        for (final view in StudioView.values) {
          container.read(studioViewProvider.notifier).state = view;
          await tester.pump();
          expect(
            tester.takeException(),
            isNull,
            reason: 'Overflow or layout error in $view at $size',
          );

          // Window controls (Minimize, Maximize/Restore, Close) must remain inside viewport bounds.
          for (final key in const [
            ValueKey('window-minimize'),
            ValueKey('window-maximize'),
            ValueKey('window-close'),
          ]) {
            final finder = find.byKey(key);
            expect(finder, findsOneWidget, reason: '$key missing at $size');
            final rect = tester.getRect(finder);
            expect(
              rect.right,
              lessThanOrEqualTo(size.width + 0.5),
              reason: '$key clipped off right edge at $size',
            );
            expect(
              rect.top,
              greaterThanOrEqualTo(0),
              reason: '$key clipped off top edge at $size',
            );
          }
        }
      }
    },
  );
}
