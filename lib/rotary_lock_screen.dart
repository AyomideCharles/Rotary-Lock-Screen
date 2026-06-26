import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const List<String> digits = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'];
const String passCode = '1234';

final Map<String, double> holeDeg = () {
  final m = <String, double>{};
  double a = -25;
  for (final d in digits) {
    m[d] = a;
    a -= 32;
  }
  return m;
}();
const double stopDeg = 10.0;

class RotaryLockScreen extends StatefulWidget {
  const RotaryLockScreen({super.key});
  @override
  State<RotaryLockScreen> createState() => _RotaryLockScreenState();
}

class _RotaryLockScreenState extends State<RotaryLockScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spring;
  late final Animation<double> _springAnim;
  double _springFrom = 0, _rotDeg = 0;

  String _entered = '';
  bool _isError = false, _unlocked = false;
  bool _dragging = false;
  String _activeDigit = '';
  double _activeMaxRot = 0, _prevAngle = 0, _virtualRot = 0;
  int _lastTick = 0;

  @override
  void initState() {
    super.initState();
    _spring = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    );
    _springAnim = CurvedAnimation(parent: _spring, curve: Curves.elasticOut);
    _springAnim.addListener(
      () => setState(() => _rotDeg = _springFrom * (1 - _springAnim.value)),
    );
  }

  @override
  void dispose() {
    _spring.dispose();
    super.dispose();
  }

  void _onPanStart(DragStartDetails d, Offset c, double holeOrb, double holeR) {
    if (_unlocked || _isError) return;
    if (_spring.isAnimating) _spring.stop();
    _dragging = false;
    final rot = _rotDeg * pi / 180;
    for (final dig in digits) {
      final a = holeDeg[dig]! * pi / 180 + rot;
      final hc = Offset(c.dx + cos(a) * holeOrb, c.dy + sin(a) * holeOrb);
      if ((d.localPosition - hc).distance <= holeR * 1.8) {
        _dragging = true;
        _activeDigit = dig;
        _activeMaxRot = ((stopDeg - holeDeg[dig]!) % 360 + 360) % 360;
        _virtualRot = _rotDeg;
        _lastTick = 0;
        _prevAngle = _pAngle(d.localPosition, c);
        break;
      }
    }
  }

  void _onPanUpdate(DragUpdateDetails d, Offset c) {
    if (!_dragging) return;
    double cur = _pAngle(d.localPosition, c), delta = cur - _prevAngle;
    if (delta > 180) delta -= 360;
    if (delta < -180) delta += 360;
    _virtualRot = max(0, _virtualRot + delta);
    final next = min(_virtualRot, _activeMaxRot);
    final tick = (next / 6).floor();
    if (tick != _lastTick && next < _activeMaxRot) {
      HapticFeedback.selectionClick();
      _lastTick = tick;
    }
    setState(() => _rotDeg = next);
    _prevAngle = cur;
  }

  void _onPanEnd(DragEndDetails _) {
    if (!_dragging) return;
    _dragging = false;
    if (_rotDeg >= _activeMaxRot - 15 && _entered.length < passCode.length) {
      HapticFeedback.mediumImpact();
      setState(() => _entered += _activeDigit);
      if (_entered.length == passCode.length) {
        if (_entered == passCode) {
          HapticFeedback.heavyImpact();
          Future.delayed(const Duration(milliseconds: 350), () {
            if (mounted) setState(() => _unlocked = true);
          });
        } else {
          HapticFeedback.vibrate();
          setState(() => _isError = true);
          Future.delayed(const Duration(milliseconds: 700), () {
            if (mounted) {
              setState(() {
                _isError = false;
                _entered = '';
              });
            }
          });
        }
      }
    }
    _springFrom = _rotDeg;
    _spring.forward(from: 0);
  }

  double _pAngle(Offset p, Offset c) =>
      atan2(p.dy - c.dy, p.dx - c.dx) * 180 / pi;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: SafeArea(child: _unlocked ? _buildUnlocked() : _buildLock()),
  );

  Widget _buildUnlocked() => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'UNLOCKED',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            letterSpacing: 4,
            color: Colors.black,
          ),
        ),
        const SizedBox(height: 20),
        TextButton(
          onPressed: () => setState(() {
            _unlocked = false;
            _entered = '';
            _isError = false;
            _rotDeg = 0;
          }),
          child: const Text(
            '← Lock again',
            style: TextStyle(color: Colors.grey),
          ),
        ),
      ],
    ),
  );

  Widget _buildLock() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 52),
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 28),
        child: Text(
          'ENTER\nPASSCODE',
          style: TextStyle(
            fontSize: 34,
            fontWeight: FontWeight.w800,
            height: 1.05,
            letterSpacing: -0.5,
            color: Colors.black,
          ),
        ),
      ),
      const SizedBox(height: 28),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: _buildDots(),
      ),
      Expanded(
        child: Center(
          child: LayoutBuilder(
            builder: (ctx, box) {
              final size = min(box.maxWidth, 370.0);
              final center = Offset(size / 2, size / 2);
              final outerR = size / 2 - 4;
              final holeOrb = outerR * 0.735;
              final holeR = outerR * 0.155;
              return GestureDetector(
                onPanStart: (d) => _onPanStart(d, center, holeOrb, holeR),
                onPanUpdate: (d) => _onPanUpdate(d, center),
                onPanEnd: _onPanEnd,
                child: CustomPaint(
                  size: Size(size, size),
                  painter: _DialPainter(rotDeg: _rotDeg, isError: _isError),
                ),
              );
            },
          ),
        ),
      ),
      const SizedBox(height: 40),
    ],
  );

  Widget _buildDots() => Row(
    children: List.generate(passCode.length, (i) {
      final filled = i < _entered.length;
      Color border, fill;
      if (_isError) {
        border = const Color(0xFFE02020);
        fill = const Color(0xFFE02020);
      } else if (filled) {
        border = Colors.black;
        fill = const Color(0xFFE02020);
      } else {
        border = Colors.black;
        fill = Colors.transparent;
      }
      return Container(
        margin: const EdgeInsets.only(right: 12),
        width: 18,
        height: 18,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: (filled || _isError) ? fill : Colors.transparent,
          border: Border.all(color: border, width: 2.5),
        ),
      );
    }),
  );
}

