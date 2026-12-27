import 'package:flutter/material.dart';

import '../services/learning_repository.dart';

/// Renders the learner-facing input and server-returned feedback for one exercise.
class LearningExerciseCard extends StatefulWidget {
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

  @override
  State<LearningExerciseCard> createState() => _LearningExerciseCardState();
}

class _LearningExerciseCardState extends State<LearningExerciseCard> {
  late final TextEditingController _sentenceController;

  bool get _usesTextInput =>
      widget.exercise.type == 'fill_in_the_blank' ||
      widget.exercise.type == 'short_answer';

  bool get _usesWordBank =>
      widget.exercise.type == 'sentence_construction';

  @override
  void initState() {
    super.initState();
    _sentenceController = TextEditingController(text: widget.selectedId ?? '');
  }

  @override
  void didUpdateWidget(covariant LearningExerciseCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_usesWordBank &&
        widget.selectedId != oldWidget.selectedId &&
        widget.selectedId != _sentenceController.text) {
      _sentenceController.text = widget.selectedId ?? '';
    }
  }

  @override
  void dispose() {
    _sentenceController.dispose();
    super.dispose();
  }

  void _appendWord(String word) {
    final current = _sentenceController.text.trim();
    final next = current.isEmpty ? word : '$current $word';
    _sentenceController.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    widget.onSelected(next);
  }

  void _clearSentence() {
    _sentenceController.clear();
    widget.onSelected('');
  }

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
                widget.exercise.prompt,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 8),
              if (_usesTextInput)
                TextFormField(
                  key: ValueKey('answer-${widget.exercise.id}'),
                  initialValue: widget.selectedId ?? '',
                  enabled: widget.enabled,
                  onChanged: widget.onSelected,
                  decoration: InputDecoration(
                    labelText: widget.exercise.type == 'fill_in_the_blank'
                        ? 'Your answer'
                        : 'Write your answer',
                    border: const OutlineInputBorder(),
                  ),
                )
              else if (_usesWordBank) ...[
                TextFormField(
                  key: ValueKey('sentence-${widget.exercise.id}'),
                  controller: _sentenceController,
                  enabled: widget.enabled,
                  onChanged: widget.onSelected,
                  decoration: InputDecoration(
                    labelText: 'Build your sentence',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      tooltip: 'Clear sentence',
                      onPressed: widget.enabled ? _clearSentence : null,
                      icon: const Icon(Icons.backspace_outlined),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final option in widget.exercise.options)
                      ActionChip(
                        label: Text(option.label),
                        onPressed: widget.enabled
                            ? () => _appendWord(option.label)
                            : null,
                      ),
                  ],
                ),
              ] else
                for (final option in widget.exercise.options)
                  RadioListTile<String>(
                    contentPadding: EdgeInsets.zero,
                    value: option.id,
                    groupValue: widget.selectedId,
                    onChanged: widget.enabled
                        ? (value) {
                            if (value != null) widget.onSelected(value);
                          }
                        : null,
                    title: Text(option.label),
                  ),
              if (widget.feedback != null) ...[
                const SizedBox(height: 8),
                Text(
                  widget.feedback!['correct'] == true ? 'Correct' : 'Incorrect',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: widget.feedback!['correct'] == true
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.error,
                  ),
                ),
                if ((widget.feedback!['explanation']?.toString() ?? '').isNotEmpty)
                  Text(widget.feedback!['explanation'].toString()),
              ],
            ],
          ),
        ),
      );
}
