import 'dart:math';
import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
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
  int stock;

  Product({
    required this.name,
    required this.emoji,
    required this.cost,
    required this.sellPrice,
    required this.stock,
  });
}

enum PaymentMethod { dinheiro, pix, cartao }

class CustomerOrder {
  final String customerName;
  final Product product;
  final int quantity;
  final PaymentMethod paymentMethod;
  final int paidAmount;

  CustomerOrder({
    required this.customerName,
    required this.product,
    required this.quantity,
    required this.paymentMethod,
    required this.paidAmount,
  });

  int get total => product.sellPrice * quantity;
  int get expectedChange => paidAmount - total;
}

// ==========================================
// MOTOR FLAME: CENÁRIO + SPRITE SHEET ANIMADO
// ==========================================
class MercadinhoFlameGame extends FlameGame {
  SpriteComponent? _bg;
  SpriteAnimationComponent? _playerAnim;
  SpriteComponent? _playerFallback;

  Vector2 moveDir = Vector2.zero();
  final double _speed = 190;
  bool _facingLeft = false;
  double _jumpTimer = 0;
  double _baseY = 0;

  PositionComponent? get _activePlayer => _playerAnim ?? _playerFallback;

  @override
  Future<void> onLoad() async {
    await super.onLoad();

    final bgSprite = await loadSprite('fundo.png');
    _bg = SpriteComponent(
      sprite: bgSprite,
      size: size,
      position: Vector2.zero(),
    );
    add(_bg!);

    _baseY = size.y * 0.92;

    // Tenta carregar o Sprite Sheet (4 quadros horizontais)
    try {
      final sheetImage = await images.load('personagem_sheet.png');
      final frameWidth = sheetImage.width / 4;
      final frameHeight = sheetImage.height.toDouble();
      final ratio = frameWidth / frameHeight;
      final playerHeight = size.y * 0.56;

      final anim = SpriteAnimation.fromFrameData(
        sheetImage,
        SpriteAnimationData.sequenced(
          amount: 4,
          stepTime: 0.14,
          textureSize: Vector2(frameWidth, frameHeight),
        ),
      );

      _playerAnim = SpriteAnimationComponent(
        animation: anim,
        size: Vector2(playerHeight * ratio, playerHeight),
        anchor: Anchor.bottomCenter,
        position: Vector2(size.x * 0.24, _baseY),
        playing: false,
      );
      add(_playerAnim!);
    } catch (_) {
      // Fallback caso personagem_sheet.png ainda não tenha sido enviado
      final playerSprite = await loadSprite('personagem.png');
      final playerHeight = size.y * 0.56;
      final ratio = playerSprite.srcSize.x / playerSprite.srcSize.y;
      _playerFallback = SpriteComponent(
        sprite: playerSprite,
        size: Vector2(playerHeight * ratio, playerHeight),
        anchor: Anchor.bottomCenter,
        position: Vector2(size.x * 0.24, _baseY),
      );
      add(_playerFallback!);
    }
  }

  void celebrateJump() {
    _jumpTimer = 0.5;
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    if (_bg != null) {
      _bg!.size = size;
    }
    final player = _activePlayer;
    if (player != null) {
      player.position.x = player.position.x.clamp(size.x * 0.12, size.x * 0.88);
      player.position.y = player.position.y.clamp(size.y * 0.72, size.y * 0.96);
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    final player = _activePlayer;
    if (player == null) return;

    // Animação de pulo ao acertar uma venda
    if (_jumpTimer > 0) {
      _jumpTimer = max(0, _jumpTimer - dt);
      final jumpOffset = sin((_jumpTimer / 0.5) * pi) * 26;
      player.position.y = (_baseY - jumpOffset).clamp(size.y * 0.60, size.y * 0.96);
    }

    if (moveDir.isZero()) {
      if (_playerAnim != null) {
        _playerAnim!.playing = false;
        _playerAnim!.animationTicker?.setToLast();
        _playerAnim!.animationTicker?.reset();
      }
      return;
    }

    if (_playerAnim != null) {
      _playerAnim!.playing = true;
    }

    player.position += moveDir * _speed * dt;
    player.position.x = player.position.x.clamp(size.x * 0.12, size.x * 0.88);
    player.position.y = player.position.y.clamp(size.y * 0.72, size.y * 0.96);
    _baseY = player.position.y;

    if (moveDir.x < 0 && !_facingLeft) {
      _facingLeft = true;
      player.flipHorizontally();
    } else if (moveDir.x > 0 && _facingLeft) {
      _facingLeft = false;
      player.flipHorizontally();
    }
  }
}

// ==========================================
// TELA PRINCIPAL + VOZ PT-BR + MÚSICA + HUD
// ==========================================
class GameScreen extends StatefulWidget {
  const GameScreen({super.key});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  final MercadinhoFlameGame _flameGame = MercadinhoFlameGame();
  final FlutterTts _tts = FlutterTts();
  final Random _rng = Random();

