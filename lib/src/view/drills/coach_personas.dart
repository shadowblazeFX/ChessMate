import 'dart:math' as math;
import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

/// 12 flat borderless Chess.com-style move review badges matching Video 1 identically:
/// pure solid vibrant circle + crisp pure-white vector symbol, ZERO outer ring/border.
enum ReviewBadgeKind {
  brilliant,
  great,
  best,
  excellent,
  good,
  book,
  forced,
  tricky,
  inaccuracy,
  mistake,
  miss,
  blunder,
}

extension ReviewBadgeKindX on ReviewBadgeKind {
  Color get color => switch (this) {
        ReviewBadgeKind.brilliant => const Color(0xFF1BACA6),
        ReviewBadgeKind.great => const Color(0xFF5C8BB0),
        ReviewBadgeKind.best => const Color(0xFF95BB4A),
        ReviewBadgeKind.excellent => const Color(0xFF81B64C),
        ReviewBadgeKind.good => const Color(0xFF8FA86A),
        ReviewBadgeKind.book => const Color(0xFFA88865),
        ReviewBadgeKind.forced => const Color(0xFF96AF8B),
        ReviewBadgeKind.tricky => const Color(0xFF9B51E0),
        ReviewBadgeKind.inaccuracy => const Color(0xFFF7C631),
        ReviewBadgeKind.mistake => const Color(0xFFE58F2A),
        ReviewBadgeKind.miss => const Color(0xFFEE6C4D),
        ReviewBadgeKind.blunder => const Color(0xFFCA3431),
      };

  String get symbol => switch (this) {
        ReviewBadgeKind.brilliant => '!!',
        ReviewBadgeKind.great => '!',
        ReviewBadgeKind.best => '★',
        ReviewBadgeKind.excellent => '👍',
        ReviewBadgeKind.good => '✓',
        ReviewBadgeKind.book => 'B',
        ReviewBadgeKind.forced => '→',
        ReviewBadgeKind.tricky => '!?',
        ReviewBadgeKind.inaccuracy => '?!',
        ReviewBadgeKind.mistake => '?',
        ReviewBadgeKind.miss => '✕',
        ReviewBadgeKind.blunder => '??',
      };

  String get label => switch (this) {
        ReviewBadgeKind.brilliant => 'Brilliant',
        ReviewBadgeKind.great => 'Great',
        ReviewBadgeKind.best => 'Best',
        ReviewBadgeKind.excellent => 'Excellent',
        ReviewBadgeKind.good => 'Good',
        ReviewBadgeKind.book => 'Book',
        ReviewBadgeKind.forced => 'Forced',
        ReviewBadgeKind.tricky => 'Tricky',
        ReviewBadgeKind.inaccuracy => 'Inaccuracy',
        ReviewBadgeKind.mistake => 'Mistake',
        ReviewBadgeKind.miss => 'Miss',
        ReviewBadgeKind.blunder => 'Blunder',
      };
}

/// Crisp, pure-vector, borderless solid-circle move feedback icon matching Video 1.
/// Renders identically on every Android DPI with zero font/PNG border artifacts.
class FlatReviewBadge extends StatelessWidget {
  const FlatReviewBadge({
    required this.kind,
    this.size = 24,
    this.shadow = false,
    super.key,
  });

  final ReviewBadgeKind kind;
  final double size;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: shadow
          ? BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.28),
                  blurRadius: 3,
                  offset: const Offset(0, 1.2),
                ),
              ],
            )
          : null,
      child: CustomPaint(
        size: Size.square(size),
        painter: _FlatBadgePainter(kind: kind),
      ),
    );
  }
}

class _FlatBadgePainter extends CustomPainter {
  const _FlatBadgePainter({required this.kind});
  final ReviewBadgeKind kind;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final c = Offset(s / 2, s / 2);
    final r = s / 2;

    // Pure solid flat circle — ZERO outer border/ring.
    final bg = Paint()
      ..color = kind.color
      ..isAntiAlias = true
      ..style = PaintingStyle.fill;
    canvas.drawCircle(c, r, bg);

    final whiteFill = Paint()
      ..color = Colors.white
      ..isAntiAlias = true
      ..style = PaintingStyle.fill;

