import 'dart:math';
import 'dart:ui';
import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const MercadinhoApp());
}

String fmtMoney(int cents) {
  final neg = cents < 0 ? '-' : '';
  final abs = cents.abs();
  return '${neg}R\$ ${abs ~/ 100},${(abs % 100).toString().padLeft(2, '0')}';
}

String speakMoney(int cents) {
  final r = cents ~/ 100;
  final c = cents % 100;
  if (c == 0) return '$r reais';
  if (r == 0) return '$c centavos';
  return '$r reais e $c centavos';
}

class MercadinhoApp extends StatelessWidget {
  const MercadinhoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mercadinho do Pietro',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFFF7043)),
        useMaterial3: true,
        fontFamily: 'sans-serif',
      ),
      home: const GameScreen(),
    );
  }
}

// ==========================================
// MODELOS DO JOGO (VALORES EM CENTAVOS)
// ==========================================
class Product {
  final String id;
  final String name;
  final String emoji;
  final int costCents;
  int sellCents;
  int stock;
  final bool isHortifruti;
  bool unlocked;
  final int unlockPriceCents;

  Product({
    required this.id,
    required this.name,
    required this.emoji,
    required this.costCents,
    required this.sellCents,
    required this.stock,
    this.isHortifruti = false,
    this.unlocked = true,
    this.unlockPriceCents = 0,
  });
}

enum PaymentMethod { dinheiro, pix, cartao, dividido, parcelado }

class OrderItem {
  final Product product;
  final int qty;
  OrderItem(this.product, this.qty);
  int get subtotal => product.sellCents * qty;
}

class CustomerOrder {
  final String customerName;
  final bool isVip;
  final List<OrderItem> items;
  final int discountCents;
  final String discountLabel;
  final PaymentMethod method;
  final int paidCashCents;
  final int installments;

  CustomerOrder({
    required this.customerName,
    required this.isVip,
    required this.items,
    required this.discountCents,
    required this.discountLabel,
    required this.method,
    required this.paidCashCents,
    this.installments = 1,
  });

  int get rawTotal => items.fold(0, (s, i) => s + i.subtotal);
  int get total => max(100, rawTotal - discountCents);
  int get totalCost => items.fold(0, (s, i) => s + (i.product.costCents * i.qty));
  int get expectedChange => paidCashCents - total;
  int get splitRemaining => total - paidCashCents;
  int get installmentValue => total ~/ installments;
}

// ==========================================
// PERSONAGEM ARTICULADO 2.5D (PIETRO)
// ==========================================
class ArticulatedPietro extends PositionComponent {
  double _time = 0.0;
  double _walkPhase = 0.0;
  double _jumpTimer = 0.0;
  bool isWalking = false;
  bool facingLeft = false;

  Color shirtColor = const Color(0xFFE53935);
  bool hasCap = false;
  bool hasGlasses = false;
  bool goldApron = false;

  ArticulatedPietro({super.position})
      : super(size: Vector2(90, 175), anchor: Anchor.bottomCenter);

  void celebrate() => _jumpTimer = 0.65;

