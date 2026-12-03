import 'dart:math';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';

void main() {
  runApp(const MercadinhoApp());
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
// MODELOS DO JOGO
// ==========================================
class Product {
  final String name;
  final String emoji;
  final int cost;
  int sellPrice;

  Product({
    required this.name,
    required this.emoji,
    required this.cost,
    required this.sellPrice,
  });
}

enum PaymentMethod { dinheiro, pix, cartao }

enum GamePhase { precificar, caixa }

class CustomerOrder {
  final String customerName;
  final Color shirtColor;
  final Product product;
  final int quantity;
  final PaymentMethod paymentMethod;
  final int paidAmount; // Usado para dinheiro ou Pix

  CustomerOrder({
    required this.customerName,
    required this.shirtColor,
    required this.product,
    required this.quantity,
    required this.paymentMethod,
    required this.paidAmount,
  });

  int get total => product.sellPrice * quantity;
  int get expectedChange => paidAmount - total;
}

// ==========================================
// MOTOR FLAME: CENA ANIMADA DA MERCEARIA
// ==========================================
class MercadinhoFlameGame extends FlameGame {
  double _time = 0;
  double customerX = -80;
  double targetCustomerX = 110;
  bool customerLeaving = false;
  Color currentCustomerColor = const Color(0xFF42A5F5);
  String currentEmoji = '🍎';

  // Partículas de moedas/estrelas ao acertar
  final List<_FloatingParticle> _particles = [];
  final Random _rng = Random();

  void summonCustomer(Color shirtColor, String emoji) {
    currentCustomerColor = shirtColor;
    currentEmoji = emoji;
    customerX = -60;
    customerLeaving = false;
  }

  void celebrateSale() {
    customerLeaving = true;
    for (int i = 0; i < 10; i++) {
      _particles.add(
        _FloatingParticle(
          x: size.x * 0.5 + (_rng.nextDouble() * 120 - 60),
          y: size.y * 0.55,
          vy: -60 - _rng.nextDouble() * 70,
          vx: _rng.nextDouble() * 60 - 30,
          life: 1.2,
          color: i.isEven ? const Color(0xFFFFD54F) : const Color(0xFF66BB6A),
        ),
      );
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    _time += dt;

    targetCustomerX = size.x * 0.28;
    if (!customerLeaving) {
      if (customerX < targetCustomerX) {
        customerX = min(targetCustomerX, customerX + 180 * dt);
      }
    } else {
      customerX -= 220 * dt;
    }

    for (final p in _particles) {
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.life -= dt;
    }
    _particles.removeWhere((p) => p.life <= 0);
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    final w = size.x;
    final h = size.y;

    // 1. Parede aconchegante da mercearia
    final wallPaint = Paint()..color = const Color(0xFFFFF8E1);
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), wallPaint);

    // 2. Toldo listrado no topo
    const stripeCount = 10;
    final stripeW = w / stripeCount;
    for (int i = 0; i < stripeCount; i++) {
      final p = Paint()
        ..color = i.isEven ? const Color(0xFFE53935) : const Color(0xFFFFFFFF);
      canvas.drawRect(Rect.fromLTWH(i * stripeW, 0, stripeW, 34), p);
    }

    // 3. Prateleira ao fundo
    final shelfPaint = Paint()..color = const Color(0xFFBCAAA4);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.08, h * 0.24, w * 0.84, 12),
        const Radius.circular(6),
      ),
      shelfPaint,
    );

    // Caixas coloridas na prateleira
    final boxColors = [
      const Color(0xFFEF5350),
      const Color(0xFF66BB6A),
      const Color(0xFFFFCA28),
      const Color(0xFF42A5F5),
      const Color(0xFFAB47BC),
    ];
    for (int i = 0; i < boxColors.length; i++) {
      final bx = w * 0.14 + i * (w * 0.15);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(bx, h * 0.24 - 28, 26, 28),
          const Radius.circular(4),
        ),
        Paint()..color = boxColors[i],
      );
    }

    // 4. Cliente animado (esquerda)
    final bobCustomer = sin(_time * 6) * 3;
    _drawCharacter(
      canvas,
      cx: customerX,
      cy: h * 0.62 + bobCustomer,
      shirtColor: currentCustomerColor,
      isPietro: false,
    );

    // 5. Pietro (personagem principal à direita, atrás do balcão)
    final bobPietro = sin(_time * 4) * 2.5;
    _drawCharacter(
      canvas,
      cx: w * 0.72,
      cy: h * 0.60 + bobPietro,
      shirtColor: const Color(0xFF2E7D32), // Avental verde do Pietro
      isPietro: true,
    );

    // 6. Balcão de madeira na frente
    final counterPaint = Paint()..color = const Color(0xFF8D6E63);
    canvas.drawRect(Rect.fromLTWH(0, h * 0.72, w, h * 0.28), counterPaint);
    final counterTopPaint = Paint()..color = const Color(0xFFA1887F);
    canvas.drawRect(Rect.fromLTWH(0, h * 0.70, w, 14), counterTopPaint);

    // 7. Caixa registradora no balcão
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.52, h * 0.59, 44, 30),
        const Radius.circular(6),
      ),
      Paint()..color = const Color(0xFF455A64),
    );
    canvas.drawRect(
      Rect.fromLTWH(w * 0.54, h * 0.61, 28, 12),
      Paint()..color = const Color(0xFF80CBC4),
    );

    // 8. Partículas de comemoração
    for (final p in _particles) {
      final alpha = (p.life.clamp(0.0, 1.0) * 255).toInt();
      canvas.drawCircle(
        Offset(p.x, p.y),
        7,
        Paint()..color = p.color.withAlpha(alpha),
      );
    }
  }

  void _drawCharacter(
    Canvas canvas, {
    required double cx,
    required double cy,
    required Color shirtColor,
    required bool isPietro,
  }) {
    // Corpo / Camisa
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, cy + 28), width: 46, height: 48),
        const Radius.circular(14),
      ),
      Paint()..color = shirtColor,
    );

    // Cabeça
    canvas.drawCircle(
      Offset(cx, cy - 10),
      22,
      Paint()..color = const Color(0xFFFFCC99),
    );

    // Cabelo / Boné do Pietro
    if (isPietro) {
      // Boné vermelho estiloso do Pietro
      canvas.drawArc(
        Rect.fromCenter(center: Offset(cx, cy - 14), width: 46, height: 34),
        pi,
        pi,
        true,
        Paint()..color = const Color(0xFFE53935),
      );
      canvas.drawRect(
        Rect.fromLTWH(cx - 26, cy - 16, 32, 6),
        Paint()..color = const Color(0xFFC62828),
      );
    } else {
      canvas.drawArc(
        Rect.fromCenter(center: Offset(cx, cy - 14), width: 44, height: 30),
        pi,
        pi,
        true,
        Paint()..color = const Color(0xFF4E342E),
      );
    }

    // Olhos
    final eyePaint = Paint()..color = const Color(0xFF212121);
    canvas.drawCircle(Offset(cx - 7, cy - 10), 2.8, eyePaint);
    canvas.drawCircle(Offset(cx + 7, cy - 10), 2.8, eyePaint);

    // Sorriso
    final smilePaint = Paint()
      ..color = const Color(0xFF5D4037)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCenter(center: Offset(cx, cy - 5), width: 16, height: 12),
      0.1 * pi,
      0.8 * pi,
      false,
      smilePaint,
    );
  }
}