class _DialPainter extends CustomPainter {
  final double rotDeg;
  final bool isError;
  const _DialPainter({required this.rotDeg, required this.isError});
  static const _dark = Color(0xFF1A1A1A);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width, cx = s / 2, cy = s / 2, c = Offset(cx, cy);
    final outerR = s / 2 - 4;
    final ringOuter = outerR * 0.95;
    final ringInner = outerR * 0.505;
    final holeOrb = outerR * 0.735;
    final holeR = outerR * 0.155;
    final centerR = outerR * 0.45;
    final capR = (ringOuter - ringInner) / 2;
    final rot = rotDeg * pi / 180;

    canvas.drawCircle(c, outerR, Paint()..color = _dark);

    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(rot);
    canvas.translate(-cx, -cy);

    final a0 = holeDeg['0']! * pi / 180;
    final a1 = holeDeg['1']! * pi / 180;
    final sweep = (a1 + 2 * pi) - a0;

    final band = Path()
      ..arcTo(Rect.fromCircle(center: c, radius: ringOuter), a0, sweep, true)
      ..arcTo(
        Rect.fromCircle(center: c, radius: ringInner),
        a0 + sweep,
        -sweep,
        false,
      )
      ..close();
    canvas.drawPath(band, Paint()..color = Colors.white);

    final cap0 = Offset(cx + cos(a0) * holeOrb, cy + sin(a0) * holeOrb);
    final cap1 = Offset(cx + cos(a1) * holeOrb, cy + sin(a1) * holeOrb);
    canvas.drawCircle(cap0, capR, Paint()..color = Colors.white);
    canvas.drawCircle(cap1, capR, Paint()..color = Colors.white);

    for (final dig in digits) {
      final a = holeDeg[dig]! * pi / 180;
      final hx = cx + cos(a) * holeOrb, hy = cy + sin(a) * holeOrb;
      canvas.drawCircle(Offset(hx, hy), holeR, Paint()..color = _dark);
    }

    canvas.restore();

    canvas.drawCircle(c, centerR, Paint()..color = Colors.white);

    final sx = cx + cos(stopDeg * pi / 180) * holeOrb;
    final sy = cy + sin(stopDeg * pi / 180) * holeOrb;
    canvas.drawCircle(
      Offset(sx, sy),
      holeR * 0.5,
      Paint()..color = isError ? const Color(0xFFE02020) : Colors.white,
    );

    final tp = TextPainter(textDirection: TextDirection.ltr);
    for (final dig in digits) {
      final a = holeDeg[dig]! * pi / 180;
      final hx = cx + cos(a) * holeOrb, hy = cy + sin(a) * holeOrb;
      tp.text = TextSpan(
        text: dig,
        style: TextStyle(
          color: Colors.white,
          fontSize: holeR * 1.0,
          fontWeight: FontWeight.w800,
        ),
      );
      tp.layout();
      tp.paint(canvas, Offset(hx - tp.width / 2, hy - tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(_DialPainter o) =>
      o.rotDeg != rotDeg || o.isError != isError;
}