  @override
  void update(double dt) {
    super.update(dt);
    _time += dt;
    _walkPhase = isWalking ? _walkPhase + dt * 11.0 : 0.0;
    if (_jumpTimer > 0.0) _jumpTimer = max(0.0, _jumpTimer - dt);
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    final cx = size.x / 2;
    final bottomY = size.y;
    final celebrating = _jumpTimer > 0.0;
    final jumpOffset = celebrating ? sin((_jumpTimer / 0.65) * pi) * 28.0 : 0.0;
    final breath = sin(_time * 3.2) * 1.8;
    final walkBob = isWalking ? (sin(_walkPhase * 2).abs() * 3.5) : 0.0;

    final shadowScale = 1.0 - (jumpOffset / 90.0);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, bottomY - 4),
        width: 58 * shadowScale,
        height: 14 * shadowScale,
      ),
      Paint()..color = const Color(0x55000000),
    );

    canvas.save();
    canvas.translate(cx, bottomY - jumpOffset - walkBob);
    if (facingLeft) canvas.scale(-1, 1);

    final legSwing = isWalking ? sin(_walkPhase) * 0.42 : 0.0;
    final armSwing = celebrating ? -2.3 : (isWalking ? -sin(_walkPhase) * 0.45 : 0.08);
    final armSwingBack = celebrating ? -2.3 : (isWalking ? sin(_walkPhase) * 0.45 : -0.08);

    _drawLeg(canvas, -10, -legSwing, true);
    _drawArm(canvas, -20, -104 + breath, armSwingBack, true);
    _drawLeg(canvas, 10, legSwing, false);
    _drawTorso(canvas, breath);
    _drawHead(canvas, breath, celebrating);
    _drawArm(canvas, 20, -104 + breath, armSwing, false);

    canvas.restore();
  }

  void _drawLeg(Canvas canvas, double offsetX, double angle, bool isBack) {
    canvas.save();
    canvas.translate(offsetX, -58);
    canvas.rotate(angle);
    final outline = Paint()
      ..color = const Color(0xFF1A1A1A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4;

    final legRect = RRect.fromRectAndRadius(const Rect.fromLTWH(-9, 0, 18, 44), const Radius.circular(8));
    canvas.drawRRect(legRect, Paint()..color = isBack ? const Color(0xFF1565C0) : const Color(0xFF1E88E5));
    canvas.drawRRect(legRect, outline);

    final shoeRect = RRect.fromRectAndRadius(const Rect.fromLTWH(-9, 40, 24, 13), const Radius.circular(6));
    canvas.drawRRect(shoeRect, Paint()..color = const Color(0xFF212121));
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-9, 49, 24, 4), const Radius.circular(3)), Paint()..color = Colors.white);
    canvas.drawRRect(shoeRect, outline);
    canvas.restore();
  }

  void _drawArm(Canvas canvas, double offsetX, double offsetY, double angle, bool isBack) {
    canvas.save();
    canvas.translate(offsetX, offsetY);
    canvas.rotate(angle);
    final outline = Paint()
      ..color = const Color(0xFF1A1A1A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;

    final sleeve = RRect.fromRectAndRadius(const Rect.fromLTWH(-8, -4, 16, 20), const Radius.circular(7));
    canvas.drawRRect(sleeve, Paint()..color = isBack ? shirtColor.withAlpha(200) : shirtColor);
    canvas.drawRRect(sleeve, outline);

    final skin = isBack ? const Color(0xFFE0A980) : const Color(0xFFF3BC92);
    final forearm = RRect.fromRectAndRadius(const Rect.fromLTWH(-6, 13, 12, 26), const Radius.circular(6));
    canvas.drawRRect(forearm, Paint()..color = skin);
    canvas.drawRRect(forearm, outline);
    canvas.drawCircle(const Offset(0, 41), 6.5, Paint()..color = skin);
    canvas.drawCircle(const Offset(0, 41), 6.5, outline);
    canvas.restore();
  }

  void _drawTorso(Canvas canvas, double breath) {
    final outline = Paint()
      ..color = const Color(0xFF1A1A1A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;

    final shirtRect = RRect.fromRectAndRadius(Rect.fromLTWH(-23, -112 + breath, 46, 58), const Radius.circular(14));
    canvas.drawRRect(shirtRect, Paint()..color = shirtColor);
    canvas.drawRRect(shirtRect, outline);

    final apronTop = goldApron ? const Color(0xFFFFD54F) : const Color(0xFF37474F);
    final apronBot = goldApron ? const Color(0xFFFF8F00) : const Color(0xFF1C2529);
    final strapPaint = Paint()..color = apronBot..strokeWidth = 4.5;
    canvas.drawLine(Offset(-12, -110 + breath), Offset(-12, -96 + breath), strapPaint);
    canvas.drawLine(Offset(12, -110 + breath), Offset(12, -96 + breath), strapPaint);

    final apronRect = RRect.fromRectAndRadius(Rect.fromLTWH(-18, -98 + breath, 36, 48), const Radius.circular(8));
    final apronGrad = Paint()
      ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [apronTop, apronBot])
          .createShader(apronRect.outerRect);
    canvas.drawRRect(apronRect, apronGrad);
    canvas.drawRRect(apronRect, outline);

    final iconColor = goldApron ? const Color(0xFF4E342E) : Colors.white;
    final cartPaint = Paint()..color = iconColor..style = PaintingStyle.stroke..strokeWidth = 1.8;
    canvas.drawRect(Rect.fromLTWH(-7, -86 + breath, 14, 9), cartPaint);
    canvas.drawCircle(Offset(-4, -74 + breath), 2, Paint()..color = iconColor);
    canvas.drawCircle(Offset(4, -74 + breath), 2, Paint()..color = iconColor);
  }

  void _drawHead(Canvas canvas, double breath, bool celebrating) {
    final headY = -138 + breath;
    final outline = Paint()..color = const Color(0xFF1A1A1A)..style = PaintingStyle.stroke..strokeWidth = 2.4;

    canvas.drawRect(Rect.fromLTWH(-7, -119 + breath, 14, 10), Paint()..color = const Color(0xFFE0A980));
    canvas.drawCircle(Offset(-22, headY + 2), 6, Paint()..color = const Color(0xFFF3BC92));
    canvas.drawCircle(Offset(22, headY + 2), 6, Paint()..color = const Color(0xFFF3BC92));

    final headRect = Rect.fromCenter(center: Offset(0, headY), width: 44, height: 48);
    final skinGrad = Paint()
      ..shader = const RadialGradient(center: Alignment(-0.25, -0.3), radius: 0.9, colors: [Color(0xFFFFD4B2), Color(0xFFE6A97E)])
          .createShader(headRect);
    canvas.drawOval(headRect, skinGrad);
    canvas.drawOval(headRect, outline);

    final beardPath = Path()
      ..moveTo(-19, headY + 4)
      ..quadraticBezierTo(-18, headY + 24, 0, headY + 25)
      ..quadraticBezierTo(18, headY + 24, 19, headY + 4)
      ..quadraticBezierTo(10, headY + 15, 0, headY + 15)
      ..quadraticBezierTo(-10, headY + 15, -19, headY + 4);
    canvas.drawPath(beardPath, Paint()..color = const Color(0xFF211A17));

    if (hasCap) {
      canvas.drawArc(Rect.fromCenter(center: Offset(0, headY - 8), width: 48, height: 36), pi, pi, true, Paint()..color = const Color(0xFF1565C0));
      canvas.drawRect(Rect.fromLTWH(-10, headY - 11, 36, 7), Paint()..color = const Color(0xFF0D47A1));
    } else {
      final hairPath = Path()
        ..moveTo(-22, headY - 4)
        ..quadraticBezierTo(-24, headY - 28, -4, headY - 27)
        ..quadraticBezierTo(16, headY - 31, 22, headY - 12)
        ..quadraticBezierTo(23, headY - 4, 19, headY - 2)
        ..quadraticBezierTo(14, headY - 14, 0, headY - 14)
        ..quadraticBezierTo(-14, headY - 14, -22, headY - 4);
      canvas.drawPath(hairPath, Paint()..color = const Color(0xFF1C1614));
    }

    final isBlinking = (_time % 3.5) > 3.38;
    if (isBlinking) {
      final blinkPaint = Paint()..color = const Color(0xFF1C1614)..strokeWidth = 2.4;
      canvas.drawLine(Offset(-11, headY - 2), Offset(-4, headY - 2), blinkPaint);
      canvas.drawLine(Offset(4, headY - 2), Offset(11, headY - 2), blinkPaint);
    } else {
      canvas.drawCircle(Offset(-8, headY - 2), 3.2, Paint()..color = const Color(0xFF1C1614));
      canvas.drawCircle(Offset(8, headY - 2), 3.2, Paint()..color = const Color(0xFF1C1614));
      canvas.drawCircle(Offset(-9, headY - 3), 1.1, Paint()..color = Colors.white);
      canvas.drawCircle(Offset(7, headY - 3), 1.1, Paint()..color = Colors.white);
    }

    if (hasGlasses) {
      final gPaint = Paint()..color = const Color(0xFF111111)..style = PaintingStyle.stroke..strokeWidth = 2.4;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(-16, headY - 8, 13, 10), const Radius.circular(3)), gPaint);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(3, headY - 8, 13, 10), const Radius.circular(3)), gPaint);
      canvas.drawLine(Offset(-3, headY - 3), Offset(3, headY - 3), gPaint);
    }

    final smileRect = Rect.fromCenter(center: Offset(0, headY + 9), width: celebrating ? 18 : 15, height: celebrating ? 11 : 8);
    canvas.drawArc(smileRect, 0, pi, true, Paint()..color = Colors.white);
    canvas.drawArc(smileRect, 0, pi, false, Paint()..color = const Color(0xFF5D4037)..style = PaintingStyle.stroke..strokeWidth = 1.8);
  }
}

// ==========================================
// CLIENTE ANIMADO NO CENÁRIO
// ==========================================
class ArticulatedCustomer extends PositionComponent {
  double _time = 0.0;
  double targetX = 0.0;
  bool leaving = false;
  bool isVip = false;
  Color shirtColor = const Color(0xFF7E57C2);

  ArticulatedCustomer({super.position})
      : super(size: Vector2(76, 150), anchor: Anchor.bottomCenter);

  void spawn({required double startX, required double counterX, required Color color, required bool vip}) {
    position.x = startX;
    targetX = counterX;
    shirtColor = color;
    isVip = vip;
    leaving = false;
  }

  void leave() => leaving = true;

  @override
  void update(double dt) {
    super.update(dt);
    _time += dt;
    if (!leaving) {
      if ((position.x - targetX).abs() > 4) {
        position.x += (targetX > position.x ? 1 : -1) * 140 * dt;
      }
    } else {
      position.x += 210 * dt;
    }
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    final cx = size.x / 2;
    final bottomY = size.y;
    final moving = leaving || (position.x - targetX).abs() > 4;
    final bob = moving ? sin(_time * 12).abs() * 4.0 : sin(_time * 3) * 1.5;

    canvas.drawOval(Rect.fromCenter(center: Offset(cx, bottomY - 4), width: 46, height: 12), Paint()..color = const Color(0x44000000));
    canvas.save();
    canvas.translate(cx, bottomY - bob);

    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-13, -46, 11, 40), const Radius.circular(5)), Paint()..color = const Color(0xFF37474F));
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(2, -46, 11, 40), const Radius.circular(5)), Paint()..color = const Color(0xFF455A64));
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-18, -94, 36, 52), const Radius.circular(12)), Paint()..color = shirtColor);
    canvas.drawCircle(const Offset(0, -112), 18, Paint()..color = const Color(0xFFFFCC99));
    canvas.drawArc(Rect.fromCenter(center: const Offset(0, -116), width: 36, height: 26), pi, pi, true, Paint()..color = const Color(0xFF5D4037));
    canvas.drawCircle(const Offset(-6, -112), 2.5, Paint()..color = Colors.black87);
    canvas.drawCircle(const Offset(6, -112), 2.5, Paint()..color = Colors.black87);

    if (isVip) {
      final crown = Path()
        ..moveTo(-12, -132)
        ..lineTo(-10, -144)
        ..lineTo(-3, -136)
        ..lineTo(0, -146)
        ..lineTo(3, -136)
        ..lineTo(10, -144)
        ..lineTo(12, -132)
        ..close();
      canvas.drawPath(crown, Paint()..color = const Color(0xFFFFD54F));
    } else if (!moving) {
      canvas.drawCircle(const Offset(0, -146), 11, Paint()..color = Colors.white);
      canvas.drawCircle(const Offset(0, -146), 6, Paint()..color = const Color(0xFF43A047));
    }

    canvas.restore();
  }
}

