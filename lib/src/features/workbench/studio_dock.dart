part of 'studio_panels.dart';

class StudioTransport extends ConsumerWidget {
  const StudioTransport({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (isPhoneLayout(context) || isCompactLandscape(context)) {
      return const _MobileStudioTransport();
    }
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 1150;
        return Container(
          height: wide ? 184 : 222,
          padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
          decoration: const BoxDecoration(
            color: Color(0xFF0E141B),
            border: Border(top: BorderSide(color: Color(0xFF1A2531))),
          ),
          child:
              wide
                  ? const Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 33, child: _DockPlayback()),
                      SizedBox(width: 24),
                      Expanded(flex: 34, child: _PitchDockPanel()),
                      SizedBox(width: 16),
                      Expanded(flex: 37, child: _DockMaster()),
                    ],
                  )
                  : const Column(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Expanded(child: _DockPlayback()),
                            SizedBox(width: 20),
                            Expanded(child: _DockMaster()),
                          ],
                        ),
                      ),
                      SizedBox(height: 12),
                      PitchControls(compact: true),
                    ],
                  ),
        );
      },
    );
  }
}

class _MobileStudioTransport extends ConsumerWidget {
  const _MobileStudioTransport();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(studioProvider);
    final controller = ref.read(studioProvider.notifier);
    final enabled = state.session != null && !state.busy;
    final compactLandscape = isCompactLandscape(context);

