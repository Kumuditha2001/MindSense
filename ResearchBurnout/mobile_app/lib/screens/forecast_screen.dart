import 'package:flutter/material.dart';
import '../services/api_service.dart';

/// Early Detection: 90-day mental-health forecast from the LSTM model.
/// Needs 30 daily check-ins before a forecast can be made.
class ForecastScreen extends StatefulWidget {
  const ForecastScreen({super.key});

  @override
  State<ForecastScreen> createState() => _ForecastScreenState();
}

class _ForecastScreenState extends State<ForecastScreen> {
  static const int _requiredDays = 30;
  static const List<String> _levels = [
    'Normal',
    'Mild Stress',
    'Moderate Stress',
    'Severe Stress',
    'Anxiety',
    'Depression',
  ];

  bool _loading = true;
  String? _error;
  int? _daysLogged;
  Map<String, dynamic>? _forecast;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await ApiService.getForecast();
      if (!mounted) return;
      setState(() {
        _forecast = result;
        _daysLogged = (result['days_logged'] as num?)?.toInt();
      });
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceFirst('Exception: ', '');
      final m = RegExp(r'You have (\d+)').firstMatch(msg);
      setState(() {
        _forecast = null;
        _error = msg;
        _daysLogged = m != null ? int.tryParse(m.group(1)!) : null;
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  String _formatDate(DateTime d) => '${d.day}/${d.month}/${d.year}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('3-Month Forecast'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Early Detection',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                const Text(
                  'Predicted from your last 30 daily check-ins',
                  style: TextStyle(color: Colors.grey),
                ),
                const SizedBox(height: 16),
                _buildBody(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_error != null) {
      final logged = _daysLogged;
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.orange.shade50,
          border: Border.all(color: Colors.orange),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('No forecast yet', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(_error!),
            if (logged != null) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: (logged / _requiredDays).clamp(0.0, 1.0),
                minHeight: 8,
                borderRadius: BorderRadius.circular(4),
              ),
              const SizedBox(height: 6),
              Text('$logged / $_requiredDays check-ins logged',
                  style: const TextStyle(color: Colors.black54)),
            ],
            const SizedBox(height: 8),
            const Text(
              'Log your daily check-in on the Check-in tab. Once you reach 30 entries, your forecast appears here.',
              style: TextStyle(color: Colors.grey),
            ),
          ],
        ),
      );
    }

    final f = _forecast!;
    final scores = ((f['forecast_scores'] as List?) ?? const [])
        .map((e) => (e as num).toDouble())
        .toList();

    final today = DateTime.now();
    final cards = <Widget>[
      _ForecastCard(
        label: 'In 30 days (${_formatDate(today.add(const Duration(days: 30)))})',
        category: (f['day_30_category'] ?? '-').toString(),
        color: Colors.orange.shade100,
      ),
      _ForecastCard(
        label: 'In 60 days (${_formatDate(today.add(const Duration(days: 60)))})',
        category: (f['day_60_category'] ?? '-').toString(),
        color: Colors.blue.shade100,
      ),
      _ForecastCard(
        label: 'In 90 days (${_formatDate(today.add(const Duration(days: 90)))})',
        category: (f['day_90_category'] ?? '-').toString(),
        color: Colors.purple.shade100,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 150,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: cards,
          ),
        ),
        const SizedBox(height: 24),
        const Text('90-day trend',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        const Text('0 = Normal  ...  5 = Depression',
            style: TextStyle(color: Colors.grey, fontSize: 12)),
        const SizedBox(height: 12),
        Container(
          height: 200,
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(8, 12, 12, 8),
          decoration: BoxDecoration(
            border: Border.all(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(12),
          ),
          child: CustomPaint(
            painter: _TrendPainter(scores, _levels.length - 1),
          ),
        ),
        const SizedBox(height: 8),
        const Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Today', style: TextStyle(color: Colors.grey, fontSize: 12)),
            Text('+90 days', style: TextStyle(color: Colors.grey, fontSize: 12)),
          ],
        ),
        const SizedBox(height: 16),
        const Text(
          'This forecast is a screening aid, not a diagnosis. If you are struggling, please talk to a counsellor or someone you trust.',
          style: TextStyle(color: Colors.grey, fontSize: 12),
        ),
      ],
    );
  }
}

class _ForecastCard extends StatelessWidget {
  final String label;
  final String category;
  final Color color;

  const _ForecastCard({
    required this.label,
    required this.category,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 210,
      margin: const EdgeInsets.only(right: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
          const Spacer(),
          const Text('Predicted Mental State',
              style: TextStyle(color: Colors.black54)),
          Text(
            category,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Colors.deepPurple,
            ),
          ),
        ],
      ),
    );
  }
}

/// Simple line chart (no extra packages needed).
class _TrendPainter extends CustomPainter {
  final List<double> values;
  final int maxLevel;

  _TrendPainter(this.values, this.maxLevel);

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = Colors.grey.shade300
      ..strokeWidth = 1;
    for (int i = 0; i <= maxLevel; i++) {
      final y = size.height - (i / maxLevel) * size.height;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    if (values.length < 2) return;

    final line = Paint()
      ..color = Colors.deepPurple
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;

    final path = Path();
    for (int i = 0; i < values.length; i++) {
      final x = (i / (values.length - 1)) * size.width;
      final v = values[i].clamp(0.0, maxLevel.toDouble());
      final y = size.height - (v / maxLevel) * size.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, line);
  }

  @override
  bool shouldRepaint(covariant _TrendPainter old) => old.values != values;
}
