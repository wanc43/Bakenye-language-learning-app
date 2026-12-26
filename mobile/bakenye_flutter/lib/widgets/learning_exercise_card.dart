import 'package:flutter/material.dart';

import '../services/learning_repository.dart';

/// Renders the learner-facing input and server-returned feedback for one exercise.
class LearningExerciseCard extends StatelessWidget {
  const LearningExerciseCard({
    super.key,
    required this.exercise,
    required this.selectedId,
    required this.enabled,
    required this.onSelected,
    this.feedback,
  });

  final MobileLearningExercise exercise;
  final String? selectedId;
  final bool enabled;
  final ValueChanged<String> onSelected;
  final Map? feedback;

  bool get _usesTextInput =>
      exercise.type == 'fill_in_the_blank' ||
      exercise.type == 'short_answer';

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                exercise.prompt,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 8),
              if (_usesTextInput)
                TextFormField(
                  key: ValueKey('answer-${exercise.id}'),
                  initialValue: selectedId ?? '',
                  enabled: enabled,
                  onChanged: onSelected,
                  decoration: InputDecoration(
                    labelText: exercise.type == 'fill_in_the_blank'
                        ? 'Your answer'
                        : 'Write your answer',
                    border: const OutlineInputBorder(),
                  ),
                )
              else
                for (final option in exercise.options)
                  RadioListTile<String>(
                    contentPadding: EdgeInsets.zero,
                    value: option.id,
                    groupValue: selectedId,
                    onChanged: enabled
                        ? (value) {
                            if (value != null) onSelected(value);
                          }
                        : null,
                    title: Text(option.label),
                  ),
              if (feedback != null) ...[
                const SizedBox(height: 8),
                Text(
                  feedback!['correct'] == true ? 'Correct' : 'Incorrect',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: feedback!['correct'] == true
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.error,
                  ),
                ),
                if ((feedback!['explanation']?.toString() ?? '').isNotEmpty)
                  Text(feedback!['explanation'].toString()),
              ],
            ],
          ),
        ),
      );
}
