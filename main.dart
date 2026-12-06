
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AnimalTalkApp());
}

class AnimalTalkApp extends StatelessWidget {
  const AnimalTalkApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'AnimalTalk AI',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0B1020),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF9B70FF),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const AnimalTalkHome(),
    );
  }
}

class AnimalTalkHome extends StatefulWidget {
  const AnimalTalkHome({super.key});

  @override
  State<AnimalTalkHome> createState() => _AnimalTalkHomeState();
}

class _AnimalTalkHomeState extends State<AnimalTalkHome> {
  final AudioRecorder recorder = AudioRecorder();
  final AudioPlayer player = AudioPlayer();
  final stt.SpeechToText speech = stt.SpeechToText();
  final TextEditingController textController =
      TextEditingController();

  StreamSubscription<Amplitude>? amplitudeSubscription;

  int selectedTab = 0;
  bool isRecording = false;
  bool isListening = false;
  bool speechAvailable = false;
  double amplitude = 0;
  String? currentRecording;
  String interpretation = '';
  String intention = '';
  String statusMessage = 'Ready to communicate with your cat';

  List<String> recordings = [];

  @override
  void initState() {
    super.initState();
    loadRecordings();
    initializeSpeech();
  }

  Future<Directory> getRecordingDirectory() async {
    final directory = await getApplicationDocumentsDirectory();
    final folder = Directory('${directory.path}/cat_recordings');

    if (!await folder.exists()) {
      await folder.create(recursive: true);
    }

    return folder;
  }

  Future<void> loadRecordings() async {
    final folder = await getRecordingDirectory();

    final files = folder
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.wav'))
        .map((file) => file.path)
        .toList();

    files.sort((a, b) => b.compareTo(a));

    if (mounted) {
      setState(() {
        recordings = files;
      });
    }
  }

  Future<void> initializeSpeech() async {
    try {
      speechAvailable = await speech.initialize();
      if (mounted) setState(() {});
    } catch (_) {
      speechAvailable = false;
    }
  }

  Future<void> startRecording() async {
    try {
      if (isRecording) return;

      final allowed = await recorder.hasPermission();

      if (!allowed) {
        showMessage('Please allow microphone permission.');
        return;
      }

      final folder = await getRecordingDirectory();

      final filePath =
          '${folder.path}/cat_${DateTime.now().millisecondsSinceEpoch}.wav';

      await recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: 44100,
          numChannels: 1,
        ),
        path: filePath,
      );

      amplitudeSubscription?.cancel();

      amplitudeSubscription =
          recorder.onAmplitudeChanged(
        const Duration(milliseconds: 150),
      ).listen((value) {
        if (mounted) {
          setState(() {
            amplitude = value.current;
          });
        }
      });

