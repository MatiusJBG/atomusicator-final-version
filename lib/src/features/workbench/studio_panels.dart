import 'dart:math' as math;
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/di/studio_controller.dart';
import '../../../core/di/native_engine_provider.dart';
import '../../../core/di/workbench_providers.dart';
import '../../../core/di/desktop_studio_state.dart';
import '../../../core/platform/platform_audio_host.dart';
import '../../../core/platform/host_platform.dart';
import '../../../core/theme/app_theme.dart';
import '../../rust_bridge/api.dart' as native;
import 'particle_loading_widgets.dart';

part 'studio_timeline.dart';
part 'studio_dock.dart';
part 'studio_export.dart';

const stemNames = {
  'lead_vocal': 'Voz principal',
  'backing_vocals': 'Coros',
  'drums': 'Batería',
  'bass': 'Bajo',
  'instrumental': 'Instrumental',
};
Color stemColor(String kind) => switch (kind) {
  'lead_vocal' => AppColors.coral,
  'backing_vocals' => AppColors.lavender,
  'drums' => AppColors.amber,
  'bass' => AppColors.blue,
  _ => AppColors.green,
};
IconData stemIcon(String kind) => switch (kind) {
  'lead_vocal' => Icons.mic_none,
  'backing_vocals' => Icons.people_outline,
  'drums' => Icons.album_outlined,
  'bass' => Icons.music_note_outlined,
  _ => Icons.piano_outlined,
};
String formatStudioTime(double value) {
  final seconds = value.isFinite ? value.floor().clamp(0, 2147483647) : 0;
  return '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
}

final timelineZoomProvider = StateProvider<double>((ref) => 1);

Future<void> openStudioFolder(BuildContext context, String directory) async {
  if (Platform.isAndroid) {
    final dir = Directory(directory);
    final files = <String>[];
    if (await dir.exists()) {
      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (entity is File &&
            (entity.path.endsWith('.wav') ||
                entity.path.endsWith('.flac') ||
                entity.path.endsWith('.mp3'))) {
          files.add(entity.path);
        }
      }
    }
    if (files.isNotEmpty) {
      await AndroidPlatformAudioHost().shareFiles(files);
      return;
    }
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Guardado en: $directory')));
    }
    return;
  }
  try {
    if (Platform.isWindows) {
      await Process.start('explorer.exe', [directory]);
    } else if (Platform.isMacOS) {
      await Process.start('open', [directory]);
    } else {
      await Process.start('xdg-open', [directory]);
    }
  } on ProcessException {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(directory)));
    }
  }
}

Future<void> openStudioSession(BuildContext context, WidgetRef ref) async {
  final directory = await FilePicker.platform.getDirectoryPath(
    dialogTitle: 'Abrir una carpeta de sesión con session.json',
  );
  if (directory != null) {
    await ref.read(studioProvider.notifier).open(directory);
  }
}

Future<void> chooseProjectsDirectory(
  BuildContext context,
  WidgetRef ref,
) async {
  try {
    await ref.read(nativeEngineStatusProvider.future);
    final current = await native.projectsDirectory();
    final directory = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Carpeta de proyectos',
      initialDirectory: current,
    );
    if (directory != null) {
      await native.setProjectsDirectory(directory: directory);
    }
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$error')));
    }
  }
}

/// Maps linear audio peak amplitude to a perceptual -48 dBFS .. 0 dBFS meter range.
double peakToMeterNormalized(double peak) {
  if (!peak.isFinite || peak <= 0.0001) return 0.0;
  final db = 20.0 * math.log(peak) / math.ln10;
  return ((db + 48.0) / 48.0).clamp(0.0, 1.0);
}

/// Zero-lag instant-attack, smooth exponential-release DAW meter ballistics.
/// Drives a [CustomPainter] directly via [ChangeNotifier] without rebuilding widgets.
class MeterBallistics extends ChangeNotifier {
  double _target = 0.0;
  double _level = 0.0;
  double _peakHold = 0.0;
  double _holdTimer = 0.0;
  bool _clipping = false;
  double _clipTimer = 0.0;

  double get level => _level;
  double get peakHold => _peakHold;
  bool get clipping => _clipping;
  bool get isActive =>
      _level > 0.001 ||
      _peakHold > 0.001 ||
      _target > 0.001 ||
      _clipTimer > 0.0;