    final whiteStroke = Paint()
      ..color = Colors.white
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (kind) {
      case ReviewBadgeKind.brilliant:
        _drawExclamation(canvas, Offset(s * 0.355, s * 0.50), s * 0.58, s * 0.145, whiteFill);
        _drawExclamation(canvas, Offset(s * 0.645, s * 0.50), s * 0.58, s * 0.145, whiteFill);
      case ReviewBadgeKind.great:
        _drawExclamation(canvas, Offset(s * 0.50, s * 0.50), s * 0.62, s * 0.17, whiteFill);
      case ReviewBadgeKind.best:
        _drawStar(canvas, Offset(s * 0.50, s * 0.49), s * 0.33, s * 0.16, whiteFill);
      case ReviewBadgeKind.excellent:
        _drawThumbsUp(canvas, s, whiteFill);
      case ReviewBadgeKind.good:
        whiteStroke.strokeWidth = s * 0.145;
        final p = Path()
          ..moveTo(s * 0.255, s * 0.53)
          ..lineTo(s * 0.43, s * 0.70)
          ..lineTo(s * 0.755, s * 0.335);
        canvas.drawPath(p, whiteStroke);
      case ReviewBadgeKind.book:
        _drawOpenBook(canvas, s, whiteFill, bg.color);
      case ReviewBadgeKind.forced:
        whiteStroke.strokeWidth = s * 0.13;
        final shaft = Path()
          ..moveTo(s * 0.24, s * 0.50)
          ..lineTo(s * 0.73, s * 0.50);
        canvas.drawPath(shaft, whiteStroke);
        final head = Path()
          ..moveTo(s * 0.52, s * 0.285)
          ..lineTo(s * 0.75, s * 0.50)
          ..lineTo(s * 0.52, s * 0.715);
        canvas.drawPath(head, whiteStroke);
      case ReviewBadgeKind.tricky:
        _drawExclamation(canvas, Offset(s * 0.32, s * 0.50), s * 0.56, s * 0.13, whiteFill);
        _drawQuestion(canvas, Offset(s * 0.65, s * 0.50), s * 0.56, s * 0.125, whiteFill, whiteStroke);
      case ReviewBadgeKind.inaccuracy:
        _drawQuestion(canvas, Offset(s * 0.365, s * 0.50), s * 0.56, s * 0.12, whiteFill, whiteStroke);
        _drawExclamation(canvas, Offset(s * 0.70, s * 0.50), s * 0.56, s * 0.125, whiteFill);
      case ReviewBadgeKind.mistake:
        _drawQuestion(canvas, Offset(s * 0.50, s * 0.50), s * 0.62, s * 0.15, whiteFill, whiteStroke);
      case ReviewBadgeKind.miss:
        whiteStroke.strokeWidth = s * 0.145;
        canvas.drawLine(Offset(s * 0.31, s * 0.31), Offset(s * 0.69, s * 0.69), whiteStroke);
        canvas.drawLine(Offset(s * 0.69, s * 0.31), Offset(s * 0.31, s * 0.69), whiteStroke);
      case ReviewBadgeKind.blunder:
        _drawQuestion(canvas, Offset(s * 0.315, s * 0.50), s * 0.55, s * 0.115, whiteFill, whiteStroke);
        _drawQuestion(canvas, Offset(s * 0.685, s * 0.50), s * 0.55, s * 0.115, whiteFill, whiteStroke);
    }
  }

  void _drawExclamation(Canvas canvas, Offset center, double h, double w, Paint fill) {
    final top = center.dy - h * 0.50;
    final barH = h * 0.68;
    final bar = Path()
      ..moveTo(center.dx - w * 0.52, top + w * 0.32)
      ..quadraticBezierTo(center.dx - w * 0.52, top, center.dx, top)
      ..quadraticBezierTo(center.dx + w * 0.52, top, center.dx + w * 0.52, top + w * 0.32)
      ..lineTo(center.dx + w * 0.30, top + barH)
      ..quadraticBezierTo(center.dx, top + barH + w * 0.14, center.dx - w * 0.30, top + barH)
      ..close();
    canvas.drawPath(bar, fill);
    canvas.drawCircle(Offset(center.dx, center.dy + h * 0.38), w * 0.44, fill);
  }

  void _drawQuestion(
    Canvas canvas,
    Offset center,
    double h,
    double strokeW,
    Paint fill,
    Paint stroke,
  ) {
    stroke.strokeWidth = strokeW;
    final r = h * 0.23;
    final archTop = center.dy - h * 0.41;
    final p = Path()
      ..moveTo(center.dx - r * 0.85, archTop + r * 0.72)
      ..cubicTo(
        center.dx - r * 0.90,
        archTop - r * 0.15,
        center.dx + r * 1.05,
        archTop - r * 0.15,
        center.dx + r * 0.95,
        archTop + r * 0.82,
      )
      ..cubicTo(
        center.dx + r * 0.90,
        archTop + r * 1.40,
        center.dx + r * 0.04,
        archTop + r * 1.48,
        center.dx + r * 0.02,
        center.dy + h * 0.12,
      );
    canvas.drawPath(p, stroke);
    canvas.drawCircle(Offset(center.dx + r * 0.02, center.dy + h * 0.365), strokeW * 0.58, fill);
  }

  void _drawStar(Canvas canvas, Offset center, double outerR, double innerR, Paint fill) {
    final path = Path();
    const pts = 5;
    for (int i = 0; i < pts * 2; i++) {
      final angle = (-math.pi / 2) + i * (math.pi / pts);
      final rad = i.isEven ? outerR : innerR;
      final pt = Offset(center.dx + math.cos(angle) * rad, center.dy + math.sin(angle) * rad);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
    canvas.drawPath(path, fill);
    // Soft rounded corners via thin fill-colored stroke matching Video 1 star
    final roundPaint = Paint()
      ..color = fill.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = outerR * 0.16
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    canvas.drawPath(path, roundPaint);
  }

  void _drawThumbsUp(Canvas canvas, double s, Paint fill) {
    // Cuff rectangle on the left
    final cuff = RRect.fromRectAndRadius(
      Rect.fromLTWH(s * 0.21, s * 0.45, s * 0.14, s * 0.30),
      Radius.circular(s * 0.045),
    );
    canvas.drawRRect(cuff, fill);
    // Hand body + upward thumb
    final hand = Path()
      ..moveTo(s * 0.385, s * 0.46)
      ..lineTo(s * 0.49, s * 0.26)
      ..quadraticBezierTo(s * 0.54, s * 0.19, s * 0.585, s * 0.25)
      ..lineTo(s * 0.56, s * 0.43)
      ..lineTo(s * 0.725, s * 0.43)
      ..quadraticBezierTo(s * 0.805, s * 0.43, s * 0.785, s * 0.52)
      ..lineTo(s * 0.735, s * 0.70)
      ..quadraticBezierTo(s * 0.715, s * 0.76, s * 0.64, s * 0.76)
      ..lineTo(s * 0.43, s * 0.76)
      ..quadraticBezierTo(s * 0.385, s * 0.76, s * 0.385, s * 0.70)
      ..close();
    canvas.drawPath(hand, fill);
  }

  void _drawOpenBook(Canvas canvas, double s, Paint fill, Color bgColor) {
    final spineGap = s * 0.045;
    final leftPage = Path()
      ..moveTo(s * 0.22, s * 0.32)
      ..quadraticBezierTo(s * 0.36, s * 0.27, s * 0.50 - spineGap / 2, s * 0.34)
      ..lineTo(s * 0.50 - spineGap / 2, s * 0.72)
      ..quadraticBezierTo(s * 0.36, s * 0.65, s * 0.22, s * 0.70)
      ..close();
    final rightPage = Path()
      ..moveTo(s * 0.78, s * 0.32)
      ..quadraticBezierTo(s * 0.64, s * 0.27, s * 0.50 + spineGap / 2, s * 0.34)
      ..lineTo(s * 0.50 + spineGap / 2, s * 0.72)
      ..quadraticBezierTo(s * 0.64, s * 0.65, s * 0.78, s * 0.70)
      ..close();
    canvas.drawPath(leftPage, fill);
    canvas.drawPath(rightPage, fill);
    // Crisp tiny spine notch at bottom
    final notch = Paint()
      ..color = bgColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.032
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    canvas.drawLine(Offset(s * 0.50, s * 0.33), Offset(s * 0.50, s * 0.73), notch);
  }

  @override
  bool shouldRepaint(covariant _FlatBadgePainter oldDelegate) => oldDelegate.kind != kind;
}