class _CoinParticle {
  double x, y, vx, vy, life;
  _CoinParticle(this.x, this.y, this.vx, this.vy, this.life);
}

// ==========================================
// MOTOR FLAME: CENÁRIO + ZONAS + PARTÍCULAS
// ==========================================
class MercadinhoFlameGame extends FlameGame {
  SpriteComponent? _bg;
  late ArticulatedPietro _player;
  late ArticulatedCustomer _customer;
  final List<_CoinParticle> _coins = [];
  final Random _rng = Random();

  Vector2 moveDir = Vector2.zero();
  final double _speed = 200;
  final ValueChanged<String> onZoneChanged;
  String _lastZone = 'Caixa';

  MercadinhoFlameGame({required this.onZoneChanged});

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    try {
      final bgSprite = await loadSprite('fundo.png');
      _bg = SpriteComponent(sprite: bgSprite, size: size, position: Vector2.zero());
      add(_bg!);
    } catch (_) {}

    _customer = ArticulatedCustomer(position: Vector2(size.x + 80, size.y * 0.86));
    add(_customer);

    _player = ArticulatedPietro(position: Vector2(size.x * 0.45, size.y * 0.93));
    add(_player);

    summonCustomer(false);
  }

  void applyLook({required Color shirt, required bool cap, required bool glasses, required bool goldApron}) {
    if (!isLoaded) return;
    _player.shirtColor = shirt;
    _player.hasCap = cap;
    _player.hasGlasses = glasses;
    _player.goldApron = goldApron;
  }

  void summonCustomer(bool vip) {
    if (!isLoaded) return;
    final colors = [const Color(0xFF7E57C2), const Color(0xFF26A69A), const Color(0xFFEC407A), const Color(0xFFFFA726)];
    _customer.spawn(
      startX: size.x + 70,
      counterX: size.x * 0.60,
      color: colors[_rng.nextInt(colors.length)],
      vip: vip,
    );
  }

  void celebrateSale({bool coinShower = false}) {
    _player.celebrate();
    _customer.leave();
    final count = coinShower ? 24 : 10;
    for (int i = 0; i < count; i++) {
      _coins.add(_CoinParticle(
        _player.position.x + (_rng.nextDouble() * 120 - 60),
        _player.position.y - 100,
        _rng.nextDouble() * 140 - 70,
        -120 - _rng.nextDouble() * 100,
        1.1,
      ));
    }
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    if (_bg != null) _bg!.size = size;
    if (isLoaded) {
      _player.position.x = _player.position.x.clamp(size.x * 0.12, size.x * 0.88);
      _player.position.y = _player.position.y.clamp(size.y * 0.74, size.y * 0.96);
      _customer.position.y = size.y * 0.86;
    }
  }

  @override
  void update(double dt) {
    super.update(dt);

    for (final c in _coins) {
      c.x += c.vx * dt;
      c.y += c.vy * dt;
      c.vy += 260 * dt;
      c.life -= dt;
    }
    _coins.removeWhere((c) => c.life <= 0);

    if (moveDir.isZero()) {
      _player.isWalking = false;
      return;
    }

    _player.isWalking = true;
    _player.position += moveDir * _speed * dt;
    _player.position.x = _player.position.x.clamp(size.x * 0.12, size.x * 0.88);
    _player.position.y = _player.position.y.clamp(size.y * 0.74, size.y * 0.96);

    if (moveDir.x < 0) _player.facingLeft = true;
    if (moveDir.x > 0) _player.facingLeft = false;

    final ratioX = _player.position.x / max(1, size.x);
    final zone = ratioX < 0.34 ? 'Prateleira' : (ratioX > 0.68 ? 'Balança' : 'Caixa');
    if (zone != _lastZone) {
      _lastZone = zone;
      onZoneChanged(zone);
    }
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    for (final c in _coins) {
      final a = (c.life.clamp(0.0, 1.0) * 255).toInt();
      canvas.drawCircle(Offset(c.x, c.y), 7, Paint()..color = const Color(0xFFFFD54F).withAlpha(a));
      canvas.drawCircle(Offset(c.x, c.y), 4, Paint()..color = const Color(0xFFFF8F00).withAlpha(a));
    }
  }
}

// ==========================================
// TELA PRINCIPAL + CARDS CARTOON ANIMADOS
// ==========================================
class GameScreen extends StatefulWidget {
  const GameScreen({super.key});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  late MercadinhoFlameGame _flameGame;
  final FlutterTts _tts = FlutterTts();
  final Random _rng = Random();

  int _nivel = 1;
  double _xp = 0.2;
  int _moedasCents = 25000;
  int _diamantes = 10;
  int _clientesAtendidos = 0;
  int _clientesDia = 0;
  int _faturamentoDiaCents = 0;
  int _custoDiaCents = 0;
  int _faturamentoTotalCents = 0;
  int _combo = 0;
  int _dia = 1;
  bool _pausado = false;
  bool _somAtivo = true;
  String _zonaAtual = 'Caixa';

  int _shirtIndex = 0;
  bool _hasCap = false;
  bool _hasGlasses = false;
  bool _goldApron = false;

  final List<Color> _shirtColors = [
    const Color(0xFFE53935),
    const Color(0xFF1E88E5),
    const Color(0xFF43A047),
    const Color(0xFF8E24AA),
  ];

  late List<Product> _products;
  final List<String> _customerNames = ['Dona Maria', 'Seu João', 'Lucas', 'Ana Clara', 'Tia Bia', 'Sr. Carlos'];

  @override
  void initState() {
    super.initState();
    _flameGame = MercadinhoFlameGame(
      onZoneChanged: (z) {
        if (mounted) setState(() => _zonaAtual = z);
      },
    );
    _products = [
      Product(id: 'cafe', name: 'Café', emoji: '☕', costCents: 650, sellCents: 1000, stock: 6),
      Product(id: 'acucar', name: 'Açúcar', emoji: '🧂', costCents: 400, sellCents: 650, stock: 6),
      Product(id: 'arroz', name: 'Arroz', emoji: '🍚', costCents: 1200, sellCents: 1800, stock: 6),
      Product(id: 'leite', name: 'Leite', emoji: '🥛', costCents: 350, sellCents: 550, stock: 6),
      Product(id: 'maca', name: 'Maçã (kg)', emoji: '🍎', costCents: 400, sellCents: 800, stock: 6, isHortifruti: true),
      Product(id: 'banana', name: 'Banana (kg)', emoji: '🍌', costCents: 300, sellCents: 600, stock: 6, isHortifruti: true),
      Product(id: 'sorvete', name: 'Sorvete', emoji: '🍦', costCents: 700, sellCents: 1200, stock: 4, unlocked: false, unlockPriceCents: 15000),
      Product(id: 'bolo', name: 'Bolo', emoji: '🎂', costCents: 1500, sellCents: 2400, stock: 4, unlocked: false, unlockPriceCents: 25000),
    ];
    _loadProgress();
    _initAudioAndVoice();
  }