  /// Updates the raw peak from the audio engine. Attack is instantaneous (0 ms).
  bool ingest(double rawPeak, {bool reducedMotion = false}) {
    final safe = rawPeak.isFinite ? rawPeak : 0.0;
    final normalized = peakToMeterNormalized(safe);
    final isClip = safe > 1.0;
    var changed = false;

    if (isClip) {
      if (!_clipping) changed = true;
      _clipping = true;
      _clipTimer = 0.75;
    }

    _target = normalized;
    if (reducedMotion) {
      if (_level != normalized || _peakHold != normalized) {
        _level = normalized;
        _peakHold = normalized;
        _holdTimer = 0.0;
        changed = true;
      }
      if (!isClip && _clipping) {
        _clipping = false;
        _clipTimer = 0.0;
        changed = true;
      }
      if (changed) notifyListeners();
      return false;
    }

    if (normalized >= _level) {
      if (_level != normalized) {
        _level = normalized;
        changed = true;
      }
    }
    if (normalized >= _peakHold) {
      if (_peakHold != normalized) {
        _peakHold = normalized;
        changed = true;
      }
      _holdTimer = 0.42;
    }

    if (changed) notifyListeners();
    return isActive && (_level > _target + 0.001 || _peakHold > _level + 0.001 || _clipTimer > 0.0);
  }

  /// Advances smooth exponential decay by [dtSeconds]. Returns `true` if more ticks are needed.
  bool step(double dtSeconds) {
    final dt = dtSeconds.clamp(0.001, 0.05);
    var changed = false;

    if (_level > _target) {
      final decay = math.exp(-dt * 14.5);
      final next = _target + (_level - _target) * decay;
      final snapped = (next - _target).abs() < 0.0015 ? _target : next;
      if (snapped != _level) {
        _level = snapped;
        changed = true;
      }
    }

    if (_peakHold > _level) {
      if (_holdTimer > 0.0) {
        _holdTimer = math.max(0.0, _holdTimer - dt);
      } else {
        final nextHold = math.max(_level, _peakHold - dt * 0.95);
        if (nextHold != _peakHold) {
          _peakHold = nextHold;
          changed = true;
        }
      }
    } else if (_peakHold < _level) {
      _peakHold = _level;
      changed = true;
    }

    if (_clipTimer > 0.0) {
      _clipTimer = math.max(0.0, _clipTimer - dt);
      if (_clipTimer == 0.0 && _clipping) {
        _clipping = false;
        changed = true;
      }
    }

    if (changed) notifyListeners();
    return _level > _target + 0.001 ||
        _peakHold > _level + 0.001 ||
        _clipTimer > 0.0;
  }
}

class TrackLevelMeter extends StatelessWidget {
  const TrackLevelMeter({
    super.key,
    required this.stemType,
    required this.peak,
  });
  final String stemType;
  final double peak;
  @override
  Widget build(BuildContext context) {
    final level = peak.isFinite ? peak.clamp(0.0, 1.0) : 0.0;
    final name = stemNames[stemType] ?? stemType;
    return Tooltip(
      message:
          '$name level: ${peak > 1 ? 'clipping' : 'post fader, before master'}',
      child: RepaintBoundary(
        child: LinearProgressIndicator(
          key: ValueKey('meter-$stemType'),
          value: level,
          minHeight: 4,
          color: peak > 1 ? AppColors.coral : AppColors.seaGlass,
          backgroundColor: AppColors.line,
          semanticsLabel: '$name audio level',
        ),
      ),
    );
  }
}

class _SmoothTrackVuBar extends StatefulWidget {
  const _SmoothTrackVuBar({
    required this.stemType,
    required this.peak,
    required this.accentColor,
  });
  final String stemType;
  final double peak;
  final Color accentColor;

  @override
  State<_SmoothTrackVuBar> createState() => _SmoothTrackVuBarState();
}