/// Distinct Coach Personalities selectable in both Play Coach & Game Review.
/// IDs map directly to StudioStore.getCoachStyle() / setCoachStyle().
class CoachPersonality {
  const CoachPersonality({
    required this.id,
    required this.name,
    required this.role,
    required this.tagline,
    required this.accentColor,
    required this.cardBg,
    required this.skinColor,
    required this.hairColor,
    required this.shirtColor,
    required this.jacketColor,
    required this.hasGlasses,
    required this.hasBeard,
    required this.longHair,
    required this.isFemale,
    required this.voiceRateFactor,
    required this.voicePitch,
    required this.greetings,
    required this.brilliantLead,
    required this.greatLead,
  });

  final String id;
  final String name;
  final String role;
  final String tagline;
  final Color accentColor;
  final Color cardBg;
  final Color skinColor;
  final Color hairColor;
  final Color shirtColor;
  final Color jacketColor;
  final bool hasGlasses;
  final bool hasBeard;
  final bool longHair;
  final bool isFemale;
  final double voiceRateFactor;
  final double voicePitch;
  final List<String> greetings;
  final String brilliantLead;
  final String greatLead;
}

const List<CoachPersonality> kCoachPersonalities = [
  CoachPersonality(
    id: 'tactical',
    name: 'Coach Vishy',
    role: 'Tactical Master',
    tagline: 'Sharp tactics, sacrifices & winning combos',
    accentColor: Color(0xFF1BACA6),
    cardBg: Color(0xFF283536),
    skinColor: Color(0xFFC7865A),
    hairColor: Color(0xFF252427),
    shirtColor: Color(0xFFD67375),
    jacketColor: Color(0xFF473E5F),
    hasGlasses: true,
    hasBeard: false,
    longHair: false,
    isFemale: false,
    voiceRateFactor: 1.02,
    voicePitch: 1.00,
    greetings: [
      'Spot the tactics early and keep your king safe!',
      'Let us calculate cleanly — look for checks, captures, and threats.',
      'Stay sharp today. Every forcing move deserves a quick check!',
    ],
    brilliantLead: 'What a shot',
    greatLead: 'Crucial find',
  ),
  CoachPersonality(
    id: 'mentor',
    name: 'Coach David',
    role: 'Friendly Mentor',
    tagline: 'Calm guidance, fundamentals & confidence',
    accentColor: Color(0xFF81B64C),
    cardBg: Color(0xFF2C3626),
    skinColor: Color(0xFFE3B18A),
    hairColor: Color(0xFF5D4029),
    shirtColor: Color(0xFFE8ECE5),
    jacketColor: Color(0xFF3E5238),
    hasGlasses: false,
    hasBeard: false,
    longHair: false,
    isFemale: false,
    voiceRateFactor: 0.95,
    voicePitch: 0.91,
    greetings: [
      'Play calmly and enjoy the game — I will guide you step by step.',
      'Focus on active pieces and safe development. You have got this!',
      'Great time for a warm-up game. Take your time on key turns.',
    ],
    brilliantLead: 'Outstanding sacrifice',
    greatLead: 'Nice precision',
  ),
  CoachPersonality(
    id: 'opening',
    name: 'Coach Maya',
    role: 'Opening Guide',
    tagline: 'Center control, harmony & book plans',
    accentColor: Color(0xFF5C8BB0),
    cardBg: Color(0xFF25323E),
    skinColor: Color(0xFFD49E76),
    hairColor: Color(0xFF2D1E19),
    shirtColor: Color(0xFF29A69E),
    jacketColor: Color(0xFFE8DFD1),
    hasGlasses: false,
    hasBeard: false,
    longHair: true,
    isFemale: true,
    voiceRateFactor: 0.98,
    voicePitch: 1.08,
    greetings: [
      'Fight for the center, develop smoothly, and castle early!',
      'Let us build clean piece harmony right out of the opening.',
      'Watch how each pawn move changes the diagonals and outposts.',
    ],
    brilliantLead: 'Inspired breakthrough',
    greatLead: 'Strong positional find',
  ),
  CoachPersonality(
    id: 'endgame',
    name: 'Coach Viktor',
    role: 'Endgame Pro',
    tagline: 'Precision, king activity & pawn races',
    accentColor: Color(0xFFE58F2A),
    cardBg: Color(0xFF3B3023),
    skinColor: Color(0xFFDFB08C),
    hairColor: Color(0xFFA7ACB2),
    shirtColor: Color(0xFF2B3544),
    jacketColor: Color(0xFF6B533E),
    hasGlasses: true,
    hasBeard: true,
    longHair: false,
    isFemale: false,
    voiceRateFactor: 0.92,
    voicePitch: 0.83,
    greetings: [
      'Small edges decide games. Keep every pawn move purposeful.',
      'Activate your pieces and deny your opponent counterplay.',
      'Stay patient — simplify only when the endgame favors you.',
    ],
    brilliantLead: 'Masterpiece move',
    greatLead: 'Surgical move',
  ),
];

