import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import '../services/plant_classifier_service.dart';

class PlantGalleryDetectorScreen extends StatefulWidget {
  const PlantGalleryDetectorScreen({super.key});

  @override
  State<PlantGalleryDetectorScreen> createState() => _PlantGalleryDetectorScreenState();
}

class _PlantGalleryDetectorScreenState extends State<PlantGalleryDetectorScreen> {
  final PlantClassifierService _classifierService = PlantClassifierService();
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  File? _selectedImage;
  String? _detectedDisease;
  double? _confidence;
  List<MapEntry<String, double>> _top3Predictions = [];
  bool _isAnalyzing = false;
  bool _isModelLoaded = false;

  List<ChatMessage> _chatMessages = [];
  GenerativeModel? _geminiModel;
  ChatSession? _chatSession;
  bool _isSendingMessage = false;

  @override
  void initState() {
    super.initState();
    _initializeModel();
  }

  Future<void> _initializeModel() async {
    await _classifierService.initialize();
    setState(() {
      _isModelLoaded = true;
    });

    // Inicializar Gemini
    _geminiModel = GenerativeModel(
      model: 'gemini-2.0-flash',
      apiKey: 'AIzaSyAGK9aMXybaYSqVBaifgcEPVPIZkgPCMIk',
    );
  }

  Future<void> _pickImage() async {
    try {
      final XFile? image = await _picker.pickImage(source: ImageSource.gallery);
      if (image != null) {
        setState(() {
          _selectedImage = File(image.path);
          _detectedDisease = null;
          _confidence = null;
          _top3Predictions = [];
          _chatMessages = [];
          _chatSession = null;
        });
        _analyzeImage();
      }
    } catch (e) {
      print('Error al seleccionar imagen: $e');
    }
  }

  Future<void> _analyzeImage() async {
    if (_selectedImage == null || !_isModelLoaded) return;

    setState(() {
      _isAnalyzing = true;
    });

    try {
      final imageBytes = await _selectedImage!.readAsBytes();
      final result = await _classifierService.classifyImage(imageBytes);

      if (result != null && mounted) {
        setState(() {
          _detectedDisease = result['disease'];
          _confidence = result['confidence'];
          _top3Predictions = List<MapEntry<String, double>>.from(result['top3'] ?? []);
        });

        // Iniciar sesión de chat con contexto
        _initializeChatSession();
      }
    } catch (e) {
      print('Error al analizar imagen: $e');
    } finally {
      setState(() {
        _isAnalyzing = false;
      });
    }
  }

  void _initializeChatSession() {
    if (_geminiModel == null || _detectedDisease == null) return;

    final contextPrompt = '''
You are an agricultural AI assistant. A plant disease detection has been made with the following results:
- Detected Disease: $_detectedDisease
- Confidence: ${_confidence?.toStringAsFixed(1)}%
- Top 3 predictions: ${_top3Predictions.map((e) => '${e.key} (${e.value.toStringAsFixed(1)}%)').join(', ')}

Please help the user with questions about this detection, providing information about:
- What this disease is
- Symptoms and signs
- Treatment recommendations
- Prevention methods
- Impact on crops

Respond in Spanish and be helpful and informative.
''';

    _chatSession = _geminiModel!.startChat(history: [
      Content.text(contextPrompt),
      Content.model([TextPart('Entendido. Estoy listo para ayudarte con preguntas sobre la detección de $_detectedDisease. ¿Qué te gustaría saber?')]),
    ]);
  }

  Future<void> _sendMessage() async {
    if (_messageController.text.trim().isEmpty || _chatSession == null) return;

    final userMessage = _messageController.text.trim();
    _messageController.clear();

    setState(() {
      _chatMessages.add(ChatMessage(text: userMessage, isUser: true));
      _isSendingMessage = true;
    });

    _scrollToBottom();

    try {
      final response = await _chatSession!.sendMessage(Content.text(userMessage));
      final responseText = response.text ?? 'Lo siento, no pude generar una respuesta.';

      setState(() {
        _chatMessages.add(ChatMessage(text: responseText, isUser: false));
        _isSendingMessage = false;
      });

      _scrollToBottom();
    } catch (e) {
      setState(() {
        _chatMessages.add(ChatMessage(
          text: 'Error al procesar la pregunta. Verifica tu conexión a internet e intenta de nuevo.',
          isUser: false,
        ));
        _isSendingMessage = false;
      });
      print('Error al enviar mensaje a Gemini: $e');
    }
  }