class _FloatingParticle {
  double x, y, vx, vy, life;
  final Color color;
  _FloatingParticle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.life,
    required this.color,
  });
}

// ==========================================
// TELA PRINCIPAL + INTERFACE INTERATIVA
// ==========================================
class GameScreen extends StatefulWidget {
  const GameScreen({super.key});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  final MercadinhoFlameGame _flameGame = MercadinhoFlameGame();
  final Random _rng = Random();

  int _caixa = 50; // Dinheiro inicial no caixa
  int _lucroTotal = 0;
  int _vendasFeitas = 0;
  GamePhase _phase = GamePhase.precificar;

  late List<Product> _products;
  int _pricingIndex = 0;
  int _targetProfit = 2;
  int _selectedPrice = 0;

  CustomerOrder? _currentOrder;
  int _trocoMontado = 0;
  String _cartaoDigitado = '';
  String _feedback = 'Olá! Sou o Pietro. Vamos definir o preço dos produtos!';
  bool _feedbackIsError = false;

  final List<String> _customerNames = [
    'Dona Maria',
    'Seu João',
    'Lucas',
    'Ana Clara',
    'Tia Bia',
  ];

  final List<Color> _customerColors = [
    const Color(0xFF42A5F5),
    const Color(0xFFAB47BC),
    const Color(0xFFFFA726),
    const Color(0xFF26A69A),
    const Color(0xFFEC407A),
  ];