CoachPersonality coachById(String id) {
  return kCoachPersonalities.firstWhere(
    (c) => c.id == id,
    orElse: () => kCoachPersonalities.first,
  );
}

/// Custom-drawn illustrated coach bust portrait — distinct hair, skin tone,
/// glasses, beard, shirt, and blazer for each coach personality.
class CoachAvatarWidget extends StatelessWidget {
  const CoachAvatarWidget({
    required this.persona,
    this.size = 56,
    this.bustOnly = false,
    this.showBorder = false,
    super.key,
  });

  final CoachPersonality persona;
  final double size;
  final bool bustOnly;
  final bool showBorder;

  @override
  Widget build(BuildContext context) {
    final art = CustomPaint(
      size: Size.square(size),
      painter: _CoachPortraitPainter(persona: persona),
    );
    if (bustOnly) {
      return SizedBox(width: size, height: size, child: art);
    }
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: persona.cardBg,
        borderRadius: BorderRadius.circular(size * 0.22),
        border: showBorder ? Border.all(color: persona.accentColor, width: 2.0) : null,
      ),
      child: art,
    );
  }
}

class _CoachPortraitPainter extends CustomPainter {
  const _CoachPortraitPainter({required this.persona});
  final CoachPersonality persona;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w * 0.5;

    Color shade(Color c, double factor) {
      final hsl = HSLColor.fromColor(c);
      return hsl.withLightness((hsl.lightness * factor).clamp(0.0, 1.0)).toColor();
    }