    if (compactLandscape) {
      return Container(
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: const BoxDecoration(
          color: Color(0xFF0E141B),
          border: Border(top: BorderSide(color: Color(0xFF1A2531))),
        ),
        child: Row(
          children: [
            IconButton(
              key: const ValueKey('transport-seek-0'),
              tooltip: 'Ir al inicio',
              style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: enabled ? () => controller.seek(0) : null,
              icon: const Icon(Icons.restart_alt, size: 20),
            ),
            SizedBox(
              width: 54,
              height: 54,
              child: IconButton.filled(
                key: const ValueKey('transport-play-pause'),
                tooltip: state.playing ? 'Pausar' : 'Reproducir',
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.seaGlass,
                  foregroundColor: const Color(0xFF04231F),
                  minimumSize: const Size(54, 54),
                ),
                onPressed:
                    enabled
                        ? () => controller.transport(
                          state.playing ? 'pause' : 'play',
                        )
                        : null,
                icon: Icon(
                  state.playing ? Icons.pause : Icons.play_arrow,
                  size: 28,
                ),
              ),
            ),
            IconButton(
              key: const ValueKey('transport-stop'),
              tooltip: 'Detener',
              style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: enabled ? () => controller.transport('stop') : null,
              icon: const Icon(Icons.stop_rounded, size: 20),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  overlayShape: SliderComponentShape.noOverlay,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 6,
                  ),
                ),
                child: Slider(
                  key: const ValueKey('transport-scrub-slider'),
                  value: state.position.clamp(0, state.duration),
                  max: state.duration > 0 ? state.duration : 1,
                  semanticFormatterCallback:
                      (v) => 'Posición ${formatStudioTime(v)}',
                  onChanged: enabled ? controller.seek : null,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${formatStudioTime(state.position)} / ${formatStudioTime(state.duration)}',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                fontFeatures: [FontFeature.tabularFigures()],
                color: AppColors.muted,
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              key: const ValueKey('transport-pitch'),
              tooltip: 'Tono en vivo',
              style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed:
                  enabled
                      ? () => showDialog<void>(
                        context: context,
                        builder: (_) => const PitchDialog(),
                      )
                      : null,
              icon: const Icon(Icons.tune, size: 20),
            ),
            IconButton(
              key: const ValueKey('transport-master'),
              tooltip: 'Volumen Master',
              style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed:
                  enabled
                      ? () => showDialog<void>(
                        context: context,
                        builder: (_) => const _MasterDialog(),
                      )
                      : null,
              icon: const Icon(Icons.volume_up, size: 20),
            ),
            IconButton.filledTonal(
              key: const ValueKey('transport-export'),
              tooltip: 'Exportar stems',
              style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed:
                  enabled
                      ? () => showDialog<void>(
                        context: context,
                        builder: (_) => const ExportDialog(),
                      )
                      : null,
              icon: const Icon(Icons.file_download_outlined, size: 20),
            ),
          ],
        ),
      );
    }

    return Container(
      height: 112,
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      decoration: const BoxDecoration(
        color: Color(0xFF0E141B),
        border: Border(top: BorderSide(color: Color(0xFF1A2531))),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          SizedBox(
            height: 34,
            child: Row(
              children: [
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      overlayShape: SliderComponentShape.noOverlay,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 6,
                      ),
                    ),
                    child: Slider(
                      key: const ValueKey('transport-scrub-slider'),
                      value: state.position.clamp(0, state.duration),
                      max: state.duration > 0 ? state.duration : 1,
                      semanticFormatterCallback:
                          (v) => 'Posición ${formatStudioTime(v)}',
                      onChanged: enabled ? controller.seek : null,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${formatStudioTime(state.position)} / ${formatStudioTime(state.duration)}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    fontFeatures: [FontFeature.tabularFigures()],
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                key: const ValueKey('transport-seek-0'),
                tooltip: 'Ir al inicio',
                style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: enabled ? () => controller.seek(0) : null,
                icon: const Icon(Icons.restart_alt, size: 20),
              ),
              SizedBox(
                width: 54,
                height: 54,
                child: IconButton.filled(
                  key: const ValueKey('transport-play-pause'),
                  tooltip: state.playing ? 'Pausar' : 'Reproducir',
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.seaGlass,
                    foregroundColor: const Color(0xFF04231F),
                    minimumSize: const Size(54, 54),
                  ),
                  onPressed:
                      enabled
                          ? () => controller.transport(
                            state.playing ? 'pause' : 'play',
                          )
                          : null,
                  icon: Icon(
                    state.playing ? Icons.pause : Icons.play_arrow,
                    size: 30,
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('transport-stop'),
                tooltip: 'Detener',
                style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: enabled ? () => controller.transport('stop') : null,
                icon: const Icon(Icons.stop_rounded, size: 20),
              ),
              IconButton(
                key: const ValueKey('transport-pitch'),
                tooltip: 'Tono en vivo',
                style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed:
                    enabled
                        ? () => showDialog<void>(
                          context: context,
                          builder: (_) => const PitchDialog(),
                        )
                        : null,
                icon: const Icon(Icons.tune, size: 20),
              ),
              IconButton(
                key: const ValueKey('transport-master'),
                tooltip: 'Volumen Master',
                style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed:
                    enabled
                        ? () => showDialog<void>(
                          context: context,
                          builder: (_) => const _MasterDialog(),
                        )
                        : null,
                icon: const Icon(Icons.volume_up, size: 20),
              ),
              IconButton.filledTonal(
                key: const ValueKey('transport-export'),
                tooltip: 'Exportar stems',
                style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed:
                    enabled
                        ? () => showDialog<void>(
                          context: context,
                          builder: (_) => const ExportDialog(),
                        )
                        : null,
                icon: const Icon(Icons.file_download_outlined, size: 20),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MasterDialog extends ConsumerWidget {
  const _MasterDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(
      studioProvider.select(
        (s) => (
          master: s.master,
          hasSession: s.session != null,
          busy: s.busy,
        ),
      ),
    );
    final enabled = state.hasSession && !state.busy;
    return AlertDialog(
      title: const Text('Volumen Master'),
      content: SizedBox(
        width: 280,
        height: 100,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                const Text('Ganancia'),
                const Spacer(),
                Text(
                  '${(state.master * 100).round()}%',
                  style: const TextStyle(
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Slider(
              value: state.master.clamp(0.0, 2.0),
              min: 0.0,
              max: 2.0,
              onChanged:
                  enabled
                      ? ref.read(studioProvider.notifier).setMaster
                      : null,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cerrar'),
        ),
      ],
    );
  }
}

class _DockPlayback extends ConsumerWidget {
  const _DockPlayback();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(
      studioProvider.select(
        (s) => (
          playing: s.playing,
          hasSession: s.session != null,
          busy: s.busy,
        ),
      ),
    );
    final controller = ref.read(studioProvider.notifier);
    final enabled = state.hasSession && !state.busy;
    final wide = MediaQuery.sizeOf(context).width >= 1200;
    final playSize = wide ? 68.0 : 56.0;
    return Row(
      children: [
        SizedBox(
          width: playSize,
          height: playSize,
          child: IconButton.filled(
            tooltip: state.playing ? 'Pausar' : 'Reproducir',
            style: IconButton.styleFrom(
              backgroundColor: AppColors.seaGlass,
              foregroundColor: const Color(0xFF04231F),
            ),
            onPressed:
                enabled
                    ? () =>
                        controller.transport(state.playing ? 'pause' : 'play')
                    : null,
            icon: Icon(
              state.playing ? Icons.pause : Icons.play_arrow,
              size: wide ? 32 : 28,
            ),
          ),
        ),
        SizedBox(width: wide ? 12 : 6),
        IconButton(
          tooltip: 'Detener',
          onPressed: enabled ? () => controller.transport('stop') : null,
          icon: const Icon(Icons.stop_rounded, size: 20),
        ),
        IconButton(
          tooltip: 'Ir al inicio',
          onPressed: enabled ? () => controller.seek(0) : null,
          icon: const Icon(Icons.restart_alt, size: 21),
        ),
        SizedBox(width: wide ? 12 : 6),
        Expanded(child: _PlaybackTimeDisplay(enabled: enabled)),
      ],
    );
  }
}

class _PlaybackTimeDisplay extends ConsumerWidget {
  const _PlaybackTimeDisplay({required this.enabled});
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(
      studioProvider.select(
        (s) => (
          position: s.position,
          duration: s.duration,
          playing: s.playing,
        ),
      ),
    );
    final controller = ref.read(studioProvider.notifier);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formatStudioTime(state.position),
              style: const TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w700,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Text(
            'de ${formatStudioTime(state.duration)}',
            style: const TextStyle(fontSize: 9, color: AppColors.muted),
          ),
          const SizedBox(height: 6),
          Text(
            state.playing ? 'REPRODUCIENDO' : 'EN PAUSA',
            style: TextStyle(
              fontSize: 7.2,
              letterSpacing: 1,
              color: state.playing ? AppColors.seaGlass : AppColors.muted,
            ),
          ),
          SizedBox(
            height: 15,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                overlayShape: SliderComponentShape.noOverlay,
                thumbShape: const RoundSliderThumbShape(
                  enabledThumbRadius: 2,
                ),
              ),
              child: Slider(
                value: state.position.clamp(0, state.duration),
                max: state.duration > 0 ? state.duration : 1,
                semanticFormatterCallback:
                    (v) => 'Posición ${formatStudioTime(v)}',
                onChanged: enabled ? controller.seek : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PitchDockPanel extends StatelessWidget {
  const _PitchDockPanel();
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.panel,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xFF22302F)),
    ),
    child: const PitchControls(),
  );
}

class _DockMaster extends ConsumerWidget {
  const _DockMaster();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(
      studioProvider.select(
        (s) => (
          master: s.master,
          busy: s.busy,
          directory: s.session?.directory,
          progress: s.job?.progress,
        ),
      ),
    );
    final enabled = state.directory != null && !state.busy;
    return Row(
      children: [
        SizedBox(
          width: 76,
          child: Column(
            children: [
              Text(
                'MASTER ${(state.master * 100).round()}%',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 7.5,
                  letterSpacing: .6,
                  fontFeatures: [FontFeature.tabularFigures()],
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(height: 6),
              const Expanded(child: _AnimatedMasterMeter()),
              SizedBox(
                height: 20,
                child: SliderTheme(
                  data: SliderTheme.of(
                    context,
                  ).copyWith(overlayShape: SliderComponentShape.noOverlay),
                  child: Slider(
                    value: state.master.clamp(0, 2),
                    max: 2,
                    semanticFormatterCallback:
                        (v) => 'Ganancia master ${v.toStringAsFixed(2)}',
                    onChanged:
                        enabled
                            ? ref.read(studioProvider.notifier).setMaster
                            : null,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.seaGlass.withValues(alpha: .08),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: AppColors.seaGlass.withValues(alpha: .18),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (state.busy) ...[
                            ParticleBurstLoader(
                              size: 14,
                              progress: state.progress,
                            ),
                            const SizedBox(width: 6),
                          ],
                          Flexible(
                            child: Text(
                              state.busy
                                  ? 'Procesando ${(state.progress != null ? "${(state.progress!.clamp(0.0, 1.0) * 100).round()}%" : "…")}'
                                  : '✓ Separación lista',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10,
                                color: AppColors.seaGlass,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Abrir carpeta de la sesión',
                    onPressed:
                        enabled
                            ? () => openStudioFolder(
                              context,
                              state.directory!,
                            )
                            : null,
                    icon: const Icon(Icons.folder_open_outlined, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 56,
                child: FilledButton.icon(
                  onPressed:
                      enabled
                          ? () => showDialog<void>(
                            context: context,
                            builder: (_) => const ExportDialog(),
                          )
                          : null,
                  icon: const Icon(Icons.file_download_outlined, size: 20),
                  label: const Text(
                    'Exportar stems',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  style: FilledButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AnimatedMasterMeter extends ConsumerStatefulWidget {
  const _AnimatedMasterMeter();

  @override
  ConsumerState<_AnimatedMasterMeter> createState() =>
      _AnimatedMasterMeterState();
}

class _AnimatedMasterMeterState extends ConsumerState<_AnimatedMasterMeter>
    with SingleTickerProviderStateMixin {
  final MeterBallistics _ballistics = MeterBallistics();
  late final Ticker _ticker;
  Duration _lastTick = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
  }

  void _syncPeak(double peak, {required bool reducedMotion}) {
    final needsDecay = _ballistics.ingest(peak, reducedMotion: reducedMotion);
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
    final peak = ref.watch(studioProvider.select((s) => s.peak));
    _syncPeak(peak, reducedMotion: MediaQuery.disableAnimationsOf(context));
    return Semantics(
      label: 'Nivel de salida master',
      value: '$peak',
      child: RepaintBoundary(
        child: SizedBox(
          width: 46,
          child: CustomPaint(
            painter: _MasterMeterPainter(_ballistics),
          ),
        ),
      ),
    );
  }
}

class _MasterMeterPainter extends CustomPainter {
  _MasterMeterPainter(this.ballistics) : super(repaint: ballistics);
  final MeterBallistics ballistics;

  static const int _segments = 22;

  @override
  void paint(Canvas canvas, Size size) {
    final normalized = ballistics.level.clamp(0.0, 1.0);
    final hold = ballistics.peakHold.clamp(0.0, 1.0);
    final holdIndex = hold > 0.02 ? (hold * (_segments - 1)).round() : -1;
    final segHeight = size.height / _segments;
    final barHeight = math.max(1.5, segHeight - 2.0);
    final radius = const Radius.circular(1.5);

    for (var i = 0; i < _segments; i++) {
      final y = size.height - (i + 1) * segHeight;
      final color =
          i > 19
              ? AppColors.coral
              : i > 16
              ? AppColors.amber
              : const Color(0xFF22C55E);
      final lit = (i + 0.5) / _segments <= normalized || i == holdIndex;
      final paint =
          Paint()..color = lit ? color : color.withValues(alpha: .10);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(12, y, 9, barHeight), radius),
        paint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(24, y, 9, barHeight), radius),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_MasterMeterPainter old) => old.ballistics != ballistics;
}

class PitchControls extends ConsumerWidget {
  const PitchControls({super.key, this.compact = false});
  final bool compact;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(
      studioProvider.select(
        (s) => (
          requestedPitch: s.requestedPitch,
          hasSession: s.session != null,
          hasLivePitch: s.livePitch != null,
          busy: s.busy,
        ),
      ),
    );
    final semitones = state.requestedPitch;
    final enabled = state.hasSession && state.hasLivePitch && !state.busy;
    final pitch = Container(
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Bajar tono',
            onPressed:
                enabled && semitones > -12
                    ? () => ref
                        .read(studioProvider.notifier)
                        .applyPitch(semitones - 1)
                    : null,
            icon: const Icon(Icons.remove, size: 15),
          ),
          Text(
            '${semitones > 0 ? "+" : ""}$semitones st',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          IconButton(
            tooltip: 'Subir tono',
            onPressed:
                enabled && semitones < 12
                    ? () => ref
                        .read(studioProvider.notifier)
                        .applyPitch(semitones + 1)
                    : null,
            icon: const Icon(Icons.add, size: 15),
          ),
          IconButton(
            tooltip: 'Restablecer tono',
            onPressed:
                enabled
                    ? () => ref.read(studioProvider.notifier).applyPitch(0)
                    : null,
            icon: const Icon(Icons.restart_alt, size: 15),
          ),
        ],
      ),
    );
    if (compact) {
      return Wrap(
        spacing: 14,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text(
            'PITCHER',
            style: TextStyle(fontSize: 9, color: AppColors.muted),
          ),
          pitch,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.tune, size: 14, color: AppColors.seaGlass),
            SizedBox(width: 8),
            Text(
              'PITCHER',
              style: TextStyle(fontSize: 9.4, fontWeight: FontWeight.w600),
            ),
            Spacer(),
            Text(
              'En vivo',
              style: TextStyle(fontSize: 8, color: AppColors.seaGlass),
            ),
          ],
        ),
        const SizedBox(height: 5),
        const Text(
          'Corrección de tono · todas las pistas',
          style: TextStyle(fontSize: 8.6, color: AppColors.muted),
        ),
        const Spacer(),
        const Text(
          'PITCH',
          style: TextStyle(fontSize: 7.2, color: AppColors.muted),
        ),
        const SizedBox(height: 5),
        pitch,
        const SizedBox(height: 3),
        SizedBox(
          height: 20,
          child: Row(
            children: [
              const Text(
                '−12 st',
                style: TextStyle(fontSize: 8, color: AppColors.muted),
              ),
              Expanded(
                child: Slider(
                  value: semitones.toDouble(),
                  min: -12,
                  max: 12,
                  divisions: 24,
                  semanticFormatterCallback:
                      (v) => 'Tono ${v.round()} semitonos',
                  onChanged:
                      enabled
                          ? (v) => ref
                              .read(studioProvider.notifier)
                              .applyPitch(v.round())
                          : null,
                ),
              ),
              const Text(
                '+12 st',
                style: TextStyle(fontSize: 8, color: AppColors.muted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class PitchDialog extends StatelessWidget {
  const PitchDialog({super.key});
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Tono en vivo'),
    content: const SizedBox(width: 570, height: 150, child: PitchControls()),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cerrar'),
      ),
    ],
  );
}
