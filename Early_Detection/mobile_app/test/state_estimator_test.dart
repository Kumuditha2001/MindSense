import 'package:flutter_test/flutter_test.dart';
import 'package:mindsense/services/state_estimator.dart';

void main() {
  test('busy day gives High stress', () {
    final e = estimateState(heartRate: 72, sleepHours: 5, studyHours: 9, deadlines: 4);
    expect(e.stressLabel, 'High');
  });

  test('typical day gives Medium stress', () {
    final e = estimateState(heartRate: 72, sleepHours: 7, studyHours: 5, deadlines: 1);
    expect(e.stressLabel, 'Medium');
  });

  test('busy day with Anxious mood gives Anxiety', () {
    final e = estimateState(
        heartRate: 72, sleepHours: 5, studyHours: 9, deadlines: 4, mood: 'Anxious');
    expect(e.mentalLabel, 'Anxiety');
    expect(e.usedMood, true);
  });
}