  @override
  void initState() {
    super.initState();
    _products = [
      Product(name: 'Maçã', emoji: '🍎', cost: 2, sellPrice: 4),
      Product(name: 'Pãozinho', emoji: '🥖', cost: 3, sellPrice: 5),
      Product(name: 'Leite', emoji: '🥛', cost: 4, sellPrice: 6),
      Product(name: 'Suco', emoji: '🧃', cost: 3, sellPrice: 6),
      Product(name: 'Chocolate', emoji: '🍫', cost: 5, sellPrice: 8),
    ];
    _setupPricingRound();
  }

  void _setupPricingRound() {
    final prod = _products[_pricingIndex];
    _targetProfit = 1 + _rng.nextInt(4); // Lucro entre R$ 1 e R$ 4
    _selectedPrice = prod.cost;
    _phase = GamePhase.precificar;
    _feedback =
        'Chegou ${prod.name} ${prod.emoji}! Custou R\$ ${prod.cost}. Queremos R\$ $_targetProfit de lucro. Qual o preço de venda?';
    _feedbackIsError = false;
  }

  void _confirmPrice() {
    final prod = _products[_pricingIndex];
    final expected = prod.cost + _targetProfit;
    if (_selectedPrice == expected) {
      setState(() {
        prod.sellPrice = expected;
        _feedbackIsError = false;
        if (_pricingIndex < _products.length - 1) {
          _pricingIndex++;
          _setupPricingRound();
        } else {
          _feedback = 'Prateleiras prontas! Hora de abrir o caixa!';
          _startNextCustomer();
        }
      });
    } else {
      setState(() {
        _feedbackIsError = true;
        _feedback =
            'Quase lá! Some o custo (R\$ ${prod.cost}) + lucro (R\$ $_targetProfit).';
      });
    }
  }

  void _startNextCustomer() {
    final prod = _products[_rng.nextInt(_products.length)];
    final qty = 1 + _rng.nextInt(3); // 1 a 3 unidades
    final total = prod.sellPrice * qty;
    final method = PaymentMethod.values[_rng.nextInt(3)];

    int paid = total;
    if (method == PaymentMethod.dinheiro) {
      // Cliente paga com uma nota maior que o total
      final notas = [5, 10, 20, 50];
      paid = notas.firstWhere((n) => n >= total, orElse: () => total + 5);
      if (paid == total) paid = total + 5; // Sempre treina troco
    } else if (method == PaymentMethod.pix) {
      // 70% de chance do Pix vir certo, 30% de vir faltando para a criança conferir!
      paid = _rng.nextDouble() < 0.7 ? total : max(1, total - (1 + _rng.nextInt(3)));
    }

    final color = _customerColors[_rng.nextInt(_customerColors.length)];
    final name = _customerNames[_rng.nextInt(_customerNames.length)];

    _flameGame.summonCustomer(color, prod.emoji);

    setState(() {
      _phase = GamePhase.caixa;
      _currentOrder = CustomerOrder(
        customerName: name,
        shirtColor: color,
        product: prod,
        quantity: qty,
        paymentMethod: method,
        paidAmount: paid,
      );
      _trocoMontado = 0;
      _cartaoDigitado = '';
      _feedbackIsError = false;
      _feedback =
          '$name quer $qty x ${prod.name} ${prod.emoji} (R\$ ${prod.sellPrice} cada).';
    });
  }