    // Long back hair (Coach Maya)
    if (persona.longHair) {
      final backHair = Path()
        ..moveTo(w * 0.21, h * 0.34)
        ..quadraticBezierTo(cx, h * 0.08, w * 0.79, h * 0.34)
        ..lineTo(w * 0.83, h * 0.80)
        ..quadraticBezierTo(cx, h * 0.86, w * 0.17, h * 0.80)
        ..close();
      canvas.drawPath(backHair, Paint()..color = persona.hairColor..isAntiAlias = true);
    }

    // Shoulders / jacket bust
    final jacketPath = Path()
      ..moveTo(w * 0.08, h * 1.02)
      ..quadraticBezierTo(w * 0.10, h * 0.76, w * 0.34, h * 0.71)
      ..lineTo(w * 0.66, h * 0.71)
      ..quadraticBezierTo(w * 0.90, h * 0.76, w * 0.92, h * 1.02)
      ..close();
    canvas.drawPath(jacketPath, Paint()..color = persona.jacketColor..isAntiAlias = true);

    // Shirt V-front
    final shirtPath = Path()
      ..moveTo(w * 0.33, h * 0.71)
      ..lineTo(w * 0.50, h * 1.02)
      ..lineTo(w * 0.67, h * 0.71)
      ..close();
    canvas.drawPath(shirtPath, Paint()..color = persona.shirtColor..isAntiAlias = true);