  Future<void> _loadProgress() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      setState(() {
        _nivel = prefs.getInt('nivel') ?? 1;
        _xp = prefs.getDouble('xp') ?? 0.2;
        _moedasCents = prefs.getInt('moedasCents') ?? 25000;
        _diamantes = prefs.getInt('diamantes') ?? 10;
        _clientesAtendidos = prefs.getInt('clientes') ?? 0;
        _faturamentoTotalCents = prefs.getInt('faturamento') ?? 0;
        _dia = prefs.getInt('dia') ?? 1;
        _shirtIndex = prefs.getInt('shirtIndex') ?? 0;
        _hasCap = prefs.getBool('hasCap') ?? false;
        _hasGlasses = prefs.getBool('hasGlasses') ?? false;
        _goldApron = prefs.getBool('goldApron') ?? false;
        for (final p in _products) {
          p.stock = prefs.getInt('stock_${p.id}') ?? p.stock;
          p.sellCents = prefs.getInt('sell_${p.id}') ?? p.sellCents;
          p.unlocked = prefs.getBool('unlock_${p.id}') ?? p.unlocked;
        }
      });
      _syncPietroLook();
    } catch (_) {}
  }

  Future<void> _saveProgress() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('nivel', _nivel);
      await prefs.setDouble('xp', _xp);
      await prefs.setInt('moedasCents', _moedasCents);
      await prefs.setInt('diamantes', _diamantes);
      await prefs.setInt('clientes', _clientesAtendidos);
      await prefs.setInt('faturamento', _faturamentoTotalCents);
      await prefs.setInt('dia', _dia);
      await prefs.setInt('shirtIndex', _shirtIndex);
      await prefs.setBool('hasCap', _hasCap);
      await prefs.setBool('hasGlasses', _hasGlasses);
      await prefs.setBool('goldApron', _goldApron);
      for (final p in _products) {
        await prefs.setInt('stock_${p.id}', p.stock);
        await prefs.setInt('sell_${p.id}', p.sellCents);
        await prefs.setBool('unlock_${p.id}', p.unlocked);
      }
    } catch (_) {}
  }

  void _syncPietroLook() {
    _flameGame.applyLook(
      shirt: _shirtColors[_shirtIndex % _shirtColors.length],
      cap: _hasCap,
      glasses: _hasGlasses,
      goldApron: _goldApron,
    );
  }

  Future<void> _initAudioAndVoice() async {
    try {
      await _tts.setLanguage('pt-BR');
      await _tts.setSpeechRate(0.5);
      await _tts.setPitch(1.05);
    } catch (_) {}
    try {
      FlameAudio.bgm.initialize();
      if (_somAtivo) await FlameAudio.bgm.play('musica.mp3', volume: 0.22);
    } catch (_) {}
    _falar('Bem-vindo ao Mercadinho do Pietro! Ande até o caixa, a prateleira ou a balança!');
  }

  Future<void> _falar(String texto) async {
    if (!_somAtivo) return;
    try {
      await _tts.stop();
      await _tts.speak(texto);
    } catch (_) {}
  }

  void _toggleSom() {
    setState(() => _somAtivo = !_somAtivo);
    try {
      if (_somAtivo) {
        FlameAudio.bgm.resume();
      } else {
        FlameAudio.bgm.pause();
        _tts.stop();
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _tts.stop();
    try {
      FlameAudio.bgm.stop();
    } catch (_) {}
    super.dispose();
  }

  void _addXp(double amount) {
    final mult = _combo >= 3 ? 2.0 : 1.0;
    _xp += amount * mult;
    while (_xp >= 1.0) {
      _xp -= 1.0;
      _nivel++;
      _diamantes += 2;
      _falar('Parabéns! Você subiu para o nível $_nivel e ganhou 2 diamantes!');
    }
    _saveProgress();
  }

  void _onInteractPressed() {
    if (_zonaAtual == 'Prateleira') {
      _openBuyAndSupplierModal();
    } else if (_zonaAtual == 'Balança') {
      _openHortifrutiScaleModal();
    } else {
      _openCashierModal();
    }
  }

  // ==========================================
  // 1. BALANÇA DO HORTIFRUTI (CARTOON 3D)
  // ==========================================
  void _openHortifrutiScaleModal() {
    final fruits = _products.where((p) => p.isHortifruti && p.unlocked).toList();
    final prod = fruits[_rng.nextInt(fruits.length)];
    final isHalf = _rng.nextBool();
    final weightLabel = isHalf ? 'meio quilo (0,5 kg)' : '2 quilos (2 kg)';
    final expectedCents = isHalf ? (prod.sellCents ~/ 2) : (prod.sellCents * 2);
    int typedCents = 0;
    bool showHint = false;
    String feedback = 'O cliente quer $weightLabel de ${prod.emoji} ${prod.name}. O quilo custa ${fmtMoney(prod.sellCents)}.';
    bool isError = false;

    _falar('Na balança! O quilo de ${prod.name} custa ${speakMoney(prod.sellCents)}. Quanto custa $weightLabel?');

    showCartoonDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setM) => CartoonDialog(
          title: 'Balança - Hortifruti',
          headerIcon: Icons.scale,
          footer: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => setM(() => showHint = !showHint),
                child: const Text('💡 Dica', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0D47A1))),
              ),
              const Text('|', style: TextStyle(color: Colors.grey)),
              TextButton(
                onPressed: () => setM(() => typedCents = 0),
                child: const Text('Limpar', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF5D4037))),
              ),
              const Text('|', style: TextStyle(color: Colors.grey)),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancelar', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFC62828))),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _cartoonInfoBox(feedback, isError),
              if (showHint)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    isHalf ? '💡 Meio quilo é a metade de ${fmtMoney(prod.sellCents)}!' : '💡 2 quilos é ${fmtMoney(prod.sellCents)} + ${fmtMoney(prod.sellCents)}!',
                    style: const TextStyle(color: Color(0xFF0D47A1), fontWeight: FontWeight.bold),
                  ),
                ),
              const SizedBox(height: 10),
              GlossyBanner(
                child: Text(
                  '⚖️ Etiqueta da balança: ${fmtMoney(typedCents)}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF0D47A1)),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [50, 100, 200, 500].map((v) => _chipMoneyBtn('+ ${fmtMoney(v)}', v < 100, () => setM(() => typedCents += v))).toList(),
              ),
              const SizedBox(height: 12),
              GlossyButton(
                label: 'Imprimir Etiqueta',
                icon: Icons.check,
                isPrimary: true,
                onTap: () {
                  if (typedCents == expectedCents) {
                    setState(() {
                      _moedasCents += expectedCents;
                      _faturamentoTotalCents += expectedCents;
                      _faturamentoDiaCents += expectedCents;
                      _combo++;
                      _addXp(0.2);
                    });
                    _flameGame.celebrateSale(coinShower: _combo >= 3);
                    Navigator.pop(ctx);
                    _falar('Pesagem perfeita! Você acertou ${speakMoney(expectedCents)}!');
                    _showToast('Balança certa! +${fmtMoney(expectedCents)}');
                  } else {
                    setM(() {
                      _combo = 0;
                      isError = true;
                      feedback = 'Ops! Confira o preço do quilo (${fmtMoney(prod.sellCents)}) para $weightLabel.';
                    });
                    _falar('Ops! Tente calcular de novo quanto dá $weightLabel.');
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // 2. CENTRAL, FORNECEDORES, PRECIFICAÇÃO E UPGRADES
  // ==========================================
  void _openBuyAndSupplierModal() {
    showCartoonDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => CartoonDialog(
        title: 'Central do Mercadinho',
        headerIcon: Icons.storefront,
        footer: Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Fechar', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFC62828))),
          ),
        ),
        child: Wrap(
          spacing: 12,
          runSpacing: 12,
          alignment: WrapAlignment.center,
          children: [
            GlossyButton(
              label: 'Fornecedores',
              icon: Icons.local_shipping,
              isPrimary: true,
              onTap: () {
                Navigator.pop(ctx);
                _openSupplierComparisonModal();
              },
            ),
            GlossyButton(
              label: 'Precificar',
              icon: Icons.sell,
              isPrimary: true,
              onTap: () {
                Navigator.pop(ctx);
                _openPricingModal();
              },
            ),
            GlossyButton(
              label: 'Visual & Loja',
              icon: Icons.auto_awesome,
              isPrimary: false,
              onTap: () {
                Navigator.pop(ctx);
                _openUpgradesModal();
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openSupplierComparisonModal() {
    final unlocked = _products.where((p) => p.unlocked).toList();
    final prod = unlocked[_rng.nextInt(unlocked.length)];
    final packQty = 4;
    final cheapUnit = prod.costCents;
    final expUnit = prod.costCents + 150;
    final aIsCheaper = _rng.nextBool();
    final priceA = aIsCheaper ? cheapUnit * packQty : expUnit;
    final qtyA = aIsCheaper ? packQty : 1;
    final priceB = aIsCheaper ? expUnit : cheapUnit * packQty;
    final qtyB = aIsCheaper ? 1 : packQty;

    _falar('Dois fornecedores trouxeram ${prod.name}! Qual sai mais barato por unidade?');

    void pick(bool choseCheaper, int price) {
      Navigator.pop(context);
      if (choseCheaper) {
        setState(() {
          prod.stock += 4;
          _moedasCents = max(0, _moedasCents - price);
          _addXp(0.25);
        });
        _flameGame.celebrateSale();
        _falar('Excelente negócio! Você economizou e ganhou 4 unidades!');
        _showToast('Boa escolha! +4 ${prod.name} no estoque!');
      } else {
        _falar('O outro fornecedor estava mais barato por unidade! Fique de olho na divisão.');
        _showToast('O outro fornecedor era mais barato por unidade!');
      }
    }

    showCartoonDialog(
      context: context,
      builder: (ctx) => CartoonDialog(
        title: 'Fornecedores - ${prod.name}',
        headerIcon: Icons.local_shipping,
        footer: Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFC62828))),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _cartoonInfoBox('${prod.emoji} Escolha qual fornecedor sai mais barato por unidade!', false),
            const SizedBox(height: 14),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: [
                GlossyButton(
                  label: 'A: ${qtyA}x por ${fmtMoney(priceA)}',
                  icon: Icons.looks_one,
                  isPrimary: true,
                  onTap: () => pick(aIsCheaper, priceA),
                ),
                GlossyButton(
                  label: 'B: ${qtyB}x por ${fmtMoney(priceB)}',
                  icon: Icons.looks_two,
                  isPrimary: true,
                  onTap: () => pick(!aIsCheaper, priceB),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _openPricingModal() {
    final unlocked = _products.where((p) => p.unlocked).toList();
    int idx = 0;
    int targetProfit = (2 + _rng.nextInt(4)) * 100 + (_rng.nextBool() ? 50 : 0);
    int chosen = unlocked[0].costCents;
    String msg = 'Some Custo + Lucro para definir o preço na prateleira!';
    bool isErr = false;

    _falar('${unlocked[0].name} custou ${speakMoney(unlocked[0].costCents)}. Com ${speakMoney(targetProfit)} de lucro, por quanto vamos vender?');

    showCartoonDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setM) {
          final prod = unlocked[idx];
          final expected = prod.costCents + targetProfit;
          return CartoonDialog(
            title: 'Precificar & Repor',
            headerIcon: Icons.sell,
            footer: Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Fechar', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFC62828))),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 6,
                  children: List.generate(unlocked.length, (i) => ChoiceChip(
                    label: Text('${unlocked[i].emoji} ${unlocked[i].name} (${unlocked[i].stock})'),
                    selected: i == idx,
                    onSelected: (_) => setM(() {
                      idx = i;
                      targetProfit = (2 + _rng.nextInt(4)) * 100 + (_rng.nextBool() ? 50 : 0);
                      chosen = unlocked[i].costCents;
                      isErr = false;
                    }),
                  )),
                ),
                const SizedBox(height: 8),
                _cartoonInfoBox(msg, isErr),
                const SizedBox(height: 10),
                GlossyBanner(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Text('Custo: ${fmtMoney(prod.costCents)}', style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF0D47A1))),
                      const Text('+', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                      Text('Lucro: ${fmtMoney(targetProfit)}', style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF1B5E20))),
                      const Text('=', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                      Text(fmtMoney(chosen), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Color(0xFFD84315))),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: [-100, -50, 50, 100, 500].map((v) => _chipMoneyBtn(v > 0 ? '+${fmtMoney(v)}' : fmtMoney(v), v.abs() < 100, () => setM(() => chosen = max(0, chosen + v)))).toList(),
                ),
                const SizedBox(height: 12),
                GlossyButton(
                  label: 'Confirmar (+4 un.)',
                  icon: Icons.check,
                  isPrimary: true,
                  onTap: () {
                    if (chosen == expected) {
                      setState(() {
                        prod.sellCents = expected;
                        prod.stock += 4;
                        _moedasCents = max(0, _moedasCents - prod.costCents);
                        _addXp(0.15);
                      });
                      _flameGame.celebrateSale();
                      Navigator.pop(ctx);
                      _falar('Acertou! ${prod.name} agora custa ${speakMoney(expected)}!');
                      _showToast('Preço atualizado: ${fmtMoney(expected)} (+4 un.)');
                    } else {
                      setM(() {
                        isErr = true;
                        msg = 'Quase! Some ${fmtMoney(prod.costCents)} + ${fmtMoney(targetProfit)}.';
                      });
                      _falar('Quase lá! Tente somar os reais e os centavos novamente.');
                    }
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _openUpgradesModal() {
    showCartoonDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setM) => CartoonDialog(
          title: 'Visual & Novos Produtos',
          headerIcon: Icons.auto_awesome,
          footer: Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Fechar', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFC62828))),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('👕 Visual do Pietro (Diamantes 💎)', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF0D47A1))),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  ElevatedButton(
                    onPressed: () {
                      setState(() => _shirtIndex = (_shirtIndex + 1) % _shirtColors.length);
                      _syncPietroLook();
                      _saveProgress();
                      setM(() {});
                    },
                    child: const Text('Trocar Camisa (Grátis)'),
                  ),
                  ElevatedButton(
                    onPressed: _hasCap || _diamantes < 3 ? null : () {
                      setState(() { _diamantes -= 3; _hasCap = true; });
                      _syncPietroLook();
                      _saveProgress();
                      setM(() {});
                    },
                    child: Text(_hasCap ? '🧢 Boné (Equipado)' : '🧢 Boné (3 💎)'),
                  ),
                  ElevatedButton(
                    onPressed: _hasGlasses || _diamantes < 4 ? null : () {
                      setState(() { _diamantes -= 4; _hasGlasses = true; });
                      _syncPietroLook();
                      _saveProgress();
                      setM(() {});
                    },
                    child: Text(_hasGlasses ? '🕶️ Óculos (Equipado)' : '🕶️ Óculos (4 💎)'),
                  ),
                  ElevatedButton(
                    onPressed: _goldApron || _diamantes < 6 ? null : () {
                      setState(() { _diamantes -= 6; _goldApron = true; });
                      _syncPietroLook();
                      _saveProgress();
                      setM(() {});
                    },
                    child: Text(_goldApron ? '🌟 Avental Ouro' : '🌟 Avental Ouro (6 💎)'),
                  ),
                ],
              ),
              const Divider(height: 18),
              const Text('📦 Desbloquear Produtos (Moedas 🪙)', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF1B5E20))),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: _products.where((p) => !p.unlocked).map((p) => ElevatedButton(
                  onPressed: _moedasCents < p.unlockPriceCents ? null : () {
                    setState(() {
                      _moedasCents -= p.unlockPriceCents;
                      p.unlocked = true;
                      p.stock = 5;
                    });
                    _saveProgress();
                    setM(() {});
                    _falar('Novo produto desbloqueado: ${p.name}!');
                  },
                  child: Text('${p.emoji} ${p.name} (${fmtMoney(p.unlockPriceCents)})'),
                )).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // 3. CAIXA COMPLETO (CARTOON 3D)
  // ==========================================
  void _openCashierModal() {
    final available = _products.where((p) => p.unlocked && p.stock > 0).toList();
    if (available.isEmpty) {
      _falar('Sem estoque! Vá até a prateleira ou clique em Loja.');
      _showToast('Sem estoque! Clique em Loja / Estoque.');
      return;
    }

    final isVip = _rng.nextDouble() < 0.22;
    final itemCount = (_nivel >= 2 || isVip) ? (2 + _rng.nextInt(2)) : 1;
    final List<OrderItem> items = [];
    for (int i = 0; i < itemCount; i++) {
      final p = available[_rng.nextInt(available.length)];
      if (items.any((it) => it.product.id == p.id)) continue;
      items.add(OrderItem(p, 1 + _rng.nextInt(min(2, p.stock))));
    }

    int discountCents = 0;
    String discountLabel = '';
    if (_rng.nextDouble() < 0.30) {
      discountCents = 200;
      discountLabel = 'Oferta: -R\$ 2,00';
    }

    final methods = [PaymentMethod.dinheiro, PaymentMethod.pix, PaymentMethod.cartao, PaymentMethod.dividido, PaymentMethod.parcelado];
    var method = methods[_rng.nextInt(methods.length)];
    final rawTotal = items.fold(0, (s, i) => s + i.subtotal);
    final total = max(100, rawTotal - discountCents);

    int installments = 1;
    if (method == PaymentMethod.parcelado) {
      if (total % 200 == 0 && total >= 400) {
        installments = 2;
      } else {
        method = PaymentMethod.cartao;
      }
    }

    int paidCash = total;
    if (method == PaymentMethod.dinheiro) {
      final notas = [1000, 2000, 5000, 10000];
      paidCash = notas.firstWhere((n) => n > total, orElse: () => ((total ~/ 1000) + 1) * 1000);
    } else if (method == PaymentMethod.pix) {
      paidCash = _rng.nextDouble() < 0.7 ? total : max(100, total - 150);
    } else if (method == PaymentMethod.dividido) {
      paidCash = (total > 1000) ? 1000 : 500;
      if (paidCash >= total) {
        method = PaymentMethod.dinheiro;
        paidCash = total + 500;
      }
    }

    var order = CustomerOrder(
      customerName: _customerNames[_rng.nextInt(_customerNames.length)],
      isVip: isVip,
      items: items,
      discountCents: discountCents,
      discountLabel: discountLabel,
      method: method,
      paidCashCents: paidCash,
      installments: installments,
    );

    _flameGame.summonCustomer(isVip);

    final resumoItens = items.map((i) => '${i.qty} ${i.product.name}').join(' e ');
    if (method == PaymentMethod.dinheiro) {
      _falar('${order.customerName} pegou $resumoItens. Total ${speakMoney(order.total)}. Pagou com ${speakMoney(order.paidCashCents)}. Quanto de troco?');
    } else if (method == PaymentMethod.pix) {
      _falar('${order.customerName} pegou $resumoItens e mandou um Pix de ${speakMoney(order.paidCashCents)}. Está certo ou errado?');
    } else if (method == PaymentMethod.dividido) {
      _falar('${order.customerName} deu ${speakMoney(order.paidCashCents)} em dinheiro. Quanto falta passar no cartão?');
    } else if (method == PaymentMethod.parcelado) {
      _falar('Compra de ${speakMoney(order.total)} em ${order.installments} vezes sem juros. Quanto fica cada parcela?');
    } else {
      _falar('${order.customerName} pegou $resumoItens no cartão. Qual o valor total na maquininha?');
    }

    int mountedCents = 0;
    bool showHint = false;
    String feedback = items.map((i) => '${i.qty}x ${i.product.emoji} ${i.product.name} (${fmtMoney(i.product.sellCents)})').join('  +  ');
    if (discountLabel.isNotEmpty) feedback += '  |  🏷️ $discountLabel';
    bool isError = false;

    showCartoonDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setM) {
          void finishSale(String okMsg) {
            bool triggerEndOfDay = false;
            setState(() {
              for (final it in order.items) {
                it.product.stock = max(0, it.product.stock - it.qty);
              }
              _moedasCents += order.total;
              _faturamentoTotalCents += order.total;
              _faturamentoDiaCents += order.total;
              _custoDiaCents += order.totalCost;
              _clientesAtendidos++;
              _clientesDia++;
              _combo++;
              if (order.isVip) _diamantes += 2;
              _addXp(order.isVip ? 0.40 : 0.25);
              if (_clientesDia >= 5) triggerEndOfDay = true;
            });
            _flameGame.celebrateSale(coinShower: _combo >= 3 || order.isVip);
            Navigator.pop(ctx);
            final comboMsg = _combo >= 3 ? ' Super Atendente! Combo $_combo!' : '';
            _falar('Muito bem! $okMsg$comboMsg');
            _showToast('$okMsg (+${fmtMoney(order.total)})${order.isVip ? " +2💎" : ""}');
            if (triggerEndOfDay) {
              Future.delayed(const Duration(milliseconds: 900), () {
                if (mounted) _openEndOfDayModal();
              });
            }
          }

          return CartoonDialog(
            title: '${order.isVip ? "👑 VIP - " : "Caixa - "}${order.customerName}',
            headerIcon: Icons.receipt_long,
            borderColor: order.isVip ? const Color(0xFFFFB300) : const Color(0xFF52B800),
            footer: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => setM(() => showHint = !showHint),
                  child: const Text('💡 Dica', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0D47A1))),
                ),
                const Text('|', style: TextStyle(color: Colors.grey)),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancelar', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFC62828))),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _cartoonInfoBox(feedback, isError),
                if (showHint)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '💡 Rascunho: Total da compra = ${fmtMoney(order.total)}',
                      style: const TextStyle(color: Color(0xFF0D47A1), fontWeight: FontWeight.bold),
                    ),
                  ),
                const SizedBox(height: 10),

                // PIX
                if (order.method == PaymentMethod.pix) ...[
                  GlossyBanner(
                    child: Text(
                      '📱 Comprovante PIX recebido: ${fmtMoney(order.paidCashCents)}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Color(0xFF0D47A1)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      GlossyButton(
                        label: 'Valor Errado',
                        icon: Icons.close,
                        isPrimary: false,
                        onTap: () {
                          if (order.paidCashCents != order.total) {
                            setM(() {
                              isError = false;
                              feedback = 'Boa! O cliente corrigiu e enviou ${fmtMoney(order.total)}!';
                              order = CustomerOrder(
                                customerName: order.customerName,
                                isVip: order.isVip,
                                items: order.items,
                                discountCents: order.discountCents,
                                discountLabel: order.discountLabel,
                                method: PaymentMethod.pix,
                                paidCashCents: order.total,
                              );
                            });
                            _falar('Boa observação! Agora o cliente enviou o valor certo.');
                          } else {
                            setM(() { _combo = 0; isError = true; feedback = 'Olhe bem! O Pix veio certinho!'; });
                          }
                        },
                      ),
                      const SizedBox(width: 14),
                      GlossyButton(
                        label: 'Confirmar Pix',
                        icon: Icons.check,
                        isPrimary: true,
                        onTap: () {
                          if (order.paidCashCents == order.total) {
                            finishSale('Pix confirmado!');
                          } else {
                            setM(() { _combo = 0; isError = true; feedback = 'Atenção! O Pix veio ${fmtMoney(order.paidCashCents)}, mas o total é ${fmtMoney(order.total)}!'; });
                            _falar('Atenção! O valor do Pix não bate com o total.');
                          }
                        },
                      ),
                    ],
                  ),
                ] else ...[
                  // DINHEIRO / CARTÃO / DIVIDIDO / PARCELADO
                  GlossyBanner(
                    child: Column(
                      children: [
                        Text(
                          order.method == PaymentMethod.dinheiro
                              ? '💵 DINHEIRO — Recebido: ${fmtMoney(order.paidCashCents)} | Monte o TROCO:'
                              : order.method == PaymentMethod.dividido
                                  ? '💵+💳 DIVIDIDO — Deu ${fmtMoney(order.paidCashCents)}. Falta no cartão:'
                                  : order.method == PaymentMethod.parcelado
                                      ? '💳 PARCELADO — ${order.installments}x sem juros. Valor de 1 PARCELA:'
                                      : '💳 CARTÃO — Monte o valor TOTAL na maquininha:',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF0D47A1)),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          fmtMoney(mountedCents),
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF1B5E20)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    children: [5, 10, 25, 50, 100, 200, 500, 1000, 2000].map((v) {
                      final label = v < 100 ? '+${v}¢' : '+R\$${v ~/ 100}';
                      return _chipMoneyBtn(label, v < 100, () => setM(() => mountedCents += v));
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      GlossyButton(
                        label: 'Limpar',
                        icon: Icons.refresh,
                        isPrimary: false,
                        onTap: () => setM(() => mountedCents = 0),
                      ),
                      const SizedBox(width: 14),
                      GlossyButton(
                        label: 'Confirmar',
                        icon: Icons.check,
                        isPrimary: true,
                        onTap: () {
                          final target = order.method == PaymentMethod.dinheiro
                              ? order.expectedChange
                              : order.method == PaymentMethod.dividido
                                  ? order.splitRemaining
                                  : order.method == PaymentMethod.parcelado
                                      ? order.installmentValue
                                      : order.total;
                          if (mountedCents == target) {
                            finishSale('Conta certinha!');
                          } else {
                            setM(() {
                              _combo = 0;
                              isError = true;
                              feedback = 'Ops! Tente de novo. Use o botão Dica se precisar de ajuda!';
                            });
                            _falar('Ops! Esse valor não está certo. Tente calcular novamente!');
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  // ==========================================
  // 4. FECHAMENTO DO DIA (CARTOON 3D)
  // ==========================================
  void _openEndOfDayModal() {
    const contaLuzCents = 2500;
    final lucroReal = _faturamentoDiaCents - _custoDiaCents - contaLuzCents;
    _falar('Fim do expediente do dia $_dia! Vamos ver quanto a mercearia lucrou hoje.');

    showCartoonDialog(
      context: context,
      builder: (ctx) => CartoonDialog(
        title: 'Fechamento - Dia $_dia',
        headerIcon: Icons.nights_stay,
        borderColor: const Color(0xFFFF7043),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _cartoonInfoBox(
              '💰 Vendido hoje: ${fmtMoney(_faturamentoDiaCents)}\n📦 Custo dos produtos: -${fmtMoney(_custoDiaCents)}\n💡 Conta de luz: -R\$ 25,00',
              false,
            ),
            const SizedBox(height: 10),
            GlossyBanner(
              child: Text(
                '📈 Lucro Real do Dia: ${fmtMoney(lucroReal)}',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: lucroReal >= 0 ? const Color(0xFF1B5E20) : const Color(0xFFC62828)),
              ),
            ),
            const SizedBox(height: 14),
            GlossyButton(
              label: 'Pagar Luz e Abrir Novo Dia',
              icon: Icons.wb_sunny,
              isPrimary: true,
              onTap: () {
                setState(() {
                  _moedasCents = max(0, _moedasCents - contaLuzCents);
                  _dia++;
                  _clientesDia = 0;
                  _faturamentoDiaCents = 0;
                  _custoDiaCents = 0;
                });
                _saveProgress();
                Navigator.pop(ctx);
                _falar('Bom dia! Começando o dia $_dia no Mercadinho do Pietro!');
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _cartoonInfoBox(String text, bool isError) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isError ? const Color(0xFFFFEBEE) : const Color(0xFFFFF3CC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isError ? const Color(0xFFEF9A9A) : const Color(0xFFFFE082), width: 1.5),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 14,
          color: isError ? const Color(0xFFB71C1C) : const Color(0xFF1A237E),
        ),
      ),
    );
  }

  Widget _chipMoneyBtn(String label, bool isCoin, VoidCallback onTap) {
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        backgroundColor: isCoin ? const Color(0xFFFFF8E1) : const Color(0xFFE8F5E9),
        foregroundColor: isCoin ? const Color(0xFFE65100) : const Color(0xFF1B5E20),
        elevation: 3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: isCoin ? const Color(0xFFFFB300) : const Color(0xFF66BB6A), width: 1.5),
        ),
      ),
      onPressed: onTap,
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.w900)),
    );
  }

  void _showToast(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text, style: const TextStyle(fontWeight: FontWeight.bold)), duration: const Duration(seconds: 2), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: GameWidget(game: _flameGame)),

          // BARRA SUPERIOR
          Positioned(
            top: 10,
            left: 12,
            right: 12,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF42A5F5),
                        border: Border.all(color: Colors.white, width: 3),
                      ),
                      child: const ClipOval(child: CustomPaint(painter: _PietroAvatarPainter())),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xDD1F2937),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.black87, width: 2),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('⭐ Nível $_nivel  •  Dia $_dia', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                          const SizedBox(height: 4),
                          SizedBox(
                            width: 100,
                            height: 7,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(value: _xp, backgroundColor: Colors.grey.shade700, color: const Color(0xFFFFCA28)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    if (_combo >= 2) ...[
                      _currencyPill('🔥', 'Combo $_combo'),
                      const SizedBox(width: 8),
                    ],
                    _currencyPill('🪙', fmtMoney(_moedasCents)),
                    const SizedBox(width: 8),
                    _currencyPill('💎', '$_diamantes'),
                  ],
                ),
                Row(
                  children: [
                    _topSquareBtn(_somAtivo ? Icons.volume_up : Icons.volume_off, _toggleSom),
                    const SizedBox(width: 8),
                    _topSquareBtn(_pausado ? Icons.play_arrow : Icons.pause, () {
                      setState(() => _pausado = !_pausado);
                      _pausado ? _flameGame.pauseEngine() : _flameGame.resumeEngine();
                    }),
                  ],
                ),
              ],
            ),
          ),

          // QUADRO DE OBJETIVOS
          Positioned(
            top: 72,
            left: 12,
            child: Container(
              width: 170,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xDD1E293B),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFFFCA28), width: 2.5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Objetivos do Dia:', style: TextStyle(color: Color(0xFFFFCA28), fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 6),
                  _goalRow('Atender 5 clientes\n($_clientesDia/5)', _clientesDia >= 5),
                  const SizedBox(height: 6),
                  _goalRow('Faturar R\$ 500\n(${fmtMoney(_faturamentoTotalCents)})', _faturamentoTotalCents >= 50000),
                ],
              ),
            ),
          ),

          // D-PAD AZUL
          Positioned(bottom: 14, left: 18, child: _buildDpad()),

          // BOTÕES COMPRAR E INTERAGIR
          Positioned(
            bottom: 14,
            right: 18,
            child: Row(
              children: [
                _actionCircleBtn(
                  icon: Icons.shopping_cart,
                  label: 'Loja / Estoque',
                  color: const Color(0xFF1976D2),
                  onTap: _openBuyAndSupplierModal,
                ),
                const SizedBox(width: 14),
                _actionCircleBtn(
                  icon: _zonaAtual == 'Balança'
                      ? Icons.scale
                      : _zonaAtual == 'Prateleira'
                          ? Icons.inventory_2
                          : Icons.pan_tool,
                  label: _zonaAtual,
                  color: const Color(0xFF43A047),
                  onTap: _onInteractPressed,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _currencyPill(String emoji, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: const Color(0xDD1F2937), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.black87, width: 2)),
      child: Row(
        children: [
          Text(emoji, style: const TextStyle(fontSize: 15)),
          const SizedBox(width: 5),
          Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _topSquareBtn(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: const Color(0xFF1E88E5), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.black87, width: 2)),
        child: Icon(icon, color: Colors.white, size: 22),
      ),
    );
  }

  Widget _goalRow(String text, bool done) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(done ? Icons.check_box : Icons.check_box_outline_blank, color: done ? const Color(0xFF66BB6A) : const Color(0xFFFFCA28), size: 16),
        const SizedBox(width: 6),
        Expanded(child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 11, height: 1.2))),
      ],
    );
  }

  Widget _buildDpad() {
    Widget dirBtn(IconData icon, Vector2 dir) {
      return GestureDetector(
        onTapDown: (_) => _flameGame.moveDir = dir,
        onTapUp: (_) => _flameGame.moveDir = Vector2.zero(),
        onTapCancel: () => _flameGame.moveDir = Vector2.zero(),
        child: Container(width: 34, height: 34, alignment: Alignment.center, child: Icon(icon, color: Colors.white, size: 22)),
      );
    }

    return Container(
      width: 108,
      height: 108,
      decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xEE1565C0), border: Border.all(color: Colors.black87, width: 3)),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          dirBtn(Icons.arrow_drop_up, Vector2(0, -1)),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              dirBtn(Icons.arrow_left, Vector2(-1, 0)),
              Container(width: 22, height: 22, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF0D47A1))),
              dirBtn(Icons.arrow_right, Vector2(1, 0)),
            ],
          ),
          dirBtn(Icons.arrow_drop_down, Vector2(0, 1)),
        ],
      ),
    );
  }

  Widget _actionCircleBtn({required IconData icon, required String label, required Color color, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color, border: Border.all(color: Colors.white, width: 3)),
            child: Icon(icon, color: Colors.white, size: 30),
          ),
          const SizedBox(height: 3),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.black87, width: 1.5)),
            child: Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11)),
          ),
        ],
      ),
    );
  }
}

