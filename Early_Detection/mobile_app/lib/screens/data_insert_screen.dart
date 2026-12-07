import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/state_estimator.dart';

/// Daily check-in. Stress and mental state are estimated automatically,
/// so there is no state selector. Mood is optional and improves accuracy.
class DataInsertScreen extends StatefulWidget {
  const DataInsertScreen({super.key});

  @override
  State<DataInsertScreen> createState() => _DataInsertScreenState();
}

class _DataInsertScreenState extends State<DataInsertScreen> {
  final _heartRate = TextEditingController();
  final _sleepHours = TextEditingController();
  final _studyHours = TextEditingController();
  final _deadlines = TextEditingController(text: '0');

  String? _mood;
  bool _isSaving = false;
  String? _message;
  bool _messageIsError = false;

  @override
  void dispose() {
    _heartRate.dispose();
    _sleepHours.dispose();
    _studyHours.dispose();
    _deadlines.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final heartRate = double.tryParse(_heartRate.text);
    final sleepHours = double.tryParse(_sleepHours.text);
    final studyHours = double.tryParse(_studyHours.text);
    final deadlines = int.tryParse(_deadlines.text);

    if (heartRate == null || sleepHours == null || studyHours == null || deadlines == null) {
      setState(() {
        _message = 'Please fill in all fields with valid numbers';
        _messageIsError = true;
      });
      return;
    }

    final estimate = estimateState(
      heartRate: heartRate,
      sleepHours: sleepHours,
      studyHours: studyHours,
      deadlines: deadlines,
      mood: _mood,
    );

    setState(() {
      _isSaving = true;
      _message = null;
    });

    try {
      await ApiService.saveHealthMetric(
        heartRate: heartRate,
        sleepHours: sleepHours,
        studyHours: studyHours,
        academicStressors: deadlines,
        mentalHealthScore: estimate.mentalIndex,
        stressLevel: estimate.backendStressLevel,
      );
      await EstimateStore.save(estimate);
      if (!mounted) return;
      setState(() {
        _message = 'Saved. Estimated stress: ${estimate.stressLabel}. '
            'Estimated mental state: ${estimate.mentalLabel}. '
            'See it on the Home tab.';
        _messageIsError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _message = 'Failed to save: ${e.toString().replaceFirst('Exception: ', '')}';
        _messageIsError = true;
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  Widget _field(TextEditingController controller, String label, IconData icon, {bool whole = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        keyboardType: whole
            ? TextInputType.number
            : const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Daily Check-in'),
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Current Health Metrics',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text(
              'Your stress level and mental state are estimated automatically from these numbers.',
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 16),
            _field(_heartRate, 'Heart Rate (BPM)', Icons.favorite),
            _field(_sleepHours, 'Sleep Hours', Icons.bedtime),
            _field(_studyHours, 'Study Hours today', Icons.menu_book),
            _field(_deadlines, 'Upcoming deadlines / exams this week', Icons.warning_amber,
                whole: true),
            const SizedBox(height: 8),
            const Text('Mood today (optional)',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            const Text(
              'Adding your mood makes the mental-state estimate more accurate.',
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final m in kMoods)
                  ChoiceChip(
                    label: Text(m),
                    selected: _mood == m,
                    onSelected: (on) {
                      setState(() {
                        _mood = on ? m : null;
                      });
                    },
                  ),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.deepPurple,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                onPressed: _isSaving ? null : _save,
                child: _isSaving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Text('Save Health Metrics'),
              ),
            ),
            if (_message != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _messageIsError ? Colors.red : Colors.green,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(_message!, style: const TextStyle(color: Colors.white)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}