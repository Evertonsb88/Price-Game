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
  double _jumpTimer = 0.0;
  double _baseY = 0.0;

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
    if (_jumpTimer > 0.0) {
      _jumpTimer = max(0.0, _jumpTimer - dt);
      final jumpOffset = sin((_jumpTimer / 0.5) * pi) * 26.0;
      player.position.y = (_baseY - jumpOffset).clamp(size.y * 0.60, size.y * 0.96);
    }

    if (moveDir.isZero()) {
      if (_playerAnim != null) {
        _playerAnim!.playing = false;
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
      FlameAudio.bgm.initialize();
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
                          'Troco montado: R\$ $trocoMontado',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.deepOrange,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [1, 2, 5, 10, 20].map((v) {
                            return ElevatedButton(
                              onPressed: () => setModalState(() => trocoMontado += v),
                              child: Text('+ R\$ $v'),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            OutlinedButton(
                              onPressed: () => setModalState(() => trocoMontado = 0),
                              child: const Text('Limpar'),
                            ),
                            const SizedBox(width: 10),
                            FilledButton(
                              onPressed: () {
                                if (trocoMontado == order.expectedChange) {
                                  finishSale('Troco certinho!');
                                } else {
                                  setModalState(() {
                                    isError = true;
                                    feedback =
                                        'Ops! Calcule R\$ ${order.paidAmount} - R\$ ${order.total}.';
                                  });
                                  _falar(
                                    'Ops, esse troco não está certo! Quanto é ${order.paidAmount} menos ${order.total}?',
                                  );
                                }
                              },
                              child: const Text('Entregar Troco'),
                            ),
                          ],
                        ),
                      ],

                      // PIX
                      if (order.paymentMethod == PaymentMethod.pix) ...[
                        const Text(
                          '📱 PAGAMENTO VIA PIX',
                          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.teal),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.teal.shade50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.teal),
                          ),
                          child: Text(
                            'Comprovante recebido: R\$ ${order.paidAmount},00',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.teal,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            OutlinedButton(
                              onPressed: () {
                                if (order.paidAmount != order.total) {
                                  setModalState(() {
                                    isError = false;
                                    feedback =
                                        'Boa! O cliente corrigiu e enviou R\$ ${order.total} agora!';
                                    order = CustomerOrder(
                                      customerName: order.customerName,
                                      product: order.product,
                                      quantity: order.quantity,
                                      paymentMethod: PaymentMethod.pix,
                                      paidAmount: order.total,
                                    );
                                  });
                                  _falar(
                                    'Boa observação! O cliente corrigiu e agora enviou ${order.total} reais. Pode confirmar!',
                                  );
                                } else {
                                  setModalState(() {
                                    isError = true;
                                    feedback = 'Confira bem! O valor do Pix está certinho.';
                                  });
                                  _falar('Olhe bem! O valor do Pix veio certinho.');
                                }
                              },
                              child: const Text('Valor Errado'),
                            ),
                            const SizedBox(width: 10),
                            FilledButton(
                              onPressed: () {
                                if (order.paidAmount == order.total) {
                                  finishSale('Pix confirmado!');
                                } else {
                                  setModalState(() {
                                    isError = true;
                                    feedback =
                                        'Atenção! O Pix veio R\$ ${order.paidAmount}, mas o total é R\$ ${order.total}!';
                                  });
                                  _falar(
                                    'Atenção! O Pix veio ${order.paidAmount} reais, mas a compra deu ${order.total} reais!',
                                  );
                                }
                              },
                              child: const Text('Confirmar Pix'),
                            ),
                          ],
                        ),
                      ],

                      // CARTÃO
                      if (order.paymentMethod == PaymentMethod.cartao) ...[
                        const Text(
                          '💳 CARTÃO DE CRÉDITO — Digite o total na maquininha:',
                          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.indigo),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: 220,
                          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF263238),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'R\$ ${cartaoDigitado.isEmpty ? "0" : cartaoDigitado},00',
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF80CBC4),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          alignment: WrapAlignment.center,
                          children: ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0']
                              .map((d) => SizedBox(
                                    width: 44,
                                    height: 36,
                                    child: ElevatedButton(
                                      style: ElevatedButton.styleFrom(padding: EdgeInsets.zero),
                                      onPressed: () => setModalState(() {
                                        if (cartaoDigitado.length < 3) cartaoDigitado += d;
                                      }),
                                      child: Text(d),
                                    ),
                                  ))
                              .toList(),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            OutlinedButton(
                              onPressed: () => setModalState(() => cartaoDigitado = ''),
                              child: const Text('Apagar'),
                            ),
                            const SizedBox(width: 10),
                            FilledButton(
                              onPressed: () {
                                final typed = int.tryParse(cartaoDigitado) ?? -1;
                                if (typed == order.total) {
                                  finishSale('Cartão aprovado!');
                                } else {
                                  setModalState(() {
                                    isError = true;
                                    feedback =
                                        'Valor incorreto! Multiplique ${order.quantity} x R\$ ${prod.sellPrice}.';
                                  });
                                  _falar(
                                    'Valor incorreto na maquininha! Quanto é ${order.quantity} vezes ${prod.sellPrice}?',
                                  );
                                }
                              },
                              child: const Text('Cobrar'),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancelar'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showToast(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text, style: const TextStyle(fontWeight: FontWeight.bold)),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _miniBox(String label, String val, Color c) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: c.withAlpha(30),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: c),
          ),
          child: Text(val, style: TextStyle(fontWeight: FontWeight.bold, color: c)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // 1. CENÁRIO + PERSONAGEM ANIMADO NO MOTOR FLAME
          Positioned.fill(
            child: GameWidget(game: _flameGame),
          ),

          // 2. BARRA SUPERIOR (AVATAR, NÍVEL, MOEDAS, DIAMANTES, SOM, PAUSA)
          Positioned(
            top: 10,
            left: 12,
            right: 12,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Avatar + Nível
                Row(
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF42A5F5),
                        border: Border.all(color: Colors.white, width: 3),
                        boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4)],
                      ),
                      child: ClipOval(
                        child: Image.asset(
                          'assets/images/personagem.png',
                          fit: BoxFit.cover,
                          alignment: Alignment.topCenter,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xDD1F2937),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.black87, width: 2),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '⭐ Nível $_nivel',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 4),
                          SizedBox(
                            width: 85,
                            height: 8,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: _xp,
                                backgroundColor: Colors.grey.shade700,
                                color: const Color(0xFFFFCA28),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                // Moedas e Diamantes
                Row(
                  children: [
                    _currencyPill('🪙', '$_moedas'),
                    const SizedBox(width: 10),
                    _currencyPill('💎', '$_diamantes'),
                  ],
                ),

                // Botões Som e Pausa
                Row(
                  children: [
                    _topSquareBtn(
                      _somAtivo ? Icons.volume_up : Icons.volume_off,
                      _toggleSom,
                    ),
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

          // 3. QUADRO DE OBJETIVOS (ESQUERDA)
          Positioned(
            top: 74,
            left: 12,
            child: Container(
              width: 165,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xDD1E293B),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFFFCA28), width: 2.5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Objetivos:',
                    style: TextStyle(
                      color: Color(0xFFFFCA28),
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _goalRow(
                    'Atender 5 clientes\n($_clientesAtendidos/5)',
                    _clientesAtendidos >= 5,
                  ),
                  const SizedBox(height: 6),
                  _goalRow(
                    'Faturar R\$ 500\n(R\$ $_faturamento / 500)',
                    _faturamento >= 500,
                  ),
                ],
              ),
            ),
          ),

          // 4. D-PAD AZUL (CANTO INFERIOR ESQUERDO)
          Positioned(
            bottom: 14,
            left: 18,
            child: _buildDpad(),
          ),

          // 5. BOTÕES COMPRAR E INTERAGIR (CANTO INFERIOR DIREITO)
          Positioned(
            bottom: 14,
            right: 18,
            child: Row(
              children: [
                _actionCircleBtn(
                  icon: Icons.shopping_cart,
                  label: 'Comprar',
                  color: const Color(0xFF1976D2),
                  onTap: _openBuyModal,
                ),
                const SizedBox(width: 14),
                _actionCircleBtn(
                  icon: Icons.pan_tool,
                  label: 'Interagir',
                  color: const Color(0xFF43A047),
                  onTap: _openCashierModal,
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
      decoration: BoxDecoration(
        color: const Color(0xDD1F2937),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.black87, width: 2),
      ),
      child: Row(
        children: [
          Text(emoji, style: const TextStyle(fontSize: 16)),
          const SizedBox(width: 6),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
        ],
      ),
    );
  }

  Widget _topSquareBtn(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: const Color(0xFF1E88E5),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.black87, width: 2),
        ),
        child: Icon(icon, color: Colors.white, size: 24),
      ),
    );
  }

  Widget _goalRow(String text, bool done) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          done ? Icons.check_box : Icons.check_box_outline_blank,
          color: done ? const Color(0xFF66BB6A) : const Color(0xFFFFCA28),
          size: 16,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(color: Colors.white, fontSize: 11, height: 1.2),
          ),
        ),
      ],
    );
  }

  Widget _buildDpad() {
    Widget dirBtn(IconData icon, Vector2 dir) {
      return GestureDetector(
        onTapDown: (_) => _flameGame.moveDir = dir,
        onTapUp: (_) => _flameGame.moveDir = Vector2.zero(),
        onTapCancel: () => _flameGame.moveDir = Vector2.zero(),
        child: Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          child: Icon(icon, color: Colors.white, size: 22),
        ),
      );
    }

    return Container(
      width: 108,
      height: 108,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xEE1565C0),
        border: Border.all(color: Colors.black87, width: 3),
        boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 6)],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          dirBtn(Icons.arrow_drop_up, Vector2(0, -1)),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              dirBtn(Icons.arrow_left, Vector2(-1, 0)),
              Container(
                width: 22,
                height: 22,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFF0D47A1),
                ),
              ),
              dirBtn(Icons.arrow_right, Vector2(1, 0)),
            ],
          ),
          dirBtn(Icons.arrow_drop_down, Vector2(0, 1)),
        ],
      ),
    );
  }

  Widget _actionCircleBtn({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 6)],
            ),
            child: Icon(icon, color: Colors.white, size: 32),
          ),
          const SizedBox(height: 3),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.black87, width: 1.5),
            ),
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
