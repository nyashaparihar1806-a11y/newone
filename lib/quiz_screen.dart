import 'dart:async';

import 'package:flutter/material.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;

import 'score_screen.dart';

class QuizScreen extends StatefulWidget {
  final String name;
  final String serverUrl;

  const QuizScreen({
    super.key,
    required this.name,
    required this.serverUrl,
  });

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  late final IO.Socket socket;

  Map<String, dynamic>? currentQuestion;

  int questionIndex = 0;
  int totalQuestions = 0;

  int timeLeft = 20;
  Timer? timer;

  String selectedAnswer = '';
  bool answered = false;
  bool isCorrect = false;

  int pointsEarned = 0;
  int totalScore = 0;

  String gameState = 'waiting';

  static const int questionTime = 20;

  final List<Color> optionColors = const [
    Color(0xFFE21B3C),
    Color(0xFF1368CE),
    Color(0xFFD89E00),
    Color(0xFF26890C),
  ];

  @override
  void initState() {
    super.initState();
    _connectSocket();
  }

  void _connectSocket() {
    socket = IO.io(
      widget.serverUrl,
      IO.OptionBuilder()
          .setTransports(['websocket'])
          .enableAutoConnect()
          .enableReconnection()
          .build(),
    );

    socket.onConnect((_) {
      debugPrint('Socket Connected');
    });

    socket.onConnectError((data) {
      debugPrint('Connection Error: $data');
    });

    socket.onDisconnect((_) {
      debugPrint('Socket Disconnected');
    });

    socket.on('new_question', (data) {
      if (!mounted) return;

      setState(() {
        currentQuestion =
        Map<String, dynamic>.from(data['question']);

        questionIndex = data['index'] ?? 0;
        totalQuestions = data['total'] ?? 0;

        selectedAnswer = '';
        answered = false;
        isCorrect = false;
        pointsEarned = 0;

        timeLeft = questionTime;

        gameState = 'question';
      });

      _startTimer();
    });

    socket.on('answer_result', (data) {
      if (!mounted) return;

      timer?.cancel();

      setState(() {
        isCorrect = data['correct'] ?? false;
        pointsEarned = data['points'] ?? 0;
        totalScore += pointsEarned;

        gameState = 'result';
      });
    });

    socket.on('answer_result', (data) {
      setState(() {
        isCorrect = data['correct'];
        pointsEarned = data['points'];
        totalScore += pointsEarned;
        gameState = 'result';
      });
      timer?.cancel();

      Future.delayed(Duration(seconds: 3), () {
        socket.emit('next_question');
      });
    });

    socket.on('game_over', (_) {
      if (!mounted) return;

      timer?.cancel();

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ScoreScreen(
            name: widget.name,
            score: totalScore,
          ),
        ),
      );
    });
  }

  void _startTimer() {
    timer?.cancel();

    timer = Timer.periodic(
      const Duration(seconds: 1),
          (timer) {
        if (!mounted) return;

        if (timeLeft > 0) {
          setState(() {
            timeLeft--;
          });
        } else {
          timer.cancel();

          if (!answered) {
            _submitAnswer('');
          }
        }
      },
    );
  }

  void _submitAnswer(String answer) {
    if (answered || currentQuestion == null) return;

    setState(() {
      answered = true;
      selectedAnswer = answer;
    });

    timer?.cancel();

    socket.emit('submit_answer', {
      'name': widget.name,
      'answer': answer,
      'timeLeft': timeLeft,
    });
  }

  Color _getOptionColor(int index) {
    if (currentQuestion == null) {
      return optionColors[index];
    }

    if (!answered) {
      return optionColors[index];
    }

    final option = currentQuestion!['options'][index];
    final correctAnswer = currentQuestion!['correct'];

    if (option == correctAnswer) {
      return Colors.green;
    }

    if (option == selectedAnswer) {
      return Colors.red;
    }

    return optionColors[index].withOpacity(0.4);
  }

  @override
  void dispose() {
    timer?.cancel();

    socket.dispose();
    socket.disconnect();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    switch (gameState) {
      case 'waiting':
        return _buildWaitingScreen();

      case 'result':
        return _buildResultScreen();

      default:
        return _buildQuestionScreen();
    }
  }

  Widget _buildWaitingScreen() {
    return Scaffold(
      backgroundColor: const Color(0xFF46178F),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(
              color: Colors.white,
            ),
            const SizedBox(height: 20),
            const Text(
              'Host ka wait karo...',
              style: TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              widget.name,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 16,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultScreen() {
    return Scaffold(
      backgroundColor:
      isCorrect ? Colors.green : Colors.red,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              isCorrect ? 'RIGHT' : 'WRONG',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 36,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 20),
            if (isCorrect)
              Text(
                '+$pointsEarned points',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                ),
              ),
            const SizedBox(height: 10),
            Text(
              'Total Score: $totalScore',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Wait for nxt ques',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 16,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuestionScreen() {
    return Scaffold(
      backgroundColor: const Color(0xFF46178F),
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(),

            LinearProgressIndicator(
              value: timeLeft / questionTime,
              backgroundColor: Colors.white24,
              color:
              timeLeft <= 5 ? Colors.red : Colors.white,
              minHeight: 6,
            ),

            const SizedBox(height: 16),

            if (currentQuestion != null)
              _buildQuestionCard(),

            if (currentQuestion != null)
              Expanded(
                child: _buildOptionsGrid(),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        mainAxisAlignment:
        MainAxisAlignment.spaceBetween,
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: timeLeft <= 5
                  ? Colors.red
                  : Colors.white,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                '$timeLeft',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: timeLeft <= 5
                      ? Colors.white
                      : const Color(0xFF46178F),
                ),
              ),
            ),
          ),

          Text(
            '${questionIndex + 1}/$totalQuestions',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),

          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 8,
            ),
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '$totalScore',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuestionCard() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          currentQuestion!['question'],
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildOptionsGrid() {
    final options =
    List<String>.from(currentQuestion!['options']);

    return Padding(
      padding: const EdgeInsets.all(16),
      child: GridView.builder(
        itemCount: options.length,
        gridDelegate:
        const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemBuilder: (context, index) {
          final option = options[index];

          return GestureDetector(
            onTap: answered
                ? null
                : () => _submitAnswer(option),
            child: AnimatedContainer(
              duration: const Duration(
                milliseconds: 300,
              ),
              decoration: BoxDecoration(
                color: _getOptionColor(index),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    option,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}