      setState(() {
        isRecording = true;
        currentRecording = filePath;
        statusMessage = 'Listening to your cat...';
      });
    } catch (e) {
      showMessage('Recording error: $e');
    }
  }

  Future<void> stopRecording() async {
    try {
      if (!isRecording) return;

      final path = await recorder.stop();

      await amplitudeSubscription?.cancel();

      if (path != null) {
        await loadRecordings();

        setState(() {
          currentRecording = path;
          isRecording = false;
          amplitude = 0;
          statusMessage = 'Recording saved successfully';
          interpretation =
              'Recording saved. Connect a validated cat sound AI model to analyze this recording.';
        });
      }
    } catch (e) {
      showMessage('Could not stop recording: $e');
    }
  }

  Future<void> playRecording(String path) async {
    try {
      await player.stop();
      await player.setFilePath(path);
      await player.play();
    } catch (e) {
      showMessage('Playback error: $e');
    }
  }

  Future<void> deleteRecording(String path) async {
    try {
      final file = File(path);

      if (await file.exists()) {
        await file.delete();
      }

      await loadRecordings();
      showMessage('Recording deleted');
    } catch (e) {
      showMessage('Could not delete recording: $e');
    }
  }

  Future<void> startVoiceInput() async {
    if (!speechAvailable) {
      await initializeSpeech();
    }

    if (!speechAvailable) {
      showMessage('Speech recognition is unavailable.');
      return;
    }

    try {
      setState(() {
        isListening = true;
      });

      await speech.listen(
        listenFor: const Duration(seconds: 30),
        onResult: (result) {
          if (!mounted) return;

          setState(() {
            textController.text = result.recognizedWords;
          });
        },
      );
    } catch (e) {
      showMessage('Voice input error: $e');
    }
  }

  Future<void> stopVoiceInput() async {
    await speech.stop();

    if (mounted) {
      setState(() {
        isListening = false;
      });
    }
  }

  String detectIntention(String sentence) {
    final words = sentence.toLowerCase();

    if (words.contains('eat') ||
        words.contains('food') ||
        words.contains('feed') ||
        words.contains('hungry')) {
      return 'Feeding routine cue';
    }

    if (words.contains('play') ||
        words.contains('toy') ||
        words.contains('fun')) {
      return 'Play invitation cue';
    }

    if (words.contains('relax') ||
        words.contains('safe') ||
        words.contains('calm')) {
      return 'Gentle comfort cue';
    }

    if (words.contains('come') ||
        words.contains('here') ||
        words.contains('kitty')) {
      return 'Attention cue';
    }

    return 'General attention cue';
  }

  Future<void> generateCatCue() async {
    final sentence = textController.text.trim();

    if (sentence.isEmpty) {
      showMessage('Speak or type something first.');
      return;
    }

    try {
      final detected = detectIntention(sentence);

      setState(() {
        intention = detected;
        statusMessage = 'Creating communication cue...';
      });

      final folder = await getRecordingDirectory();
      final filePath =
          '${folder.path}/cat_cue_${DateTime.now().millisecondsSinceEpoch}.wav';

      final frequency = detected.contains('Feeding')
          ? 950.0
          : detected.contains('Play')
              ? 1250.0
              : detected.contains('comfort')
                  ? 650.0
                  : 850.0;

      await createSoundCue(filePath, frequency);

      await player.stop();
      await player.setFilePath(filePath);
      await player.play();

      setState(() {
        statusMessage = 'Communication cue playing';
        interpretation =
            'Your English message: "$sentence"\n\n'
            'Detected intention: $detected\n\n'
            'Output: A gentle synthesized sound cue. '
            'This is not a literal cat-language translation.';
      });
    } catch (e) {
      showMessage('Sound generation error: $e');
    }
  }

  Future<void> createSoundCue(
    String filePath,
    double frequency,
  ) async {
    const sampleRate = 44100;
    const durationSeconds = 0.9;

    final sampleCount = sampleRate * durationSeconds;
    final bytes = Uint8List(44 + sampleCount * 2);
    final data = ByteData.sublistView(bytes);

    void writeText(int offset, String value) {
      for (int i = 0; i < value.length; i++) {
        data.setUint8(offset + i, value.codeUnitAt(i));
      }
    }

    writeText(0, 'RIFF');
    data.setUint32(4, 36 + sampleCount * 2, Endian.little);
    writeText(8, 'WAVE');
    writeText(12, 'fmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little);
    data.setUint16(22, 1, Endian.little);
    data.setUint32(24, sampleRate, Endian.little);
    data.setUint32(28, sampleRate * 2, Endian.little);
    data.setUint16(32, 2, Endian.little);
    data.setUint16(34, 16, Endian.little);
    writeText(36, 'data');
    data.setUint32(40, sampleCount * 2, Endian.little);

    for (int i = 0; i < sampleCount; i++) {
      final time = i / sampleRate;

      final envelope = min(
        1.0,
        min(time / 0.08, (durationSeconds - time) / 0.15),
      ).clamp(0.0, 1.0);

      final frequencySweep = frequency + (150 * time);
      final sample = sin(2 * pi * frequencySweep * time) *
          envelope *
          0.10;

      final value = (sample * 32767).round();

      data.setInt16(
        44 + i * 2,
        value,
        Endian.little,
      );
    }

    await File(filePath).writeAsBytes(bytes);
  }

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget buildCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Color color = const Color(0xFF9B70FF),
  }) {
    return Card(
      color: const Color(0xFF171E33),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: color.withValues(alpha: 0.16),
                child: Icon(icon, color: color, size: 27),
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios, size: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget buildHome() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'ANIMALTALK AI',
          style: TextStyle(
            letterSpacing: 3,
            fontSize: 13,
            color: Color(0xFFB49AFF),
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Understand your cat.',
          style: TextStyle(
            fontSize: 27,
            fontWeight: FontWeight.bold,
          ),
        ),
        const Text(
          'A new way to explore cat communication.',
          style: TextStyle(color: Colors.white60),
        ),
        const SizedBox(height: 25),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(
              colors: [
                Color(0xFF49328C),
                Color(0xFF172E58),
              ],
            ),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.pets, size: 38),
              SizedBox(height: 14),
              Text(
                'Your Cat Communication Assistant',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 8),
              Text(
                'Record sounds, explore possible meanings '
                'and create gentle communication cues.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        buildCard(
          icon: Icons.mic,
          title: 'Cat to English',
          subtitle: 'Record and analyze cat vocalizations',
          onTap: () => setState(() => selectedTab = 1),
        ),
        buildCard(
          icon: Icons.graphic_eq,
          title: 'English to Cat',
          subtitle: 'Speak or type and create a sound cue',
          onTap: () => setState(() => selectedTab = 2),
          color: const Color(0xFF36D8C0),
        ),
        buildCard(
          icon: Icons.history,
          title: 'Recording History',
          subtitle: '${recordings.length} saved recordings',
          onTap: () => setState(() => selectedTab = 3),
        ),
        const SizedBox(height: 20),
        const Text(
          'Offline recording available',
          style: TextStyle(color: Colors.greenAccent),
        ),
      ],
    );
  }

  Widget buildRecorder() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'CAT VOICE RECORDER',
          style: TextStyle(
            fontSize: 23,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          'Capture your cat’s natural vocalizations.',
          style: TextStyle(color: Colors.white60),
        ),
        const SizedBox(height: 35),
        Container(
          height: 180,
          decoration: BoxDecoration(
            color: const Color(0xFF171E33),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isRecording ? Icons.graphic_eq : Icons.pets,
                size: 55,
                color: const Color(0xFFB49AFF),
              ),
              const SizedBox(height: 15),
              Text(
                isRecording ? 'RECORDING...' : 'READY TO RECORD',
                style: const TextStyle(
                  letterSpacing: 2,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                statusMessage,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white60,
                  fontSize: 12,
                ),
              ),
              if (isRecording)
                Text(
                  'Audio level: ${amplitude.toStringAsFixed(1)} dB',
                  style: const TextStyle(color: Colors.greenAccent),
                ),
            ],
          ),
        ),
        const SizedBox(height: 25),
        Center(
          child: IconButton.filled(
            onPressed: isRecording ? stopRecording : startRecording,
            iconSize: 42,
            padding: const EdgeInsets.all(20),
            style: IconButton.styleFrom(
              backgroundColor: isRecording
                  ? Colors.redAccent
                  : const Color(0xFF895DFF),
            ),
            icon: Icon(
              isRecording ? Icons.stop : Icons.mic,
            ),
          ),
        ),
        const SizedBox(height: 15),
        Center(
          child: Text(
            isRecording ? 'TAP TO STOP' : 'TAP TO RECORD',
            style: const TextStyle(letterSpacing: 2),
          ),
        ),
        if (interpretation.isNotEmpty) ...[
          const SizedBox(height: 25),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(interpretation),
            ),
          ),
        ],
      ],
    );
  }

  Widget buildTalk() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'ENGLISH TO CAT',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          'Speak or type a message for your cat.',
          style: TextStyle(color: Colors.white60),
        ),
        const SizedBox(height: 25),
        TextField(
          controller: textController,
          maxLines: 4,
          decoration: InputDecoration(
            hintText: 'Example: Come here, kitty...',
            filled: true,
            fillColor: const Color(0xFF171E33),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 15),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: isListening
                    ? stopVoiceInput
                    : startVoiceInput,
                icon: Icon(
                  isListening ? Icons.stop : Icons.mic,
                ),
                label: Text(
                  isListening ? 'Stop listening' : 'Speak English',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        SizedBox(
          height: 55,
          child: FilledButton.icon(
            onPressed: generateCatCue,
            icon: const Icon(Icons.graphic_eq),
            label: const Text('GENERATE CAT CUE'),
          ),
        ),
        const SizedBox(height: 25),
        if (interpretation.isNotEmpty)
          Card(
            color: const Color(0xFF171E33),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'COMMUNICATION RESULT',
                    style: TextStyle(
                      color: Color(0xFFB49AFF),
                      letterSpacing: 1.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(interpretation),
                  const SizedBox(height: 10),
                  if (intention.isNotEmpty)
                    Text(
                      intention,
                      style: const TextStyle(
                        color: Colors.greenAccent,
                      ),
                    ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 20),
        const Text(
          'Note: Sound cues are experimental attention signals, '
          'not verified cat-language translations.',
          style: TextStyle(
            color: Colors.white54,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  Widget buildHistory() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'RECORDING HISTORY',
          style: TextStyle(
            fontSize: 23,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 20),
        if (recordings.isEmpty)
          const Text(
            'No recordings yet. Record your cat to get started