  int _nivel = 1;
  double _xp = 0.2;
  int _moedas = 250;
  int _diamantes = 10;
  int _clientesAtendidos = 0;
  int _faturamento = 0;
  bool _pausado = false;
  bool _somAtivo = true;

  late List<Product> _products;

  final List<String> _customerNames = [
    'Dona Maria',
    'Seu João',
    'Lucas',
    'Ana Clara',
    'Tia Bia',
  ];

  @override
  void initState() {
    super.initState();
    _products = [
      Product(name: 'Café', emoji: '☕', cost: 8, sellPrice: 12, stock: 5),
      Product(name: 'Açúcar', emoji: '🧂', cost: 5, sellPrice: 8, stock: 5),
      Product(name: 'Arroz', emoji: '🍚', cost: 15, sellPrice: 22, stock: 5),
      Product(name: 'Leite', emoji: '🥛', cost: 4, sellPrice: 7, stock: 5),
      Product(name: 'Maçã', emoji: '🍎', cost: 3, sellPrice: 5, stock: 5),
    ];
    _initAudioAndVoice();
  }

  Future<void> _initAudioAndVoice() async {
    try {
      await _tts.setLanguage('pt-BR');
      await _tts.setSpeechRate(0.5);
      await _tts.setPitch(1.05);
    } catch (_) {}

    try {
      await FlameAudio.bgm.initialize();
      if (_somAtivo) {
        await FlameAudio.bgm.play('musica.mp3', volume: 0.25);
      }
    } catch (_) {
      // Se musica.mp3 não existir ainda, o jogo segue normalmente
    }

    _falar('Bem-vindo ao Mercadinho do Pietro! Vamos atender os clientes?');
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
    _xp += amount;
    if (_xp >= 1.0) {
      _xp -= 1.0;
      _nivel++;
      _diamantes += 2;
      _falar('Parabéns! Você subiu para o nível $_nivel!');
    }
  }

