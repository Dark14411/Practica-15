import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:vibration/vibration.dart';
import 'dart:async';
import '../models/bird.dart';
import '../models/block.dart';
import '../models/enemy.dart';
import '../models/particle.dart';
import '../models/star_system.dart';
import '../utils/physics_engine.dart';
import '../utils/collision_detector.dart';
import '../widgets/slingshot_painter.dart';
import '../widgets/game_objects.dart';
import '../widgets/trajectory_painter.dart';

class GameScreen extends StatefulWidget {
  const GameScreen({Key? key}) : super(key: key);

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Bird _bird;
  List<Block> _blocks = [];
  List<Enemy> _enemies = [];
  List<Particle> _particles = [];

  final Offset _initialBirdPosition = const Offset(150, 280);
  final double _groundY = 420;
  final double _maxStretch = 100;

  int _score = 0;
  int _birdsRemaining = 3;
  int _currentLevel = 1;
  bool _isDragging = false;
  bool _levelComplete = false;
  bool _gameOver = false;
  Timer? _resetTimer;

  // Nuevas variables para la cámara
  double _cameraOffsetX = 0.0;
  final double _cameraSpeed = 0.1; // Suavidad del seguimiento

  // Variable para la posición de arrastre (trayectoria)
  Offset? _dragPosition;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 16), // 60 FPS
    )..addListener(_update);

    _bird = Bird(position: _initialBirdPosition);
    _loadLevel(_currentLevel);
    _controller.repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    _resetTimer?.cancel();
    super.dispose();
  }

  void _update() {
    if (_gameOver || _levelComplete) return;

    setState(() {
      // Actualizar física del pájaro
      PhysicsEngine.applyGravity(_bird);

      // Actualizar bloques
      for (var block in _blocks) {
        PhysicsEngine.applyGravityToBlock(block);
      }

      // Actualizar enemigos
      for (var enemy in _enemies) {
        PhysicsEngine.applyGravityToEnemy(enemy);
      }

      // Actualizar partículas
      _particles.removeWhere((p) => !p.isAlive);
      for (var particle in _particles) {
        particle.update();
      }

      // Actualizar cámara para seguir al pájaro
      _updateCamera();

      // Colisiones con el suelo
      PhysicsEngine.handleGroundCollisions(_bird, _blocks, _enemies, _groundY);

      // Detectar colisiones
      var collisions = CollisionDetector.detectAllCollisions(
        _bird,
        _blocks,
        _enemies,
      );

      // Manejar colisiones
      CollisionDetector.handleCollisions(
        collisions,
        _bird,
        _addScore,
        _vibrateHeavy,
      );

      // Eliminar objetos destruidos y crear partículas
      _blocks.removeWhere((block) {
        if (block.isDestroyed) {
          _createExplosion(block.position, block.color);
          return true;
        }
        return false;
      });

      _enemies.removeWhere((enemy) {
        if (enemy.isDestroyed) {
          _createExplosion(enemy.position, Colors.green);
          return true;
        }
        return false;
      });

      // Verificar victoria/derrota
      _checkLevelComplete();
      _checkGameOver();

      // Resetear pájaro si está inactivo
      if (_bird.isLaunched && !_bird.isActive && _resetTimer == null) {
        _resetTimer = Timer(const Duration(milliseconds: 1500), () {
          if (!_levelComplete && !_gameOver) {
            _resetBird();
          }
        });
      }
    });
  }

  void _loadLevel(int level) {
    _blocks.clear();
    _enemies.clear();
    _particles.clear();
    _levelComplete = false;
    _gameOver = false;
    _birdsRemaining = 3;

    switch (level) {
      case 1:
        _loadLevel1();
        break;
      case 2:
        _loadLevel2();
        break;
      case 3:
        _loadLevel3();
        break;
      default:
        _showVictoryScreen();
    }
  }

  void _loadLevel1() {
    // Torre simple 3x3
    final baseX = 500.0;
    final baseY = _groundY;

    for (int i = 0; i < 3; i++) {
      for (int j = 0; j < 3; j++) {
        _blocks.add(
          Block(
            position: Offset(baseX + (j - 1) * 45, baseY - 45 - (i * 45)),
            type: (i + j) % 2 == 0 ? BlockType.wood : BlockType.stone,
          ),
        );
      }
    }

    _enemies.add(Enemy(position: Offset(baseX, baseY - 180)));
  }

  void _loadLevel2() {
    // Dos torres
    final tower1X = 450.0;
    final tower2X = 650.0;
    final baseY = _groundY;

    for (final towerX in [tower1X, tower2X]) {
      for (int i = 0; i < 4; i++) {
        for (int j = 0; j < 2; j++) {
          _blocks.add(
            Block(
              position: Offset(towerX + (j - 0.5) * 45, baseY - 45 - (i * 45)),
              type: (i + j) % 2 == 0 ? BlockType.wood : BlockType.stone,
            ),
          );
        }
      }

      _enemies.add(Enemy(position: Offset(towerX, baseY - 200)));
    }
  }

  void _loadLevel3() {
    // Torre grande 5x4
    final baseX = 550.0;
    final baseY = _groundY;

    for (int i = 0; i < 4; i++) {
      for (int j = 0; j < 5; j++) {
        _blocks.add(
          Block(
            position: Offset(baseX + (j - 2) * 45, baseY - 45 - (i * 45)),
            type: (i + j) % 2 == 0 ? BlockType.wood : BlockType.stone,
          ),
        );
      }
    }

    _enemies.add(Enemy(position: Offset(baseX - 70, baseY - 100)));
    _enemies.add(Enemy(position: Offset(baseX + 70, baseY - 100)));
    _enemies.add(Enemy(position: Offset(baseX, baseY - 200)));
  }

  void _onPanStart(DragStartDetails details) {
    final touchPos = details.localPosition;
    final distance = (_bird.position - touchPos).distance;

    if (distance < 30 && !_bird.isLaunched) {
      setState(() {
        _isDragging = true;
        _dragPosition = touchPos;
      });
    }
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (!_isDragging) return;

    final newPos = details.localPosition;
    final dragVector = newPos - _initialBirdPosition;

    // Limitar estiramiento
    if (dragVector.distance <= _maxStretch) {
      setState(() {
        _bird.position = newPos;
        _dragPosition = newPos;
      });
    } else {
      final limitedPos =
          _initialBirdPosition +
          Offset.fromDirection(dragVector.direction, _maxStretch);
      setState(() {
        _bird.position = limitedPos;
        _dragPosition = limitedPos;
      });
    }
  }

  void _onPanEnd(DragEndDetails details) {
    if (!_isDragging) return;

    final launchVelocity = PhysicsEngine.calculateLaunchVelocity(
      _initialBirdPosition,
      _bird.position,
    );

    setState(() {
      _bird.launch(launchVelocity);
      _isDragging = false;
      _dragPosition = null;
      _birdsRemaining--;
    });

    _vibrateLaunch();
  }

  void _resetBird() {
    _resetTimer?.cancel();
    _resetTimer = null;

    if (_birdsRemaining > 0) {
      setState(() {
        _bird.reset(_initialBirdPosition);
        _cameraOffsetX = 0.0; // Resetear cámara
      });
    }
  }

  void _updateCamera() {
    // Seguir al pájaro solo si está en el aire
    if (_bird.isLaunched && _bird.isActive) {
      // Calcular la posición objetivo de la cámara
      final targetOffsetX =
          _bird.position.dx - 400; // Mantener pájaro en el centro-izquierda

      // Smooth lerp hacia el objetivo
      _cameraOffsetX += (targetOffsetX - _cameraOffsetX) * _cameraSpeed;

      // Limitar la cámara para no mostrar área vacía
      _cameraOffsetX = _cameraOffsetX.clamp(0.0, 600.0);
    }
  }

  void _checkLevelComplete() {
    if (_enemies.where((e) => !e.isDestroyed).isEmpty && !_levelComplete) {
      _levelComplete = true;

      // Bonus por pájaros no usados
      _addScore(_birdsRemaining * 1000);

      Future.delayed(const Duration(seconds: 2), () {
        setState(() {
          _currentLevel++;
          _loadLevel(_currentLevel);
        });
      });
    }
  }

  void _checkGameOver() {
    final birdsInUse = _bird.isLaunched && _bird.isActive;
    final enemiesLeft = _enemies.where((e) => !e.isDestroyed).isNotEmpty;

    if (_birdsRemaining == 0 && !birdsInUse && enemiesLeft && !_gameOver) {
      setState(() => _gameOver = true);
    }
  }

  void _addScore(int points) {
    setState(() => _score += points);
  }

  void _createExplosion(Offset position, Color color) {
    _particles.addAll(
      Particle.createExplosion(position: position, color: color, count: 15),
    );
  }

  Future<void> _vibrateLaunch() async {
    if (await Vibration.hasVibrator() ?? false) {
      Vibration.vibrate(duration: 50);
    } else {
      HapticFeedback.lightImpact();
    }
  }

  Future<void> _vibrateHeavy() async {
    if (await Vibration.hasVibrator() ?? false) {
      Vibration.vibrate(duration: 100);
    } else {
      HapticFeedback.mediumImpact();
    }
  }

  void _showVictoryScreen() {
    setState(() => _levelComplete = true);
  }

  void _restartGame() {
    setState(() {
      _score = 0;
      _currentLevel = 1;
      _gameOver = false;
      _bird.reset(_initialBirdPosition);
      _loadLevel(_currentLevel);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.blue[300]!, Colors.blue[50]!],
          ),
        ),
        child: Stack(
          children: [
            // Juego principal con cámara
            GestureDetector(
              onPanStart: _onPanStart,
              onPanUpdate: _onPanUpdate,
              onPanEnd: _onPanEnd,
              child: ClipRect(
                child: Transform.translate(
                  offset: Offset(-_cameraOffsetX, 0),
                  child: CustomPaint(
                    painter: _GamePainter(
                      bird: _bird,
                      blocks: _blocks,
                      enemies: _enemies,
                      particles: _particles,
                      groundY: _groundY,
                      showSlingshot: !_bird.isLaunched,
                      dragPosition: _dragPosition,
                      initialBirdPosition: _initialBirdPosition,
                    ),
                    size: Size.infinite,
                  ),
                ),
              ),
            ),

            // HUD
            _buildHUD(),

            // Pantalla de victoria
            if (_levelComplete && _currentLevel > 3) _buildVictoryScreen(),

            // Pantalla de Game Over
            if (_gameOver) _buildGameOverScreen(),
          ],
        ),
      ),
    );
  }

  Widget _buildHUD() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Score
                Text(
                  'SCORE: $_score',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    shadows: [Shadow(color: Colors.black, blurRadius: 4)],
                  ),
                ),

                // Pájaros restantes
                Row(
                  children: List.generate(
                    3,
                    (index) => Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Icon(
                        Icons.circle,
                        color: index < _birdsRemaining
                            ? Colors.red
                            : Colors.red.withOpacity(0.3),
                        size: 24,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // Nivel
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'LEVEL $_currentLevel',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  shadows: [Shadow(color: Colors.black, blurRadius: 4)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVictoryScreen() {
    final stars = StarSystem.calculateStars(_score, _currentLevel - 1);
    final performanceText = StarSystem.getPerformanceText(stars);
    final starColor = StarSystem.getStarColor(stars);

    return Container(
      color: Colors.black.withOpacity(0.7),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'YOU WIN! 🎉',
              style: TextStyle(
                fontSize: 48,
                fontWeight: FontWeight.bold,
                color: Colors.yellow,
              ),
            ),
            const SizedBox(height: 20),

            // Performance text
            Text(
              performanceText,
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: starColor,
              ),
            ),
            const SizedBox(height: 20),

            // Estrellas
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                StarSystem.maxStars,
                (index) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(
                    index < stars ? Icons.star : Icons.star_border,
                    color: index < stars ? starColor : Colors.grey,
                    size: 60,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),

            Text(
              'Final Score: $_score',
              style: const TextStyle(fontSize: 32, color: Colors.white),
            ),
            const SizedBox(height: 40),
            ElevatedButton(
              onPressed: _restartGame,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                padding: const EdgeInsets.symmetric(
                  horizontal: 40,
                  vertical: 16,
                ),
              ),
              child: const Text(
                'PLAY AGAIN',
                style: TextStyle(fontSize: 24, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGameOverScreen() {
    return Container(
      color: Colors.black.withOpacity(0.7),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'GAME OVER 😢',
              style: TextStyle(
                fontSize: 48,
                fontWeight: FontWeight.bold,
                color: Colors.red,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Score: $_score',
              style: const TextStyle(fontSize: 32, color: Colors.white),
            ),
            const SizedBox(height: 40),
            ElevatedButton(
              onPressed: _restartGame,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                padding: const EdgeInsets.symmetric(
                  horizontal: 40,
                  vertical: 16,
                ),
              ),
              child: const Text(
                'RESTART',
                style: TextStyle(fontSize: 24, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GamePainter extends CustomPainter {
  final Bird bird;
  final List<Block> blocks;
  final List<Enemy> enemies;
  final List<Particle> particles;
  final double groundY;
  final bool showSlingshot;
  final Offset? dragPosition;
  final Offset initialBirdPosition;

  _GamePainter({
    required this.bird,
    required this.blocks,
    required this.enemies,
    required this.particles,
    required this.groundY,
    required this.showSlingshot,
    this.dragPosition,
    required this.initialBirdPosition,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Dibujar suelo
    final groundPaint = Paint()..color = Colors.green[700]!;
    canvas.drawRect(
      Rect.fromLTWH(0, groundY, size.width + 1200, size.height - groundY),
      groundPaint,
    );

    // Línea de tierra/césped
    final dirtPaint = Paint()..color = Colors.brown[600]!;
    canvas.drawRect(
      Rect.fromLTWH(
        0,
        groundY + 30,
        size.width + 1200,
        size.height - groundY - 30,
      ),
      dirtPaint,
    );

    // Dibujar honda
    if (showSlingshot) {
      SlingshotPainter(birdPosition: bird.position).paint(canvas, size);
    }

    // Dibujar trayectoria predictiva
    if (dragPosition != null && showSlingshot) {
      TrajectoryPainter(
        startPosition: initialBirdPosition,
        currentDragPosition: dragPosition!,
      ).paint(canvas, size);
    }

    // Dibujar objetos del juego
    GameObjectsPainter(
      bird: bird,
      blocks: blocks,
      enemies: enemies,
      particles: particles,
    ).paint(canvas, size);
  }

  @override
  bool shouldRepaint(_GamePainter oldDelegate) => true;
}
