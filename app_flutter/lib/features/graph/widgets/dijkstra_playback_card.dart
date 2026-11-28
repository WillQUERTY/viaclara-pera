import 'package:flutter/material.dart';

import '../../../core/theme/pera_theme.dart';
import '../../../data/models/models.dart';

class DijkstraPlaybackCard extends StatelessWidget {
  final int currentStep;
  final int totalSteps;
  final bool playing;
  final bool fastSpeed;
  final TraceStep? latestStep;
  final ValueChanged<bool> onSpeedChanged;
  final ValueChanged<int> onSeek;
  final VoidCallback onReset;
  final VoidCallback? onPrev;
  final VoidCallback onTogglePlay;
  final VoidCallback? onNext;

  const DijkstraPlaybackCard({
    super.key,
    required this.currentStep,
    required this.totalSteps,
    required this.playing,
    required this.fastSpeed,
    required this.latestStep,
    required this.onSpeedChanged,
    required this.onSeek,
    required this.onReset,
    required this.onPrev,
    required this.onTogglePlay,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Paso $currentStep de $totalSteps',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: PeraColors.ink,
                  fontSize: 15,
                ),
              ),
              const Spacer(),
              ChoiceChip(
                label: Text(fastSpeed ? '2x' : '1x'),
                selected: fastSpeed,
                visualDensity: VisualDensity.compact,
                onSelected: onSpeedChanged,
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 4,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
            ),
            child: Slider(
              value: currentStep.toDouble(),
              min: 0,
              max: totalSteps.toDouble(),
              divisions: totalSteps,
              onChanged: (v) => onSeek(v.round()),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Reiniciar',
                onPressed: onReset,
                icon: const Icon(Icons.replay_rounded),
              ),
              IconButton(
                tooltip: 'Paso anterior',
                onPressed: onPrev,
                icon: const Icon(Icons.skip_previous_rounded),
              ),
              const SizedBox(width: 4),
              FilledButton.icon(
                onPressed: onTogglePlay,
                icon: Icon(
                  playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                ),
                label: Text(playing ? 'Pausar' : 'Reproducir'),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Paso siguiente',
                onPressed: onNext,
                icon: const Icon(Icons.skip_next_rounded),
              ),
            ],
          ),
          if (latestStep != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: PeraColors.sage,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: PeraColors.border),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: PeraColors.teal,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      latestStep!.kind.toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '#${latestStep!.step} · ${latestStep!.nodeName}'
                      '${latestStep!.edgeId.isNotEmpty ? " (${latestStep!.edgeId})" : ""}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                        color: PeraColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