    // Lapels
    final lapelPaint = Paint()..color = shade(persona.jacketColor, 0.82)..isAntiAlias = true;
    final leftLapel = Path()
      ..moveTo(w * 0.33, h * 0.71)
      ..lineTo(w * 0.27, h * 0.84)
      ..lineTo(w * 0.45, h * 0.98)
      ..lineTo(w * 0.38, h * 0.72)
      ..close();
    final rightLapel = Path()
      ..moveTo(w * 0.67, h * 0.71)
      ..lineTo(w * 0.73, h * 0.84)
      ..lineTo(w * 0.55, h * 0.98)
      ..lineTo(w * 0.62, h * 0.72)
      ..close();
    canvas.drawPath(leftLapel, lapelPaint);
    canvas.drawPath(rightLapel, lapelPaint);

    // Neck
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.415, h * 0.56, w * 0.17, h * 0.20),
        Radius.circular(w * 0.06),
      ),
      Paint()..color = shade(persona.skinColor, 0.88)..isAntiAlias = true,
    );

    // Collar flaps
    final collar = Paint()..color = shade(persona.shirtColor, 0.90)..isAntiAlias = true;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.415, h * 0.69)
        ..lineTo(w * 0.50, h * 0.77)
        ..lineTo(w * 0.35, h * 0.79)
        ..close(),
      collar,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.585, h * 0.69)
        ..lineTo(w * 0.50, h * 0.77)
        ..lineTo(w * 0.65, h * 0.79)
        ..close(),
      collar,
    );

    // Ears
    final earPaint = Paint()..color = shade(persona.skinColor, 0.92)..isAntiAlias = true;
    canvas.drawOval(Rect.fromCenter(center: Offset(w * 0.27, h * 0.44), width: w * 0.09, height: h * 0.13), earPaint);
    canvas.drawOval(Rect.fromCenter(center: Offset(w * 0.73, h * 0.44), width: w * 0.09, height: h * 0.13), earPaint);

    // Gold earrings for Coach Maya
    if (persona.longHair) {
      final gold = Paint()..color = const Color(0xFFF3C653)..isAntiAlias = true;
      canvas.drawCircle(Offset(w * 0.275, h * 0.515), w * 0.022, gold);
      canvas.drawCircle(Offset(w * 0.725, h * 0.515), w * 0.022, gold);
    }

    // Head oval
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, h * 0.42), width: w * 0.44, height: h * 0.47),
      Paint()..color = persona.skinColor..isAntiAlias = true,
    );

    // Hair top
    final hair = Paint()..color = persona.hairColor..isAntiAlias = true;
    final hairHighlight = Paint()..color = shade(persona.hairColor, 1.35)..isAntiAlias = true;
    if (persona.longHair) {
      final bangs = Path()
        ..moveTo(w * 0.27, h * 0.40)
        ..quadraticBezierTo(w * 0.25, h * 0.16, cx, h * 0.15)
        ..quadraticBezierTo(w * 0.76, h * 0.16, w * 0.73, h * 0.40)
        ..quadraticBezierTo(w * 0.65, h * 0.26, cx, h * 0.27)
        ..quadraticBezierTo(w * 0.36, h * 0.26, w * 0.27, h * 0.40)
        ..close();
      canvas.drawPath(bangs, hair);
    } else {
      final topHair = Path()
        ..moveTo(w * 0.275, h * 0.41)
        ..quadraticBezierTo(w * 0.24, h * 0.15, cx, h * 0.145)
        ..quadraticBezierTo(w * 0.76, h * 0.15, w * 0.725, h * 0.41)
        ..lineTo(w * 0.685, h * 0.30)
        ..quadraticBezierTo(w * 0.56, h * 0.255, w * 0.39, h * 0.28)
        ..lineTo(w * 0.315, h * 0.31)
        ..close();
      canvas.drawPath(topHair, hair);
      canvas.drawArc(
        Rect.fromCenter(center: Offset(w * 0.47, h * 0.25), width: w * 0.28, height: h * 0.11),
        math.pi * 1.1,
        math.pi * 0.75,
        false,
        hairHighlight..style = PaintingStyle.stroke..strokeWidth = w * 0.028..strokeCap = StrokeCap.round,
      );
    }

    // Trim beard (Coach Viktor)
    if (persona.hasBeard) {
      final beard = Path()
        ..moveTo(w * 0.305, h * 0.49)
        ..quadraticBezierTo(w * 0.32, h * 0.655, cx, h * 0.665)
        ..quadraticBezierTo(w * 0.68, h * 0.655, w * 0.695, h * 0.49)
        ..quadraticBezierTo(w * 0.65, h * 0.575, cx, h * 0.575)
        ..quadraticBezierTo(w * 0.35, h * 0.575, w * 0.305, h * 0.49)
        ..close();
      canvas.drawPath(beard, Paint()..color = persona.hairColor..isAntiAlias = true);
    }

    // Eyebrows
    final brow = Paint()
      ..color = shade(persona.hairColor, 0.85)
      ..strokeWidth = w * 0.028
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true;
    canvas.drawLine(Offset(w * 0.35, h * 0.365), Offset(w * 0.45, h * 0.36), brow);
    canvas.drawLine(Offset(w * 0.55, h * 0.36), Offset(w * 0.65, h * 0.365), brow);

    // Eyes
    final eyePaint = Paint()..color = const Color(0xFF1E1C1A)..isAntiAlias = true;
    canvas.drawCircle(Offset(w * 0.405, h * 0.415), w * 0.025, eyePaint);
    canvas.drawCircle(Offset(w * 0.595, h * 0.415), w * 0.025, eyePaint);
    final glint = Paint()..color = Colors.white..isAntiAlias = true;
    canvas.drawCircle(Offset(w * 0.413, h * 0.407), w * 0.008, glint);
    canvas.drawCircle(Offset(w * 0.603, h * 0.407), w * 0.008, glint);

    // Glasses (Coach Vishy & Coach Viktor)
    if (persona.hasGlasses) {
      final frame = Paint()
        ..color = persona.id == 'tactical' ? const Color(0xFFD9C7B2) : const Color(0xFF2B2D31)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.020
        ..isAntiAlias = true;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.325, h * 0.382, w * 0.145, h * 0.075), Radius.circular(w * 0.025)),
        frame,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.53, h * 0.382, w * 0.145, h * 0.075), Radius.circular(w * 0.025)),
        frame,
      );
      canvas.drawLine(Offset(w * 0.47, h * 0.415), Offset(w * 0.53, h * 0.415), frame);
    }

    // Subtle nose curve
    final nose = Paint()
      ..color = shade(persona.skinColor, 0.78)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.018
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    canvas.drawArc(
      Rect.fromCenter(center: Offset(cx, h * 0.475), width: w * 0.08, height: h * 0.045),
      0.15,
      math.pi - 0.3,
      false,
      nose,
    );

    // Warm friendly smile
    final smilePath = Path()
      ..moveTo(w * 0.41, h * 0.535)
      ..quadraticBezierTo(cx, h * 0.595, w * 0.59, h * 0.535)
      ..quadraticBezierTo(cx, h * 0.558, w * 0.41, h * 0.535)
      ..close();
    canvas.drawPath(smilePath, Paint()..color = Colors.white..isAntiAlias = true);
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.405, h * 0.532)
        ..quadraticBezierTo(cx, h * 0.595, w * 0.595, h * 0.532),
      Paint()
        ..color = persona.hasBeard ? const Color(0xFF42352C) : shade(persona.skinColor, 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.016
        ..strokeCap = StrokeCap.round
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(covariant _CoachPortraitPainter oldDelegate) =>
      oldDelegate.persona.id != persona.id;
}


/// Resolves the visual destination square of a move for square highlights and corner badges.
/// Fixes castling moves in dartchess where NormalMove.to can be the rook square (e.g. e1h1 -> g1, e1a1 -> c1).
Square visualMoveDestSquare(Position before, NormalMove move) {
  final piece = before.board.pieceAt(move.from);
  if (piece != null && piece.role == Role.king) {
    final target = before.board.pieceAt(move.to);
    final fromFile = move.from.value & 7;
    final fromRank = move.from.value >> 3;
    final toFile = move.to.value & 7;
    final isRookCastle = target != null && target.color == piece.color && target.role == Role.rook;
    if (isRookCastle || (toFile - fromFile).abs() >= 2) {
      final isKingside = toFile > fromFile;
      final kingDestFile = isKingside ? 6 : 2; // g-file or c-file
      return Square.fromCoords(File.values[kingDestFile], Rank.values[fromRank]);
    }
  }
  return move.to;
}