class _SmoothTrackVuBarState extends State<_SmoothTrackVuBar>
    with SingleTickerProviderStateMixin {
  final MeterBallistics _ballistics = MeterBallistics();
  late final Ticker _ticker;
  Duration _lastTick = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _ingestPeak(reducedMotion: false);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ingestPeak(reducedMotion: MediaQuery.disableAnimationsOf(context));
  }

  @override
  void didUpdateWidget(covariant _SmoothTrackVuBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.peak != widget.peak) {
      _ingestPeak(reducedMotion: MediaQuery.disableAnimationsOf(context));
    }
  }

  void _ingestPeak({required bool reducedMotion}) {
    final needsDecay = _ballistics.ingest(
      widget.peak,
      reducedMotion: reducedMotion,
    );
    if (needsDecay && !_ticker.isActive) {
      _lastTick = Duration.zero;
      _ticker.start();
    } else if (!needsDecay && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _onTick(Duration elapsed) {
    final dt =
        _lastTick == Duration.zero
            ? 1.0 / 60.0
            : (elapsed - _lastTick).inMicroseconds / 1000000.0;
    _lastTick = elapsed;
    if (!_ballistics.step(dt)) {
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _ballistics.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = stemNames[widget.stemType] ?? widget.stemType;
    return Tooltip(
      message:
          '$name level: ${widget.peak > 1 ? 'clipping' : 'post fader, before master'}',
      child: Semantics(
        label: '$name audio level',
        value: '${(widget.peak.isFinite ? widget.peak.clamp(0.0, 1.0) * 100 : 0).round()}%',
        child: RepaintBoundary(
          child: SizedBox(
            height: 7,
            width: double.infinity,
            child: CustomPaint(
              key: ValueKey('meter-${widget.stemType}'),
              painter: _TrackVuBarPainter(
                ballistics: _ballistics,
                accentColor: widget.accentColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TrackVuBarPainter extends CustomPainter {
  _TrackVuBarPainter({
    required this.ballistics,
    required this.accentColor,
  }) : super(repaint: ballistics);

  final MeterBallistics ballistics;
  final Color accentColor;

  static final Paint _trackPaint = Paint()..color = const Color(0xFF1A2531);
  static final Paint _peakPaint = Paint()..color = AppColors.text;
  static final Paint _clipPaint = Paint()..color = AppColors.coral;

  @override
  void paint(Canvas canvas, Size size) {
    const segments = 14;
    const gap = 1.5;
    final segWidth = (size.width - gap * (segments - 1)) / segments;
    if (segWidth <= 0) return;

    final level = ballistics.level;
    final hold = ballistics.peakHold;
    final clipping = ballistics.clipping;
    final radius = const Radius.circular(1.5);

    for (var i = 0; i < segments; i++) {
      final x = i * (segWidth + gap);
      final threshold = (i + 0.5) / segments;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, 0, segWidth, size.height),
        radius,
      );
      if (threshold <= level) {
        final color =
            i >= 12
                ? AppColors.coral
                : i >= 10
                ? AppColors.amber
                : accentColor;
        canvas.drawRRect(rect, Paint()..color = color);
      } else {
        canvas.drawRRect(rect, _trackPaint);
      }
    }

    if (hold > 0.02) {
      final holdX = (hold * size.width).clamp(1.0, size.width - 1.5);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(holdX - 1.0, 0, 2.0, size.height),
          radius,
        ),
        clipping ? _clipPaint : _peakPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_TrackVuBarPainter old) =>
      old.ballistics != ballistics || old.accentColor != accentColor;
}

class StudioFeedback extends ConsumerWidget {
  const StudioFeedback({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(
      studioProvider.select(
        (s) => (
          job: s.job,
          busy: s.busy,
          cancelling: s.cancelling,
          error: s.error,
        ),
      ),
    );
    final job = state.job;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 140),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ref
                .watch(recoverableJobsProvider)
                .when(
                  loading: () => const SizedBox.shrink(),
                  error:
                      (error, _) =>
                          ref.watch(nativeEngineStatusProvider).hasValue
                              ? Row(
                                children: [
                                  const Expanded(
                                    child: Text(
                                      'No se pudo leer el historial de recuperación.',
                                    ),
                                  ),
                                  TextButton(
                                    onPressed:
                                        () => ref.invalidate(
                                          recoverableJobsProvider,
                                        ),
                                    child: const Text('Reintentar'),
                                  ),
                                ],
                              )
                              : const SizedBox.shrink(),
                  data: (jobs) {
                    final uniqueJobs = <String, native.UiRecoverableJobDto>{};
                    for (final saved in jobs) {
                      uniqueJobs[saved.sourcePath] = saved;
                    }
                    final displayJobs = uniqueJobs.values.toList();
                    if (displayJobs.isEmpty) return const SizedBox.shrink();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final saved in displayJobs)
                          Row(
                            children: [
                              const Icon(Icons.restore, size: 16),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Separación interrumpida: ${saved.sourcePath.split(RegExp(r'[/\\]')).last}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              TextButton(
                                onPressed: () {
                                  ref
                                      .read(separationFlowProvider.notifier)
                                      .state = true;
                                  ref
                                      .read(separationResultProvider.notifier)
                                      .state = false;
                                  ref
                                      .read(studioProvider.notifier)
                                      .resumeSavedJob(saved.id);
                                },
                                child: const Text('Reanudar'),
                              ),
                              TextButton(
                                onPressed:
                                    () => ref
                                        .read(studioProvider.notifier)
                                        .discardSavedJob(saved.id),
                                child: const Text('Descartar'),
                              ),
                            ],
                          ),
                        if (displayJobs.length > 1)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              icon: const Icon(Icons.clear_all, size: 14),
                              label: const Text(
                                'Descartar todos',
                                style: TextStyle(fontSize: 10),
                              ),
                              onPressed: () {
                                for (final job in jobs) {
                                  ref
                                      .read(studioProvider.notifier)
                                      .discardSavedJob(job.id);
                                }
                              },
                            ),
                          ),
                      ],
                    );
                  },
                ),
            if (state.busy) ...[
              ParticleProgressBar(
                progress: jobIsActive(job?.status) ? job!.progress : null,
                height: 6,
              ),
              Row(
                children: [
                  const Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: ParticleBurstLoader(size: 16),
                  ),
                  Expanded(
                    child: Text(
                      job != null && jobIsActive(job.status)
                          ? '${(job.progress.clamp(0.0, 1.0) * 100).round()} % · ${job.message}'
                          : (job?.message ?? 'Iniciando…'),
                      maxLines: 2,
                    ),
                  ),
                  TextButton(
                    onPressed:
                        job?.status == native.UiJobStatus.running &&
                                !state.cancelling
                            ? () => ref.read(studioProvider.notifier).cancel()
                            : null,
                    child: Text(
                      state.cancelling
                          ? 'Cancelando y limpiando temporales…'
                          : 'Cancelar',
                    ),
                  ),
                ],
              ),
            ],
            if (state.error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (job?.failure ==
                        native.UiJobFailure.insufficientResources)
                      const Text(
                        'Recursos insuficientes para iniciar el trabajo. El motor indica abajo lo requerido y lo disponible. Libera espacio o memoria y vuelve a intentarlo.',
                      ),
                    SelectableText(
                      state.error!,
                      style: const TextStyle(color: AppColors.coral),
                    ),
                    if (state.error!.contains('Authorize'))
                      TextButton(
                        onPressed: () async {
                          final sources = ref.read(workbenchProvider).sources;
                          if (sources.isEmpty) return;
                          final approved = await showDialog<bool>(
                            context: context,
                            builder:
                                (context) => AlertDialog(
                                  title: const Text(
                                    '¿Descargar los modelos de separación?',
                                  ),
                                  content: const Text(
                                    'Se descargarán los cuatro modelos UVR/Kuielab revisados (unos 180 MB). Se verifica SHA-256 antes de procesar. Los modelos se guardan en este equipo y tu audio permanece local. UVR, Anjok07, aufr33 y Kuielab/KINoAI — MIT.',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed:
                                          () => Navigator.pop(context, false),
                                      child: const Text('Cancelar'),
                                    ),
                                    FilledButton(
                                      onPressed:
                                          () => Navigator.pop(context, true),
                                      child: const Text('Descargar y separar'),
                                    ),
                                  ],
                                ),
                          );
                          if (approved == true) {
                            ref.read(separationFlowProvider.notifier).state =
                                true;
                            ref.read(separationResultProvider.notifier).state =
                                false;
                            await ref
                                .read(studioProvider.notifier)
                                .separate(
                                  ref
                                      .read(workbenchProvider)
                                      .selectedSource!
                                      .path,
                                  allowDownload: true,
                                );
                          }
                        },
                        child: const Text('Descargar modelos y reintentar'),
                      ),
                  ],
                ),
              ),
            if (job?.status == native.UiJobStatus.cancelled)
              const Text(
                'Operación cancelada. Se conserva la sesión anterior.',
              ),
            if (job?.status == native.UiJobStatus.completed &&
                job?.outputDirectory != null)
              SelectableText('Guardado en ${job!.outputDirectory}'),
          ],
        ),
      ),
    );
  }
}
