import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PyUploaderApp());
}

class PyUploaderApp extends StatelessWidget {
  const PyUploaderApp({super.key});

  @override
  Widget build(BuildContext context) {
    final baseTheme = ThemeData.dark(useMaterial3: true);
    return MaterialApp(
      title: 'Py Uploader',
      debugShowCheckedModeBanner: false,
      theme: baseTheme.copyWith(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF3B82F6),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF0F172A),
        textTheme: GoogleFonts.cairoTextTheme(baseTheme.textTheme),
      ),
      builder: (context, child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String? _serverUrl;
  bool _isLoading = false;
  String _statusMessage = 'جاهز لرفع ملفات Python (.py)';
  String? _selectedFileName;
  String? _selectedFilePath;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _serverUrl = prefs.getString('server_url');
    });
  }

  Future<void> _saveServerUrl(String rawUrl) async {
    final trimmed = rawUrl.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('server_url', trimmed);
    if (!mounted) return;
    setState(() {
      _serverUrl = trimmed.isEmpty ? null : trimmed;
    });
  }

  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(type: FileType.any);
      if (result == null || result.files.isEmpty) return;

      final file = result.files.single;
      final path = file.path;
      final name = file.name;

      if (!name.toLowerCase().endsWith('.py')) {
        _showSnackBar('يجب أن يكون الملف بصيغة .py فقط', Colors.redAccent);
        return;
      }
      if (path == null || path.isEmpty) {
        _showSnackBar('تعذر قراءة مسار الملف', Colors.redAccent);
        return;
      }

      if (!mounted) return;
      setState(() {
        _selectedFileName = name;
        _selectedFilePath = path;
        _statusMessage = 'الملف المحدد: $name';
      });
    } catch (e) {
      _showSnackBar('حدث خطأ أثناء اختيار الملف: $e', Colors.redAccent);
    }
  }

  Future<void> _uploadSelectedFile() async {
    final url = _serverUrl?.trim() ?? '';
    if (url.isEmpty) {
      _showSnackBar('يرجى إدخال رابط السيرفر من أيقونة الإعدادات أولاً', Colors.orange);
      _showServerDialog();
      return;
    }

    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme || (!uri.isScheme('http') && !uri.isScheme('https'))) {
      _showSnackBar('رابط السيرفر غير صالح (يجب أن يبدأ بـ http:// أو https://)', Colors.redAccent);
      return;
    }

    if (_selectedFilePath == null || _selectedFileName == null) {
      _showSnackBar('يرجى اختيار ملف .py أولاً', Colors.orange);
      return;
    }

    final file = File(_selectedFilePath!);
    if (!await file.exists()) {
      _showSnackBar('الملف غير موجود، أعد اختياره', Colors.redAccent);
      return;
    }

    setState(() {
      _isLoading = true;
      _statusMessage = 'جارٍ رفع $_selectedFileName...';
    });

    try {
      final request = http.MultipartRequest('POST', uri);
      request.files.add(await http.MultipartFile.fromPath('file', file.path));

      final streamedResponse = await request.send().timeout(const Duration(seconds: 30));
      final response = await http.Response.fromStream(streamedResponse);

      if (!mounted) return;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        setState(() => _statusMessage = 'تم رفع $_selectedFileName بنجاح');
        _showSnackBar('تم الرفع بنجاح ✅', Colors.green);
      } else {
        setState(() => _statusMessage = 'فشل الرفع (رمز الحالة: ${response.statusCode})');
        _showSnackBar('فشل الرفع: ${response.statusCode}', Colors.redAccent);
      }
    } on SocketException {
      if (!mounted) return;
      setState(() => _statusMessage = 'لا يوجد اتصال بالإنترنت أو تعذر الوصول للسيرفر');
      _showSnackBar('تعذر الاتصال بالسيرفر، تحقق من الشبكة والرابط', Colors.redAccent);
    } on TimeoutException {
      if (!mounted) return;
      setState(() => _statusMessage = 'انتهت مهلة الاتصال بالسيرفر');
      _showSnackBar('انتهت مهلة الاتصال بالسيرفر', Colors.redAccent);
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMessage = 'حدث خطأ أثناء الرفع');
      _showSnackBar('خطأ في الاتصال: $e', Colors.redAccent);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSnackBar(String msg, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(color: Colors.white)),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showServerDialog() {
    final controller = TextEditingController(text: _serverUrl ?? '');
    showDialog<void>(
      context: context,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('إعدادات السيرفر', style: TextStyle(color: Colors.white)),
          content: TextField(
            controller: controller,
            textDirection: TextDirection.ltr,
            keyboardType: TextInputType.url,
            style: const TextStyle(color: Colors.white),
            decoration: const InputDecoration(
              hintText: 'http://192.168.1.10:5000/upload',
              hintStyle: TextStyle(color: Colors.grey),
              enabledBorder: OutlineInputBorder(
                borderSide: BorderSide(color: Color(0xFF3B82F6)),
              ),
              focusedBorder: OutlineInputBorder(
                borderSide: BorderSide(color: Color(0xFF60A5FA), width: 2),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              onPressed: () async {
                await _saveServerUrl(controller.text);
                if (context.mounted) Navigator.pop(context);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF3B82F6),
                foregroundColor: Colors.white,
              ),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    ).then((_) => controller.dispose());
  }

  @override
  Widget build(BuildContext context) {
    final hasServer = _serverUrl != null && _serverUrl!.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Py Uploader'),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'إعدادات السيرفر',
            icon: const Icon(Icons.settings),
            onPressed: _isLoading ? null : _showServerDialog,
          ),
        ],
      ),
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF1E293B),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF3B82F6).withOpacity(0.28),
                            blurRadius: 24,
                            spreadRadius: 4,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.cloud_upload_outlined,
                        size: 72,
                        color: Color(0xFF60A5FA),
                      ),
                    ),
                    const SizedBox(height: 28),
                    Text(
                      _statusMessage,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16, color: Colors.white70),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A).withOpacity(0.6),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: hasServer ? const Color(0xFF3B82F6).withOpacity(0.5) : Colors.orange.withOpacity(0.5),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            hasServer ? Icons.link : Icons.warning_amber_rounded,
                            size: 18,
                            color: hasServer ? const Color(0xFF60A5FA) : Colors.orange,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              hasServer ? _serverUrl! : 'لم يتم ضبط رابط السيرفر بعد',
                              textDirection: hasServer ? TextDirection.ltr : TextDirection.rtl,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: hasServer ? Colors.white : Colors.orangeAccent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 28),
                    if (_isLoading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: CircularProgressIndicator(color: Color(0xFF60A5FA)),
                      )
                    else ...[
                      ElevatedButton.icon(
                        onPressed: _pickFile,
                        icon: const Icon(Icons.file_open),
                        label: Text(
                          _selectedFileName == null ? 'اختر ملف .py' : 'تغيير الملف',
                          style: const TextStyle(fontSize: 16),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF334155),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(double.infinity, 52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        onPressed: _uploadSelectedFile,
                        icon: const Icon(Icons.upload),
                        label: const Text('رفع إلى السيرفر', style: TextStyle(fontSize: 16)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF3B82F6),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(double.infinity, 52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