  void _completeSale(String successMessage) {
    final order = _currentOrder!;
    final profit = (order.product.sellPrice - order.product.cost) * order.quantity;
    _flameGame.celebrateSale();

    setState(() {
      _caixa += order.total;
      _lucroTotal += profit;
      _vendasFeitas++;
      _feedbackIsError = false;
      _feedback = '$successMessage (+R\$ $profit de lucro!)';
    });

    Future.delayed(const Duration(milliseconds: 1400), () {
      if (mounted) _startNextCustomer();
    });
  }

  void _checkCashChange() {
    final order = _currentOrder!;
    if (_trocoMontado == order.expectedChange) {
      _completeSale('Troco certinho! Mandou muito bem, Pietro!');
    } else {
      setState(() {
        _feedbackIsError = true;
        _feedback =
            'Ops! Total é R\$ ${order.total} e o cliente deu R\$ ${order.paidAmount}. Quanto falta de troco?';
      });
    }
  }

  void _checkPix(bool accepted) {
    final order = _currentOrder!;
    final isPixCorrect = order.paidAmount == order.total;
    if (accepted && isPixCorrect) {
      _completeSale('Pix confirmado com sucesso!');
    } else if (!accepted && !isPixCorrect) {
      setState(() {
        _feedbackIsError = false;
        _feedback =
            'Boa observação! O cliente pediu desculpas e enviou o valor certo agora!';
        _currentOrder = CustomerOrder(
          customerName: order.customerName,
          shirtColor: order.shirtColor,
          product: order.product,
          quantity: order.quantity,
          paymentMethod: PaymentMethod.pix,
          paidAmount: order.total,
        );
      });
    } else {
      setState(() {
        _feedbackIsError = true;
        _feedback = isPixCorrect
            ? 'Olhe bem! O Pix veio no valor certinho de R\$ ${order.total}.'
            : 'Atenção! O Pix veio R\$ ${order.paidAmount}, mas a compra deu R\$ ${order.total}!';
      });
    }
  }

  void _checkCard() {
    final order = _currentOrder!;
    final typed = int.tryParse(_cartaoDigitado) ?? -1;
    if (typed == order.total) {
      _completeSale('Cartão aprovado na maquininha!');
    } else {
      setState(() {
        _feedbackIsError = true;
        _feedback =
            'Valor incorreto na maquininha! Multiplique ${order.quantity} x R\$ ${order.product.sellPrice}.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFF3E0),
      body: SafeArea(
        child: Column(
          children: [
            // Placar superior
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              color: const Color(0xFFE65100),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    '🏪 Mercadinho do Pietro',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  Row(
                    children: [
                      _statBadge('💰 Caixa: R\$ $_caixa'),
                      const SizedBox(width: 8),
                      _statBadge('📈 Lucro: R\$ $_lucroTotal'),
                    ],
                  ),
                ],
              ),
            ),

            // Cena Flame animada (topo)
            SizedBox(
              height: 195,
              width: double.infinity,
              child: GameWidget(game: _flameGame),
            ),

            // Balão de fala do Pietro
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _feedbackIsError
                    ? const Color(0xFFFFEBEE)
                    : const Color(0xFFE8F5E9),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _feedbackIsError
                      ? const Color(0xFFE53935)
                      : const Color(0xFF43A047),
                  width: 2,
                ),
              ),
              child: Text(
                _feedback,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: _feedbackIsError
                      ? const Color(0xFFB71C1C)
                      : const Color(0xFF1B5E20),
                ),
              ),
            ),

