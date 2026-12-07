import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

const List<String> kStressLabels = ['Low', 'Medium', 'High'];
const List<String> kMentalLabels = [
  'Normal',
  'Mild Stress',
  'Moderate Stress',
  'Severe Stress',
  'Anxiety',
  'Depression',
];
const List<String> kMoods = ['Anxious', 'Happy', 'Neutral', 'Sad'];

/// A multinomial logistic regression trained on student_data_clean.csv.
class _Model {
  final List<double> mean;
  final List<double> scale;
  final List<List<double>> coef;
  final List<double> intercept;

  const _Model(this.mean, this.scale, this.coef, this.intercept);

  List<double> probabilities(List<double> x) {
    final logits = <double>[];
    for (var k = 0; k < coef.length; k++) {
      var z = intercept[k];
      for (var j = 0; j < x.length; j++) {
        z += coef[k][j] * ((x[j] - mean[j]) / scale[j]);
      }
      logits.add(z);
    }
    final maxLogit = logits.reduce(math.max);
    final exps = logits.map((z) => math.exp(z - maxLogit)).toList();
    final sum = exps.reduce((a, b) => a + b);
    return exps.map((e) => e / sum).toList();
  }
}

// Inputs: heart rate, sleep hours, study hours, deadlines.
const _stressModel = _Model(
  [71.75371, 5.80008, 6.12921, 3.1037],
  [2.38256, 0.84401, 2.38268, 2.0378],
  [
    [-0.16186, 1.74821, -1.32058, -4.22299],
    [-0.02377, -0.07666, -0.12281, -0.20066],
    [0.18563, -1.67155, 1.44339, 4.42365],
  ],
  [-8.76909, 4.05942, 4.70966],
);

// Mental state from the 4 numbers only (low confidence).
const _mental4 = _Model(
  [71.75371, 5.80008, 6.12921, 3.1037],
  [2.38256, 0.84401, 2.38268, 2.0378],
  [
    [-0.02812, 1.76322, -0.15939, -1.82632],
    [0.06179, 1.51425, -0.26084, -1.18756],
    [-0.00054, -0.02862, -0.61556, 0.0549],
    [-0.01336, -1.21669, 0.31022, 1.0331],
    [-0.0014, -0.98542, 0.35939, 0.95475],
    [-0.01837, -1.04674, 0.36618, 0.97114],
  ],
  [-5.98134, -3.47336, 1.14359, 2.69675, 3.33168, 2.28269],
);

// Mental state from the 4 numbers + mood (Anxious, Happy, Neutral, Sad).
const _mental8 = _Model(
  [71.75371, 5.80008, 6.12921, 3.1037, 0.36735, 0.07884, 0.26295, 0.29087],
  [2.38256, 0.84401, 2.38268, 2.0378, 0.48208, 0.26948, 0.44024, 0.45416],
  [
    [-0.03092, 2.18191, -0.34219, -2.10787, -0.1966, 0.50148, 0.46361, -0.53827],
    [0.07054, 1.77475, -0.40601, -1.40039, 0.03005, 0.28579, 0.20317, -0.39842],
    [0.00519, 0.01082, -0.67033, 0.03075, -0.42286, 0.11116, 0.1337, 0.2533],
    [-0.01691, -1.44641, 0.42888, 1.19216, -2.25411, 0.29209, 0.84086, 1.4043],
    [-0.00544, -1.23385, 0.49417, 1.13684, 1.62148, -0.66827, -0.89049, -0.46146],
    [-0.02246, -1.28722, 0.49547, 1.14851, 1.22204, -0.52226, -0.75085, -0.25945],
  ],
  [-7.38575, -3.89099, 1.26985, 1.0284, 4.89382, 4.08467],
);

int _argMax(List<double> p) {
  var best = 0;
  for (var i = 1; i < p.length; i++) {
    if (p[i] > p[best]) best = i;
  }
  return best;
}

class StateEstimate {
  final int stressIndex;
  final double stressConfidence;
  final int mentalIndex;
  final double mentalConfidence;
  final bool usedMood;
  final String date;

  const StateEstimate({
    required this.stressIndex,
    required this.stressConfidence,
    required this.mentalIndex,
    required this.mentalConfidence,
    required this.usedMood,
    required this.date,
  });

  String get stressLabel => kStressLabels[stressIndex];
  String get mentalLabel => kMentalLabels[mentalIndex];

  /// Stress on the 1-10 scale the backend uses.
  int get backendStressLevel => const [2, 5, 8][stressIndex];
}

/// Estimates today's stress level and mental state automatically.
StateEstimate estimateState({
  required double heartRate,
  required double sleepHours,
  required double studyHours,
  required int deadlines,
  String? mood,
}) {
  // Keep inputs inside the range the models were trained on.
  final nums = <double>[
    heartRate.clamp(62.0, 81.4).toDouble(),
    sleepHours.clamp(2.74, 8.53).toDouble(),
    studyHours.clamp(0.0, 16.4).toDouble(),
    deadlines.clamp(0, 9).toDouble(),
  ];

  final stressProbs = _stressModel.probabilities(nums);
  final stressIndex = _argMax(stressProbs);

  final moodIndex = mood == null ? -1 : kMoods.indexOf(mood);
  final useMood = moodIndex >= 0;
  final features = useMood
      ? <double>[
          ...nums,
          for (var i = 0; i < kMoods.length; i++) i == moodIndex ? 1.0 : 0.0,
        ]
      : nums;
  final mentalProbs = (useMood ? _mental8 : _mental4).probabilities(features);
  final mentalIndex = _argMax(mentalProbs);

  return StateEstimate(
    stressIndex: stressIndex,
    stressConfidence: stressProbs[stressIndex],
    mentalIndex: mentalIndex,
    mentalConfidence: mentalProbs[mentalIndex],
    usedMood: useMood,
    date: DateTime.now().toIso8601String().substring(0, 10),
  );
}

/// Lets the Home tab update as soon as a check-in is saved.
final ValueNotifier<StateEstimate?> latestEstimate = ValueNotifier<StateEstimate?>(null);

class EstimateStore {
  static Future<void> save(StateEstimate e) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('est_stress', e.stressIndex);
    await prefs.setDouble('est_stress_conf', e.stressConfidence);
    await prefs.setInt('est_mental', e.mentalIndex);
    await prefs.setDouble('est_mental_conf', e.mentalConfidence);
    await prefs.setBool('est_mood', e.usedMood);
    await prefs.setString('est_date', e.date);
    latestEstimate.value = e;
  }

  static Future<StateEstimate?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final stress = prefs.getInt('est_stress');
    final stressConf = prefs.getDouble('est_stress_conf');
    final mental = prefs.getInt('est_mental');
    final mentalConf = prefs.getDouble('est_mental_conf');
    final usedMood = prefs.getBool('est_mood');
    final date = prefs.getString('est_date');
    if (stress == null || stressConf == null || mental == null ||
        mentalConf == null || usedMood == null || date == null) {
      return null;
    }
    return StateEstimate(
      stressIndex: stress.clamp(0, kStressLabels.length - 1).toInt(),
      stressConfidence: stressConf,
      mentalIndex: mental.clamp(0, kMentalLabels.length - 1).toInt(),
      mentalConfidence: mentalConf,
      usedMood: usedMood,
      date: date,
    );
  }
}