class _PietroAvatarPainter extends CustomPainter {
  const _PietroAvatarPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height * 0.56;
    canvas.drawCircle(Offset(cx, cy + 20), 18, Paint()..color = const Color(0xFFE53935));
    canvas.drawCircle(Offset(cx, cy), 15, Paint()..color = const Color(0xFFF3BC92));
    canvas.drawArc(Rect.fromCenter(center: Offset(cx, cy - 3), width: 31, height: 24), pi, pi, true, Paint()..color = const Color(0xFF1C1614));
    canvas.drawArc(Rect.fromCenter(center: Offset(cx, cy + 5), width: 26, height: 18), 0, pi, true, Paint()..color = const Color(0xFF211A17));
    canvas.drawCircle(Offset(cx - 5, cy - 1), 2, Paint()..color = const Color(0xFF1C1614));
    canvas.drawCircle(Offset(cx + 5, cy - 1), 2, Paint()..color = const Color(0xFF1C1614));
    canvas.drawArc(Rect.fromCenter(center: Offset(cx, cy + 5), width: 10, height: 6), 0, pi, true, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ==========================================
// COMPONENTES VISUAIS CARTOON 3D + ANIMAÇÕES
// ==========================================
Future<T?> showCartoonDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = false,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: 'Dialog',
    barrierColor: Colors.black.withAlpha(115),
    transitionDuration: const Duration(milliseconds: 340),
    pageBuilder: (ctx, anim1, anim2) => BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
      child: Center(child: Material(color: Colors.transparent, child: builder(ctx))),
    ),
    transitionBuilder: (ctx, anim, secondaryAnim, child) {
      final scale = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
      return FadeTransition(
        opacity: anim,
        child: ScaleTransition(scale: scale, child: child),
      );
    },
  );
}