  void _scrollToBottom() {
    Future.delayed(Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Color _getConfidenceColor(double confidence) {
    if (confidence >= 70) return Colors.green;
    if (confidence >= 50) return Colors.orange;
    return Colors.red;
  }

  String _formatDiseaseName(String disease) {
    return disease
        .split(' ')
        .map((word) => word.isEmpty ? '' : word[0].toUpperCase() + word.substring(1))
        .join(' ');
  }

  @override
  void dispose() {
    _classifierService.dispose();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: Colors.grey[100],
      appBar: AppBar(
        title: Text('Análisis desde Galería'),
        backgroundColor: Color(0xFF00897B),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: Icon(Icons.photo_library),
            onPressed: _pickImage,
            tooltip: 'Seleccionar otra imagen',
          ),
        ],
      ),
      body: SafeArea(
        child: _selectedImage == null
            ? _buildEmptyState()
            : Column(
                children: [
                  _buildImageAndResults(),
                  if (_detectedDisease != null) _buildChatSection(),
                ],
              ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.photo_library_outlined,
            size: 100,
            color: Colors.grey[400],
          ),
          const SizedBox(height: 20),
          Text(
            'Selecciona una imagen',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Colors.grey[600],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Toca el botón + para comenzar',
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey[500],
            ),
          ),
          const SizedBox(height: 30),
          ElevatedButton.icon(
            onPressed: _pickImage,
            icon: Icon(Icons.add_photo_alternate),
            label: Text('Seleccionar Imagen'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Color(0xFF00897B),
              foregroundColor: Colors.white,
              padding: EdgeInsets.symmetric(horizontal: 30, vertical: 15),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImageAndResults() {
    return Container(
      color: Colors.white,
      child: Column(
        children: [
          // Imagen seleccionada
          Container(
            height: 200,
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.black,
            ),
            child: _selectedImage != null
                ? Image.file(_selectedImage!, fit: BoxFit.contain)
                : SizedBox(),
          ),

          // Resultados de detección
          if (_isAnalyzing)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(color: Color(0xFF00897B)),
                  SizedBox(width: 16),
                  Text('Analizando imagen...'),
                ],
              ),
            ),

          if (_detectedDisease != null && !_isAnalyzing)
            Container(
              margin: EdgeInsets.all(16),
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _getConfidenceColor(_confidence!).withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _getConfidenceColor(_confidence!),
                  width: 2,
                ),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(
                        _detectedDisease!.contains('healthy')
                            ? Icons.check_circle
                            : Icons.warning_amber_rounded,
                        color: _getConfidenceColor(_confidence!),
                        size: 40,
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _formatDiseaseName(_detectedDisease!),
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              '${_confidence!.toStringAsFixed(1)}% de confianza',
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.grey[600],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (_top3Predictions.length > 1) ...[
                    Divider(height: 24),
                    Text(
                      'Otras posibilidades:',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey[600],
                      ),
                    ),
                    SizedBox(height: 8),
                    ..._top3Predictions.skip(1).map((entry) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _formatDiseaseName(entry.key),
                                style: TextStyle(fontSize: 11),
                              ),
                            ),
                            Text(
                              '${entry.value.toStringAsFixed(1)}%',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.grey[600],
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildChatSection() {
    return Expanded(
      child: Container(
        decoration: BoxDecoration(
          color: Colors.grey[100],
        ),
        child: Column(
          children: [
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Color(0xFF00897B),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black12,
                    blurRadius: 4,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Icon(Icons.chat_bubble_outline, color: Colors.white, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'Pregunta sobre esta detección',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),

            Expanded(
              child: _chatMessages.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.question_answer_outlined,
                              size: 60, color: Colors.grey[400]),
                          SizedBox(height: 12),
                          Text(
                            '¿Tienes preguntas sobre esta enfermedad?',
                            style: TextStyle(color: Colors.grey[600]),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      controller: _scrollController,
                      padding: EdgeInsets.all(16),
                      itemCount: _chatMessages.length,
                      itemBuilder: (context, index) {
                        return _buildChatBubble(_chatMessages[index]);
                      },
                    ),
            ),

            if (_isSendingMessage)
              Padding(
                padding: const EdgeInsets.all(8.0),
                child: Row(
                  children: [
                    SizedBox(width: 16),
                    SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF00897B),
                      ),
                    ),
                    SizedBox(width: 12),
                    Text('Gemini está escribiendo...', style: TextStyle(color: Colors.grey[600])),
                  ],
                ),
              ),

            Container(
              padding: EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black12,
                    blurRadius: 4,
                    offset: Offset(0, -2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      decoration: InputDecoration(
                        hintText: 'Escribe tu pregunta...',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(25),
                          borderSide: BorderSide.none,
                        ),
                        filled: true,
                        fillColor: Colors.grey[200],
                        contentPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  SizedBox(width: 8),
                  CircleAvatar(
                    backgroundColor: Color(0xFF00897B),
                    child: IconButton(
                      icon: Icon(Icons.send, color: Colors.white),
                      onPressed: _sendMessage,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChatBubble(ChatMessage message) {
    return Align(
      alignment: message.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: EdgeInsets.only(bottom: 12),
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: message.isUser ? Color(0xFF00897B) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black12,
              blurRadius: 4,
              offset: Offset(0, 2),
            ),
          ],
        ),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
        child: Text(
          message.text,
          style: TextStyle(
            color: message.isUser ? Colors.white : Colors.black87,
            fontSize: 14,
          ),
        ),
      ),
    );
  }
}

class ChatMessage {
  final String text;
  final bool isUser;

  ChatMessage({required this.text, required this.isUser});
}