            // Área Interativa (Precificação ou Caixa)
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: _phase == GamePhase.precificar
                    ? _buildPricingPanel()
                    : _buildCashierPanel(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statBadge(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(45),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _buildPricingPanel() {
    final prod = _products[_pricingIndex];
    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(
              '📦 Entrega ${_pricingIndex + 1} de ${_products.length}',
              style: const TextStyle(fontSize: 14, color: Colors.grey),
            ),
            const SizedBox(height: 6),
            Text(
              '${prod.emoji} ${prod.name}',
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _infoChip('Custo', 'R\$ ${prod.cost}', Colors.blueGrey),
                const Text('+', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                _infoChip('Lucro', 'R\$ $_targetProfit', Colors.green),
                const Text('=', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                _infoChip('Venda', 'R\$ $_selectedPrice', Colors.deepOrange),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ElevatedButton(
                  onPressed: () => setState(() {
                    if (_selectedPrice > 0) _selectedPrice--;
                  }),
                  child: const Text('- R\$ 1', style: TextStyle(fontSize: 18)),
                ),
                const SizedBox(width: 16),
                ElevatedButton(
                  onPressed: () => setState(() => _selectedPrice++),
                  child: const Text('+ R\$ 1', style: TextStyle(fontSize: 18)),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _confirmPrice,
                icon: const Icon(Icons.check_circle),
                label: const Text('Colocar na Prateleira', style: TextStyle(fontSize: 16)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCashierPanel() {
    final order = _currentOrder!;
    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            // Resumo do pedido
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${order.quantity}x ${order.product.emoji} ${order.product.name} (R\$ ${order.product.sellPrice})',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'Vendas: $_vendasFeitas',
                    style: const TextStyle(fontSize: 13, color: Colors.brown),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            if (order.paymentMethod == PaymentMethod.dinheiro)
              _buildCashPayment(order),
            if (order.paymentMethod == PaymentMethod.pix)
              _buildPixPayment(order),
            if (order.paymentMethod == PaymentMethod.cartao)
              _buildCardPayment(order),
          ],
        ),
      ),
    );
  }

  Widget _buildCashPayment(CustomerOrder order) {
    return Column(
      children: [
        const Text(
          '💵 Pagamento em DINHEIRO',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.green),
        ),
        const SizedBox(height: 6),
        Text(
          'Total: R\$ ${order.total}  |  Cliente entregou: R\$ ${order.paidAmount}',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
        Text(
          'Troco selecionado: R\$ $_trocoMontado',
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.deepOrange,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [1, 2, 5, 10, 20].map((valor) {
            return ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFE8F5E9),
                foregroundColor: const Color(0xFF1B5E20),
              ),
              onPressed: () => setState(() => _trocoMontado += valor),
              child: Text('+ R\$ $valor', style: const TextStyle(fontWeight: FontWeight.bold)),
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => setState(() => _trocoMontado = 0),
                child: const Text('Limpar'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed: _checkCashChange,
                child: const Text('Entregar Troco'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPixPayment(CustomerOrder order) {
    return Column(
      children: [
        const Text(
          '📱 Pagamento via PIX',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.teal),
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFE0F2F1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.teal),
          ),
          child: Column(
            children: [
              const Text('Comprovante recebido no celular do Pietro:'),
              const SizedBox(height: 4),
              Text(
                'R\$ ${order.paidAmount},00',
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  color: Colors.teal,
                ),
              ),
              Text('De: ${order.customerName}'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Text('O valor do Pix bate com o total da compra?'),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _checkPix(false),
                icon: const Icon(Icons.close, color: Colors.red),
                label: const Text('Está errado'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                onPressed: () => _checkPix(true),
                icon: const Icon(Icons.check),
                label: const Text('Está certo!'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCardPayment(CustomerOrder order) {
    return Column(
      children: [
        const Text(
          '💳 Pagamento no CARTÃO DE CRÉDITO',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.indigo),
        ),
        const SizedBox(height: 6),
        const Text('Digite o valor total da compra na maquininha:'),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
          decoration: BoxDecoration(
            color: const Color(0xFF263238),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            'R\$ ${_cartaoDigitado.isEmpty ? "0" : _cartaoDigitado},00',
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Color(0xFF80CBC4),
              fontFamily: 'monospace',
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'].map((d) {
            return SizedBox(
              width: 56,
              child: ElevatedButton(
                onPressed: () => setState(() {
                  if (_cartaoDigitado.length < 3) _cartaoDigitado += d;
                }),
                child: Text(d, style: const TextStyle(fontSize: 18)),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => setState(() => _cartaoDigitado = ''),
                child: const Text('Apagar'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed: _checkCard,
                child: const Text('Cobrar no Cartão'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _infoChip(String label, String value, Color color) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: color.withAlpha(30),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color),
          ),
          child: Text(
            value,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color),
          ),
        ),
      ],
    );
  }
}