class CartoonDialog extends StatelessWidget {
  final String title;
  final IconData headerIcon;
  final Color borderColor;
  final Color headerColorTop;
  final Color headerColorBottom;
  final Widget child;
  final Widget? footer;

  const CartoonDialog({
    super.key,
    required this.title,
    this.headerIcon = Icons.receipt_long,
    this.borderColor = const Color(0xFF52B800),
    this.headerColorTop = const Color(0xFF42A5F5),
    this.headerColorBottom = const Color(0xFF0D47A1),
    required this.child,
    this.footer,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 540),
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(18, 34, 18, 12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF8DF),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: borderColor, width: 5),
              boxShadow: [
                BoxShadow(
                  color: borderColor.withAlpha(180),
                  offset: const Offset(0, 6),
                  blurRadius: 0,
                ),
                const BoxShadow(
                  color: Color(0x66000000),
                  offset: Offset(0, 14),
                  blurRadius: 20,
                ),
              ],
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  child,
                  if (footer != null) ...[
                    const SizedBox(height: 8),
                    footer!,
                  ],
                ],
              ),
            ),
          ),
          Positioned(
            top: -24,
            left: 22,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [headerColorTop, headerColorBottom],
                ),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0xFF90CAF9), width: 2.5),
                boxShadow: const [
                  BoxShadow(color: Color(0xFF0A2E6E), offset: Offset(0, 4), blurRadius: 0),
                  BoxShadow(color: Color(0x44000000), offset: Offset(0, 8), blurRadius: 10),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(headerIcon, color: Colors.white, size: 22),
                  const SizedBox(width: 8),
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                      shadows: [
                        Shadow(color: Color(0xAA000000), offset: Offset(0, 2), blurRadius: 3),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class GlossyBanner extends StatelessWidget {
  final Widget child;
  const GlossyBanner({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFB3E5FC), Color(0xFF64B5F6)],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withAlpha(200), width: 2),
        boxShadow: const [
          BoxShadow(color: Color(0x330D47A1), offset: Offset(0, 4), blurRadius: 6),
        ],
      ),
      child: child,
    );
  }
}

