import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:android_intent_plus/android_intent.dart';
import 'package:android_intent_plus/flag.dart';
import 'package:intl/intl.dart';

void main() {
  runApp(const JarvisApp());
}

class JarvisApp extends StatelessWidget {
  const JarvisApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(),
      home: const JarvisScreen(),
    );
  }
}

class JarvisScreen extends StatefulWidget {
  const JarvisScreen({super.key});

  @override
  State<JarvisScreen> createState() => _JarvisScreenState();
}

class _JarvisScreenState extends State<JarvisScreen>
    with SingleTickerProviderStateMixin {
  // Configure a chave via --dart-define.
  final String apiKey = const String.fromEnvironment('GEMINI_API_KEY');

  late GenerativeModel model;
  final stt.SpeechToText speech = stt.SpeechToText();
  final FlutterTts tts = FlutterTts();

  bool isListening = false;
  bool isSpeaking = false;
  bool initialized = false;

  String responseText = '';
  List<Content> history = [];

  Timer? timer;
  int remainingSeconds = 0;

  late AnimationController animationController;
  late Animation<double> animation;

  final List<Color> colors = [
    Colors.blue,
    Colors.cyan,
    Colors.red,
    Colors.purple,
    Colors.orange,
  ];

  int colorIndex = 0;

  @override
  void initState() {
    super.initState();

    if (apiKey.isEmpty) {
      responseText = 'API key not configured';
    } else {
      model = GenerativeModel(
        model: 'gemini-2.5-flash',
        apiKey: apiKey,
      );
    }

    animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    animation = Tween<double>(begin: 0.92, end: 1.08).animate(
      CurvedAnimation(
        parent: animationController,
        curve: Curves.easeInOut,
      ),
    );

    initializeVoice();
  }

  Future<void> initializeVoice() async {
    await tts.setLanguage('en-au');
    await tts.setPitch(0.8);
    await tts.setSpeechRate(0.55);
    await tts.awaitSpeakCompletion(true);

    tts.setCompletionHandler(() {
      if (mounted) {
        setState(() => isSpeaking = false);
      }
    });

    bool available = await speech.initialize(
      onStatus: (status) {
        if (status == 'done' || status == 'notListening') {
          if (mounted) {
            setState(() => isListening = false);
          }
        }
      },
      onError: (error) {
        print('Speech error: $error');
      },
    );

    if (mounted) {
      setState(() => initialized = available);
    }
  }

  Future<void> speak(String text) async {
    if (text.isEmpty) return;

    if (speech.isListening) {
      await speech.stop();
    }

    setState(() {
      responseText = text;
      isSpeaking = true;
      isListening = false;
    });

    await tts.speak(text);
  }

  Future<void> startListening() async {
    if (!initialized) {
      await initializeVoice();
    }

    if (!initialized) {
      speak('Speech recognition is unavailable.');
      return;
    }

    await tts.stop();

    setState(() {
      isListening = true;
      isSpeaking = false;
    });

    await speech.listen(
      onResult: (result) {
        if (result.finalResult) {
          final query = result.recognizedWords.toLowerCase().trim();

          setState(() {
            isListening = false;
          });

          processQuery(query);
        }
      },
      listenFor: const Duration(seconds: 30),
      pauseFor: const Duration(seconds: 4),
      partialResults: false,
    );
  }

  Future<void> processQuery(String query) async {
    if (query.isEmpty) return;

    if (query.contains('time')) {
      tellTime();
      return;
    }

    if (query.contains('set timer')) {
      handleTimer(query);
      return;
    }

    if (query.startsWith('open ')) {
      openApp(query);
      return;
    }

    if (query.contains('weather')) {
      openWeather();
      return;
    }

    if (apiKey.isEmpty) {
      speak('Please configure your Gemini API key.');
      return;
    }

    try {
      final chat = model.startChat(history: history);

      const instruction = '''
You are JARVIS, a helpful voice assistant inspired by a futuristic AI.
Be concise because your responses will be spoken aloud.
Do not claim to be a real person.
''';

      final result = await chat.sendMessage(
        Content.text('$instruction\n\nUser: $query'),
      );

      final answer = result.text ?? 'I could not generate a response.';

      history.add(Content.text(query));
      history.add(Content.text(answer));

      speak(answer);
    } catch (e) {
      print('Gemini error: $e');
      speak('There was an error connecting to Gemini.');
    }
  }

  void tellTime() {
    final time = DateFormat.jm().format(DateTime.now());
    speak('The current time is $time.');
  }

  Future<void> openWeather() async {
    final url = Uri.parse('https://www.google.com/search?q=weather+today');

    try {
      await launchUrl(url, mode: LaunchMode.externalApplication);
      speak('Opening the weather.');
    } catch (e) {
      speak('Unable to open the browser.');
    }
  }

  void handleTimer(String query) {
    final match = RegExp(r'(\d+)\s*(minute|min|m)')
        .firstMatch(query);

    if (match == null) {
      speak('Please say the number of minutes.');
      return;
    }

    final minutes = int.parse(match.group(1)!);
    startTimer(minutes);
  }

  void startTimer(int minutes) {
    timer?.cancel();

    setState(() {
      remainingSeconds = minutes * 60;
    });

    speak('Timer set for $minutes minutes.');

    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }

      if (remainingSeconds <= 1) {
        t.cancel();

        setState(() {
          remainingSeconds = 0;
        });

        speak('Timer completed.');
      } else {
        setState(() {
          remainingSeconds--;
        });
      }
    });
  }

  Future<void> openApp(String query) async {
    final apps = <String, String>{
      'chrome': 'com.android.chrome',
      'whatsapp': 'com.whatsapp',
      'camera': 'com.android.camera',
      'youtube': 'com.google.android.youtube',
      'maps': 'com.google.android.apps.maps',
      'gmail': 'com.google.android.gm',
      'settings': 'com.android.settings',
      'play store': 'com.android.vending',
      'calculator': 'com.android.calculator2',
      'calendar': 'com.google.android.calendar',
      'clock': 'com.android.deskclock',
      'photos': 'com.google.android.apps.photos',
    };

    final cleaned = query.replaceFirst('open ', '').trim();
    String? packageName;

    for (final entry in apps.entries) {
      if (cleaned.contains(entry.key)) {
        packageName = entry.value;
        break;
      }
    }

    if (packageName == null) {
      speak('I could not identify that application.');
      return;
    }

    try {
      final intent = AndroidIntent(
        action: 'android.intent.action.MAIN',
        category: 'android.intent.category.LAUNCHER',
        package: packageName,
        flags: <int>[Flag.FLAG_ACTIVITY_NEW_TASK],
      );

      await intent.launch();
      speak('Opening $cleaned.');
    } catch (e) {
      print(e);
      speak('Unable to open the application.');
    }
  }

  void stopListening() {
    speech.stop();

    setState(() {
      isListening = false;
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    speech.stop();
    tts.stop();
    animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = colors[colorIndex % colors.length];

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text(
          'J.A.R.V.I.S',
          style: TextStyle(
            letterSpacing: 4,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: CircuitPainter(),
            ),
          ),
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (remainingSeconds > 0)
                  Text(
                    'TIMER: '
                    '${(remainingSeconds ~/ 60).toString().padLeft(2, '0')}:'
                    '${(remainingSeconds % 60).toString().padLeft(2, '0')}',
                    style: const TextStyle(
                      color: Colors.orange,
                      fontSize: 25,
                    ),
                  ),
                const SizedBox(height: 20),
                Text(
                  isListening
                      ? 'LISTENING...'
                      : isSpeaking
                          ? 'JARVIS RESPONDING'
                          : 'READY',
                  style: TextStyle(
                    color: color,
                    fontSize: 20,
                    letterSpacing: 3,
                  ),
                ),
                const SizedBox(height: 40),
                AnimatedBuilder(
                  animation: animation,
                  builder: (context, child) {
                    return Transform.scale(
                      scale: isListening || isSpeaking
                          ? animation.value
                          : 1.0,
                      child: GestureDetector(
                        onTap: () {
                          if (isListening) {
                            stopListening();
                          } else {
                            colorIndex++;
                            startListening();
                          }
                        },
                        child: Container(
                          width: 220,
                          height: 220,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [
                                color,
                                color.withOpacity(0.4),
                                Colors.black,
                              ],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: color.withOpacity(0.7),
                                blurRadius: 40,
                                spreadRadius: 10,
                              ),
                            ],
                          ),
                          child: CustomPaint(
                            painter: ReactorPainter(color: color),
                            child: const Center(
                              child: Icon(
                                Icons.power_settings_new,
                                size: 65,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 40),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    responseText,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  onPressed: startListening,
                  icon: const Icon(Icons.mic),
                  label: const Text('FALAR COM JARVIS'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class CircuitPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final random = Random(42);

    final paint = Paint()
      ..color = Colors.blue.withOpacity(0.15)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;

    for (int i = 0; i < 100; i++) {
      final x = random.nextDouble() * size.width;
      final y = random.nextDouble() * size.height;

      final path = Path()
        ..moveTo(x, y)
        ..lineTo(
          x + random.nextDouble() * 80,
          y + random.nextDouble() * 80,
        );

      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class ReactorPainter extends CustomPainter {
  final Color color;

  ReactorPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    final paint = Paint()
      ..color = color
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;

    for (int i = 0; i < 12; i++) {
      final angle = i * pi / 6;

      final start = Offset(
        center.dx + cos(angle) * radius * 0.7,
        center.dy + sin(angle) * radius * 0.7,
      );

      final end = Offset(
        center.dx + cos(angle) * radius * 0.95,
        center.dy + sin(angle) * radius * 0.95,
      );

      canvas.drawLine(start, end, paint);
    }

    canvas.drawCircle(center, radius * 0.6, paint);
    canvas.drawCircle(center, radius * 0.4, paint);
  }

  @override
  bool shouldRepaint(covariant ReactorPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