  // ==========================================
  // MODAL: COMPRAR MERCADORIA E DEFINIR LUCRO
  // ==========================================
  void _openBuyModal() {
    int selectedIndex = 0;
    int targetProfit = 2 + _rng.nextInt(5);
    int chosenSellPrice = _products[0].cost;
    String msg = 'Escolha o produto, some Custo + Lucro e reponha o estoque!';
    bool isError = false;

    final firstProd = _products[0];
    _falar(
      'Chegou ${firstProd.name}! Custou ${firstProd.cost} reais. Se queremos $targetProfit reais de lucro, por quanto vamos vender?',
    );

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final prod = _products[selectedIndex];
            final expectedPrice = prod.cost + targetProfit;

            return AlertDialog(
              backgroundColor: const Color(0xFFFFF8E1),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: Color(0xFF1976D2), width: 3),
              ),
              title: const Text(
                '🛒 Comprar Estoque & Precificar',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
              content: SizedBox(
                width: 460,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: List.generate(_products.length, (i) {
                          final p = _products[i];
                          final selected = i == selectedIndex;
                          return ChoiceChip(
                            label: Text('${p.emoji} ${p.name} (${p.stock})'),
                            selected: selected,
                            onSelected: (_) {
                              setModalState(() {
                                selectedIndex = i;
                                targetProfit = 2 + _rng.nextInt(5);
                                chosenSellPrice = p.cost;
                                isError = false;
                                msg =
                                    '${p.name} custa R\$ ${p.cost}. Queremos R\$ $targetProfit de lucro.';
                              });
                              _falar(
                                '${p.name} custou ${p.cost} reais. Com $targetProfit reais de lucro, qual deve ser o preço de venda?',
                              );
                            },
                          );
                        }),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isError ? Colors.red.shade50 : Colors.green.shade50,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          msg,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: isError ? Colors.red.shade900 : Colors.green.shade900,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _miniBox('Custo', 'R\$ ${prod.cost}', Colors.blueGrey),
                          const Text('+', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                          _miniBox('Lucro', 'R\$ $targetProfit', Colors.green),
                          const Text('=', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                          _miniBox('Venda', 'R\$ $chosenSellPrice', Colors.deepOrange),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ElevatedButton(
                            onPressed: () => setModalState(() {
                              if (chosenSellPrice > 0) chosenSellPrice--;
                            }),
                            child: const Text('- R\$ 1'),
                          ),
                          const SizedBox(width: 12),
                          ElevatedButton(
                            onPressed: () => setModalState(() => chosenSellPrice++),
                            child: const Text('+ R\$ 1'),
                          ),
                          const SizedBox(width: 12),
                          ElevatedButton(
                            onPressed: () => setModalState(() => chosenSellPrice += 5),
                            child: const Text('+ R\$ 5'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Fechar'),
                ),
                FilledButton(
                  onPressed: () {
                    if (_moedas < prod.cost) {
                      setModalState(() {
                        isError = true;
                        msg = 'Moedas insuficientes para comprar ${prod.name}!';
                      });
                      _falar('Ops! Você não tem moedas suficientes para comprar ${prod.name}.');
                      return;
                    }
                    if (chosenSellPrice == expectedPrice) {
                      setState(() {
                        _moedas -= prod.cost;
                        prod.stock += 3;
                        prod.sellPrice = expectedPrice;
                        _addXp(0.15);
                      });
                      _flameGame.celebrateJump();
                      Navigator.pop(ctx);
                      _falar('Acertou! ${prod.name} agora custa $expectedPrice reais na prateleira!');
                      _showToast('Estoque reposto! ${prod.name} agora custa R\$ $expectedPrice.');
                    } else {
                      setModalState(() {
                        isError = true;
                        msg = 'Quase! Some R\$ ${prod.cost} + R\$ $targetProfit.';
                      });
                      _falar('Quase lá! Quanto é ${prod.cost} mais $targetProfit? Tente de novo!');
                    }
                  },
                  child: const Text('Confirmar Compra (+3 un.)'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ==========================================
  // MODAL: INTERAGIR NO CAIXA (DINHEIRO, PIX, CARTÃO)
  // ==========================================
  void _openCashierModal() {
    final available = _products.where((p) => p.stock > 0).toList();
    if (available.isEmpty) {
      _falar('As prateleiras estão vazias! Clique em Comprar para repor o estoque.');
      _showToast('Sem estoque! Clique em Comprar para repor as prateleiras.');
      return;
    }

    final prod = available[_rng.nextInt(available.length)];
    final qty = 1 + _rng.nextInt(min(3, prod.stock));
    final total = prod.sellPrice * qty;
    final method = PaymentMethod.values[_rng.nextInt(3)];

    int paid = total;
    if (method == PaymentMethod.dinheiro) {
      final notas = [10, 20, 50, 100];
      paid = notas.firstWhere((n) => n > total, orElse: () => total + 10);
    } else if (method == PaymentMethod.pix) {
      paid = _rng.nextDouble() < 0.7 ? total : max(1, total - (1 + _rng.nextInt(4)));
    }

    var order = CustomerOrder(
      customerName: _customerNames[_rng.nextInt(_customerNames.length)],
      product: prod,
      quantity: qty,
      paymentMethod: method,
      paidAmount: paid,
    );

    if (method == PaymentMethod.dinheiro) {
      _falar(
        '${order.customerName} quer $qty ${prod.name} de ${prod.sellPrice} reais, dando $total reais. Pagou com $paid reais. Quanto devemos dar de troco?',
      );
    } else if (method == PaymentMethod.pix) {
      _falar(
        '${order.customerName} comprou $qty ${prod.name} de ${prod.sellPrice} reais e enviou um Pix de $paid reais. Esse valor está certo ou errado?',
      );
    } else {
      _falar(
        '${order.customerName} quer $qty ${prod.name} de ${prod.sellPrice} reais no cartão. Qual o valor total para digitar na maquininha?',
      );
    }

    int trocoMontado = 0;
    String cartaoDigitado = '';
    String feedback =
        '${order.customerName} quer ${order.quantity}x ${prod.emoji} ${prod.name} (R\$ ${prod.sellPrice} cada).';
    bool isError = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            void finishSale(String okMsg) {
              setState(() {
                prod.stock -= order.quantity;
                _moedas += order.total;
                _faturamento += order.total;
                _clientesAtendidos++;
                _addXp(0.25);
              });
              _flameGame.celebrateJump();
              Navigator.pop(ctx);
              _falar('Muito bem! $okMsg');
              _showToast('$okMsg (+R\$ ${order.total})');
            }

            return AlertDialog(
              backgroundColor: const Color(0xFFFFF8E1),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: Color(0xFF43A047), width: 3),
              ),
              title: Text(
                '🧾 Caixa — ${order.customerName}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
              content: SizedBox(
                width: 480,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isError ? Colors.red.shade50 : Colors.green.shade50,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          feedback,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: isError ? Colors.red.shade900 : Colors.green.shade900,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),

                      // DINHEIRO
                      if (order.paymentMethod == PaymentMethod.dinheiro) ...[
                        Text(
                          '💵 DINHEIRO — Total: R\$ ${order.total} | Recebido: R\$ ${order.paidAmount}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Troco montado: R