class GlossyButton extends StatefulWidget {
  final String label;
  final IconData icon;
  final bool isPrimary;
  final VoidCallback onTap;

  const GlossyButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.isPrimary = true,
  });

  @override
  State<GlossyButton> createState() => _GlossyButtonState();
}

class _GlossyButtonState extends State<GlossyButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final topColor = widget.isPrimary ? const Color(0xFF76E000) : const Color(0xFFFFFFFF);
    final botColor = widget.isPrimary ? const Color(0xFF2E9E00) : const Color(0xFFE0E0E0);
    final shadowColor = widget.isPrimary ? const Color(0xFF1B5E00) : const Color(0xFF9E9E9E);
    final textColor = widget.isPrimary ? Colors.white : const Color(0xFFC62828);
    final iconBg = widget.isPrimary ? const Color(0xFF2E9E00) : const Color(0xFFD32F2F);

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.93 : 1.0,
        duration: const Duration(milliseconds: 90),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [topColor, botColor],
            ),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: Colors.white.withAlpha(220), width: 2),
            boxShadow: [
              BoxShadow(
                color: shadowColor,
                offset: Offset(0, _pressed ? 2 : 5),
                blurRadius: 0,
              ),
              const BoxShadow(color: Color(0x33000000), offset: Offset(0, 8), blurRadius: 8),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: iconBg,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: Icon(widget.icon, color: Colors.white, size: 18),
              ),
              const SizedBox(width: 8),
              Text(
                widget.label,
                style: TextStyle(
                  color: textColor,
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                  shadows: widget.isPrimary
                      ? const [Shadow(color: Color(0x88000000), offset: Offset(0, 1.5), blurRadius: 2)]
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
